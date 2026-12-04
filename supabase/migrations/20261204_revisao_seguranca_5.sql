-- Revisão de segurança 5 (2026-12-04)
--
-- 1) Avisos no celular (push):
--    - registrar_push só aceita endereços dos serviços de push dos navegadores (Apple, Google/Chrome,
--      Mozilla/Firefox, Microsoft/Edge), com tamanhos válidos, e guarda no máximo 10 aparelhos por conta.
--      Antes aceitava qualquer https://, e o servidor (push-personal) mandaria requisições para qualquer site.
--    - testar_push: no máximo 5 testes a cada 15 minutos por conta.
-- 2) Regras do aluno (pela API, fora do app, dava para ganhar aula sem pagar):
--    - registrar_presenca: o aluno só desfaz um aviso de falta ('j') cujo horário ainda não passou, nunca
--      apaga o "Presente"/"Faltou" marcado pelo Personal, e não desfaz o aviso se já agendou a reposição
--      daquela falta (antes ficava com a reposição E com a aula original).
--    - agendar_reposicao: o aluno não remarca uma reposição que já aconteceu.
--    - desmarcar_reposicao: o aluno não desmarca uma reposição depois do horário dela (antes só barrava
--      datas passadas; no mesmo dia, depois da aula, dava para desmarcar e ganhar o crédito de volta).
-- 3) Perfil do Personal: limites de tamanho (nome 80, WhatsApp 15 dígitos, Chave Pix 140).

-- 1) push --------------------------------------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.registrar_push(p_endpoint text, p_p256dh text, p_auth text, p_user_agent text DEFAULT NULL::text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE v_uid uuid := auth.uid();
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Usuário não autenticado.'; END IF;
  -- só os serviços de push dos navegadores (Safari/iPhone, Chrome/Android, Firefox, Edge)
  IF coalesce(p_endpoint, '') !~ '^https://(web\.push\.apple\.com|[a-z0-9-]+\.push\.apple\.com|fcm\.googleapis\.com|android\.googleapis\.com|updates\.push\.services\.mozilla\.com|[a-z0-9-]+\.notify\.windows\.com)/'
     OR length(p_endpoint) > 1000
     OR coalesce(p_p256dh, '') !~ '^[A-Za-z0-9_=+/-]{20,200}$'
     OR coalesce(p_auth, '') !~ '^[A-Za-z0-9_=+/-]{8,100}$' THEN
    RAISE EXCEPTION 'Inscrição inválida.';
  END IF;
  INSERT INTO public.push_inscricoes (endpoint, user_id, p256dh, auth, user_agent)
  VALUES (p_endpoint, v_uid, p_p256dh, p_auth, left(p_user_agent, 300))
  ON CONFLICT (endpoint) DO UPDATE SET user_id = v_uid, p256dh = EXCLUDED.p256dh, auth = EXCLUDED.auth,
    user_agent = EXCLUDED.user_agent, criado_em = now();
  -- no máximo 10 aparelhos por conta: apaga os mais antigos
  DELETE FROM public.push_inscricoes
  WHERE user_id = v_uid AND endpoint IN (
    SELECT endpoint FROM public.push_inscricoes WHERE user_id = v_uid
    ORDER BY criado_em DESC OFFSET 10
  );
END;
$function$;

CREATE OR REPLACE FUNCTION public.testar_push()
 RETURNS integer
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE v_uid uuid := auth.uid(); n int; v_chave text;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Usuário não autenticado.'; END IF;
  v_chave := 'pushteste:' || v_uid::text;
  IF public._codigo_bloqueado(v_chave, 5) THEN
    RAISE EXCEPTION 'Você já enviou vários testes seguidos. Aguarde 15 minutos e tente de novo.';
  END IF;
  PERFORM public._registrar_tentativa(ARRAY[v_chave]);
  SELECT count(*) INTO n FROM public.push_inscricoes WHERE user_id = v_uid;
  PERFORM public._disparar_push(v_uid, 'Diário do Personal', 'Tudo certo! Você vai receber aqui os avisos de falta e reposição dos seus alunos. 💪', 'teste');
  RETURN n;
END;
$function$;

-- 2) regras do aluno ---------------------------------------------------------------------------------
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
    BEGIN
      SELECT valor::jsonb INTO v_slots FROM public.app_config WHERE personal_id = v_rep.personal_id AND chave = 'rep_slots_dow';
    EXCEPTION WHEN OTHERS THEN v_slots := NULL; END;
    v_liberada := EXISTS (SELECT 1 FROM public.presencas pr WHERE pr.personal_id = v_rep.personal_id AND pr.data = p_data
                            AND to_char(pr.hora, 'HH24:MI') = v_hm AND pr.status = 'j');
    IF NOT v_liberada AND NOT (v_slots IS NOT NULL AND jsonb_typeof(v_slots -> v_dow::text) = 'array'
                               AND EXISTS (SELECT 1 FROM jsonb_array_elements_text(v_slots -> v_dow::text) s WHERE left(s, 5) = v_hm)) THEN
      RAISE EXCEPTION 'Este horário não está disponível para reposição.';
    END IF;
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
$function$;

