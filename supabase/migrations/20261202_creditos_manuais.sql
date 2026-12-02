-- Crédito manual de aula: o Personal concede créditos ao aluno (aulas extras ou aulas em haver
-- de antes de usar o app). O aluno agenda no app dele, nos horários livres, até a validade.
-- O crédito manual é uma linha de reposicoes com origem = 'manual', sem data/hora de falta
-- e com validade própria (a regra de 15 dias continua só para crédito de falta avisada).

-- ---------- colunas ----------
ALTER TABLE public.reposicoes ADD COLUMN IF NOT EXISTS origem text NOT NULL DEFAULT 'falta';
ALTER TABLE public.reposicoes ADD COLUMN IF NOT EXISTS validade date;
ALTER TABLE public.reposicoes ADD COLUMN IF NOT EXISTS motivo text;
ALTER TABLE public.reposicoes ALTER COLUMN falta_data DROP NOT NULL;
ALTER TABLE public.reposicoes ALTER COLUMN falta_hora DROP NOT NULL;

ALTER TABLE public.reposicoes DROP CONSTRAINT IF EXISTS reposicoes_origem_check;
ALTER TABLE public.reposicoes ADD CONSTRAINT reposicoes_origem_check CHECK (origem IN ('falta', 'manual'));
ALTER TABLE public.reposicoes DROP CONSTRAINT IF EXISTS reposicoes_falta_obrigatoria;
ALTER TABLE public.reposicoes ADD CONSTRAINT reposicoes_falta_obrigatoria
  CHECK (origem = 'manual' OR (falta_data IS NOT NULL AND falta_hora IS NOT NULL));
ALTER TABLE public.reposicoes DROP CONSTRAINT IF EXISTS reposicoes_manual_validade;
ALTER TABLE public.reposicoes ADD CONSTRAINT reposicoes_manual_validade
  CHECK (origem = 'falta' OR validade IS NOT NULL);
ALTER TABLE public.reposicoes DROP CONSTRAINT IF EXISTS reposicoes_motivo_tamanho;
ALTER TABLE public.reposicoes ADD CONSTRAINT reposicoes_motivo_tamanho
  CHECK (motivo IS NULL OR char_length(motivo) <= 80);

-- ---------- conceder créditos (só o Personal dono do aluno) ----------
CREATE OR REPLACE FUNCTION public.conceder_creditos(p_aluno_id uuid, p_qtd integer, p_validade date, p_motivo text DEFAULT NULL)
RETURNS integer LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_hoje date := (now() AT TIME ZONE 'America/Sao_Paulo')::date;
  v_motivo text := nullif(btrim(coalesce(p_motivo, '')), '');
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Usuário não autenticado.'; END IF;
  IF NOT EXISTS (SELECT 1 FROM public.alunos WHERE id = p_aluno_id AND personal_id = v_uid) THEN
    RAISE EXCEPTION 'Aluno não encontrado.';
  END IF;
  IF NOT public.personal_em_dia() THEN
    RAISE EXCEPTION 'Seu acesso ao Diário do Personal está bloqueado. Assine para voltar a usar.';
  END IF;
  IF p_qtd IS NULL OR p_qtd < 1 OR p_qtd > 20 THEN RAISE EXCEPTION 'Escolha de 1 a 20 créditos.'; END IF;
  IF p_validade IS NULL OR p_validade < v_hoje OR p_validade > v_hoje + 365 THEN
    RAISE EXCEPTION 'A validade deve ficar entre hoje e 1 ano.';
  END IF;
  IF v_motivo IS NOT NULL THEN v_motivo := left(v_motivo, 80); END IF;
  INSERT INTO public.reposicoes (personal_id, aluno_id, falta_data, falta_hora, origem, validade, motivo)
  SELECT v_uid, p_aluno_id, NULL, NULL, 'manual', p_validade, v_motivo FROM generate_series(1, p_qtd);
  RETURN p_qtd;
