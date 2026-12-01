-- Senha por e-mail (2026-12-01): o app passou a usar "Esqueci a senha" com link por e-mail
-- (Supabase Auth) e "Trocar senha" logado (updateUser). As RPCs que trocavam a senha com o
-- código de 6 dígitos do aluno (código permanente, conhecido pelo Personal) deixam de existir.
-- Com isso nenhuma função do schema public fica executável por anon.
-- Aplicar SÓ depois que o app novo estiver no ar.
DROP FUNCTION IF EXISTS public.redefinir_senha_por_codigo_v2(text, text, text);
DROP FUNCTION IF EXISTS public.validar_codigo_aluno(uuid, text);
