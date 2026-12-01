-- Revisão de segurança (2026-12-01): itens 3 e 4

-- Item 3) Funções do push estavam executáveis por PUBLIC/anon.
-- Causa: "ALTER DEFAULT PRIVILEGES ... IN SCHEMA public REVOKE ..." não remove o privilégio
-- global padrão do PostgreSQL (EXECUTE para PUBLIC); só o default GLOBAL (sem IN SCHEMA) remove.
REVOKE EXECUTE ON FUNCTION public.registrar_push(text, text, text, text) FROM PUBLIC, anon;
REVOKE EXECUTE ON FUNCTION public.remover_push(text) FROM PUBLIC, anon;
REVOKE EXECUTE ON FUNCTION public.testar_push() FROM PUBLIC, anon;
-- Daqui em diante, funções criadas pelo papel postgres não nascem executáveis por PUBLIC.
ALTER DEFAULT PRIVILEGES FOR ROLE postgres REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC;

-- Item 4) Alunos vinculados liam todas as colunas de personais (ids da Kiwify, datas de e-mails...).
-- Passa a liberar só as colunas que o app usa. A RLS (personais_select_self_or_linked) continua valendo.
REVOKE SELECT ON public.personais FROM anon, authenticated;
GRANT SELECT (user_id, nome_profissional, whatsapp, pix_key, piloto_ate, ativo, is_super_admin,
              plano, assinatura_ate, assinatura_status)
  ON public.personais TO authenticated;
