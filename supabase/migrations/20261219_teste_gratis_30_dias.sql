-- Teste grátis do Personal passa de 7 para 30 dias para todo cadastro (2026-12-19, pedido do Danilo:
-- "deixa o link de 30 dias no nosso site, melhor do que 7"). Em vez de pôr o código do convite no site
-- (repositório público), o padrão passa a ser 30 dias. Links de convite continuam valendo com os dias deles.

CREATE OR REPLACE FUNCTION public.handle_new_personal_user()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_conv text;
  v_dias integer;
BEGIN
  IF COALESCE(NEW.raw_user_meta_data->>'role', '') = 'personal' THEN
    v_conv := NULLIF(upper(btrim(left(COALESCE(NEW.raw_user_meta_data->>'convite', ''), 60))), '');
    IF v_conv IS NOT NULL AND NOT EXISTS (SELECT 1 FROM public.personais WHERE user_id = NEW.id) THEN
      BEGIN
        v_dias := public._usar_convite(v_conv);
      EXCEPTION WHEN others THEN
        v_dias := NULL;
      END;
    END IF;
    INSERT INTO public.personais (user_id, nome_profissional, whatsapp, pix_key, piloto_ate, ativo, is_super_admin, convite)
    VALUES (
      NEW.id,
      COALESCE(NULLIF(left(trim(NEW.raw_user_meta_data->>'nome_profissional'), 80), ''), 'Personal Trainer'),
      left(regexp_replace(COALESCE(NEW.raw_user_meta_data->>'whatsapp', ''), '\D', '', 'g'), 15),
      left(COALESCE(trim(NEW.raw_user_meta_data->>'pix_key'), ''), 140),
      ((now() AT TIME ZONE 'America/Sao_Paulo')::date + COALESCE(v_dias, 30)),
      true,
      false,
      CASE WHEN v_dias IS NOT NULL THEN v_conv END
    )
    ON CONFLICT (user_id) DO NOTHING;
  END IF;
  RETURN NEW;
END;
$function$;

CREATE OR REPLACE FUNCTION public.criar_perfil_personal(p_nome_profissional text, p_whatsapp text, p_pix_key text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_uid uuid := auth.uid();
  v_conv text;
  v_dias integer;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Usuário não autenticado.'; END IF;
  IF EXISTS (SELECT 1 FROM public.vinculos WHERE user_id = v_uid) THEN RAISE EXCEPTION 'Esta conta já está vinculada como aluno.'; END IF;
  IF EXISTS (SELECT 1 FROM public.personais WHERE user_id = v_uid) THEN RETURN; END IF;
  SELECT NULLIF(upper(btrim(left(COALESCE(u.raw_user_meta_data->>'convite', ''), 60))), '') INTO v_conv
  FROM auth.users u WHERE u.id = v_uid;
  IF v_conv IS NOT NULL THEN
    BEGIN
      v_dias := public._usar_convite(v_conv);
    EXCEPTION WHEN others THEN
      v_dias := NULL;
    END;
  END IF;
  INSERT INTO public.personais (user_id, nome_profissional, whatsapp, pix_key, piloto_ate, ativo, is_super_admin, convite)
  VALUES (
    v_uid,
    COALESCE(NULLIF(left(trim(p_nome_profissional), 80), ''), 'Personal Trainer'),
    left(regexp_replace(COALESCE(p_whatsapp, ''), '\D', '', 'g'), 15),
    left(COALESCE(trim(p_pix_key), ''), 140),
    ((now() AT TIME ZONE 'America/Sao_Paulo')::date + COALESCE(v_dias, 30)),
    true,
    false,
    CASE WHEN v_dias IS NOT NULL THEN v_conv END
  )
  ON CONFLICT (user_id) DO NOTHING;
END;
$function$;

REVOKE EXECUTE ON FUNCTION public.handle_new_personal_user() FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION public.criar_perfil_personal(text, text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.criar_perfil_personal(text, text, text) TO authenticated;
