-- Notificações push no celular do Personal (2026-11-30)
-- Quando um aluno avisa falta / desfaz o aviso / agenda ou desmarca reposição, o app chama
-- notificar_personal(); além de gravar no feed, ela agora pede à Edge Function push-personal
-- que envie a notificação para todos os aparelhos inscritos do Personal.
-- Chaves VAPID no Vault (criadas fora desta migration, para não irem ao Git):
--   vault 'vapid_public_key'  (também no front: VAPID_PUBLIC_KEY em /login/index.html)
--   vault 'vapid_private_key'

-- 1) Aparelhos inscritos
CREATE TABLE IF NOT EXISTS public.push_inscricoes (
  endpoint text PRIMARY KEY,
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  p256dh text NOT NULL,
  auth text NOT NULL,
  user_agent text,
  criado_em timestamptz NOT NULL DEFAULT now(),
  ultimo_envio_ok_em timestamptz
);
CREATE INDEX IF NOT EXISTS idx_push_inscricoes_user ON public.push_inscricoes(user_id);
ALTER TABLE public.push_inscricoes ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "push_select_own" ON public.push_inscricoes;
CREATE POLICY "push_select_own" ON public.push_inscricoes FOR SELECT TO authenticated USING (user_id = auth.uid());

-- 2) Inscrever / remover este aparelho (o mesmo aparelho pode trocar de conta)
CREATE OR REPLACE FUNCTION public.registrar_push(p_endpoint text, p_p256dh text, p_auth text, p_user_agent text DEFAULT NULL)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_uid uuid := auth.uid();
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Usuário não autenticado.'; END IF;
  IF coalesce(p_endpoint,'') !~ '^https://' OR coalesce(p_p256dh,'') = '' OR coalesce(p_auth,'') = '' THEN
    RAISE EXCEPTION 'Inscrição inválida.';
  END IF;
  INSERT INTO public.push_inscricoes (endpoint, user_id, p256dh, auth, user_agent)
  VALUES (p_endpoint, v_uid, p_p256dh, p_auth, left(p_user_agent, 300))
  ON CONFLICT (endpoint) DO UPDATE SET user_id = v_uid, p256dh = EXCLUDED.p256dh, auth = EXCLUDED.auth,
    user_agent = EXCLUDED.user_agent, criado_em = now();
END;
$$;

CREATE OR REPLACE FUNCTION public.remover_push(p_endpoint text)
RETURNS void LANGUAGE sql SECURITY DEFINER SET search_path = public AS $$
  DELETE FROM public.push_inscricoes WHERE endpoint = p_endpoint AND user_id = auth.uid();
$$;

-- 3) Disparo (interno): pede à Edge Function o envio para os aparelhos de um usuário
CREATE OR REPLACE FUNCTION public._disparar_push(p_user_id uuid, p_titulo text, p_corpo text, p_tag text DEFAULT NULL)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_key text;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.push_inscricoes WHERE user_id = p_user_id) THEN RETURN; END IF;
  SELECT decrypted_secret INTO v_key FROM vault.decrypted_secrets WHERE name = 'webhook_key' LIMIT 1;
  IF v_key IS NULL THEN RETURN; END IF;
  PERFORM net.http_post(
    url := 'https://jiudjwiicarrzrcpdknt.supabase.co/functions/v1/push-personal',
    body := jsonb_build_object('user_id', p_user_id, 'title', p_titulo, 'body', p_corpo, 'tag', p_tag),
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-webhook-key', v_key)
  );
EXCEPTION WHEN OTHERS THEN
  RETURN; -- push nunca pode impedir a ação do aluno
END;
$$;
REVOKE EXECUTE ON FUNCTION public._disparar_push(uuid, text, text, text) FROM PUBLIC, anon, authenticated;

-- 4) Teste: o próprio usuário manda um push para os seus aparelhos
CREATE OR REPLACE FUNCTION public.testar_push()
RETURNS integer LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_uid uuid := auth.uid(); n int;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Usuário não autenticado.'; END IF;
  SELECT count(*) INTO n FROM public.push_inscricoes WHERE user_id = v_uid;
  PERFORM public._disparar_push(v_uid, 'Diário do Personal', 'Tudo certo! Você vai receber aqui os avisos de falta e reposição dos seus alunos. 💪', 'teste');
  RETURN n;
END;
$$;

-- 5) Chaves VAPID para a Edge Function (só service_role)
CREATE OR REPLACE FUNCTION public.vapid_chaves()
RETURNS TABLE(public_key text, private_key text) LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT (SELECT decrypted_secret FROM vault.decrypted_secrets WHERE name = 'vapid_public_key' LIMIT 1),
         (SELECT decrypted_secret FROM vault.decrypted_secrets WHERE name = 'vapid_private_key' LIMIT 1);
$$;
REVOKE EXECUTE ON FUNCTION public.vapid_chaves() FROM PUBLIC, anon, authenticated;
GRANT  EXECUTE ON FUNCTION public.vapid_chaves() TO service_role;

GRANT EXECUTE ON FUNCTION public.registrar_push(text, text, text, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.remover_push(text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.testar_push() TO authenticated;

-- 6) notificar_personal: mesma lógica de antes + push quando quem age é o aluno
CREATE OR REPLACE FUNCTION public.notificar_personal(p_aluno_id uuid, p_texto text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_uid uuid := auth.uid(); v_nome text; v_personal_id uuid; v_raw text; v_arr jsonb := '[]'::jsonb; v_ev jsonb; v_hm text;
BEGIN
  IF v_uid IS NULL THEN RETURN; END IF;
  SELECT a.nome, a.personal_id INTO v_nome, v_personal_id FROM public.alunos a
  WHERE a.id = p_aluno_id AND (a.personal_id = v_uid OR EXISTS (SELECT 1 FROM public.vinculos v WHERE v.user_id = v_uid AND v.aluno_id = a.id));
  IF v_personal_id IS NULL THEN RETURN; END IF;
  SELECT valor INTO v_raw FROM public.app_config WHERE personal_id = v_personal_id AND chave = 'aluno_feed';
  IF v_raw IS NOT NULL AND v_raw <> '' THEN
    BEGIN v_arr := v_raw::jsonb; IF jsonb_typeof(v_arr) <> 'array' THEN v_arr := '[]'::jsonb; END IF;
    EXCEPTION WHEN OTHERS THEN v_arr := '[]'::jsonb; END;
  END IF;
  v_hm := to_char(now() AT TIME ZONE 'America/Sao_Paulo', 'DD/MM HH24:MI');
  v_ev := jsonb_build_object('id', 'n_' || floor(extract(epoch from now()) * 1000)::text || '_' || substr(md5(random()::text), 1, 4), 'aluno', v_nome, 'msg', COALESCE(p_texto, ''), 'hora', v_hm, 'read', false);
  v_arr := jsonb_build_array(v_ev) || v_arr;
  SELECT COALESCE(jsonb_agg(elem), '[]'::jsonb) INTO v_arr FROM (SELECT elem FROM jsonb_array_elements(v_arr) WITH ORDINALITY AS t(elem, ord) WHERE ord <= 40) sub;
  INSERT INTO public.app_config (personal_id, chave, valor) VALUES (v_personal_id, 'aluno_feed', v_arr::text)
  ON CONFLICT (personal_id, chave) DO UPDATE SET valor = EXCLUDED.valor;

  IF v_uid <> v_personal_id THEN
    PERFORM public._disparar_push(v_personal_id, COALESCE(v_nome, 'Aluno'), left(COALESCE(p_texto, ''), 180), 'aluno-' || p_aluno_id::text);
  END IF;
END;
$$;
