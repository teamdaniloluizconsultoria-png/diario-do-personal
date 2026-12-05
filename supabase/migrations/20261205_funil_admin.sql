-- Funil no painel 📊 Personais (só o super admin) — 2026-12-05
-- Para cada Personal: cadastro, e-mail confirmado, alunos, horários na grade, alunos que entraram no app
-- e assinatura. O app monta o funil: cadastrou → confirmou o e-mail → cadastrou aluno → montou horários
-- → aluno entrou no app → assinou.
CREATE OR REPLACE FUNCTION public.admin_funil_personais()
RETURNS TABLE(user_id uuid, nome_profissional text, whatsapp text, created_at timestamptz, email_confirmado boolean,
              total_alunos bigint, total_aulas bigint, alunos_no_app bigint,
              piloto_ate date, assinatura_ate date, plano text, ativo boolean, is_super_admin boolean)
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
         p.piloto_ate, p.assinatura_ate, p.plano, p.ativo, p.is_super_admin
  FROM public.personais p LEFT JOIN auth.users u ON u.id = p.user_id
  ORDER BY p.is_super_admin DESC, p.created_at DESC;
END;
$$;
REVOKE EXECUTE ON FUNCTION public.admin_funil_personais() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_funil_personais() TO authenticated;
