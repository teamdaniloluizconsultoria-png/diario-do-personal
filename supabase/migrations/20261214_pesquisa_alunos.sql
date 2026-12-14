-- Pesquisa anônima com alunos de personal (2026-12-14, pedido do Danilo)
-- Página pública /pesquisa/ (sem login) grava pela RPC responder_pesquisa; só o super admin lê o resultado.

CREATE TABLE IF NOT EXISTS public.pesquisa_alunos (
  id bigserial PRIMARY KEY,
  criado_em timestamptz NOT NULL DEFAULT now(),
  aparelho uuid NOT NULL UNIQUE,                 -- número aleatório guardado no navegador (1 resposta por aparelho)
  treina text NOT NULL CHECK (treina IN ('sim','ja','nao')),
  repoe text CHECK (repoe IN ('sempre','as_vezes','so_ele_falta','nunca')),
  quem_lembra text CHECK (quem_lembra IN ('personal','eu','ninguem')),
  facilidade smallint CHECK (facilidade BETWEEN 1 AND 5),
  perdidas text CHECK (perdidas IN ('0','1','2','3+')),
  como text CHECK (como IN ('whatsapp','app','pessoalmente','outro')),
  historia text CHECK (historia IS NULL OR length(historia) <= 500),
  pode_usar boolean NOT NULL DEFAULT false,
  origem text CHECK (origem IS NULL OR length(origem) <= 40)
);
ALTER TABLE public.pesquisa_alunos ENABLE ROW LEVEL SECURITY; -- sem políticas: só funções SECURITY DEFINER
REVOKE ALL ON public.pesquisa_alunos FROM PUBLIC, anon, authenticated;
REVOKE ALL ON SEQUENCE public.pesquisa_alunos_id_seq FROM PUBLIC, anon, authenticated;

-- Grava uma resposta. Devolve 'ok', 'repetida' ou a mensagem de erro (sem RAISE, para o limite valer).
CREATE OR REPLACE FUNCTION public.responder_pesquisa(
  p_aparelho uuid, p_treina text, p_repoe text, p_quem_lembra text, p_facilidade integer,
  p_perdidas text, p_como text, p_historia text, p_pode_usar boolean, p_origem text)
RETURNS text
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_ip text := public._ip_requisicao();
  k_ip text := CASE WHEN v_ip IS NULL THEN NULL ELSE 'pesquisa:ip:' || v_ip END;
  v_hist text := NULLIF(btrim(left(COALESCE(p_historia, ''), 500)), '');
  v_orig text := NULLIF(left(regexp_replace(COALESCE(p_origem, ''), '[^a-zA-Z0-9_-]', '', 'g'), 40), '');
  v_sim boolean := p_treina IN ('sim','ja');
BEGIN
  IF p_aparelho IS NULL OR p_treina IS NULL OR p_treina NOT IN ('sim','ja','nao') THEN RETURN 'Resposta incompleta.'; END IF;
  IF v_sim AND (p_repoe IS NULL OR p_quem_lembra IS NULL OR p_facilidade IS NULL OR p_perdidas IS NULL OR p_como IS NULL) THEN
    RETURN 'Resposta incompleta.';
  END IF;
  IF p_repoe IS NOT NULL AND p_repoe NOT IN ('sempre','as_vezes','so_ele_falta','nunca') THEN RETURN 'Resposta inválida.'; END IF;
  IF p_quem_lembra IS NOT NULL AND p_quem_lembra NOT IN ('personal','eu','ninguem') THEN RETURN 'Resposta inválida.'; END IF;
  IF p_facilidade IS NOT NULL AND (p_facilidade < 1 OR p_facilidade > 5) THEN RETURN 'Resposta inválida.'; END IF;
  IF p_perdidas IS NOT NULL AND p_perdidas NOT IN ('0','1','2','3+') THEN RETURN 'Resposta inválida.'; END IF;
  IF p_como IS NOT NULL AND p_como NOT IN ('whatsapp','app','pessoalmente','outro') THEN RETURN 'Resposta inválida.'; END IF;
  IF EXISTS (SELECT 1 FROM public.pesquisa_alunos WHERE aparelho = p_aparelho) THEN RETURN 'repetida'; END IF;
  -- no máximo 20 respostas a cada 15 min pela mesma rede (no 4G muita gente sai pelo mesmo IP)
  IF public._codigo_bloqueado(k_ip, 20) THEN RETURN 'Muitas respostas desta rede agora. Tente de novo em alguns minutos.'; END IF;
  PERFORM public._registrar_tentativa(ARRAY[k_ip]);
  INSERT INTO public.pesquisa_alunos (aparelho, treina, repoe, quem_lembra, facilidade, perdidas, como, historia, pode_usar, origem)
  VALUES (p_aparelho, p_treina,
          CASE WHEN v_sim THEN p_repoe END, CASE WHEN v_sim THEN p_quem_lembra END,
          CASE WHEN v_sim THEN p_facilidade::smallint END, CASE WHEN v_sim THEN p_perdidas END,
          CASE WHEN v_sim THEN p_como END, CASE WHEN v_sim THEN v_hist END,
          v_sim AND v_hist IS NOT NULL AND COALESCE(p_pode_usar, false), v_orig)
  ON CONFLICT (aparelho) DO NOTHING;
  RETURN 'ok';
