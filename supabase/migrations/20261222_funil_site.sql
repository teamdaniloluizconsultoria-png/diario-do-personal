-- Contagem anônima do caminho até o cadastro (2026-12-22, pedido do Danilo)
-- Guarda só TOTAIS por dia, etapa e origem: nenhum identificador de pessoa, aparelho ou IP nesta tabela.
-- O navegador evita contar a mesma etapa duas vezes no mesmo dia (localStorage diario_funil).

CREATE TABLE IF NOT EXISTS public.funil_site (
  dia date NOT NULL,
  etapa text NOT NULL CHECK (etapa IN ('visita','ficou','clique','cadastro','digitou','tentou','erro','criou')),
  origem text NOT NULL CHECK (origem IN ('ads','meta','google','wa','convite','outro','direto')),
  total integer NOT NULL DEFAULT 0,
  PRIMARY KEY (dia, etapa, origem)
);
ALTER TABLE public.funil_site ENABLE ROW LEVEL SECURITY; -- sem políticas: só funções SECURITY DEFINER
REVOKE ALL ON public.funil_site FROM PUBLIC, anon, authenticated;

-- Soma 1 na etapa. Pública (o site é visto sem login); não devolve dado nenhum.
CREATE OR REPLACE FUNCTION public.contar_funil(p_etapa text, p_origem text)
RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_ip text := public._ip_requisicao();
  k_ip text := CASE WHEN v_ip IS NULL THEN NULL ELSE 'funil:ip:' || v_ip END;
  v_orig text := CASE WHEN p_origem IN ('ads','meta','google','wa','convite','direto') THEN p_origem ELSE 'outro' END;
BEGIN
  IF p_etapa IS NULL OR p_etapa NOT IN ('visita','ficou','clique','cadastro','digitou','tentou','erro','criou') THEN RETURN; END IF;
  -- no máximo 120 contagens a cada 15 min pela mesma rede (no 4G muita gente sai pelo mesmo IP);
  -- o IP fica só na tabela do limite, sem ligação com a contagem, e é apagado após 1 dia
  IF public._codigo_bloqueado(k_ip, 120) THEN RETURN; END IF;
  PERFORM public._registrar_tentativa(ARRAY[k_ip]);
  INSERT INTO public.funil_site AS f (dia, etapa, origem, total)
  VALUES ((now() AT TIME ZONE 'America/Sao_Paulo')::date, p_etapa, v_orig, 1)
  ON CONFLICT (dia, etapa, origem) DO UPDATE SET total = f.total + 1;
END;
$$;
REVOKE EXECUTE ON FUNCTION public.contar_funil(text, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.contar_funil(text, text) TO anon, authenticated;

-- Totais para o painel 📊 Personais (só o super admin)
CREATE OR REPLACE FUNCTION public.admin_funil_site()
RETURNS TABLE(dia date, etapa text, origem text, total integer)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.personais pa WHERE pa.user_id = auth.uid() AND pa.is_super_admin = true) THEN
    RAISE EXCEPTION 'Acesso restrito ao administrador principal.';
  END IF;
  RETURN QUERY
  SELECT f.dia, f.etapa, f.origem, f.total
  FROM public.funil_site f
  WHERE f.dia > (now() AT TIME ZONE 'America/Sao_Paulo')::date - 30
  ORDER BY 1 DESC;
END;
$$;
REVOKE EXECUTE ON FUNCTION public.admin_funil_site() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_funil_site() TO authenticated;
