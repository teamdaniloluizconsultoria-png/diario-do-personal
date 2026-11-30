-- Bloqueio do Personal também no banco (2026-11-30)
-- Mesma regra de pilotInfo() no app:
--   super admin -> liberado · ativo = false -> bloqueado · assinatura_ate >= hoje -> liberado
--   piloto_ate >= hoje -> liberado · sem nenhuma data -> liberado (legado) · senão -> bloqueado
-- Personal bloqueado: continua LENDO os próprios dados (nada é apagado), mas não grava.
-- Alunos do Personal bloqueado continuam usando o app normalmente (as RPCs só barram o dono).

-- 1) Regra de acesso
CREATE OR REPLACE FUNCTION public.personal_em_dia()
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT COALESCE((
    SELECT p.is_super_admin OR (
      p.ativo AND (
        (p.assinatura_ate IS NOT NULL AND p.assinatura_ate >= t.hoje) OR
        (p.piloto_ate IS NOT NULL AND p.piloto_ate >= t.hoje) OR
        (p.piloto_ate IS NULL AND p.assinatura_ate IS NULL)
      )
    )
    FROM public.personais p, (SELECT (now() AT TIME ZONE 'America/Sao_Paulo')::date AS hoje) t
    WHERE p.user_id = auth.uid()
  ), false);
$$;
REVOKE EXECUTE ON FUNCTION public.personal_em_dia() FROM PUBLIC, anon;
GRANT  EXECUTE ON FUNCTION public.personal_em_dia() TO authenticated;

-- 2) Políticas de escrita exigem Personal em dia.
--    "(SELECT public.personal_em_dia())" é avaliado uma vez por consulta (initplan), não por linha.

-- alunos
DROP POLICY IF EXISTS "alunos_insert_personal" ON public.alunos;
DROP POLICY IF EXISTS "alunos_update_personal" ON public.alunos;
DROP POLICY IF EXISTS "alunos_delete_personal" ON public.alunos;
CREATE POLICY "alunos_insert_personal" ON public.alunos FOR INSERT TO authenticated
  WITH CHECK (personal_id = auth.uid() AND public.is_personal() AND (SELECT public.personal_em_dia()));
CREATE POLICY "alunos_update_personal" ON public.alunos FOR UPDATE TO authenticated
  USING (personal_id = auth.uid() AND (SELECT public.personal_em_dia()))
  WITH CHECK (personal_id = auth.uid() AND (SELECT public.personal_em_dia()));
CREATE POLICY "alunos_delete_personal" ON public.alunos FOR DELETE TO authenticated
  USING (personal_id = auth.uid() AND (SELECT public.personal_em_dia()));

-- tabelas com política FOR ALL de escrita + política de SELECT separada
DO $$
DECLARE t text;
BEGIN
  FOREACH t IN ARRAY ARRAY['aulas','reposicoes','presencas','pagamentos','app_config'] LOOP
    EXECUTE format('DROP POLICY IF EXISTS %I ON public.%I', t || '_write_personal', t);
    EXECUTE format('CREATE POLICY %I ON public.%I FOR ALL TO authenticated USING (personal_id = auth.uid() AND (SELECT public.personal_em_dia())) WITH CHECK (personal_id = auth.uid() AND (SELECT public.personal_em_dia()))', t || '_write_personal', t);
  END LOOP;
END $$;

-- contatos e codigos_acesso: tinham uma única política FOR ALL (inclusive leitura).
-- Separa leitura (sempre permitida ao dono) de escrita (só em dia).
DROP POLICY IF EXISTS "contatos_personal_only" ON public.contatos;
CREATE POLICY "contatos_select_personal" ON public.contatos FOR SELECT TO authenticated
  USING (personal_id = auth.uid());
CREATE POLICY "contatos_write_personal" ON public.contatos FOR ALL TO authenticated
  USING (personal_id = auth.uid() AND (SELECT public.personal_em_dia()))
  WITH CHECK (personal_id = auth.uid() AND (SELECT public.personal_em_dia()));

DROP POLICY IF EXISTS "codigos_personal_only" ON public.codigos_acesso;
CREATE POLICY "codigos_select_personal" ON public.codigos_acesso FOR SELECT TO authenticated
  USING (personal_id = auth.uid());
CREATE POLICY "codigos_write_personal" ON public.codigos_acesso FOR ALL TO authenticated
  USING (personal_id = auth.uid() AND (SELECT public.personal_em_dia()))
  WITH CHECK (personal_id = auth.uid() AND (SELECT public.personal_em_dia()));

-- vinculos: Personal desvincular aluno
DROP POLICY IF EXISTS "vinculos_delete_personal" ON public.vinculos;
CREATE POLICY "vinculos_delete_personal" ON public.vinculos FOR DELETE TO authenticated
  USING (personal_id = auth.uid() AND (SELECT public.personal_em_dia()));

-- 3) RPCs SECURITY DEFINER (ignoram RLS): barram o DONO bloqueado; aluno segue livre.
CREATE OR REPLACE FUNCTION public.registrar_presenca(p_aluno_id uuid, p_data date, p_hora time, p_status text, p_is_reposicao boolean DEFAULT false)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_personal_id uuid;
  v_is_owner boolean := false;
  v_is_student boolean := false;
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

CREATE OR REPLACE FUNCTION public.agendar_reposicao(p_reposicao_id uuid, p_data date, p_hora time)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_rep record;
  v_is_owner boolean;
  v_is_student boolean;
  v_today date := (now() AT TIME ZONE 'America/Sao_Paulo')::date;
  v_prazo date;
  v_slot_ts timestamptz;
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
  END IF;
  UPDATE public.reposicoes SET data = p_data, hora = p_hora WHERE id = p_reposicao_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.desmarcar_reposicao(p_reposicao_id uuid)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_rep record;
  v_is_owner boolean;
  v_is_student boolean;
  v_today date := (now() AT TIME ZONE 'America/Sao_Paulo')::date;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Usuário não autenticado.'; END IF;
  SELECT * INTO v_rep FROM public.reposicoes WHERE id = p_reposicao_id;
  IF NOT FOUND THEN RAISE EXCEPTION 'Reposição não encontrada.'; END IF;
  v_is_owner := (v_rep.personal_id = v_uid);
  v_is_student := EXISTS (SELECT 1 FROM public.vinculos WHERE user_id = v_uid AND aluno_id = v_rep.aluno_id);
  IF NOT v_is_owner AND NOT v_is_student THEN RAISE EXCEPTION 'Sem permissão para desmarcar esta reposição.'; END IF;
  IF v_is_owner AND NOT public.personal_em_dia() THEN
    RAISE EXCEPTION 'Seu acesso ao Diário do Personal está bloqueado. Assine para voltar a usar.';
  END IF;
  IF NOT v_is_owner AND v_rep.data IS NOT NULL AND v_rep.data < v_today THEN RAISE EXCEPTION 'Não é possível desmarcar reposição de data passada.'; END IF;
  IF v_rep.data IS NOT NULL AND v_rep.hora IS NOT NULL THEN
    DELETE FROM public.presencas WHERE aluno_id = v_rep.aluno_id AND data = v_rep.data AND hora = v_rep.hora AND is_reposicao = true;
  END IF;
  UPDATE public.reposicoes SET data = NULL, hora = NULL WHERE id = p_reposicao_id;
END;
$$;
