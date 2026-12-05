-- Monte sua semana (2026-12-05): alunos criados só com o nome ficam com valor 0 até o Personal completar.
-- O aviso diário de vencimento ignora quem ainda não tem mensalidade (não avisa "R$ 0,00 vence hoje").
CREATE OR REPLACE FUNCTION public.notificar_vencimentos_do_dia(p_data date DEFAULT NULL)
RETURNS integer LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_hoje date := COALESCE(p_data, (now() AT TIME ZONE 'America/Sao_Paulo')::date);
  v_mes text := to_char(COALESCE(p_data, (now() AT TIME ZONE 'America/Sao_Paulo')::date), 'YYYY-MM');
  v_dia int := extract(day FROM COALESCE(p_data, (now() AT TIME ZONE 'America/Sao_Paulo')::date))::int;
  r record; a record; v_qtd int; v_nomes text; v_personais int := 0;
BEGIN
  FOR r IN
    SELECT DISTINCT al.personal_id FROM public.alunos al
    WHERE least(coalesce(al.venc, 10), 28) = v_dia
      AND coalesce(al.tipo, 'presencial') <> 'online'
      AND coalesce(al.valor, 0) > 0
      AND NOT EXISTS (SELECT 1 FROM public.pagamentos pg WHERE pg.aluno_id = al.id AND pg.mes = v_mes)
  LOOP
    IF EXISTS (SELECT 1 FROM public.app_config WHERE personal_id = r.personal_id AND chave = 'venc_aviso_data' AND valor = v_hoje::text) THEN
      CONTINUE;
    END IF;
    v_qtd := 0; v_nomes := '';
    FOR a IN
      SELECT al.nome, al.valor FROM public.alunos al
      WHERE al.personal_id = r.personal_id
        AND least(coalesce(al.venc, 10), 28) = v_dia
        AND coalesce(al.tipo, 'presencial') <> 'online'
        AND coalesce(al.valor, 0) > 0
        AND NOT EXISTS (SELECT 1 FROM public.pagamentos pg WHERE pg.aluno_id = al.id AND pg.mes = v_mes)
      ORDER BY al.nome
    LOOP
      PERFORM public._feed_adicionar(r.personal_id, a.nome,
        '💰 Mensalidade vence hoje (R$ ' || replace(to_char(coalesce(a.valor, 0), 'FM999999990.00'), '.', ',') || '). Veja em Pagamentos → Cobrar hoje.');
      v_qtd := v_qtd + 1;
      v_nomes := v_nomes || CASE WHEN v_qtd > 1 THEN ', ' ELSE '' END || split_part(a.nome, ' ', 1);
    END LOOP;
    INSERT INTO public.app_config (personal_id, chave, valor) VALUES (r.personal_id, 'venc_aviso_data', v_hoje::text)
    ON CONFLICT (personal_id, chave) DO UPDATE SET valor = EXCLUDED.valor;
    PERFORM public._disparar_push(
      r.personal_id,
      CASE WHEN v_qtd = 1 THEN '💰 Vencimento hoje' ELSE '💰 ' || v_qtd || ' vencimentos hoje' END,
      CASE WHEN v_qtd = 1 THEN 'Hoje vence a mensalidade de ' || v_nomes || '. Abra Pagamentos para cobrar.'
           ELSE 'Vencem hoje: ' || v_nomes || '. Abra Pagamentos para cobrar.' END,
      'vencimentos');
    v_personais := v_personais + 1;
  END LOOP;
  RETURN v_personais;
END;
$$;
REVOKE EXECUTE ON FUNCTION public.notificar_vencimentos_do_dia(date) FROM PUBLIC, anon, authenticated;
