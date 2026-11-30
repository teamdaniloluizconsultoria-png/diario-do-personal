-- Remove as versões sem limite de tentativas (2026-11-30).
-- O app passou a usar redefinir_senha_por_codigo_v2 e claim_code_v2 (PR #4).
DROP FUNCTION IF EXISTS public.claim_code(text);
DROP FUNCTION IF EXISTS public.redefinir_senha_por_codigo(text, text, text);
