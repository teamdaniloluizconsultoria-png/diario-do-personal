-- Limpeza de segurança (2026-11-30)
-- 1) Remove objetos legados da versão single-tenant (sem uso no front)
DROP FUNCTION IF EXISTS public.horarios_ocupados(date);
DROP FUNCTION IF EXISTS public.my_aluno_id();
DROP FUNCTION IF EXISTS public.is_admin();
DROP TABLE IF EXISTS public.admins;

-- 2) Fecha todas as funções do schema public para anon/PUBLIC
REVOKE EXECUTE ON ALL FUNCTIONS IN SCHEMA public FROM PUBLIC, anon;

-- 3) Funções de trigger: ninguém precisa chamar via API
REVOKE EXECUTE ON FUNCTION public.handle_new_personal_user()    FROM authenticated;
REVOKE EXECUTE ON FUNCTION public.sync_personal_id_from_aluno() FROM authenticated;
REVOKE EXECUTE ON FUNCTION public.trg_gerar_codigo_aluno()      FROM authenticated;

-- 4) RPCs usadas pelo app (usuário logado) + helpers usados nas políticas RLS
GRANT EXECUTE ON FUNCTION public.criar_perfil_personal(text, text, text)               TO authenticated;
GRANT EXECUTE ON FUNCTION public.atualizar_perfil_personal(text, text, text)           TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_resumo_personais()                              TO authenticated;
GRANT EXECUTE ON FUNCTION public.claim_code(text)                                      TO authenticated;
GRANT EXECUTE ON FUNCTION public.registrar_presenca(uuid, date, time, text, boolean)   TO authenticated;
GRANT EXECUTE ON FUNCTION public.agendar_reposicao(uuid, date, time)                   TO authenticated;
GRANT EXECUTE ON FUNCTION public.desmarcar_reposicao(uuid)                             TO authenticated;
GRANT EXECUTE ON FUNCTION public.validar_codigo_aluno(uuid, text)                      TO authenticated;
GRANT EXECUTE ON FUNCTION public.notificar_personal(uuid, text)                        TO authenticated;
GRANT EXECUTE ON FUNCTION public.agenda_ocupacao_personal()                            TO authenticated;
GRANT EXECUTE ON FUNCTION public.meu_aluno_id()                                        TO authenticated;
GRANT EXECUTE ON FUNCTION public.is_personal()                                         TO authenticated;

-- 5) Única RPC pública (tela "esqueci a senha", usuário ainda não logado)
GRANT EXECUTE ON FUNCTION public.redefinir_senha_por_codigo(text, text, text) TO anon, authenticated;

-- 6) Funções criadas no futuro não ficam abertas para anon por padrão
ALTER DEFAULT PRIVILEGES IN SCHEMA public REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC, anon;
