-- Aulas em dupla ou grupo (vagas por horário) — 2026-12-05
-- Padrão: 1 aluno por horário (como sempre foi). O Personal pode ligar "dupla ou grupo" no app e escolher
-- quantos alunos cabem em cada horário (app_config.vagas_horario = 2..10). Com vagas, o aluno também pode
-- repor numa turma que ainda tem lugar.

-- O aluno lê o número de vagas do seu Personal (além dos horários de reposição)
DROP POLICY IF EXISTS app_config_select_tenant ON public.app_config;
CREATE POLICY app_config_select_tenant ON public.app_config FOR SELECT TO authenticated
  USING (personal_id = (SELECT auth.uid())
         OR (chave IN ('rep_slots_dow', 'vagas_horario') AND EXISTS (SELECT 1 FROM public.vinculos v
               WHERE v.user_id = (SELECT auth.uid()) AND v.personal_id = app_config.personal_id)));

-- Uso interno: vagas por horário do Personal (1 quando não configurado ou inválido; no máximo 10)
CREATE OR REPLACE FUNCTION public._vagas_horario(p_personal_id uuid)
RETURNS integer LANGUAGE sql STABLE SET search_path = public AS $$
  SELECT COALESCE((
    SELECT CASE WHEN c.valor ~ '^[0-9]{1,2}$' THEN least(greatest(c.valor::int, 1), 10) END
    FROM public.app_config c WHERE c.personal_id = p_personal_id AND c.chave = 'vagas_horario'
  ), 1);
$$;
REVOKE EXECUTE ON FUNCTION public._vagas_horario(uuid) FROM PUBLIC, anon, authenticated;

