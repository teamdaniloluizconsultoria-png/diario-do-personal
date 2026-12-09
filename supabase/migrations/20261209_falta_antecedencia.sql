-- Antecedência mínima do aviso de falta (2026-12-09, pedido do Danilo)
-- Cada Personal escolhe em app_config 'falta_antecedencia_horas' (0 = sem prazo, padrão; 1, 2, 3, 6, 12 ou 24).
-- O aluno que avisa com menos antecedência continua podendo avisar (o Personal fica sabendo e o horário
-- fica livre), mas o aviso NÃO gera crédito de reposição: presencas.sem_credito = true.

ALTER TABLE public.presencas ADD COLUMN IF NOT EXISTS sem_credito boolean NOT NULL DEFAULT false;

CREATE OR REPLACE FUNCTION public._falta_antecedencia(p_personal uuid)
RETURNS integer
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path TO 'public'
AS $$
  SELECT COALESCE((
    SELECT CASE WHEN btrim(valor) IN ('0','1','2','3','6','12','24') THEN btrim(valor)::int ELSE 0 END
    FROM public.app_config
    WHERE personal_id = p_personal AND chave = 'falta_antecedencia_horas'
    LIMIT 1), 0);
$$;
REVOKE EXECUTE ON FUNCTION public._falta_antecedencia(uuid) FROM PUBLIC, anon, authenticated;

-- o aluno lê também o prazo do seu Personal (para mostrar nas regras e avisar antes de confirmar)
DROP POLICY IF EXISTS app_config_select_tenant ON public.app_config;
CREATE POLICY app_config_select_tenant ON public.app_config FOR SELECT TO authenticated
USING (
  personal_id = (SELECT auth.uid())
  OR (chave = ANY (ARRAY['rep_slots_dow','vagas_horario','lembretes_alunos','falta_antecedencia_horas'])
      AND EXISTS (SELECT 1 FROM public.vinculos v
                  WHERE v.user_id = (SELECT auth.uid()) AND v.personal_id = app_config.personal_id))
);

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
