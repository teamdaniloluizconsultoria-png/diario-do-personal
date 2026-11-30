-- Assinaturas via Kiwify (2026-11-30)
-- Regra de acesso do Personal (calculada no front, função accessInfo() em /login/index.html):
--   super admin                      -> liberado
--   ativo = false                    -> bloqueado (chave manual do admin)
--   assinatura_ate >= hoje           -> liberado (assinatura paga, já com carência)
--   piloto_ate >= hoje               -> liberado (teste grátis)
--   caso contrário                   -> bloqueado (dados preservados)

-- 1) Colunas de assinatura no perfil do Personal
ALTER TABLE public.personais ADD COLUMN IF NOT EXISTS plano text NOT NULL DEFAULT 'piloto';
ALTER TABLE public.personais ADD COLUMN IF NOT EXISTS assinatura_status text;
ALTER TABLE public.personais ADD COLUMN IF NOT EXISTS assinatura_ate date;
ALTER TABLE public.personais ADD COLUMN IF NOT EXISTS gateway_customer_id text;
ALTER TABLE public.personais ADD COLUMN IF NOT EXISTS gateway_subscription_id text;
ALTER TABLE public.personais ADD COLUMN IF NOT EXISTS assinatura_atualizada_em timestamptz;

DO $$ BEGIN
  ALTER TABLE public.personais ADD CONSTRAINT personais_plano_check CHECK (plano IN ('piloto','mensal','anual'));
EXCEPTION WHEN duplicate_object THEN NULL; END $$;

-- 2) Compras feitas antes de o Personal criar a conta (casadas pelo e-mail no cadastro)
CREATE TABLE IF NOT EXISTS public.assinaturas_pendentes (
  email text PRIMARY KEY,
  plano text NOT NULL CHECK (plano IN ('mensal','anual')),
  assinatura_status text,
  assinatura_ate date,
  gateway_customer_id text,
  gateway_subscription_id text,
  atualizado_em timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.assinaturas_pendentes ENABLE ROW LEVEL SECURITY; -- sem políticas: só service_role

-- 3) Registro de todos os webhooks recebidos (auditoria / suporte)
CREATE TABLE IF NOT EXISTS public.kiwify_eventos (
  id bigserial PRIMARY KEY,
  recebido_em timestamptz NOT NULL DEFAULT now(),
  evento text,
  order_id text,
  email text,
  resultado text,
  payload jsonb
);
CREATE INDEX IF NOT EXISTS idx_kiwify_eventos_email ON public.kiwify_eventos(lower(email));
ALTER TABLE public.kiwify_eventos ENABLE ROW LEVEL SECURITY; -- sem políticas: só service_role

-- 4) Aplica um evento de assinatura (chamada só pela Edge Function, com service_role)
--    p_acao: 'ativar'  -> plano/assinatura_ate = max(atual, p_ate)
--            'revogar' -> assinatura_ate = ontem (reembolso / chargeback)
--            'status'  -> só registra o status (cancelada, atrasada), mantém o período já pago
CREATE OR REPLACE FUNCTION public.aplicar_evento_assinatura(
  p_email text, p_acao text, p_plano text, p_ate date, p_status text,
  p_customer_id text, p_subscription_id text
)
RETURNS text LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_email text := lower(trim(COALESCE(p_email, '')));
  v_uid uuid;
  v_ontem date := (now() AT TIME ZONE 'America/Sao_Paulo')::date - 1;