END;
$$;
REVOKE EXECUTE ON FUNCTION public.responder_pesquisa(uuid, text, text, text, integer, text, text, text, boolean, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.responder_pesquisa(uuid, text, text, text, integer, text, text, text, boolean, text) TO anon, authenticated;

-- Resultado para o painel 📊 Personais (só o super admin)
CREATE OR REPLACE FUNCTION public.admin_pesquisa_alunos()
RETURNS json
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
DECLARE v json;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.personais pa WHERE pa.user_id = auth.uid() AND pa.is_super_admin = true) THEN
    RAISE EXCEPTION 'Acesso restrito ao administrador principal.';
  END IF;
  SELECT json_build_object(
    'total', (SELECT count(*) FROM public.pesquisa_alunos),
    'com_personal', (SELECT count(*) FROM public.pesquisa_alunos WHERE treina IN ('sim','ja')),
    'hoje', (SELECT count(*) FROM public.pesquisa_alunos WHERE (criado_em AT TIME ZONE 'America/Sao_Paulo')::date = (now() AT TIME ZONE 'America/Sao_Paulo')::date),
    'treina', (SELECT json_object_agg(treina, n) FROM (SELECT treina, count(*) n FROM public.pesquisa_alunos GROUP BY 1) x),
    'repoe', (SELECT json_object_agg(repoe, n) FROM (SELECT repoe, count(*) n FROM public.pesquisa_alunos WHERE repoe IS NOT NULL GROUP BY 1) x),
    'quem_lembra', (SELECT json_object_agg(quem_lembra, n) FROM (SELECT quem_lembra, count(*) n FROM public.pesquisa_alunos WHERE quem_lembra IS NOT NULL GROUP BY 1) x),
    'facilidade', (SELECT json_object_agg(facilidade, n) FROM (SELECT facilidade, count(*) n FROM public.pesquisa_alunos WHERE facilidade IS NOT NULL GROUP BY 1) x),
    'perdidas', (SELECT json_object_agg(perdidas, n) FROM (SELECT perdidas, count(*) n FROM public.pesquisa_alunos WHERE perdidas IS NOT NULL GROUP BY 1) x),
    'como', (SELECT json_object_agg(como, n) FROM (SELECT como, count(*) n FROM public.pesquisa_alunos WHERE como IS NOT NULL GROUP BY 1) x),
    'origem', (SELECT json_object_agg(o, n) FROM (SELECT COALESCE(origem, 'direto') o, count(*) n FROM public.pesquisa_alunos GROUP BY 1) x),
    'historias', (SELECT COALESCE(json_agg(h ORDER BY h.criado_em DESC), '[]'::json) FROM (
       SELECT criado_em, historia, pode_usar, repoe, quem_lembra FROM public.pesquisa_alunos
       WHERE historia IS NOT NULL ORDER BY criado_em DESC LIMIT 60) h)
  ) INTO v;
  RETURN v;
END;
$$;
REVOKE EXECUTE ON FUNCTION public.admin_pesquisa_alunos() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_pesquisa_alunos() TO authenticated;
