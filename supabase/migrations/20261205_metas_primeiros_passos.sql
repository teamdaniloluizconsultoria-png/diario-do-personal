-- Metas de primeiros passos (Personal e aluno) — 2026-12-05
-- O app mostra o checklist "🎯 Primeiros passos" e marca cada meta sozinho quando ela é cumprida:
--   Personal: 1) alunos e horários  2) WhatsApp + convite para os alunos  3) app na Tela de Início
--             4) avisos no celular  5) horários liberados para reposição
--   Aluno:    1) app na Tela de Início  2) lembretes no celular
-- Quase tudo o app já sabe pelos dados (alunos, aulas, contatos, vinculos, push_inscricoes e
-- app_config 'rep_slots_dow'). Faltavam duas informações:
--   * alunos.convite_em: quando o Personal enviou o convite do app pela mensagem pronta (o app grava
--     ao abrir o WhatsApp com o texto do convite).
--   * metas_concluidas: o que só o aparelho sabe (o app aberto pelo ícone da Tela de Início), gravado
--     por registrar_meta(). Cada conta tem no máximo uma linha por meta.

-- 1) Convite enviado
ALTER TABLE public.alunos ADD COLUMN IF NOT EXISTS convite_em timestamptz;

-- 2) Metas registradas pelo aparelho (leitura só da própria conta; escrita só pela função)
CREATE TABLE IF NOT EXISTS public.metas_concluidas (
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  meta text NOT NULL CHECK (meta IN ('app_instalado')),
  feito_em timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, meta)
);
ALTER TABLE public.metas_concluidas ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.metas_concluidas FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.metas_concluidas TO authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.metas_concluidas TO service_role;
DROP POLICY IF EXISTS metas_select_own ON public.metas_concluidas;
CREATE POLICY metas_select_own ON public.metas_concluidas FOR SELECT TO authenticated
  USING (user_id = (SELECT auth.uid()));

-- Devolve true quando a meta foi registrada agora (false se já estava registrada)
CREATE OR REPLACE FUNCTION public.registrar_meta(p_meta text)
RETURNS boolean
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_uid uuid := auth.uid();
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Faça login para continuar.';
  END IF;
  IF p_meta IS NULL OR p_meta NOT IN ('app_instalado') THEN
    RAISE EXCEPTION 'Meta inválida.';
  END IF;
  INSERT INTO public.metas_concluidas (user_id, meta) VALUES (v_uid, p_meta)
  ON CONFLICT (user_id, meta) DO NOTHING;
  RETURN FOUND;
END;
$$;
REVOKE EXECUTE ON FUNCTION public.registrar_meta(text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.registrar_meta(text) TO authenticated;

-- 3) O Personal liberou ao menos um horário de reposição? (app_config 'rep_slots_dow' = {"1":["06:00"],...})
--    Texto inválido conta como "não" (o painel do administrador nunca quebra por um valor estranho).
CREATE OR REPLACE FUNCTION public._tem_horario_reposicao(p_personal_id uuid)
RETURNS boolean
LANGUAGE plpgsql STABLE SET search_path = public AS $$
DECLARE
  v jsonb;
BEGIN
  SELECT c.valor::jsonb INTO v
  FROM public.app_config c
  WHERE c.personal_id = p_personal_id AND c.chave = 'rep_slots_dow';
  IF v IS NULL OR jsonb_typeof(v) <> 'object' THEN
    RETURN false;
  END IF;
  RETURN EXISTS (
    SELECT 1 FROM jsonb_each(v) e
    WHERE jsonb_typeof(e.value) = 'array' AND jsonb_array_length(e.value) > 0
  );
EXCEPTION WHEN others THEN
  RETURN false;
END;
$$;
REVOKE EXECUTE ON FUNCTION public._tem_horario_reposicao(uuid) FROM PUBLIC, anon, authenticated;

-- 4) Funil do painel 📊 Personais: + os primeiros passos de cada Personal
--    (o tipo de retorno mudou, por isso DROP + CREATE)
DROP FUNCTION IF EXISTS public.admin_funil_personais();
CREATE FUNCTION public.admin_funil_personais()
RETURNS TABLE(user_id uuid, nome_profissional text, whatsapp text, created_at timestamptz, email_confirmado boolean,
              total_alunos bigint, total_aulas bigint, alunos_no_app bigint,
              piloto_ate date, assinatura_ate date, plano text, ativo boolean, is_super_admin boolean,
              alunos_com_whats bigint, alunos_convidados bigint,
              app_instalado boolean, avisos_ativos boolean, reposicao_liberada boolean)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.personais pa WHERE pa.user_id = auth.uid() AND pa.is_super_admin = true) THEN
    RAISE EXCEPTION 'Acesso restrito ao administrador principal.';
  END IF;
  RETURN QUERY
  SELECT p.user_id, p.nome_profissional, p.whatsapp, p.created_at, (u.email_confirmed_at IS NOT NULL),
         (SELECT count(*) FROM public.alunos a WHERE a.personal_id = p.user_id),
         (SELECT count(*) FROM public.aulas au WHERE au.personal_id = p.user_id),
         (SELECT count(DISTINCT v.aluno_id) FROM public.vinculos v WHERE v.personal_id = p.user_id),
         p.piloto_ate, p.assinatura_ate, p.plano, p.ativo, p.is_super_admin,
         (SELECT count(*) FROM public.alunos a
            WHERE a.personal_id = p.user_id
              AND EXISTS (SELECT 1 FROM public.contatos ct WHERE ct.aluno_id = a.id AND coalesce(btrim(ct.telefone), '') <> '')),
         (SELECT count(*) FROM public.alunos a
            WHERE a.personal_id = p.user_id
              AND (a.convite_em IS NOT NULL OR EXISTS (SELECT 1 FROM public.vinculos v2 WHERE v2.aluno_id = a.id))),
         EXISTS (SELECT 1 FROM public.metas_concluidas m WHERE m.user_id = p.user_id AND m.meta = 'app_instalado'),
         EXISTS (SELECT 1 FROM public.push_inscricoes ps WHERE ps.user_id = p.user_id),
         public._tem_horario_reposicao(p.user_id)
  FROM public.personais p LEFT JOIN auth.users u ON u.id = p.user_id
  ORDER BY p.is_super_admin DESC, p.created_at DESC;
END;
$$;
REVOKE EXECUTE ON FUNCTION public.admin_funil_personais() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_funil_personais() TO authenticated;
