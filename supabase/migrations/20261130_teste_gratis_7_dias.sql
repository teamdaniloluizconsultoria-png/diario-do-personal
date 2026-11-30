-- Teste grátis do Personal passa de 30 para 7 dias (2026-11-30).
-- Vale só para contas novas; quem já está no teste mantém a data atual.
-- CREATE OR REPLACE preserva as permissões (GRANT/REVOKE) já aplicadas.

CREATE OR REPLACE FUNCTION public.handle_new_personal_user()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF COALESCE(NEW.raw_user_meta_data->>'role', '') = 'personal' THEN
    INSERT INTO public.personais (user_id, nome_profissional, whatsapp, pix_key, piloto_ate, ativo, is_super_admin)
    VALUES (
      NEW.id,
      COALESCE(NULLIF(trim(NEW.raw_user_meta_data->>'nome_profissional'), ''), 'Personal Trainer'),
      regexp_replace(COALESCE(NEW.raw_user_meta_data->>'whatsapp', ''), '\D', '', 'g'),
      COALESCE(trim(NEW.raw_user_meta_data->>'pix_key'), ''),
      ((now() AT TIME ZONE 'America/Sao_Paulo')::date + 7),
      true,
      false
    )
    ON CONFLICT (user_id) DO NOTHING;
  END IF;
  RETURN NEW;
END;
$$;

CREATE OR REPLACE FUNCTION public.criar_perfil_personal(p_nome_profissional text, p_whatsapp text, p_pix_key text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_uid uuid := auth.uid();
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Usuário não autenticado.'; END IF;
  IF EXISTS (SELECT 1 FROM public.vinculos WHERE user_id = v_uid) THEN RAISE EXCEPTION 'Esta conta já está vinculada como aluno.'; END IF;
  INSERT INTO public.personais (user_id, nome_profissional, whatsapp, pix_key, piloto_ate, ativo, is_super_admin)
  VALUES (
    v_uid,
    COALESCE(NULLIF(trim(p_nome_profissional), ''), 'Personal Trainer'),
    regexp_replace(COALESCE(p_whatsapp, ''), '\D', '', 'g'),
    COALESCE(trim(p_pix_key), ''),
    ((now() AT TIME ZONE 'America/Sao_Paulo')::date + 7),
    true,
    false
  )
  ON CONFLICT (user_id) DO NOTHING;
END;
$$;
