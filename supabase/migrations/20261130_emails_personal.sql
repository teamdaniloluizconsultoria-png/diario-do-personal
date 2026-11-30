-- E-mails do Personal via Resend (2026-11-30)
--   1) Boas-vindas ao criar a conta (teste de 7 dias) -> disparado por trigger em personais
--   2) Assinatura confirmada no primeiro pagamento     -> disparado pela Edge Function kiwify-webhook
-- Os dois passam pela Edge Function emails-personal (templates + envio pelo Resend).
-- A chave que autentica o trigger na Edge Function fica no Vault (nome 'webhook_key'),
-- com o mesmo valor do secret WEBHOOK_KEY das Edge Functions. Ela é criada fora desta
-- migration (SELECT vault.create_secret('<valor>', 'webhook_key')) para não ir ao Git.

CREATE EXTENSION IF NOT EXISTS pg_net;

-- 1) Controle para não enviar o mesmo e-mail duas vezes
ALTER TABLE public.personais ADD COLUMN IF NOT EXISTS email_boas_vindas_em timestamptz;
ALTER TABLE public.personais ADD COLUMN IF NOT EXISTS email_assinatura_em timestamptz;

-- 2) Dados do Personal pelo id ou pelo e-mail (só service_role / Edge Functions)
CREATE OR REPLACE FUNCTION public.personal_para_email(p_user_id uuid DEFAULT NULL, p_email text DEFAULT NULL)
RETURNS TABLE(user_id uuid, email text, nome_profissional text, piloto_ate date, plano text, assinatura_ate date,
              is_super_admin boolean, email_boas_vindas_em timestamptz, email_assinatura_em timestamptz)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT p.user_id, u.email::text, p.nome_profissional, p.piloto_ate, p.plano, p.assinatura_ate,
         p.is_super_admin, p.email_boas_vindas_em, p.email_assinatura_em
  FROM public.personais p JOIN auth.users u ON u.id = p.user_id
  WHERE (p_user_id IS NOT NULL AND p.user_id = p_user_id)
     OR (p_email IS NOT NULL AND lower(u.email) = lower(trim(p_email)))
  LIMIT 1;
$$;
REVOKE EXECUTE ON FUNCTION public.personal_para_email(uuid, text) FROM PUBLIC, anon, authenticated;
GRANT  EXECUTE ON FUNCTION public.personal_para_email(uuid, text) TO service_role;

-- 3) Trigger: novo Personal -> pede o e-mail de boas-vindas (assíncrono, não atrasa o cadastro)
CREATE OR REPLACE FUNCTION public.disparar_email_boas_vindas()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_key text;
BEGIN
  IF NEW.is_super_admin THEN RETURN NEW; END IF;
  SELECT decrypted_secret INTO v_key FROM vault.decrypted_secrets WHERE name = 'webhook_key' LIMIT 1;
  IF v_key IS NULL THEN RETURN NEW; END IF;
  PERFORM net.http_post(
    url := 'https://jiudjwiicarrzrcpdknt.supabase.co/functions/v1/emails-personal',
    body := jsonb_build_object('tipo', 'boas_vindas', 'user_id', NEW.user_id),
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-webhook-key', v_key)
  );
  RETURN NEW;
EXCEPTION WHEN OTHERS THEN
  RETURN NEW; -- e-mail nunca pode impedir o cadastro
END;
$$;
REVOKE EXECUTE ON FUNCTION public.disparar_email_boas_vindas() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS trg_email_boas_vindas ON public.personais;
CREATE TRIGGER trg_email_boas_vindas AFTER INSERT ON public.personais
FOR EACH ROW EXECUTE FUNCTION public.disparar_email_boas_vindas();
