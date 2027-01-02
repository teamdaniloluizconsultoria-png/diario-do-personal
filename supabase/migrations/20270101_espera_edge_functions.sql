-- Espera de 30 s (o padrão do pg_net é 5 s) nas chamadas às Edge Functions.
-- Em 2027-01-01 a função de e-mails demorou a acordar e as respostas ficaram como "tempo esgotado",
-- embora os envios tenham seguido: assim uma falha real não se confunde com demora.
CREATE OR REPLACE FUNCTION public._pedir_email(p_user_id uuid, p_tipo text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public' AS $$
DECLARE v_key text;
BEGIN
  SELECT decrypted_secret INTO v_key FROM vault.decrypted_secrets WHERE name = 'webhook_key' LIMIT 1;
  IF v_key IS NULL THEN RETURN; END IF;
  PERFORM net.http_post(
    url := 'https://rncrapyjszmyokpiuaks.supabase.co/functions/v1/emails-personal',
    body := jsonb_build_object('tipo', p_tipo, 'user_id', p_user_id),
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-webhook-key', v_key),
    timeout_milliseconds := 30000
  );
EXCEPTION WHEN OTHERS THEN
  RETURN; -- aviso ou e-mail nunca pode impedir a ação de quem chamou
END;
$$;

CREATE OR REPLACE FUNCTION public._pedir_email_boas_vindas(p_user_id uuid)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public' AS $$
DECLARE v_key text;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.personais WHERE user_id = p_user_id AND NOT is_super_admin AND email_boas_vindas_em IS NULL) THEN
    RETURN;
  END IF;
  SELECT decrypted_secret INTO v_key FROM vault.decrypted_secrets WHERE name = 'webhook_key' LIMIT 1;
  IF v_key IS NULL THEN RETURN; END IF;
  PERFORM net.http_post(
    url := 'https://rncrapyjszmyokpiuaks.supabase.co/functions/v1/emails-personal',
    body := jsonb_build_object('tipo', 'boas_vindas', 'user_id', p_user_id),
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-webhook-key', v_key),
    timeout_milliseconds := 30000
  );
EXCEPTION WHEN OTHERS THEN
  RETURN; -- aviso ou e-mail nunca pode impedir a ação de quem chamou
END;
$$;

CREATE OR REPLACE FUNCTION public._disparar_push(p_user_id uuid, p_titulo text, p_corpo text, p_tag text DEFAULT NULL::text, p_url text DEFAULT NULL::text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public' AS $$
DECLARE v_key text;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.push_inscricoes WHERE user_id = p_user_id) THEN RETURN; END IF;
  SELECT decrypted_secret INTO v_key FROM vault.decrypted_secrets WHERE name = 'webhook_key' LIMIT 1;
  IF v_key IS NULL THEN RETURN; END IF;
  PERFORM net.http_post(
    url := 'https://rncrapyjszmyokpiuaks.supabase.co/functions/v1/push-personal',
    body := jsonb_build_object('user_id', p_user_id, 'title', p_titulo, 'body', p_corpo, 'tag', p_tag, 'url', p_url),
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-webhook-key', v_key),
    timeout_milliseconds := 30000
  );
EXCEPTION WHEN OTHERS THEN
  RETURN; -- aviso ou e-mail nunca pode impedir a ação de quem chamou
END;
$$;

REVOKE EXECUTE ON FUNCTION public._pedir_email(uuid, text) FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION public._pedir_email_boas_vindas(uuid) FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION public._disparar_push(uuid, text, text, text, text) FROM PUBLIC, anon, authenticated;