-- agendar_reposicao (regras do aluno; o Personal dono continua sem travas):
--   disponível = horário liberado pelo Personal (rep_slots_dow)
--                OU vaga aberta por aula fixa que não vai acontecer (falta avisada ou aluno pausado no dia)
--                OU turma com vagas (vagas_horario > 1 e há aula fixa no horário);
--   ocupado    = aulas fixas que acontecem + reposições já marcadas >= vagas do horário;
--   e o aluno não agenda reposição dentro da própria pausa.
-- Com vagas = 1 o resultado é o mesmo de antes, exceto num horário com 2 alunos fixos em que só um avisou
-- falta: antes a vaga era aceita; agora o horário continua ocupado pelo outro aluno.
CREATE OR REPLACE FUNCTION public.agendar_reposicao(p_reposicao_id uuid, p_data date, p_hora time without time zone)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_uid uuid := auth.uid();
  v_rep record;
  v_is_owner boolean;
  v_is_student boolean;
  v_today date := (now() AT TIME ZONE 'America/Sao_Paulo')::date;
  v_prazo date;
  v_slot_ts timestamptz;
  v_hm text := to_char(p_hora, 'HH24:MI');
  v_dow int := extract(dow FROM p_data)::int;
  v_slots jsonb;
  v_vagas int;
  v_fixas int;
  v_abertas int;
  v_reps int;
  v_liberado boolean;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Usuário não autenticado.'; END IF;
  SELECT * INTO v_rep FROM public.reposicoes WHERE id = p_reposicao_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'Reposição não encontrada.'; END IF;
  v_is_owner := (v_rep.personal_id = v_uid);
  v_is_student := EXISTS (SELECT 1 FROM public.vinculos WHERE user_id = v_uid AND aluno_id = v_rep.aluno_id);
  IF NOT v_is_owner AND NOT v_is_student THEN RAISE EXCEPTION 'Sem permissão para agendar esta reposição.'; END IF;
  IF v_is_owner AND NOT public.personal_em_dia() THEN
    RAISE EXCEPTION 'Seu acesso ao Diário do Personal está bloqueado. Assine para voltar a usar.';
  END IF;
  IF NOT v_is_owner THEN
    -- uma reposição que já aconteceu não pode ser remarcada (o aluno ganharia outra aula)
    IF v_rep.data IS NOT NULL AND (v_rep.data + COALESCE(v_rep.hora, '00:00'::time)) <= (now() AT TIME ZONE 'America/Sao_Paulo') THEN
      RAISE EXCEPTION 'Esta reposição já aconteceu e não pode ser remarcada.';
    END IF;
    IF p_data < v_today THEN RAISE EXCEPTION 'Não é possível agendar em data passada.'; END IF;
    IF v_rep.origem = 'manual' THEN
      v_prazo := COALESCE(v_rep.validade, v_today);
      IF v_today > v_prazo THEN RAISE EXCEPTION 'Este crédito venceu em %.', to_char(v_prazo, 'DD/MM'); END IF;
      IF p_data > v_prazo THEN RAISE EXCEPTION 'Este crédito vale até %. Escolha um dia até essa data.', to_char(v_prazo, 'DD/MM'); END IF;
    ELSE
      v_prazo := (COALESCE(v_rep.falta_data, v_today) + 15);
      IF v_today > v_prazo THEN RAISE EXCEPTION 'Este crédito expirou após o prazo de 15 dias.'; END IF;
      IF p_data > v_prazo THEN RAISE EXCEPTION 'A reposição deve ser agendada em até 15 dias a partir da falta.'; END IF;
    END IF;
    v_slot_ts := ((p_data::text || ' ' || p_hora::text)::timestamp AT TIME ZONE 'America/Sao_Paulo');
    IF v_slot_ts < (now() + interval '12 hours') THEN RAISE EXCEPTION 'O agendamento exige no mínimo 12 horas de antecedência.'; END IF;
    IF v_rep.origem = 'falta' AND v_rep.falta_data IS NOT NULL AND v_rep.falta_hora IS NOT NULL AND NOT EXISTS (
         SELECT 1 FROM public.presencas pr WHERE pr.aluno_id = v_rep.aluno_id AND pr.data = v_rep.falta_data
           AND date_trunc('minute', pr.hora) = date_trunc('minute', v_rep.falta_hora) AND pr.status = 'j' AND NOT pr.is_reposicao) THEN
      RAISE EXCEPTION 'Esta falta não está mais avisada.';
    END IF;
    -- pausa combinada com o Personal: sem aulas (nem reposição) no período
    IF public._aluno_pausado(v_rep.aluno_id, p_data) THEN
      RAISE EXCEPTION 'Suas aulas estão pausadas nesse dia (combinado com o seu Personal).';
    END IF;
    BEGIN
      SELECT valor::jsonb INTO v_slots FROM public.app_config WHERE personal_id = v_rep.personal_id AND chave = 'rep_slots_dow';
    EXCEPTION WHEN OTHERS THEN v_slots := NULL; END;
    v_vagas := public._vagas_horario(v_rep.personal_id);
    -- aulas fixas neste dia e horário: as que acontecem e as que deixaram vaga (falta avisada ou pausa)
    SELECT count(*) FILTER (WHERE NOT x.livre), count(*) FILTER (WHERE x.livre)
      INTO v_fixas, v_abertas
    FROM (
      SELECT (public._aluno_pausado(au.aluno_id, p_data)
              OR EXISTS (SELECT 1 FROM public.presencas pr
                         WHERE pr.aluno_id = au.aluno_id AND pr.data = p_data
                           AND to_char(pr.hora, 'HH24:MI') = v_hm AND pr.status = 'j' AND NOT pr.is_reposicao)) AS livre
      FROM public.aulas au JOIN public.alunos al ON al.id = au.aluno_id
      WHERE au.personal_id = v_rep.personal_id AND au.dow = v_dow AND to_char(au.hora, 'HH24:MI') = v_hm
        AND COALESCE(al.tipo, 'presencial') <> 'online'
    ) x;
    SELECT count(*) INTO v_reps FROM public.reposicoes r
    WHERE r.personal_id = v_rep.personal_id AND r.id <> p_reposicao_id
      AND r.data = p_data AND to_char(r.hora, 'HH24:MI') = v_hm;
    v_liberado := (v_slots IS NOT NULL AND jsonb_typeof(v_slots -> v_dow::text) = 'array'
                   AND EXISTS (SELECT 1 FROM jsonb_array_elements_text(v_slots -> v_dow::text) s WHERE left(s, 5) = v_hm))
                  OR v_abertas > 0
                  OR (v_vagas > 1 AND v_fixas > 0);
    IF NOT v_liberado THEN
      RAISE EXCEPTION 'Este horário não está disponível para reposição.';
    END IF;
    IF v_fixas + v_reps >= v_vagas THEN
      RAISE EXCEPTION 'Este horário já está ocupado.';
    END IF;
  END IF;
  UPDATE public.reposicoes SET data = p_data, hora = p_hora WHERE id = p_reposicao_id;
END;
$function$;
REVOKE EXECUTE ON FUNCTION public.agendar_reposicao(uuid, date, time without time zone) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.agendar_reposicao(uuid, date, time without time zone) TO authenticated;