END;
$$;
REVOKE EXECUTE ON FUNCTION public.conceder_creditos(uuid, integer, date, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.conceder_creditos(uuid, integer, date, text) TO authenticated;

-- ---------- remover um crédito manual ainda não agendado (só o Personal) ----------
CREATE OR REPLACE FUNCTION public.remover_credito(p_reposicao_id uuid)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_rep record;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Usuário não autenticado.'; END IF;
  SELECT * INTO v_rep FROM public.reposicoes WHERE id = p_reposicao_id;
  IF NOT FOUND OR v_rep.personal_id <> v_uid THEN RAISE EXCEPTION 'Crédito não encontrado.'; END IF;
  IF NOT public.personal_em_dia() THEN
    RAISE EXCEPTION 'Seu acesso ao Diário do Personal está bloqueado. Assine para voltar a usar.';
  END IF;
  IF v_rep.origem <> 'manual' THEN RAISE EXCEPTION 'Só créditos concedidos manualmente podem ser removidos.'; END IF;
  IF v_rep.data IS NOT NULL THEN RAISE EXCEPTION 'Este crédito já foi agendado. Desmarque a reposição antes de remover.'; END IF;
  DELETE FROM public.reposicoes WHERE id = p_reposicao_id;
END;
$$;
REVOKE EXECUTE ON FUNCTION public.remover_credito(uuid) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.remover_credito(uuid) TO authenticated;

-- ---------- registrar_presenca: desfazer falta só apaga crédito de falta (nunca o manual) ----------
CREATE OR REPLACE FUNCTION public.registrar_presenca(p_aluno_id uuid, p_data date, p_hora time without time zone, p_status text, p_is_reposicao boolean DEFAULT false)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_personal_id uuid;
  v_is_owner boolean := false;
  v_is_student boolean := false;
  v_agora timestamp := (now() AT TIME ZONE 'America/Sao_Paulo');
  v_today date := (now() AT TIME ZONE 'America/Sao_Paulo')::date;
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
    IF p_status = 'j' AND (p_data + p_hora) <= v_agora THEN
      RAISE EXCEPTION 'Este horário já passou.';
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
$$;

-- ---------- agendar_reposicao: crédito manual vale até a validade escolhida pelo Personal ----------
CREATE OR REPLACE FUNCTION public.agendar_reposicao(p_reposicao_id uuid, p_data date, p_hora time without time zone)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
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
  v_liberada boolean;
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
    -- crédito de falta: a falta precisa continuar avisada
    IF v_rep.origem = 'falta' AND v_rep.falta_data IS NOT NULL AND v_rep.falta_hora IS NOT NULL AND NOT EXISTS (
         SELECT 1 FROM public.presencas pr WHERE pr.aluno_id = v_rep.aluno_id AND pr.data = v_rep.falta_data
           AND date_trunc('minute', pr.hora) = date_trunc('minute', v_rep.falta_hora) AND pr.status = 'j' AND NOT pr.is_reposicao) THEN
      RAISE EXCEPTION 'Esta falta não está mais avisada.';
    END IF;
    -- horário liberado pelo Personal nesse dia da semana, ou vaga de uma falta avisada nesse dia
    BEGIN
      SELECT valor::jsonb INTO v_slots FROM public.app_config WHERE personal_id = v_rep.personal_id AND chave = 'rep_slots_dow';
    EXCEPTION WHEN OTHERS THEN v_slots := NULL; END;
    v_liberada := EXISTS (SELECT 1 FROM public.presencas pr WHERE pr.personal_id = v_rep.personal_id AND pr.data = p_data
                            AND to_char(pr.hora, 'HH24:MI') = v_hm AND pr.status = 'j');
    IF NOT v_liberada AND NOT (v_slots IS NOT NULL AND jsonb_typeof(v_slots -> v_dow::text) = 'array'
                               AND EXISTS (SELECT 1 FROM jsonb_array_elements_text(v_slots -> v_dow::text) s WHERE left(s, 5) = v_hm)) THEN
      RAISE EXCEPTION 'Este horário não está disponível para reposição.';
    END IF;
    -- e livre: sem aula fixa (que não tenha sido liberada) e sem outra reposição no mesmo horário
    IF NOT v_liberada AND EXISTS (SELECT 1 FROM public.aulas au JOIN public.alunos al ON al.id = au.aluno_id
                                  WHERE au.personal_id = v_rep.personal_id AND au.dow = v_dow AND to_char(au.hora, 'HH24:MI') = v_hm
                                    AND COALESCE(al.tipo, 'presencial') <> 'online') THEN
      RAISE EXCEPTION 'Este horário já está ocupado.';
    END IF;
    IF EXISTS (SELECT 1 FROM public.reposicoes r WHERE r.personal_id = v_rep.personal_id AND r.id <> p_reposicao_id
                 AND r.data = p_data AND to_char(r.hora, 'HH24:MI') = v_hm) THEN
      RAISE EXCEPTION 'Este horário já está ocupado.';
    END IF;
  END IF;
  UPDATE public.reposicoes SET data = p_data, hora = p_hora WHERE id = p_reposicao_id;
END;
$$;