BEGIN
  IF v_email = '' THEN RETURN 'sem_email'; END IF;
  IF p_acao NOT IN ('ativar','revogar','status') THEN RETURN 'acao_invalida'; END IF;

  SELECT p.user_id INTO v_uid FROM public.personais p JOIN auth.users u ON u.id = p.user_id
  WHERE lower(u.email) = v_email LIMIT 1;

  IF v_uid IS NOT NULL THEN
    UPDATE public.personais SET
      plano = CASE WHEN p_acao = 'ativar' AND p_plano IN ('mensal','anual') THEN p_plano ELSE plano END,
      assinatura_ate = CASE
        WHEN p_acao = 'ativar'  THEN GREATEST(COALESCE(assinatura_ate, p_ate), p_ate)
        WHEN p_acao = 'revogar' THEN LEAST(COALESCE(assinatura_ate, v_ontem), v_ontem)
        ELSE assinatura_ate END,
      assinatura_status = COALESCE(p_status, assinatura_status),
      gateway_customer_id = COALESCE(p_customer_id, gateway_customer_id),
      gateway_subscription_id = COALESCE(p_subscription_id, gateway_subscription_id),
      assinatura_atualizada_em = now()
    WHERE user_id = v_uid;
    RETURN 'personal_atualizado';
  END IF;

  -- Ainda não tem conta de Personal com esse e-mail: guarda para aplicar no cadastro
  INSERT INTO public.assinaturas_pendentes AS ap (email, plano, assinatura_status, assinatura_ate, gateway_customer_id, gateway_subscription_id)
  VALUES (v_email, CASE WHEN p_plano IN ('mensal','anual') THEN p_plano ELSE 'mensal' END, p_status,
          CASE WHEN p_acao = 'ativar' THEN p_ate WHEN p_acao = 'revogar' THEN v_ontem ELSE NULL END,
          p_customer_id, p_subscription_id)
  ON CONFLICT (email) DO UPDATE SET
    plano = CASE WHEN p_acao = 'ativar' AND p_plano IN ('mensal','anual') THEN p_plano ELSE ap.plano END,
    assinatura_ate = CASE
      WHEN p_acao = 'ativar'  THEN GREATEST(COALESCE(ap.assinatura_ate, p_ate), p_ate)
      WHEN p_acao = 'revogar' THEN LEAST(COALESCE(ap.assinatura_ate, v_ontem), v_ontem)
      ELSE ap.assinatura_ate END,
    assinatura_status = COALESCE(p_status, ap.assinatura_status),
    gateway_customer_id = COALESCE(p_customer_id, ap.gateway_customer_id),
    gateway_subscription_id = COALESCE(p_subscription_id, ap.gateway_subscription_id),
    atualizado_em = now();
  RETURN 'pendente_sem_conta';
END;
$$;
REVOKE EXECUTE ON FUNCTION public.aplicar_evento_assinatura(text, text, text, date, text, text, text) FROM PUBLIC, anon, authenticated;
GRANT  EXECUTE ON FUNCTION public.aplicar_evento_assinatura(text, text, text, date, text, text, text) TO service_role;

-- 5) Ao criar o perfil de Personal, aplica uma compra feita antes do cadastro
CREATE OR REPLACE FUNCTION public.aplicar_assinatura_pendente()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_email text; v_ap record;
BEGIN
  SELECT lower(email) INTO v_email FROM auth.users WHERE id = NEW.user_id;
  IF v_email IS NULL THEN RETURN NEW; END IF;
  SELECT * INTO v_ap FROM public.assinaturas_pendentes WHERE email = v_email;
  IF NOT FOUND THEN RETURN NEW; END IF;
  UPDATE public.personais SET
    plano = v_ap.plano,
    assinatura_ate = v_ap.assinatura_ate,
    assinatura_status = v_ap.assinatura_status,
    gateway_customer_id = v_ap.gateway_customer_id,
    gateway_subscription_id = v_ap.gateway_subscription_id,
    assinatura_atualizada_em = now()
  WHERE user_id = NEW.user_id;
  DELETE FROM public.assinaturas_pendentes WHERE email = v_email;
  RETURN NEW;
END;
$$;
REVOKE EXECUTE ON FUNCTION public.aplicar_assinatura_pendente() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS trg_aplicar_assinatura_pendente ON public.personais;
CREATE TRIGGER trg_aplicar_assinatura_pendente AFTER INSERT ON public.personais
FOR EACH ROW EXECUTE FUNCTION public.aplicar_assinatura_pendente();

-- 6) O Personal não pode alterar os próprios campos de assinatura.
--    (Hoje não há política de UPDATE em personais para authenticated; o perfil é
--    alterado só via atualizar_perfil_personal, que não toca nessas colunas.)
