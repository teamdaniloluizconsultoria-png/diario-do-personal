-- Boas-vindas: nova tentativa automática (2026-12-22)
-- O e-mail de boas-vindas só era pedido uma vez (no cadastro ou na confirmação do e-mail). Se o envio
-- falhasse, o Personal nunca recebia: foi o que aconteceu com os 2 cadastros de 5 e 7/12, quando o
-- EMAIL_REPLY_TO estava fora do formato. Agora a rotina diária das 9h (cron emails-teste-gratis) pede de
-- novo para quem se cadastrou nos últimos 5 dias, confirmou o e-mail e ainda não recebeu.
-- A Edge Function marca personais.email_boas_vindas_em quando envia, então não repete.
CREATE OR REPLACE FUNCTION public.emails_teste_do_dia(p_data date DEFAULT NULL)
RETURNS integer LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_hoje date := COALESCE(p_data, (now() AT TIME ZONE 'America/Sao_Paulo')::date);
  r record;
  v_n int := 0;
BEGIN
  FOR r IN
    SELECT p.user_id FROM public.personais p JOIN auth.users u ON u.id = p.user_id
    WHERE NOT p.is_super_admin AND p.ativo AND p.email_boas_vindas_em IS NULL
      AND u.email_confirmed_at IS NOT NULL
      AND u.email_confirmed_at < now() - interval '10 minutes'
      AND p.created_at > now() - interval '5 days'
  LOOP
    PERFORM public._pedir_email_boas_vindas(r.user_id);
    v_n := v_n + 1;
  END LOOP;
  FOR r IN SELECT e.destino, e.tipo_email FROM public._emails_teste_pendentes(v_hoje) e LOOP
    PERFORM public._pedir_email(r.destino, r.tipo_email);
    v_n := v_n + 1;
  END LOOP;
  RETURN v_n;
END;
$$;
REVOKE EXECUTE ON FUNCTION public.emails_teste_do_dia(date) FROM PUBLIC, anon, authenticated;
