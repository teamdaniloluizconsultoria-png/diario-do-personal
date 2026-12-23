-- Fechar a agenda em um dia ou período: feriado, folga, viagem (migration fechar_agenda, 2026-12-23)
--   * dias_fechados: um registro por dia. O aluno vinculado lê os dias (e o motivo) do seu Personal; só as RPCs gravam.
--   * fechar_agenda(): tira as aulas fixas do(s) dia(s). Com p_repor, cada aula vira um crédito manual
--     (reposicoes.fechado_data = dia fechado), válido por p_dias depois do último dia fechado.
--   * reabrir_agenda(): devolve as aulas e apaga os créditos desses dias que ainda não foram agendados.
--   * Dia fechado: sem reposição (agendar_reposicao), sem aviso de falta (registrar_presenca) e sem lembrete de treino.

CREATE TABLE IF NOT EXISTS public.dias_fechados (
  personal_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  data date NOT NULL,
  motivo text CHECK (char_length(motivo) <= 60),
  repoe boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT now(),
  PRIMARY KEY (personal_id, data)
);
ALTER TABLE public.dias_fechados ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.dias_fechados FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.dias_fechados TO authenticated;
GRANT ALL ON public.dias_fechados TO service_role;
DROP POLICY IF EXISTS dias_fechados_select ON public.dias_fechados;
CREATE POLICY dias_fechados_select ON public.dias_fechados FOR SELECT TO authenticated
USING (
  personal_id = (SELECT auth.uid())
  OR EXISTS (SELECT 1 FROM public.vinculos v
             WHERE v.user_id = (SELECT auth.uid()) AND v.personal_id = dias_fechados.personal_id)
);
ALTER TABLE public.dias_fechados REPLICA IDENTITY FULL;
DO $$ BEGIN
  ALTER PUBLICATION supabase_realtime ADD TABLE public.dias_fechados;
EXCEPTION WHEN duplicate_object THEN NULL; END $$;

-- crédito que nasceu de um dia fechado (o app mostra "Aula de Qui, 24/12" em vez de "Aula extra")
ALTER TABLE public.reposicoes ADD COLUMN IF NOT EXISTS fechado_data date;

CREATE OR REPLACE FUNCTION public._dia_fechado(p_personal_id uuid, p_data date)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT EXISTS (SELECT 1 FROM public.dias_fechados d WHERE d.personal_id = p_personal_id AND d.data = p_data);
$$;
REVOKE EXECUTE ON FUNCTION public._dia_fechado(uuid, date) FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.fechar_agenda(p_ini date, p_fim date, p_motivo text DEFAULT NULL, p_repor boolean DEFAULT false, p_dias integer DEFAULT 30)
RETURNS integer LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_agora timestamp := (now() AT TIME ZONE 'America/Sao_Paulo');
  v_motivo text := NULLIF(btrim(regexp_replace(COALESCE(p_motivo, ''), '\s+', ' ', 'g')), '');
  v_dia date;
  v_n integer := 0;
