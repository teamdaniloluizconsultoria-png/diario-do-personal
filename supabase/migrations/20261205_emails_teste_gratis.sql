-- E-mails durante o teste grátis — 2026-12-05
-- Para o Personal que ainda não assinou, com e-mail confirmado e conta ativa (nunca para o super admin):
--   teste_d3  — 3º dia (faltam 5): dica conforme o que ele já fez (montar a semana / convidar alunos / reposição)
--   teste_d5  — 5º dia (faltam 3): resumo do que já organizou + como continuar
--   teste_d7  — 7º dia (faltam 1): o teste termina amanhã
--   teste_fim — dia seguinte ao fim: os dados continuam salvos, como voltar
-- O texto fica na Edge Function emails-personal; cada tipo sai uma vez só (tabela emails_enviados).
-- O envio diário é ligado à parte, depois da aprovação dos textos (e junto com o app novo no ar):
--   SELECT cron.schedule('emails-teste-gratis', '0 12 * * *', $$SELECT public.emails_teste_do_dia()$$);
--   (12:00 UTC = 09:00 em São Paulo)

CREATE TABLE IF NOT EXISTS public.emails_enviados (
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  tipo text NOT NULL,
  enviado_em timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (user_id, tipo)
);
ALTER TABLE public.emails_enviados ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.emails_enviados FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.emails_enviados TO service_role;

-- Pede um e-mail à Edge Function emails-personal (chave do Vault, igual ao boas-vindas)
CREATE OR REPLACE FUNCTION public._pedir_email(p_user_id uuid, p_tipo text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_key text;
BEGIN
  SELECT decrypted_secret INTO v_key FROM vault.decrypted_secrets WHERE name = 'webhook_key' LIMIT 1;
  IF v_key IS NULL THEN RETURN; END IF;
  PERFORM net.http_post(
    url := 'https://jiudjwiicarrzrcpdknt.supabase.co/functions/v1/emails-personal',
    body := jsonb_build_object('tipo', p_tipo, 'user_id', p_user_id),
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-webhook-key', v_key)
  );
EXCEPTION WHEN OTHERS THEN
  RETURN;
END;
$$;
REVOKE EXECUTE ON FUNCTION public._pedir_email(uuid, text) FROM PUBLIC, anon, authenticated;

-- Quem recebe qual e-mail hoje (não envia nada; usada pelo envio e para conferir)
CREATE OR REPLACE FUNCTION public._emails_teste_pendentes(p_data date)
RETURNS TABLE(destino uuid, tipo_email text)
LANGUAGE sql STABLE SET search_path = public AS $$
  SELECT x.uid, x.tipo_email
  FROM (
    SELECT p.user_id AS uid,
           CASE p.piloto_ate - p_data WHEN 5 THEN 'teste_d3' WHEN 3 THEN 'teste_d5' WHEN 1 THEN 'teste_d7' WHEN -1 THEN 'teste_fim' END AS tipo_email
    FROM public.personais p JOIN auth.users u ON u.id = p.user_id
    WHERE NOT p.is_super_admin AND p.ativo AND p.piloto_ate IS NOT NULL
      AND u.email_confirmed_at IS NOT NULL
      AND (p.assinatura_ate IS NULL OR p.assinatura_ate < p_data)
      AND (p.piloto_ate - p_data) IN (5, 3, 1, -1)
  ) x
  WHERE NOT EXISTS (SELECT 1 FROM public.emails_enviados e WHERE e.user_id = x.uid AND e.tipo = x.tipo_email);
$$;
REVOKE EXECUTE ON FUNCTION public._emails_teste_pendentes(date) FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.emails_teste_do_dia(p_data date DEFAULT NULL)
RETURNS integer LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_hoje date := COALESCE(p_data, (now() AT TIME ZONE 'America/Sao_Paulo')::date);
  r record;
  v_n int := 0;
BEGIN
  FOR r IN SELECT e.destino, e.tipo_email FROM public._emails_teste_pendentes(v_hoje) e LOOP
    PERFORM public._pedir_email(r.destino, r.tipo_email);
    v_n := v_n + 1;
  END LOOP;
  RETURN v_n;
END;
$$;
REVOKE EXECUTE ON FUNCTION public.emails_teste_do_dia(date) FROM PUBLIC, anon, authenticated;

-- A Edge Function conta o que o Personal já fez para personalizar o texto (só service_role)
CREATE OR REPLACE FUNCTION public.progresso_personal(p_user_id uuid)
RETURNS TABLE(alunos bigint, horarios bigint, alunos_no_app bigint)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT (SELECT count(*) FROM public.alunos a WHERE a.personal_id = p_user_id),
         (SELECT count(*) FROM public.aulas au WHERE au.personal_id = p_user_id),
         (SELECT count(DISTINCT v.aluno_id) FROM public.vinculos v WHERE v.personal_id = p_user_id);
$$;
REVOKE EXECUTE ON FUNCTION public.progresso_personal(uuid) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.progresso_personal(uuid) TO service_role;
