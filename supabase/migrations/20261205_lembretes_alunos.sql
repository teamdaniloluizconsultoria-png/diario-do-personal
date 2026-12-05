-- Lembretes automáticos no celular do aluno — 2026-12-05
-- Todo dia às 20:00 (São Paulo), para cada aluno que ativou os avisos no celular (☰ Menu do aluno):
--   1) aula de amanhã (treino fixo que vai acontecer e/ou reposição marcada);
--   2) reposição vencendo em 3 dias (crédito ainda não agendado);
--   3) mensalidade vencendo amanhã (sem a chave Pix na notificação: ela aparece ao abrir o app).
-- Só para Personal com acesso em dia (teste grátis ou assinatura): Personal que parou de usar não deixa
-- o aluno recebendo lembrete de uma agenda velha. Aluno pausado não recebe. O Personal pode desligar
-- cada tipo no app (app_config.lembretes_alunos = {"aula":true,"credito":true,"mensalidade":true}).

-- 1) Regra de acesso do Personal num lugar só (a mesma de pilotInfo() no app)
CREATE OR REPLACE FUNCTION public._personal_ativo(p_personal_id uuid)
RETURNS boolean LANGUAGE sql STABLE SET search_path = public AS $$
  SELECT COALESCE((
    SELECT p.is_super_admin OR (
      p.ativo AND (
        (p.assinatura_ate IS NOT NULL AND p.assinatura_ate >= t.hoje) OR
        (p.piloto_ate IS NOT NULL AND p.piloto_ate >= t.hoje) OR
        (p.piloto_ate IS NULL AND p.assinatura_ate IS NULL)
      )
    )
    FROM public.personais p, (SELECT (now() AT TIME ZONE 'America/Sao_Paulo')::date AS hoje) t
    WHERE p.user_id = p_personal_id
  ), false);
$$;
REVOKE EXECUTE ON FUNCTION public._personal_ativo(uuid) FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.personal_em_dia()
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT public._personal_ativo(auth.uid());
$$;
REVOKE EXECUTE ON FUNCTION public.personal_em_dia() FROM PUBLIC, anon;
GRANT  EXECUTE ON FUNCTION public.personal_em_dia() TO authenticated;

-- 2) Push com link para uma aba do app (ex.: /login/?aba=rep). A Edge Function push-personal só aceita
--    /login/ com ?aba= de letras; qualquer outra coisa vira /login/.
DROP FUNCTION IF EXISTS public._disparar_push(uuid, text, text, text);
CREATE FUNCTION public._disparar_push(p_user_id uuid, p_titulo text, p_corpo text, p_tag text DEFAULT NULL, p_url text DEFAULT NULL)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_key text;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.push_inscricoes WHERE user_id = p_user_id) THEN RETURN; END IF;
  SELECT decrypted_secret INTO v_key FROM vault.decrypted_secrets WHERE name = 'webhook_key' LIMIT 1;
  IF v_key IS NULL THEN RETURN; END IF;
  PERFORM net.http_post(
    url := 'https://jiudjwiicarrzrcpdknt.supabase.co/functions/v1/push-personal',
    body := jsonb_build_object('user_id', p_user_id, 'title', p_titulo, 'body', p_corpo, 'tag', p_tag, 'url', p_url),
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-webhook-key', v_key)
  );
EXCEPTION WHEN OTHERS THEN
  RETURN; -- push nunca pode impedir a ação de quem chamou
END;
$$;
REVOKE EXECUTE ON FUNCTION public._disparar_push(uuid, text, text, text, text) FROM PUBLIC, anon, authenticated;

-- 3) Teste de notificação com o texto certo para Personal e para aluno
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
  IF EXISTS (SELECT 1 FROM public.personais WHERE user_id = v_uid) THEN
    PERFORM public._disparar_push(v_uid, 'Diário do Personal', 'Tudo certo! Você vai receber aqui os avisos de falta e reposição dos seus alunos. 💪', 'teste');
  ELSE
    PERFORM public._disparar_push(v_uid, 'Diário do Personal', 'Tudo certo! Você vai receber aqui os lembretes das suas aulas, reposições e mensalidade. 💪', 'teste');
  END IF;
  RETURN n;
