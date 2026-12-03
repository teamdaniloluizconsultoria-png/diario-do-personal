-- Revisão de segurança 4 (2026-12-03), parte 1.
-- 1) Remove reposicoes.motivo: desde a migration motivo_privado ficava sempre vazia (o motivo do
--    crédito manual mora em creditos_motivos, que só o Personal lê). O app no ar não lê mais a coluna.
-- 2) Cria meu_perfil_personal(): o Personal lê o próprio perfil completo (inclusive teste/assinatura)
--    por esta função. A parte 2 tira do papel "authenticated" a leitura direta das colunas de
--    assinatura, para o aluno não ver o status de assinatura do Personal dele.

ALTER TABLE public.reposicoes DROP CONSTRAINT IF EXISTS reposicoes_motivo_vazio;
ALTER TABLE public.reposicoes DROP COLUMN IF EXISTS motivo;

CREATE OR REPLACE FUNCTION public.meu_perfil_personal()
RETURNS TABLE (
  user_id uuid, nome_profissional text, whatsapp text, pix_key text, piloto_ate date, ativo boolean,
  is_super_admin boolean, plano text, assinatura_ate date, assinatura_status text
)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT p.user_id, p.nome_profissional, p.whatsapp, p.pix_key, p.piloto_ate, p.ativo,
         p.is_super_admin, p.plano, p.assinatura_ate, p.assinatura_status
  FROM public.personais p
  WHERE p.user_id = auth.uid();
$$;
REVOKE EXECUTE ON FUNCTION public.meu_perfil_personal() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.meu_perfil_personal() TO authenticated;
