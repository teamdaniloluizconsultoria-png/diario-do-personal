-- Limite de tentativas do código de 6 dígitos (2026-11-30)
--
-- Regra: 5 códigos errados em 15 minutos bloqueiam a conta/e-mail por 15 minutos;
--        20 códigos errados em 15 minutos bloqueiam o IP por 15 minutos.
--
-- Por que funções novas (_v2): um RAISE EXCEPTION desfaz a transação inteira,
-- inclusive o registro da tentativa errada. Por isso as versões novas devolvem o
-- erro como valor (sem RAISE) e o registro da tentativa fica gravado.
-- As funções antigas (claim_code, redefinir_senha_por_codigo) são removidas numa
-- migration seguinte, depois que o app passar a usar as _v2.

-- 1) Registro de tentativas erradas
CREATE TABLE IF NOT EXISTS public.tentativas_codigo (
  id bigserial PRIMARY KEY,
  chave text NOT NULL,           -- 'reset:email:<email>', 'reset:ip:<ip>', 'claim:user:<uid>', 'claim:ip:<ip>', 'validar:user:<uid>'
  criado_em timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_tentativas_codigo_chave ON public.tentativas_codigo(chave, criado_em DESC);
ALTER TABLE public.tentativas_codigo ENABLE ROW LEVEL SECURITY; -- sem políticas: só funções SECURITY DEFINER

-- 2) Auxiliares (não expostas na API)
CREATE OR REPLACE FUNCTION public._ip_requisicao()
RETURNS text LANGUAGE plpgsql STABLE SET search_path = public AS $$
DECLARE v_h json; v_ip text;
BEGIN
  BEGIN
    v_h := current_setting('request.headers', true)::json;
  EXCEPTION WHEN OTHERS THEN RETURN NULL;
  END;
  IF v_h IS NULL THEN RETURN NULL; END IF;
  v_ip := COALESCE(v_h->>'cf-connecting-ip', split_part(COALESCE(v_h->>'x-forwarded-for', ''), ',', 1), v_h->>'x-real-ip');
  v_ip := NULLIF(trim(v_ip), '');
  RETURN v_ip;
END;
$$;

CREATE OR REPLACE FUNCTION public._codigo_bloqueado(p_chave text, p_limite int)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT p_chave IS NOT NULL AND (
    SELECT count(*) FROM public.tentativas_codigo
    WHERE chave = p_chave AND criado_em > now() - interval '15 minutes'
  ) >= p_limite;
$$;

CREATE OR REPLACE FUNCTION public._registrar_tentativa(p_chaves text[])
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  INSERT INTO public.tentativas_codigo (chave)
  SELECT c FROM unnest(p_chaves) AS c WHERE c IS NOT NULL;
  -- limpeza oportunista
  DELETE FROM public.tentativas_codigo WHERE criado_em < now() - interval '1 day';
END;
$$;

REVOKE EXECUTE ON FUNCTION public._ip_requisicao()                 FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION public._codigo_bloqueado(text, int)     FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION public._registrar_tentativa(text[])     FROM PUBLIC, anon, authenticated;

-- 3) Redefinir senha por código (tela "esqueci a senha", sem login)
--    Retorna NULL em caso de sucesso, ou a mensagem de erro.
CREATE OR REPLACE FUNCTION public.redefinir_senha_por_codigo_v2(p_email text, p_codigo text, p_nova_senha text)
RETURNS text LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, extensions AS $$
DECLARE
  v_user_id uuid;
  v_clean text := regexp_replace(COALESCE(p_codigo, ''), '\D', '', 'g');
  v_email text := lower(trim(COALESCE(p_email, '')));
  v_ip text := public._ip_requisicao();
  k_email text := 'reset:email:' || v_email;
  k_ip text := CASE WHEN v_ip IS NULL THEN NULL ELSE 'reset:ip:' || v_ip END;
BEGIN
  IF length(COALESCE(p_nova_senha, '')) < 6 THEN RETURN 'A nova senha deve ter pelo menos 6 caracteres.'; END IF;
  IF v_email = '' THEN RETURN 'Informe o seu e-mail.'; END IF;
  IF length(v_clean) <> 6 THEN RETURN 'Código inválido.'; END IF;
  IF public._codigo_bloqueado(k_email, 5) OR public._codigo_bloqueado(k_ip, 20) THEN
    RETURN 'Muitas tentativas com código errado. Aguarde 15 minutos e tente novamente.';
  END IF;

  SELECT u.id INTO v_user_id FROM auth.users u
  JOIN public.vinculos v ON v.user_id = u.id
  JOIN public.codigos_acesso ca ON ca.aluno_id = v.aluno_id
  WHERE lower(u.email) = v_email AND ca.codigo = v_clean LIMIT 1;

  IF v_user_id IS NULL THEN
    PERFORM public._registrar_tentativa(ARRAY[k_email, k_ip]);
    RETURN 'E-mail ou código inválido.';
  END IF;

  UPDATE auth.users SET encrypted_password = crypt(p_nova_senha, gen_salt('bf')), updated_at = now() WHERE id = v_user_id;
  RETURN NULL;