BEGIN
  IF v_uid IS NULL OR NOT EXISTS (SELECT 1 FROM public.personais WHERE user_id = v_uid) THEN
    RAISE EXCEPTION 'Só o Personal pode fechar a agenda.';
  END IF;
  IF NOT public.personal_em_dia() THEN
    RAISE EXCEPTION 'Seu acesso ao Diário do Personal está bloqueado. Assine para voltar a usar.';
  END IF;
  IF p_ini IS NULL OR p_fim IS NULL OR p_fim < p_ini THEN RAISE EXCEPTION 'Escolha o primeiro e o último dia.'; END IF;
  IF p_ini < v_agora::date THEN RAISE EXCEPTION 'Não é possível fechar um dia que já passou.'; END IF;
  IF p_fim > p_ini + 30 THEN RAISE EXCEPTION 'Feche no máximo 31 dias de cada vez.'; END IF;
  IF p_fim > v_agora::date + 365 THEN RAISE EXCEPTION 'Escolha dias dentro dos próximos 12 meses.'; END IF;
  IF char_length(v_motivo) > 60 THEN RAISE EXCEPTION 'O motivo pode ter até 60 letras.'; END IF;
  IF COALESCE(p_repor, false) AND (p_dias IS NULL OR p_dias < 1 OR p_dias > 90) THEN
    RAISE EXCEPTION 'A validade do crédito deve ser de 1 a 90 dias.';
  END IF;
  SELECT data INTO v_dia FROM public.dias_fechados
  WHERE personal_id = v_uid AND data BETWEEN p_ini AND p_fim ORDER BY data LIMIT 1;
  IF v_dia IS NOT NULL THEN
    RAISE EXCEPTION 'A agenda já está fechada em %. Para mudar, reabra esse dia antes.', to_char(v_dia, 'DD/MM');
  END IF;
  -- reposição marcada e ainda por acontecer: o Personal remarca antes, para o aluno não perder a aula
  SELECT data INTO v_dia FROM public.reposicoes
  WHERE personal_id = v_uid AND data BETWEEN p_ini AND p_fim AND (data + COALESCE(hora, '23:59'::time)) > v_agora
  ORDER BY data LIMIT 1;
  IF v_dia IS NOT NULL THEN
    RAISE EXCEPTION 'Há reposição marcada em %. Remarque ou desmarque antes de fechar a agenda.', to_char(v_dia, 'DD/MM');
  END IF;

  INSERT INTO public.dias_fechados (personal_id, data, motivo, repoe)
  SELECT v_uid, g::date, v_motivo, COALESCE(p_repor, false) FROM generate_series(p_ini, p_fim, interval '1 day') g;

  IF COALESCE(p_repor, false) THEN
    -- uma aula fixa = um crédito. Fica de fora: aluno online, em pausa, aula que já passou e aula já registrada
    -- (quem já tinha avisado a falta já tem o crédito dela)
    INSERT INTO public.reposicoes (personal_id, aluno_id, falta_data, falta_hora, origem, validade, fechado_data)
    SELECT v_uid, au.aluno_id, NULL, NULL, 'manual', p_fim + p_dias, d.data
    FROM public.dias_fechados d
    JOIN public.aulas au ON au.personal_id = v_uid AND au.dow = extract(dow FROM d.data)::int
    JOIN public.alunos al ON al.id = au.aluno_id AND al.personal_id = v_uid
    WHERE d.personal_id = v_uid AND d.data BETWEEN p_ini AND p_fim
      AND COALESCE(al.tipo, 'presencial') <> 'online'
      AND NOT public._aluno_pausado(au.aluno_id, d.data)
      AND (d.data + au.hora) > v_agora
      AND NOT EXISTS (SELECT 1 FROM public.presencas pr
                      WHERE pr.aluno_id = au.aluno_id AND pr.data = d.data AND NOT pr.is_reposicao
                        AND date_trunc('minute', pr.hora) = date_trunc('minute', au.hora));
    GET DIAGNOSTICS v_n = ROW_COUNT;
  END IF;
  RETURN v_n;
END;
$$;
REVOKE EXECUTE ON FUNCTION public.fechar_agenda(date, date, text, boolean, integer) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.fechar_agenda(date, date, text, boolean, integer) TO authenticated;

-- devolve quantos créditos desses dias já estavam agendados (continuam marcados; o Personal decide)
CREATE OR REPLACE FUNCTION public.reabrir_agenda(p_ini date, p_fim date)
RETURNS integer LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_hoje date := (now() AT TIME ZONE 'America/Sao_Paulo')::date;
  v_n integer := 0;