END;
$function$;
REVOKE EXECUTE ON FUNCTION public.testar_push() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.testar_push() TO authenticated;

-- 4) "07:00" · "07:00 e 18:00" · "07:00, 12:00 e 18:00"
CREATE OR REPLACE FUNCTION public._juntar_lista(p text[])
RETURNS text LANGUAGE sql IMMUTABLE SET search_path = public AS $$
  SELECT CASE
    WHEN p IS NULL OR array_length(p, 1) IS NULL THEN ''
    WHEN array_length(p, 1) = 1 THEN p[1]
    ELSE array_to_string(p[1:array_length(p, 1) - 1], ', ') || ' e ' || p[array_length(p, 1)]
  END;
$$;
REVOKE EXECUTE ON FUNCTION public._juntar_lista(text[]) FROM PUBLIC, anon, authenticated;

-- 5) Monta os lembretes do dia (não envia nada; usada pelo envio e pelos testes)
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
          titulo := 'Amanhã: treino às ' || public._juntar_lista(v_fixas) || ' e reposição às ' || public._juntar_lista(v_reps);
          corpo := 'Amanhã (' || v_quando || ')' || v_com || ': treino às ' || public._juntar_lista(v_fixas)
                   || ' e reposição às ' || public._juntar_lista(v_reps)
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

-- 6) Envio do dia (pg_cron). Não repete no mesmo dia (app_config.lembretes_alunos_data por Personal).
--    p_data: só para teste/reprocessamento (= hoje em São Paulo quando vazio).
CREATE OR REPLACE FUNCTION public.lembretes_alunos_do_dia(p_data date DEFAULT NULL)
RETURNS integer LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_hoje date := COALESCE(p_data, (now() AT TIME ZONE 'America/Sao_Paulo')::date);
  x record;
  v_n int := 0;
  v_feitos uuid[] := '{}';
BEGIN
  FOR x IN
    SELECT l.destino, l.do_personal, l.lembrete, l.titulo, l.corpo, l.link
    FROM public._lembretes_alunos(v_hoje) l
    WHERE NOT EXISTS (SELECT 1 FROM public.app_config c
                      WHERE c.personal_id = l.do_personal AND c.chave = 'lembretes_alunos_data' AND c.valor = v_hoje::text)
  LOOP
    PERFORM public._disparar_push(x.destino, x.titulo, x.corpo, 'lembrete-' || x.lembrete, x.link);
    v_n := v_n + 1;
    IF NOT (x.do_personal = ANY (v_feitos)) THEN v_feitos := v_feitos || x.do_personal; END IF;
  END LOOP;
  INSERT INTO public.app_config (personal_id, chave, valor)
  SELECT f, 'lembretes_alunos_data', v_hoje::text FROM unnest(v_feitos) AS f
  ON CONFLICT (personal_id, chave) DO UPDATE SET valor = EXCLUDED.valor;
  RETURN v_n;
END;
$$;
REVOKE EXECUTE ON FUNCTION public.lembretes_alunos_do_dia(date) FROM PUBLIC, anon, authenticated;

-- 7) Para o Personal ver quais alunos ativaram os lembretes no celular (só os dele)
CREATE OR REPLACE FUNCTION public.lembretes_alunos_ativos()
RETURNS TABLE(aluno_id uuid) LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT DISTINCT v.aluno_id FROM public.vinculos v
  WHERE v.personal_id = auth.uid()
    AND EXISTS (SELECT 1 FROM public.push_inscricoes s WHERE s.user_id = v.user_id);
$$;
REVOKE EXECUTE ON FUNCTION public.lembretes_alunos_ativos() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.lembretes_alunos_ativos() TO authenticated;

-- 8) Agenda: todo dia às 23:00 UTC = 20:00 em São Paulo
DO $$ BEGIN
  PERFORM cron.unschedule('lembretes-alunos');
EXCEPTION WHEN OTHERS THEN NULL; END $$;
SELECT cron.schedule('lembretes-alunos', '0 23 * * *', $$SELECT public.lembretes_alunos_do_dia()$$);
