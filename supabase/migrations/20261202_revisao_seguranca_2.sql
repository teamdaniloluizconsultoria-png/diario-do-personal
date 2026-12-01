-- Revisão de segurança 2 (2026-12-02)
-- 1) Privilégios de tabela: anon não precisa de nenhuma tabela; authenticated não precisa de
--    TRUNCATE/TRIGGER/REFERENCES (TRUNCATE nem passa pela RLS). Tabelas só do servidor ficam sem acesso.
-- 2) registrar_presenca: o aluno só avisa falta numa aula FIXA dele (dia da semana + horário),
--    de hoje (horário ainda por vir) até 60 dias. Antes dava para criar créditos de reposição
--    em qualquer data/hora chamando a API direto.
-- 3) agendar_reposicao: o aluno só agenda reposição de falta ainda avisada, em horário liberado
--    pelo Personal (ou vaga de falta avisada) e livre — o mesmo que o app já mostra.
-- 4) notificar_personal: texto limitado a 200 caracteres e no máximo 30 avisos a cada 15 min por usuário.

-- ---------- 1) privilégios ----------
REVOKE ALL ON ALL TABLES IN SCHEMA public FROM anon;
REVOKE TRUNCATE, TRIGGER, REFERENCES ON ALL TABLES IN SCHEMA public FROM authenticated;
REVOKE ALL ON public.assinaturas_pendentes, public.kiwify_eventos, public.tentativas_codigo FROM authenticated;
REVOKE INSERT, UPDATE, DELETE ON public.personais FROM authenticated;       -- perfil só muda pelas RPCs
REVOKE INSERT, UPDATE, DELETE ON public.push_inscricoes FROM authenticated; -- só por registrar_push/remover_push
-- tabelas criadas no futuro: nada para anon, nada de TRUNCATE/TRIGGER/REFERENCES para authenticated
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public REVOKE ALL ON TABLES FROM anon;
ALTER DEFAULT PRIVILEGES FOR ROLE postgres IN SCHEMA public REVOKE TRUNCATE, TRIGGER, REFERENCES ON TABLES FROM authenticated;

-- ---------- 2) registrar_presenca ----------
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
      WHERE aluno_id = p_aluno_id AND falta_data = p_data
        AND (falta_hora IS NULL OR date_trunc('minute', falta_hora) = date_trunc('minute', p_hora)) AND data IS NULL;
    END IF;
  END IF;
END;
$$;
REVOKE EXECUTE ON FUNCTION public.registrar_presenca(uuid, date, time, text, boolean) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.registrar_presenca(uuid, date, time, text, boolean) TO authenticated;

-- ---------- 3) agendar_reposicao ----------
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
    v_prazo := (COALESCE(v_rep.falta_data, v_today) + 15);
    IF p_data < v_today THEN RAISE EXCEPTION 'Não é possível agendar em data passada.'; END IF;
    IF v_today > v_prazo THEN RAISE EXCEPTION 'Este crédito expirou após o prazo de 15 dias.'; END IF;
    IF p_data > v_prazo THEN RAISE EXCEPTION 'A reposição deve ser agendada em até 15 dias a partir da falta.'; END IF;
    v_slot_ts := ((p_data::text || ' ' || p_hora::text)::timestamp AT TIME ZONE 'America/Sao_Paulo');
    IF v_slot_ts < (now() + interval '12 hours') THEN RAISE EXCEPTION 'O agendamento exige no mínimo 12 horas de antecedência.'; END IF;
    -- o crédito precisa vir de uma falta ainda avisada
    IF v_rep.falta_data IS NOT NULL AND v_rep.falta_hora IS NOT NULL AND NOT EXISTS (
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
REVOKE EXECUTE ON FUNCTION public.agendar_reposicao(uuid, date, time) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.agendar_reposicao(uuid, date, time) TO authenticated;

-- ---------- 4) notificar_personal ----------
CREATE OR REPLACE FUNCTION public.notificar_personal(p_aluno_id uuid, p_texto text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_uid uuid := auth.uid(); v_nome text; v_personal_id uuid; v_raw text; v_arr jsonb := '[]'::jsonb; v_ev jsonb; v_hm text;
  v_texto text := left(regexp_replace(COALESCE(p_texto, ''), '[[:cntrl:]]', ' ', 'g'), 200);
  v_chave text := 'notif:' || COALESCE(auth.uid()::text, '');
BEGIN
  IF v_uid IS NULL THEN RETURN; END IF;
  SELECT a.nome, a.personal_id INTO v_nome, v_personal_id FROM public.alunos a
  WHERE a.id = p_aluno_id AND (a.personal_id = v_uid OR EXISTS (SELECT 1 FROM public.vinculos v WHERE v.user_id = v_uid AND v.aluno_id = a.id));
  IF v_personal_id IS NULL THEN RETURN; END IF;
  -- limite anti-spam: 30 avisos a cada 15 minutos por usuário (usa a mesma tabela de tentativas)
  IF public._codigo_bloqueado(v_chave, 30) THEN RETURN; END IF;
  PERFORM public._registrar_tentativa(ARRAY[v_chave]);
  SELECT valor INTO v_raw FROM public.app_config WHERE personal_id = v_personal_id AND chave = 'aluno_feed';
  IF v_raw IS NOT NULL AND v_raw <> '' THEN
    BEGIN v_arr := v_raw::jsonb; IF jsonb_typeof(v_arr) <> 'array' THEN v_arr := '[]'::jsonb; END IF;
    EXCEPTION WHEN OTHERS THEN v_arr := '[]'::jsonb; END;
  END IF;
  v_hm := to_char(now() AT TIME ZONE 'America/Sao_Paulo', 'DD/MM HH24:MI');
  v_ev := jsonb_build_object('id', 'n_' || floor(extract(epoch from now()) * 1000)::text || '_' || substr(md5(random()::text), 1, 4), 'aluno', v_nome, 'msg', v_texto, 'hora', v_hm, 'read', false);
  v_arr := jsonb_build_array(v_ev) || v_arr;
  SELECT COALESCE(jsonb_agg(elem), '[]'::jsonb) INTO v_arr FROM (SELECT elem FROM jsonb_array_elements(v_arr) WITH ORDINALITY AS t(elem, ord) WHERE ord <= 40) sub;
  INSERT INTO public.app_config (personal_id, chave, valor) VALUES (v_personal_id, 'aluno_feed', v_arr::text)
  ON CONFLICT (personal_id, chave) DO UPDATE SET valor = EXCLUDED.valor;
  IF v_uid <> v_personal_id THEN
    PERFORM public._disparar_push(v_personal_id, COALESCE(v_nome, 'Aluno'), left(v_texto, 180), 'aluno-' || p_aluno_id::text);
  END IF;
END;
$$;
REVOKE EXECUTE ON FUNCTION public.notificar_personal(uuid, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.notificar_personal(uuid, text) TO authenticated;