BEGIN
  IF v_uid IS NULL OR NOT EXISTS (SELECT 1 FROM public.personais WHERE user_id = v_uid) THEN
    RAISE EXCEPTION 'Só o Personal pode reabrir a agenda.';
  END IF;
  IF NOT public.personal_em_dia() THEN
    RAISE EXCEPTION 'Seu acesso ao Diário do Personal está bloqueado. Assine para voltar a usar.';
  END IF;
  IF p_ini IS NULL OR p_fim IS NULL OR p_fim < p_ini THEN RAISE EXCEPTION 'Escolha os dias para reabrir.'; END IF;
  IF p_ini < v_hoje THEN RAISE EXCEPTION 'Este dia já passou.'; END IF;
  DELETE FROM public.dias_fechados WHERE personal_id = v_uid AND data BETWEEN p_ini AND p_fim;
  DELETE FROM public.reposicoes
  WHERE personal_id = v_uid AND origem = 'manual' AND data IS NULL AND fechado_data BETWEEN p_ini AND p_fim;
  SELECT count(*) INTO v_n FROM public.reposicoes
  WHERE personal_id = v_uid AND origem = 'manual' AND data IS NOT NULL AND fechado_data BETWEEN p_ini AND p_fim;
  RETURN v_n;
END;
$$;
REVOKE EXECUTE ON FUNCTION public.reabrir_agenda(date, date) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.reabrir_agenda(date, date) TO authenticated;

-- Funções que já existiam, agora respeitando o dia fechado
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
  -- agenda fechada nesse dia (feriado, folga): ninguém marca reposição, nem o Personal (basta reabrir o dia)
  IF public._dia_fechado(v_rep.personal_id, p_data) THEN
    RAISE EXCEPTION 'A agenda está fechada em %. Escolha outro dia.', to_char(p_data, 'DD/MM');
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
  v_atual_sem boolean := false;
  v_horas integer := 0;
  v_sem_credito boolean := false;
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
    -- agenda fechada pelo Personal: não há aula (nem para avisar falta, nem para desfazer o aviso)
    IF public._dia_fechado(v_personal_id, p_data) THEN
      RAISE EXCEPTION 'O seu Personal fechou a agenda nesse dia: não há aula.';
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
    SELECT status, sem_credito INTO v_atual, v_atual_sem FROM public.presencas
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
    -- antecedência mínima escolhida pelo Personal: aviso em cima da hora fica registrado, sem crédito
    IF p_status = 'j' THEN
      IF v_atual = 'j' THEN
        v_sem_credito := COALESCE(v_atual_sem, false); -- aviso já existente: mantém como estava
      ELSE
        v_horas := public._falta_antecedencia(v_personal_id);
        v_sem_credito := v_horas > 0 AND (p_data + p_hora) < v_agora + make_interval(hours => v_horas);
      END IF;
    END IF;
  END IF;
  IF p_status IS NULL THEN
    DELETE FROM public.presencas
    WHERE aluno_id = p_aluno_id AND data = p_data AND date_trunc('minute', hora) = date_trunc('minute', p_hora) AND is_reposicao = p_is_reposicao;
  ELSE
    UPDATE public.presencas SET status = p_status, personal_id = v_personal_id, sem_credito = v_sem_credito
    WHERE aluno_id = p_aluno_id AND data = p_data AND date_trunc('minute', hora) = date_trunc('minute', p_hora) AND is_reposicao = p_is_reposicao;
    IF NOT FOUND THEN
      INSERT INTO public.presencas (personal_id, aluno_id, data, hora, status, is_reposicao, sem_credito)
      VALUES (v_personal_id, p_aluno_id, p_data, p_hora, p_status, p_is_reposicao, v_sem_credito);
    END IF;
  END IF;
  IF NOT p_is_reposicao THEN
    IF p_status = 'j' AND NOT v_sem_credito THEN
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

CREATE OR REPLACE FUNCTION public._lembretes_alunos(p_data date)
RETURNS TABLE(destino uuid, do_personal uuid, lembrete text, titulo text, corpo text, link text)
LANGUAGE plpgsql STABLE SET search_path = public AS $$
DECLARE
  v_amanha date := p_data + 1;
  v_dow int := extract(dow FROM p_data + 1)::int;
  v_dias text[] := ARRAY['domingo', 'segunda', 'terça', 'quarta', 'quinta', 'sexta', 'sábado'];
  v_quando text;
  r record;
  v_cfg jsonb;
  v_fixas text[];
  v_reps text[];
  v_qtd int;
  v_com text;
