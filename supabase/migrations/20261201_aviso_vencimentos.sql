-- Aviso diário de vencimento de mensalidade (2026-12-01)
-- Todo dia às 08:00 (America/Sao_Paulo = 11:00 UTC), para cada Personal com alunos presenciais
-- cuja mensalidade vence hoje e ainda não foi marcada como paga no mês:
--   * um item por aluno em "Últimas atualizações" (app_config.aluno_feed);
--   * uma notificação push por Personal (push-personal), com os nomes.
-- Dia de vencimento = least(coalesce(venc,10),28), igual a pay() no front.
-- Não repete no mesmo dia: app_config chave 'venc_aviso_data'.

CREATE EXTENSION IF NOT EXISTS pg_cron;

-- Acrescenta um item ao feed do Personal (mesmo formato de notificar_personal; máx. 40 itens)
CREATE OR REPLACE FUNCTION public._feed_adicionar(p_personal_id uuid, p_titulo text, p_msg text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_raw text; v_arr jsonb := '[]'::jsonb; v_ev jsonb;
BEGIN
  SELECT valor INTO v_raw FROM public.app_config WHERE personal_id = p_personal_id AND chave = 'aluno_feed';
  IF v_raw IS NOT NULL AND v_raw <> '' THEN
    BEGIN v_arr := v_raw::jsonb; IF jsonb_typeof(v_arr) <> 'array' THEN v_arr := '[]'::jsonb; END IF;
    EXCEPTION WHEN OTHERS THEN v_arr := '[]'::jsonb; END;
  END IF;
  v_ev := jsonb_build_object(
    'id', 'v_' || floor(extract(epoch from clock_timestamp()) * 1000)::text || '_' || substr(md5(random()::text), 1, 4),
    'aluno', p_titulo, 'msg', COALESCE(p_msg, ''),
    'hora', to_char(now() AT TIME ZONE 'America/Sao_Paulo', 'DD/MM HH24:MI'), 'read', false);
  v_arr := jsonb_build_array(v_ev) || v_arr;
  SELECT COALESCE(jsonb_agg(elem), '[]'::jsonb) INTO v_arr
  FROM (SELECT elem FROM jsonb_array_elements(v_arr) WITH ORDINALITY AS t(elem, ord) WHERE ord <= 40) sub;
  INSERT INTO public.app_config (personal_id, chave, valor) VALUES (p_personal_id, 'aluno_feed', v_arr::text)
  ON CONFLICT (personal_id, chave) DO UPDATE SET valor = EXCLUDED.valor;
END;
$$;
REVOKE EXECUTE ON FUNCTION public._feed_adicionar(uuid, text, text) FROM PUBLIC, anon, authenticated;

-- p_data: só para teste/reprocessamento; o agendamento chama sem parâmetro (= hoje em São Paulo).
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

-- Agenda: todo dia às 11:00 UTC = 08:00 em São Paulo (Brasil sem horário de verão)
DO $$ BEGIN
  PERFORM cron.unschedule('aviso-vencimentos-do-dia');
EXCEPTION WHEN OTHERS THEN NULL; END $$;
SELECT cron.schedule('aviso-vencimentos-do-dia', '0 11 * * *', $$SELECT public.notificar_vencimentos_do_dia()$$);