END;
$$;
REVOKE EXECUTE ON FUNCTION public.redefinir_senha_por_codigo_v2(text, text, text) FROM PUBLIC;
GRANT  EXECUTE ON FUNCTION public.redefinir_senha_por_codigo_v2(text, text, text) TO anon, authenticated;

-- 4) Vincular conta de aluno pelo código (usuário logado)
--    Retorna {"aluno_id": "<uuid>"} em caso de sucesso, ou {"erro": "<mensagem>"}.
CREATE OR REPLACE FUNCTION public.claim_code_v2(p_codigo text)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_aluno_id uuid;
  v_personal_id uuid;
  v_clean text := regexp_replace(COALESCE(p_codigo, ''), '\D', '', 'g');
  v_ip text := public._ip_requisicao();
  k_user text;
  k_ip text := CASE WHEN v_ip IS NULL THEN NULL ELSE 'claim:ip:' || v_ip END;
BEGIN
  IF v_uid IS NULL THEN RETURN jsonb_build_object('erro', 'Usuário não autenticado.'); END IF;
  k_user := 'claim:user:' || v_uid::text;
  IF EXISTS (SELECT 1 FROM public.personais WHERE user_id = v_uid) THEN
    RETURN jsonb_build_object('erro', 'Contas de Personal Trainer não podem ser vinculadas como aluno.');
  END IF;
  IF length(v_clean) <> 6 THEN RETURN jsonb_build_object('erro', 'Código deve ter 6 dígitos.'); END IF;
  IF public._codigo_bloqueado(k_user, 5) OR public._codigo_bloqueado(k_ip, 20) THEN
    RETURN jsonb_build_object('erro', 'Muitas tentativas com código errado. Aguarde 15 minutos e tente novamente.');
  END IF;

  SELECT ca.aluno_id, a.personal_id INTO v_aluno_id, v_personal_id
  FROM public.codigos_acesso ca JOIN public.alunos a ON a.id = ca.aluno_id
  WHERE ca.codigo = v_clean LIMIT 1;

  IF v_aluno_id IS NULL THEN
    PERFORM public._registrar_tentativa(ARRAY[k_user, k_ip]);
    RETURN jsonb_build_object('erro', 'Código inválido.');
  END IF;
  IF EXISTS (SELECT 1 FROM public.vinculos WHERE aluno_id = v_aluno_id AND user_id <> v_uid) THEN
    RETURN jsonb_build_object('erro', 'Este código já foi vinculado a outra conta.');
  END IF;

  DELETE FROM public.vinculos WHERE user_id = v_uid;
  INSERT INTO public.vinculos (user_id, aluno_id, personal_id) VALUES (v_uid, v_aluno_id, v_personal_id);
  RETURN jsonb_build_object('aluno_id', v_aluno_id);
END;
$$;
REVOKE EXECUTE ON FUNCTION public.claim_code_v2(text) FROM PUBLIC, anon;
GRANT  EXECUTE ON FUNCTION public.claim_code_v2(text) TO authenticated;

-- 5) Validar código do próprio aluno (troca de senha logado). Já retorna boolean,
--    então ganha o limite no lugar: errado -> registra e retorna false;
--    bloqueado -> erro com mensagem (nada a registrar).
CREATE OR REPLACE FUNCTION public.validar_codigo_aluno(p_aluno_id uuid, p_codigo text)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_clean text := regexp_replace(COALESCE(p_codigo, ''), '\D', '', 'g');
  k_user text;
BEGIN
  IF v_uid IS NULL OR length(v_clean) <> 6 THEN RETURN false; END IF;
  IF NOT EXISTS (SELECT 1 FROM public.vinculos WHERE user_id = v_uid AND aluno_id = p_aluno_id) THEN RETURN false; END IF;
  k_user := 'validar:user:' || v_uid::text;
  IF public._codigo_bloqueado(k_user, 5) THEN
    RAISE EXCEPTION 'Muitas tentativas com código errado. Aguarde 15 minutos e tente novamente.';
  END IF;
  IF EXISTS (SELECT 1 FROM public.codigos_acesso WHERE aluno_id = p_aluno_id AND codigo = v_clean) THEN
    RETURN true;
  END IF;
  PERFORM public._registrar_tentativa(ARRAY[k_user]);
  RETURN false;
END;
$$;
