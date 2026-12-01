-- E-mail de boas-vindas só depois que o Personal confirma o e-mail (2026-12-01)
-- Com "Confirm email" ligado no Supabase Auth, o cadastro cria auth.users e personais ANTES
-- da confirmação. Para não mandar e-mail a endereços que a pessoa não comprovou ser dona:
--   * ao criar o perfil (personais), só envia se o e-mail já estiver confirmado;
--   * ao confirmar o e-mail (auth.users.email_confirmed_at passa de NULL para valor), envia.
-- Com a confirmação desligada (auto-confirm), o e-mail já nasce confirmado e o envio
-- continua acontecendo na criação do perfil. A Edge Function não repete o envio
-- (personais.email_boas_vindas_em).

CREATE OR REPLACE FUNCTION public._pedir_email_boas_vindas(p_user_id uuid)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_key text;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.personais WHERE user_id = p_user_id AND NOT is_super_admin AND email_boas_vindas_em IS NULL) THEN
    RETURN;
  END IF;
  SELECT decrypted_secret INTO v_key FROM vault.decrypted_secrets WHERE name = 'webhook_key' LIMIT 1;
  IF v_key IS NULL THEN RETURN; END IF;
  PERFORM net.http_post(
    url := 'https://jiudjwiicarrzrcpdknt.supabase.co/functions/v1/emails-personal',
    body := jsonb_build_object('tipo', 'boas_vindas', 'user_id', p_user_id),
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-webhook-key', v_key)
  );
EXCEPTION WHEN OTHERS THEN
  RETURN; -- e-mail nunca pode impedir cadastro ou confirmação
END;
$$;
REVOKE EXECUTE ON FUNCTION public._pedir_email_boas_vindas(uuid) FROM PUBLIC, anon, authenticated;

-- Criação do perfil: só envia se o e-mail já está confirmado
CREATE OR REPLACE FUNCTION public.disparar_email_boas_vindas()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF NEW.is_super_admin THEN RETURN NEW; END IF;
  IF EXISTS (SELECT 1 FROM auth.users WHERE id = NEW.user_id AND email_confirmed_at IS NOT NULL) THEN
    PERFORM public._pedir_email_boas_vindas(NEW.user_id);
  END IF;
  RETURN NEW;
EXCEPTION WHEN OTHERS THEN
  RETURN NEW;
END;
$$;
REVOKE EXECUTE ON FUNCTION public.disparar_email_boas_vindas() FROM PUBLIC, anon, authenticated;

-- Confirmação do e-mail: envia as boas-vindas
CREATE OR REPLACE FUNCTION public.disparar_boas_vindas_na_confirmacao()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF OLD.email_confirmed_at IS NULL AND NEW.email_confirmed_at IS NOT NULL THEN
    PERFORM public._pedir_email_boas_vindas(NEW.id);
  END IF;
  RETURN NEW;
EXCEPTION WHEN OTHERS THEN
  RETURN NEW;
END;
$$;
REVOKE EXECUTE ON FUNCTION public.disparar_boas_vindas_na_confirmacao() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS on_auth_user_confirmed_boas_vindas ON auth.users;
CREATE TRIGGER on_auth_user_confirmed_boas_vindas
AFTER UPDATE OF email_confirmed_at ON auth.users
FOR EACH ROW EXECUTE FUNCTION public.disparar_boas_vindas_na_confirmacao();
