-- Primeiros passos: + perfil do Personal e + vídeos do aluno — 2026-12-05
-- Personal: novo 1º passo "Completar seu perfil: WhatsApp e chave Pix" (o app lê do próprio perfil; aqui só o
--           painel do administrador ganha a coluna perfil_completo).
-- Aluno:    novo 3º passo "Ver os 2 vídeos: avisar falta e remarcar". O app grava cada vídeo assistido até o fim
--           (80% ou mais) com registrar_meta('video_avisar_falta') / registrar_meta('video_agendar_reposicao').

-- 1) Metas aceitas
ALTER TABLE public.metas_concluidas DROP CONSTRAINT IF EXISTS metas_concluidas_meta_check;
ALTER TABLE public.metas_concluidas ADD CONSTRAINT metas_concluidas_meta_check
  CHECK (meta IN ('app_instalado', 'video_avisar_falta', 'video_agendar_reposicao'));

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
  IF p_meta IS NULL OR p_meta NOT IN ('app_instalado', 'video_avisar_falta', 'video_agendar_reposicao') THEN
    RAISE EXCEPTION 'Meta inválida.';
  END IF;
  INSERT INTO public.metas_concluidas (user_id, meta) VALUES (v_uid, p_meta)
  ON CONFLICT (user_id, meta) DO NOTHING;
  RETURN FOUND;
END;
$$;
REVOKE EXECUTE ON FUNCTION public.registrar_meta(text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.registrar_meta(text) TO authenticated;

-- 2) Funil do painel 📊 Personais: + perfil completo (WhatsApp e chave Pix preenchidos)
--    (o tipo de retorno mudou, por isso DROP + CREATE)
DROP FUNCTION IF EXISTS public.admin_funil_personais();
CREATE FUNCTION public.admin_funil_personais()
RETURNS TABLE(user_id uuid, nome_profissional text, whatsapp text, created_at timestamptz, email_confirmado boolean,
              total_alunos bigint, total_aulas bigint, alunos_no_app bigint,
              piloto_ate date, assinatura_ate date, plano text, ativo boolean, is_super_admin boolean,
              alunos_com_whats bigint, alunos_convidados bigint,
              app_instalado boolean, avisos_ativos boolean, reposicao_liberada boolean,
              perfil_completo boolean)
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
         public._tem_horario_reposicao(p.user_id),
         (coalesce(btrim(p.whatsapp), '') <> '' AND coalesce(btrim(p.pix_key), '') <> '')
  FROM public.personais p LEFT JOIN auth.users u ON u.id = p.user_id
  ORDER BY p.is_super_admin DESC, p.created_at DESC;
END;
$$;
REVOKE EXECUTE ON FUNCTION public.admin_funil_personais() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_funil_personais() TO authenticated;