BEGIN
  v_quando := v_dias[v_dow + 1] || ', ' || to_char(v_amanha, 'DD/MM');
  FOR r IN
    SELECT v.user_id AS u, v.aluno_id AS aid, v.personal_id AS pid, al.valor AS mensal, al.venc AS dia_venc,
           trim(split_part(COALESCE(pe.nome_profissional, ''), '/', 1)) AS pers,
           (COALESCE(pe.pix_key, '') <> '') AS tem_pix,
           (SELECT c.valor FROM public.app_config c WHERE c.personal_id = v.personal_id AND c.chave = 'lembretes_alunos') AS cfg
    FROM public.vinculos v
    JOIN public.alunos al ON al.id = v.aluno_id AND al.personal_id = v.personal_id
    JOIN public.personais pe ON pe.user_id = v.personal_id
    WHERE COALESCE(al.tipo, 'presencial') <> 'online'
      AND EXISTS (SELECT 1 FROM public.push_inscricoes s WHERE s.user_id = v.user_id)
      AND public._personal_ativo(v.personal_id)
      AND NOT public._aluno_pausado(v.aluno_id, v_amanha)
  LOOP
    v_cfg := '{}'::jsonb;
    IF r.cfg IS NOT NULL THEN
      BEGIN
        v_cfg := r.cfg::jsonb;
      EXCEPTION WHEN OTHERS THEN
        v_cfg := '{}'::jsonb;
      END;
      IF jsonb_typeof(v_cfg) <> 'object' THEN v_cfg := '{}'::jsonb; END IF;
    END IF;
    v_com := CASE WHEN r.pers <> '' THEN ' com ' || r.pers ELSE '' END;

    -- 1) aula de amanhã: fixas que vão acontecer (sem falta avisada) + reposições marcadas
    IF COALESCE(v_cfg ->> 'aula', 'true') <> 'false' THEN
      SELECT array_agg(to_char(au.hora, 'HH24:MI') ORDER BY au.hora) INTO v_fixas
      FROM public.aulas au
      WHERE au.aluno_id = r.aid AND au.dow = v_dow
        AND NOT public._dia_fechado(r.pid, v_amanha)
        AND NOT EXISTS (SELECT 1 FROM public.presencas pr
                        WHERE pr.aluno_id = r.aid AND pr.data = v_amanha AND NOT pr.is_reposicao
                          AND date_trunc('minute', pr.hora) = date_trunc('minute', au.hora));
      SELECT array_agg(to_char(rp.hora, 'HH24:MI') ORDER BY rp.hora) INTO v_reps
      FROM public.reposicoes rp
      WHERE rp.aluno_id = r.aid AND rp.data = v_amanha AND rp.hora IS NOT NULL
        AND NOT EXISTS (SELECT 1 FROM public.presencas pr
                        WHERE pr.aluno_id = r.aid AND pr.data = v_amanha AND pr.is_reposicao AND pr.status = 'j'
                          AND date_trunc('minute', pr.hora) = date_trunc('minute', rp.hora));
      IF v_fixas IS NOT NULL OR v_reps IS NOT NULL THEN
        destino := r.u; do_personal := r.pid; lembrete := 'aula'; link := '/login/?aba=aulas';
        IF v_reps IS NULL THEN
          IF array_length(v_fixas, 1) = 1 THEN
            titulo := 'Treino amanhã às ' || v_fixas[1];
            corpo := 'Seu treino' || v_com || ' é amanhã (' || v_quando || ') às ' || v_fixas[1] || '.';
          ELSE
            titulo := 'Treinos amanhã: ' || public._juntar_lista(v_fixas);
            corpo := 'Seus treinos' || v_com || ' são amanhã (' || v_quando || ') às ' || public._juntar_lista(v_fixas) || '.';
          END IF;
          corpo := corpo || ' Não vai conseguir ir? Avise no app antes do horário e garanta a sua reposição.';
        ELSIF v_fixas IS NULL THEN
          titulo := 'Reposição amanhã às ' || public._juntar_lista(v_reps);
          corpo := 'Sua reposição' || v_com || ' é amanhã (' || v_quando || ') às ' || public._juntar_lista(v_reps)
                   || '. Se não puder ir, desmarque no app antes do horário.';
        ELSE
          titulo := 'Amanhã: treino e reposição';
          corpo := 'Amanhã (' || v_quando || ')' || v_com || ': treino às ' || public._juntar_lista(v_fixas)
                   || '; reposição às ' || public._juntar_lista(v_reps)
                   || '. Não vai conseguir ir? Avise ou desmarque no app antes do horário.';
        END IF;
        RETURN NEXT;
      END IF;
    END IF;

    -- 2) reposição vencendo em 3 dias (crédito ainda não agendado e ainda válido)
    IF COALESCE(v_cfg ->> 'credito', 'true') <> 'false' THEN
      SELECT count(*) INTO v_qtd
      FROM public.reposicoes rp
      WHERE rp.aluno_id = r.aid AND rp.data IS NULL
        AND ((rp.origem = 'manual' AND rp.validade = p_data + 3)
          OR (rp.origem = 'falta' AND rp.falta_data + 15 = p_data + 3
              AND EXISTS (SELECT 1 FROM public.presencas pr
                          WHERE pr.aluno_id = rp.aluno_id AND pr.data = rp.falta_data AND pr.status = 'j' AND NOT pr.is_reposicao
                            AND date_trunc('minute', pr.hora) = date_trunc('minute', rp.falta_hora))));
      IF v_qtd > 0 THEN
        destino := r.u; do_personal := r.pid; lembrete := 'credito'; link := '/login/?aba=rep';
        titulo := CASE WHEN v_qtd = 1 THEN 'Sua reposição vence em 3 dias' ELSE 'Suas ' || v_qtd || ' reposições vencem em 3 dias' END;
        corpo := 'Você tem ' || CASE WHEN v_qtd = 1 THEN '1 aula' ELSE v_qtd || ' aulas' END || ' para repor até '
                 || v_dias[extract(dow FROM p_data + 3)::int + 1] || ', ' || to_char(p_data + 3, 'DD/MM')
                 || '. Agende no app, em Reposições, para não perder.';
        RETURN NEXT;
      END IF;
    END IF;

    -- 3) mensalidade vencendo amanhã (mesma regra de dia de pay() no app)
    IF COALESCE(v_cfg ->> 'mensalidade', 'true') <> 'false'
       AND COALESCE(r.mensal, 0) > 0
       AND least(COALESCE(r.dia_venc, 10), 28) = extract(day FROM v_amanha)::int
       AND NOT EXISTS (SELECT 1 FROM public.pagamentos pg WHERE pg.aluno_id = r.aid AND pg.mes = to_char(v_amanha, 'YYYY-MM')) THEN
      destino := r.u; do_personal := r.pid; lembrete := 'mensalidade'; link := '/login/';
      titulo := 'Mensalidade vence amanhã';
      corpo := 'Sua mensalidade de R$ ' || replace(to_char(r.mensal, 'FM999999990.00'), '.', ',')
               || ' vence amanhã (' || to_char(v_amanha, 'DD/MM') || ').'
               || CASE WHEN r.tem_pix THEN ' Toque para abrir o app e copiar a chave Pix.' ELSE ' Toque para ver no app.' END;
      RETURN NEXT;
    END IF;
  END LOOP;
END;
$$;
REVOKE EXECUTE ON FUNCTION public._lembretes_alunos(date) FROM PUBLIC, anon, authenticated;