CREATE OR REPLACE FUNCTION public.desmarcar_reposicao(p_reposicao_id uuid)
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
  v_agora timestamp := (now() AT TIME ZONE 'America/Sao_Paulo');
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
  -- o aluno só desmarca antes do horário da reposição
  IF NOT v_is_owner AND v_rep.data IS NOT NULL
     AND (v_rep.data + COALESCE(v_rep.hora, '23:59'::time)) <= v_agora THEN
    RAISE EXCEPTION 'Não é possível desmarcar uma reposição que já passou.';
  END IF;
  IF v_rep.data IS NOT NULL AND v_rep.hora IS NOT NULL THEN
    DELETE FROM public.presencas WHERE aluno_id = v_rep.aluno_id AND data = v_rep.data AND hora = v_rep.hora AND is_reposicao = true;
  END IF;
  UPDATE public.reposicoes SET data = NULL, hora = NULL WHERE id = p_reposicao_id;
END;
$function$;

-- 3) limites de tamanho no perfil do Personal --------------------------------------------------------
CREATE OR REPLACE FUNCTION public.atualizar_perfil_personal(p_nome_profissional text, p_whatsapp text, p_pix_key text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE
  v_uid uuid := auth.uid();
BEGIN
  IF v_uid IS NULL THEN
    RAISE EXCEPTION 'Usuário não autenticado.';
  END IF;

  UPDATE public.personais
  SET nome_profissional = COALESCE(NULLIF(left(trim(p_nome_profissional), 80), ''), nome_profissional),
      whatsapp = left(regexp_replace(COALESCE(p_whatsapp, ''), '\D', '', 'g'), 15),
      pix_key = left(COALESCE(trim(p_pix_key), ''), 140)
  WHERE user_id = v_uid;

  IF NOT FOUND THEN
    RAISE EXCEPTION 'Perfil de Personal não encontrado.';
  END IF;
END;
$function$;

CREATE OR REPLACE FUNCTION public.criar_perfil_personal(p_nome_profissional text, p_whatsapp text, p_pix_key text)
 RETURNS void
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
DECLARE v_uid uuid := auth.uid();
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Usuário não autenticado.'; END IF;
  IF EXISTS (SELECT 1 FROM public.vinculos WHERE user_id = v_uid) THEN RAISE EXCEPTION 'Esta conta já está vinculada como aluno.'; END IF;
  INSERT INTO public.personais (user_id, nome_profissional, whatsapp, pix_key, piloto_ate, ativo, is_super_admin)
  VALUES (
    v_uid,
    COALESCE(NULLIF(left(trim(p_nome_profissional), 80), ''), 'Personal Trainer'),
    left(regexp_replace(COALESCE(p_whatsapp, ''), '\D', '', 'g'), 15),
    left(COALESCE(trim(p_pix_key), ''), 140),
    ((now() AT TIME ZONE 'America/Sao_Paulo')::date + 7),
    true,
    false
  )
  ON CONFLICT (user_id) DO NOTHING;
END;
$function$;

CREATE OR REPLACE FUNCTION public.handle_new_personal_user()
 RETURNS trigger
 LANGUAGE plpgsql
 SECURITY DEFINER
 SET search_path TO 'public'
AS $function$
BEGIN
  IF COALESCE(NEW.raw_user_meta_data->>'role', '') = 'personal' THEN
    INSERT INTO public.personais (user_id, nome_profissional, whatsapp, pix_key, piloto_ate, ativo, is_super_admin)
    VALUES (
      NEW.id,
      COALESCE(NULLIF(left(trim(NEW.raw_user_meta_data->>'nome_profissional'), 80), ''), 'Personal Trainer'),
      left(regexp_replace(COALESCE(NEW.raw_user_meta_data->>'whatsapp', ''), '\D', '', 'g'), 15),
      left(COALESCE(trim(NEW.raw_user_meta_data->>'pix_key'), ''), 140),
      ((now() AT TIME ZONE 'America/Sao_Paulo')::date + 7),
      true,
      false
    )
    ON CONFLICT (user_id) DO NOTHING;
  END IF;
  RETURN NEW;
END;
$function$;

-- privilégios: iguais aos de antes (CREATE OR REPLACE mantém), conferidos explicitamente
REVOKE EXECUTE ON FUNCTION public.registrar_push(text, text, text, text) FROM PUBLIC, anon;
REVOKE EXECUTE ON FUNCTION public.testar_push() FROM PUBLIC, anon;
REVOKE EXECUTE ON FUNCTION public.registrar_presenca(uuid, date, time without time zone, text, boolean) FROM PUBLIC, anon;
REVOKE EXECUTE ON FUNCTION public.agendar_reposicao(uuid, date, time without time zone) FROM PUBLIC, anon;
REVOKE EXECUTE ON FUNCTION public.desmarcar_reposicao(uuid) FROM PUBLIC, anon;
REVOKE EXECUTE ON FUNCTION public.atualizar_perfil_personal(text, text, text) FROM PUBLIC, anon;
REVOKE EXECUTE ON FUNCTION public.criar_perfil_personal(text, text, text) FROM PUBLIC, anon;
REVOKE EXECUTE ON FUNCTION public.handle_new_personal_user() FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.registrar_push(text, text, text, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.testar_push() TO authenticated;
GRANT EXECUTE ON FUNCTION public.registrar_presenca(uuid, date, time without time zone, text, boolean) TO authenticated;
GRANT EXECUTE ON FUNCTION public.agendar_reposicao(uuid, date, time without time zone) TO authenticated;
GRANT EXECUTE ON FUNCTION public.desmarcar_reposicao(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.atualizar_perfil_personal(text, text, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.criar_perfil_personal(text, text, text) TO authenticated;
