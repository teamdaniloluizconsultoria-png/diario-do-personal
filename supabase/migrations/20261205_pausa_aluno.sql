-- Pausar aluno (férias, viagem, lesão) — 2026-12-05
-- Só o Personal define a pausa: a tabela alunos só é gravável pelo dono (políticas alunos_*_personal).
-- Durante a pausa: as aulas fixas do aluno não acontecem (somem da agenda), o horário fica livre para
-- reposição, não há cobrança nem lembretes, e o aluno não consegue avisar falta (não gera crédito).
-- pausa_fim NULL = sem data de volta definida.

ALTER TABLE public.alunos ADD COLUMN IF NOT EXISTS pausa_inicio date;
ALTER TABLE public.alunos ADD COLUMN IF NOT EXISTS pausa_fim date;
ALTER TABLE public.alunos DROP CONSTRAINT IF EXISTS alunos_pausa_valida;
ALTER TABLE public.alunos ADD CONSTRAINT alunos_pausa_valida
  CHECK (pausa_fim IS NULL OR (pausa_inicio IS NOT NULL AND pausa_fim >= pausa_inicio));

-- Uso interno (chamada pelas funções do banco)
CREATE OR REPLACE FUNCTION public._aluno_pausado(p_aluno_id uuid, p_data date)
RETURNS boolean LANGUAGE sql STABLE SET search_path = public AS $$
  SELECT EXISTS (
    SELECT 1 FROM public.alunos a
    WHERE a.id = p_aluno_id AND a.pausa_inicio IS NOT NULL
      AND a.pausa_inicio <= p_data AND (a.pausa_fim IS NULL OR p_data <= a.pausa_fim)
  );
$$;
REVOKE EXECUTE ON FUNCTION public._aluno_pausado(uuid, date) FROM PUBLIC, anon, authenticated;

-- registrar_presenca: o aluno não avisa falta num dia de pausa (senão ganharia crédito de reposição)
CREATE OR REPLACE FUNCTION public.registrar_presenca(p_aluno_id uuid, p_data date, p_hora time without time zone, p_status text, p_is_reposicao boolean DEFAULT false)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_uid uuid := auth.uid();
  v_personal_id uuid;
  v_is_owner boolean := false;
  v_is_student boolean := false;
  v_agora timestamp := (now() AT TIME ZONE 'America/Sao_Paulo');
  v_today date := (now() AT TIME ZONE 'America/Sao_Paulo')::date;
  v_atual text;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Usuário não autenticado.'; END IF;
  SELECT personal_id INTO v_personal_id FROM public.alunos WHERE id = p_aluno_id;
  IF v_personal_id IS NULL THEN RAISE EXCEPTION 'Aluno não encontrado.'; END IF;
  v_is_owner := (v_personal_id = v_uid);
  v_is_student := EXISTS (SELECT 1 FROM public.vinculos WHERE user_id = v_uid AND aluno_id = p_aluno_id);
  IF NOT v_is_owner AND NOT v_is_student THEN RAISE EXCEPTION 'Sem permissão para alterar este registro.'; END IF;
  IF v_is_owner AND NOT public.personal_em_dia() THEN
    RAISE EXCEPTION 'Seu acesso ao Diário do Personal está bloqueado. Assine para voltar a usar.';
  END IF;
  IF NOT v_is_owner THEN
    IF p_is_reposicao THEN RAISE EXCEPTION 'Aluno não pode alterar presença de reposição.'; END IF;
    IF p_data < v_today THEN RAISE EXCEPTION 'Não é permitido alterar datas passadas.'; END IF;
    IF p_status IS NOT NULL AND p_status <> 'j' THEN RAISE EXCEPTION 'Aluno só pode avisar ou desfazer falta antecipada.'; END IF;
    IF p_data > v_today + 60 THEN RAISE EXCEPTION 'Só é possível avisar falta para os próximos 60 dias.'; END IF;
    IF NOT EXISTS (SELECT 1 FROM public.aulas au WHERE au.aluno_id = p_aluno_id
                     AND au.dow = extract(dow FROM p_data)::int
                     AND date_trunc('minute', au.hora) = date_trunc('minute', p_hora)) THEN
      RAISE EXCEPTION 'Não há aula sua neste dia e horário.';
    END IF;
    -- dia de pausa combinada com o Personal: não há aula, então não há falta para avisar
    IF p_status = 'j' AND public._aluno_pausado(p_aluno_id, p_data) THEN
      RAISE EXCEPTION 'Suas aulas estão pausadas nesse dia (combinado com o seu Personal).';
    END IF;
    -- avisar e desfazer só antes do horário da aula
    IF (p_data + p_hora) <= v_agora THEN
      RAISE EXCEPTION 'Este horário já passou.';
    END IF;
    -- o aluno nunca altera o "Presente"/"Faltou" marcado pelo Personal
    SELECT status INTO v_atual FROM public.presencas
    WHERE aluno_id = p_aluno_id AND data = p_data AND date_trunc('minute', hora) = date_trunc('minute', p_hora)
      AND is_reposicao = false
    LIMIT 1;
    IF v_atual IS NOT NULL AND v_atual <> 'j' THEN
      RAISE EXCEPTION 'Este registro foi feito pelo seu Personal e não pode ser alterado por aqui.';
    END IF;
    IF p_status IS NULL THEN
      IF v_atual IS NULL THEN RETURN; END IF; -- nada para desfazer
      -- não desfaz o aviso se a reposição desta falta já foi agendada (ficaria com as duas aulas)
      IF EXISTS (SELECT 1 FROM public.reposicoes r
                 WHERE r.aluno_id = p_aluno_id AND r.origem = 'falta' AND r.falta_data = p_data
                   AND date_trunc('minute', r.falta_hora) = date_trunc('minute', p_hora)
                   AND r.data IS NOT NULL) THEN
        RAISE EXCEPTION 'Você já agendou a reposição desta falta. Desmarque a reposição antes de desfazer o aviso.';
      END IF;
    END IF;
  END IF;
  IF p_status IS NULL THEN
    DELETE FROM public.presencas
    WHERE aluno_id = p_aluno_id AND data = p_data AND date_trunc('minute', hora) = date_trunc('minute', p_hora) AND is_reposicao = p_is_reposicao;
  ELSE
    UPDATE public.presencas SET status = p_status, personal_id = v_personal_id
    WHERE aluno_id = p_aluno_id AND data = p_data AND date_trunc('minute', hora) = date_trunc('minute', p_hora) AND is_reposicao = p_is_reposicao;
    IF NOT FOUND THEN
      INSERT INTO public.presencas (personal_id, aluno_id, data, hora, status, is_reposicao)
      VALUES (v_personal_id, p_aluno_id, p_data, p_hora, p_status, p_is_reposicao);
    END IF;
  END IF;
  IF NOT p_is_reposicao THEN
    IF p_status = 'j' THEN
      IF NOT EXISTS (SELECT 1 FROM public.reposicoes WHERE aluno_id = p_aluno_id AND falta_data = p_data AND date_trunc('minute', falta_hora) = date_trunc('minute', p_hora)) THEN
        INSERT INTO public.reposicoes (personal_id, aluno_id, falta_data, falta_hora) VALUES (v_personal_id, p_aluno_id, p_data, p_hora);
      END IF;
    ELSE
      DELETE FROM public.reposicoes
      WHERE aluno_id = p_aluno_id AND origem = 'falta' AND falta_data = p_data
        AND (falta_hora IS NULL OR date_trunc('minute', falta_hora) = date_trunc('minute', p_hora)) AND data IS NULL;
    END IF;
  END IF;
