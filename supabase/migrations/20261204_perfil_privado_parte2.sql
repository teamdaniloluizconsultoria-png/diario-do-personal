-- Revisão de segurança 4, parte 2 (2026-12-04).
-- O aluno deixa de ler o status de teste/assinatura do Personal dele.
-- O app no ar (desde a PR #34) já não lê essas colunas direto da tabela:
--   - o Personal lê o próprio perfil completo por meu_perfil_personal() (SECURITY DEFINER);
--   - o aluno lê do Personal só user_id, nome_profissional, whatsapp e pix_key.
-- personal_em_dia() e admin_resumo_personais() são SECURITY DEFINER e não dependem deste privilégio.
-- Para desfazer: GRANT SELECT (piloto_ate, ativo, is_super_admin, plano, assinatura_ate, assinatura_status)
--   ON public.personais TO authenticated;

REVOKE SELECT (piloto_ate, ativo, is_super_admin, plano, assinatura_ate, assinatura_status)
  ON public.personais FROM authenticated;
