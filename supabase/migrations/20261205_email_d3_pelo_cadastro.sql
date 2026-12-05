-- E-mail do 3º dia do teste grátis contado pela data do cadastro — 2026-12-05
-- Antes o 3º dia era calculado pelo fim do teste (piloto_ate − 5). Com um teste mais longo (ex.: os 30 dias
-- dados a mão aos primeiros Personais), o e-mail "você está no 3º dia" sairia no 26º dia. Agora:
--   teste_d3  = 3º dia desde o cadastro (created_at + 2, horário de Brasília), se ainda faltarem mais de 3 dias
--   teste_d5 / teste_d7 / teste_fim = continuam pelo fim do teste (faltam 3 dias / falta 1 dia / acabou ontem)
CREATE OR REPLACE FUNCTION public._emails_teste_pendentes(p_data date)
RETURNS TABLE(destino uuid, tipo_email text)
LANGUAGE sql STABLE SET search_path = public AS $$
  SELECT x.uid, x.tipo_email
  FROM (
    SELECT p.user_id AS uid,
           CASE
             WHEN (p.created_at AT TIME ZONE 'America/Sao_Paulo')::date + 2 = p_data AND p.piloto_ate - p_data > 3 THEN 'teste_d3'
             WHEN p.piloto_ate - p_data = 3 THEN 'teste_d5'
             WHEN p.piloto_ate - p_data = 1 THEN 'teste_d7'
             WHEN p.piloto_ate - p_data = -1 THEN 'teste_fim'
           END AS tipo_email
    FROM public.personais p JOIN auth.users u ON u.id = p.user_id
    WHERE NOT p.is_super_admin AND p.ativo AND p.piloto_ate IS NOT NULL
      AND u.email_confirmed_at IS NOT NULL
      AND (p.assinatura_ate IS NULL OR p.assinatura_ate < p_data)
  ) x
  WHERE x.tipo_email IS NOT NULL
    AND NOT EXISTS (SELECT 1 FROM public.emails_enviados e WHERE e.user_id = x.uid AND e.tipo = x.tipo_email);
$$;