END;
$function$;
REVOKE EXECUTE ON FUNCTION public.registrar_presenca(uuid, date, time without time zone, text, boolean) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.registrar_presenca(uuid, date, time without time zone, text, boolean) TO authenticated;

-- Ocupação anônima dos horários (para o aluno ver as vagas de reposição):
--  - 'fixa' agora traz o período de pausa do aluno daquele horário (sem nome), para o app liberar a vaga
--    nos dias de pausa;
--  - 'liberada' (falta avisada) só conta aula fixa (não reposição) e não repete aluno já pausado no dia.
DROP FUNCTION IF EXISTS public.agenda_ocupacao_personal();
CREATE FUNCTION public.agenda_ocupacao_personal()
RETURNS TABLE(kind text, data date, dow int, hora text, pausa_de date, pausa_ate date)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
DECLARE v_uid uuid := auth.uid(); v_personal_id uuid; v_today date := (now() AT TIME ZONE 'America/Sao_Paulo')::date;
BEGIN
  IF v_uid IS NULL THEN RETURN; END IF;
  SELECT v.personal_id INTO v_personal_id FROM public.vinculos v WHERE v.user_id = v_uid LIMIT 1;
  IF v_personal_id IS NULL THEN RETURN; END IF;
  RETURN QUERY
  SELECT 'fixa'::text, NULL::date, au.dow::int, to_char(au.hora, 'HH24:MI'), al.pausa_inicio, al.pausa_fim
  FROM public.aulas au JOIN public.alunos al ON al.id = au.aluno_id
  WHERE au.personal_id = v_personal_id AND COALESCE(al.tipo, 'presencial') <> 'online'
  UNION ALL
  SELECT 'rep'::text, r.data, NULL::int, to_char(r.hora, 'HH24:MI'), NULL::date, NULL::date
  FROM public.reposicoes r JOIN public.alunos al ON al.id = r.aluno_id
  WHERE r.personal_id = v_personal_id AND r.data >= v_today AND COALESCE(al.tipo, 'presencial') <> 'online'
  UNION ALL
  SELECT 'liberada'::text, p.data, NULL::int, to_char(p.hora, 'HH24:MI'), NULL::date, NULL::date
  FROM public.presencas p JOIN public.alunos al ON al.id = p.aluno_id
  WHERE p.personal_id = v_personal_id AND p.data >= v_today AND p.status = 'j' AND NOT p.is_reposicao
    AND COALESCE(al.tipo, 'presencial') <> 'online'
    AND NOT public._aluno_pausado(p.aluno_id, p.data);
END;
$$;
REVOKE EXECUTE ON FUNCTION public.agenda_ocupacao_personal() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.agenda_ocupacao_personal() TO authenticated;

-- Aviso diário de vencimento: não avisa aluno pausado nem sem mensalidade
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
      AND NOT public._aluno_pausado(al.id, v_hoje)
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
        AND NOT public._aluno_pausado(al.id, v_hoje)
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
