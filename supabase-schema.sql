-- ============================================================================
-- DIÁRIO DO PERSONAL — SCHEMA CONSOLIDADO MULTI-PERSONAL (SUPABASE)
-- Contém estrutura, triggers, RLS, Realtime e todas as RPCs atuais
-- ============================================================================

CREATE EXTENSION IF NOT EXISTS pgcrypto;

-- 1. TABELA DE PERFIS DE PERSONAIS
CREATE TABLE IF NOT EXISTS public.personais (
  user_id uuid PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
  nome_profissional text NOT NULL DEFAULT 'Personal Trainer',
  whatsapp text NOT NULL DEFAULT '',
  pix_key text NOT NULL DEFAULT '',
  piloto_ate date,
  ativo boolean NOT NULL DEFAULT true,
  is_super_admin boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT now()
);

-- 2. GARANTIA DE COLUNAS MULTI-TENANT E ÍNDICES
ALTER TABLE public.alunos         ADD COLUMN IF NOT EXISTS personal_id uuid DEFAULT auth.uid();
ALTER TABLE public.aulas          ADD COLUMN IF NOT EXISTS personal_id uuid DEFAULT auth.uid();
ALTER TABLE public.reposicoes     ADD COLUMN IF NOT EXISTS personal_id uuid DEFAULT auth.uid();
ALTER TABLE public.presencas      ADD COLUMN IF NOT EXISTS personal_id uuid DEFAULT auth.uid();
ALTER TABLE public.pagamentos     ADD COLUMN IF NOT EXISTS personal_id uuid DEFAULT auth.uid();
ALTER TABLE public.vinculos       ADD COLUMN IF NOT EXISTS personal_id uuid DEFAULT auth.uid();
ALTER TABLE public.contatos       ADD COLUMN IF NOT EXISTS personal_id uuid DEFAULT auth.uid();
ALTER TABLE public.codigos_acesso ADD COLUMN IF NOT EXISTS personal_id uuid DEFAULT auth.uid();
ALTER TABLE public.app_config     ADD COLUMN IF NOT EXISTS personal_id uuid DEFAULT auth.uid();

CREATE INDEX IF NOT EXISTS idx_alunos_personal      ON public.alunos(personal_id);
CREATE INDEX IF NOT EXISTS idx_aulas_personal       ON public.aulas(personal_id);
CREATE INDEX IF NOT EXISTS idx_reposicoes_personal  ON public.reposicoes(personal_id);
CREATE INDEX IF NOT EXISTS idx_presencas_personal   ON public.presencas(personal_id);
CREATE INDEX IF NOT EXISTS idx_pagamentos_personal  ON public.pagamentos(personal_id);
CREATE INDEX IF NOT EXISTS idx_vinculos_personal    ON public.vinculos(personal_id);
CREATE INDEX IF NOT EXISTS idx_vinculos_user        ON public.vinculos(user_id);

-- 3. TRIGGERS DE INTEGRIDADE E ONBOARDING
CREATE OR REPLACE FUNCTION public.sync_personal_id_from_aluno()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
  v_pid uuid;
BEGIN
  SELECT personal_id INTO v_pid FROM public.alunos WHERE id = NEW.aluno_id;
  IF v_pid IS NOT NULL THEN
    NEW.personal_id := v_pid;
  ELSIF NEW.personal_id IS NULL THEN
    NEW.personal_id := auth.uid();
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_sync_pid_aulas ON public.aulas;
CREATE TRIGGER trg_sync_pid_aulas BEFORE INSERT ON public.aulas
FOR EACH ROW EXECUTE FUNCTION public.sync_personal_id_from_aluno();

DROP TRIGGER IF EXISTS trg_sync_pid_reposicoes ON public.reposicoes;
CREATE TRIGGER trg_sync_pid_reposicoes BEFORE INSERT ON public.reposicoes
FOR EACH ROW EXECUTE FUNCTION public.sync_personal_id_from_aluno();

DROP TRIGGER IF EXISTS trg_sync_pid_presencas ON public.presencas;
CREATE TRIGGER trg_sync_pid_presencas BEFORE INSERT ON public.presencas
FOR EACH ROW EXECUTE FUNCTION public.sync_personal_id_from_aluno();

DROP TRIGGER IF EXISTS trg_sync_pid_pagamentos ON public.pagamentos;
CREATE TRIGGER trg_sync_pid_pagamentos BEFORE INSERT ON public.pagamentos
FOR EACH ROW EXECUTE FUNCTION public.sync_personal_id_from_aluno();

DROP TRIGGER IF EXISTS trg_sync_pid_vinculos ON public.vinculos;
CREATE TRIGGER trg_sync_pid_vinculos BEFORE INSERT ON public.vinculos
FOR EACH ROW EXECUTE FUNCTION public.sync_personal_id_from_aluno();

DROP TRIGGER IF EXISTS trg_sync_pid_contatos ON public.contatos;
CREATE TRIGGER trg_sync_pid_contatos BEFORE INSERT ON public.contatos
FOR EACH ROW EXECUTE FUNCTION public.sync_personal_id_from_aluno();

DROP TRIGGER IF EXISTS trg_sync_pid_codigos ON public.codigos_acesso;
CREATE TRIGGER trg_sync_pid_codigos BEFORE INSERT ON public.codigos_acesso
FOR EACH ROW EXECUTE FUNCTION public.sync_personal_id_from_aluno();

CREATE OR REPLACE FUNCTION public.handle_new_personal_user()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
BEGIN
  IF COALESCE(NEW.raw_user_meta_data->>'role', '') = 'personal' THEN
    INSERT INTO public.personais (
      user_id, nome_profissional, whatsapp, pix_key, piloto_ate, ativo, is_super_admin
    )
    VALUES (
      NEW.id,
      COALESCE(NULLIF(trim(NEW.raw_user_meta_data->>'nome_profissional'), ''), 'Personal Trainer'),
      regexp_replace(COALESCE(NEW.raw_user_meta_data->>'whatsapp', ''), '\D', '', 'g'),
      COALESCE(trim(NEW.raw_user_meta_data->>'pix_key'), ''),
      ((now() AT TIME ZONE 'America/Sao_Paulo')::date + 7) /* teste grátis de 7 dias (migration teste_gratis_7_dias) */,
      true,
      false
    )
    ON CONFLICT (user_id) DO NOTHING;
  END IF;
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS on_auth_user_created_personal ON auth.users;
CREATE TRIGGER on_auth_user_created_personal
AFTER INSERT ON auth.users
FOR EACH ROW EXECUTE FUNCTION public.handle_new_personal_user();

-- 4. FUNÇÕES AUXILIARES & RLS
CREATE OR REPLACE FUNCTION public.meu_aluno_id()
RETURNS uuid
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT aluno_id FROM public.vinculos WHERE user_id = auth.uid() LIMIT 1;
$$;

CREATE OR REPLACE FUNCTION public.is_personal()
RETURNS boolean
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
  SELECT EXISTS (SELECT 1 FROM public.personais WHERE user_id = auth.uid());
$$;

ALTER TABLE public.personais      ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.alunos         ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.aulas          ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.reposicoes     ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.presencas      ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.pagamentos     ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.vinculos       ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.contatos       ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.codigos_acesso ENABLE ROW LEVEL SECURITY;
ALTER TABLE public.app_config     ENABLE ROW LEVEL SECURITY;

-- 5. REALTIME (REPLICA IDENTITY FULL PARA EVENTOS DELETE COM FILTRO)
ALTER TABLE public.presencas  REPLICA IDENTITY FULL;
ALTER TABLE public.reposicoes REPLICA IDENTITY FULL;
ALTER TABLE public.aulas      REPLICA IDENTITY FULL;
ALTER TABLE public.alunos     REPLICA IDENTITY FULL;
ALTER TABLE public.pagamentos REPLICA IDENTITY FULL;
ALTER TABLE public.app_config REPLICA IDENTITY FULL;

DO $$
DECLARE t text;
BEGIN
  FOREACH t IN ARRAY ARRAY['presencas','reposicoes','aulas','alunos','pagamentos','app_config']
  LOOP
    BEGIN
      EXECUTE format('ALTER PUBLICATION supabase_realtime ADD TABLE public.%I', t);
    EXCEPTION WHEN duplicate_object THEN NULL;
    END;
  END LOOP;
END $$;

-- 6. POLÍTICAS RLS (RESUMO ESTRITO)
DO $$
DECLARE pol record;
BEGIN
  FOR pol IN
    SELECT schemaname, tablename, policyname FROM pg_policies
    WHERE schemaname = 'public'
      AND tablename IN ('personais','alunos','aulas','reposicoes','presencas','pagamentos','vinculos','contatos','codigos_acesso','app_config')
  LOOP
    EXECUTE format('DROP POLICY IF EXISTS %I ON %I.%I', pol.policyname, pol.schemaname, pol.tablename);
  END LOOP;
END $$;

CREATE POLICY "personais_select_self_or_linked" ON public.personais FOR SELECT TO authenticated
USING (user_id = auth.uid() OR EXISTS (SELECT 1 FROM public.vinculos v WHERE v.user_id = auth.uid() AND v.personal_id = personais.user_id));

CREATE POLICY "alunos_select_tenant"   ON public.alunos FOR SELECT TO authenticated USING (personal_id = auth.uid() OR id = public.meu_aluno_id());
CREATE POLICY "alunos_insert_personal" ON public.alunos FOR INSERT TO authenticated WITH CHECK (personal_id = auth.uid() AND public.is_personal());
CREATE POLICY "alunos_update_personal" ON public.alunos FOR UPDATE TO authenticated USING (personal_id = auth.uid()) WITH CHECK (personal_id = auth.uid());
CREATE POLICY "alunos_delete_personal" ON public.alunos FOR DELETE TO authenticated USING (personal_id = auth.uid());

CREATE POLICY "aulas_select_tenant"  ON public.aulas FOR SELECT TO authenticated USING (personal_id = auth.uid() OR aluno_id = public.meu_aluno_id());
CREATE POLICY "aulas_write_personal" ON public.aulas FOR ALL    TO authenticated USING (personal_id = auth.uid()) WITH CHECK (personal_id = auth.uid());

CREATE POLICY "reposicoes_select_tenant"  ON public.reposicoes FOR SELECT TO authenticated USING (personal_id = auth.uid() OR aluno_id = public.meu_aluno_id());
CREATE POLICY "reposicoes_write_personal" ON public.reposicoes FOR ALL    TO authenticated USING (personal_id = auth.uid()) WITH CHECK (personal_id = auth.uid());

CREATE POLICY "presencas_select_tenant"  ON public.presencas FOR SELECT TO authenticated USING (personal_id = auth.uid() OR aluno_id = public.meu_aluno_id());
CREATE POLICY "presencas_write_personal" ON public.presencas FOR ALL    TO authenticated USING (personal_id = auth.uid()) WITH CHECK (personal_id = auth.uid());

CREATE POLICY "pagamentos_select_tenant"  ON public.pagamentos FOR SELECT TO authenticated USING (personal_id = auth.uid() OR aluno_id = public.meu_aluno_id());
CREATE POLICY "pagamentos_write_personal" ON public.pagamentos FOR ALL    TO authenticated USING (personal_id = auth.uid()) WITH CHECK (personal_id = auth.uid());

CREATE POLICY "vinculos_select_tenant"   ON public.vinculos FOR SELECT TO authenticated USING (personal_id = auth.uid() OR user_id = auth.uid());
CREATE POLICY "vinculos_delete_personal" ON public.vinculos FOR DELETE TO authenticated USING (personal_id = auth.uid());

CREATE POLICY "contatos_personal_only" ON public.contatos       FOR ALL TO authenticated USING (personal_id = auth.uid()) WITH CHECK (personal_id = auth.uid());
CREATE POLICY "codigos_personal_only"  ON public.codigos_acesso FOR ALL TO authenticated USING (personal_id = auth.uid()) WITH CHECK (personal_id = auth.uid());

CREATE POLICY "app_config_select_tenant" ON public.app_config FOR SELECT TO authenticated
USING (personal_id = auth.uid() OR (chave = 'rep_slots_dow' AND EXISTS (SELECT 1 FROM public.vinculos v WHERE v.user_id = auth.uid() AND v.personal_id = app_config.personal_id)));
CREATE POLICY "app_config_write_personal" ON public.app_config FOR ALL TO authenticated USING (personal_id = auth.uid()) WITH CHECK (personal_id = auth.uid());

-- 7. FUNÇÕES RPC DO APLICATIVO

CREATE OR REPLACE FUNCTION public.criar_perfil_personal(p_nome_profissional text, p_whatsapp text, p_pix_key text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_uid uuid := auth.uid();
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Usuário não autenticado.'; END IF;
  IF EXISTS (SELECT 1 FROM public.vinculos WHERE user_id = v_uid) THEN RAISE EXCEPTION 'Esta conta já está vinculada como aluno.'; END IF;
  INSERT INTO public.personais (user_id, nome_profissional, whatsapp, pix_key, piloto_ate, ativo, is_super_admin)
  VALUES (v_uid, COALESCE(NULLIF(trim(p_nome_profissional), ''), 'Personal Trainer'), regexp_replace(COALESCE(p_whatsapp, ''), '\D', '', 'g'), COALESCE(trim(p_pix_key), ''), ((now() AT TIME ZONE 'America/Sao_Paulo')::date + 7) /* teste grátis de 7 dias (migration teste_gratis_7_dias) */, true, false)
  ON CONFLICT (user_id) DO NOTHING;
END;
$$;

CREATE OR REPLACE FUNCTION public.atualizar_perfil_personal(p_nome_profissional text, p_whatsapp text, p_pix_key text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_uid uuid := auth.uid();
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Usuário não autenticado.'; END IF;
  UPDATE public.personais
  SET nome_profissional = COALESCE(NULLIF(trim(p_nome_profissional), ''), nome_profissional),
      whatsapp = regexp_replace(COALESCE(p_whatsapp, ''), '\D', '', 'g'),
      pix_key = COALESCE(trim(p_pix_key), '')
  WHERE user_id = v_uid;
  IF NOT FOUND THEN RAISE EXCEPTION 'Perfil de Personal não encontrado.'; END IF;
END;
$$;

CREATE OR REPLACE FUNCTION public.admin_resumo_personais()
RETURNS TABLE(user_id uuid, nome_profissional text, whatsapp text, total_alunos bigint, piloto_ate date, ativo boolean, is_super_admin boolean, created_at timestamptz)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.personais p WHERE p.user_id = auth.uid() AND p.is_super_admin = true) THEN
    RAISE EXCEPTION 'Acesso restrito ao administrador principal.';
  END IF;
  RETURN QUERY
  SELECT p.user_id, p.nome_profissional, p.whatsapp, COUNT(a.id)::bigint, p.piloto_ate, p.ativo, p.is_super_admin, p.created_at
  FROM public.personais p
  LEFT JOIN public.alunos a ON a.personal_id = p.user_id
  GROUP BY p.user_id, p.nome_profissional, p.whatsapp, p.piloto_ate, p.ativo, p.is_super_admin, p.created_at
  ORDER BY p.is_super_admin DESC, total_alunos DESC, p.created_at DESC;
END;
$$;

CREATE OR REPLACE FUNCTION public.claim_code(p_codigo text)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_aluno_id uuid;
  v_personal_id uuid;
  v_clean text := regexp_replace(COALESCE(p_codigo, ''), '\D', '', 'g');
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Usuário não autenticado.'; END IF;
  IF EXISTS (SELECT 1 FROM public.personais WHERE user_id = v_uid) THEN RAISE EXCEPTION 'Contas de Personal Trainer não podem ser vinculadas como aluno.'; END IF;
  IF length(v_clean) <> 6 THEN RAISE EXCEPTION 'Código deve ter 6 dígitos.'; END IF;
  SELECT ca.aluno_id, a.personal_id INTO v_aluno_id, v_personal_id
  FROM public.codigos_acesso ca JOIN public.alunos a ON a.id = ca.aluno_id
  WHERE ca.codigo = v_clean LIMIT 1;
  IF v_aluno_id IS NULL THEN RAISE EXCEPTION 'Código inválido.'; END IF;
  IF EXISTS (SELECT 1 FROM public.vinculos WHERE aluno_id = v_aluno_id AND user_id <> v_uid) THEN RAISE EXCEPTION 'Este código já foi vinculado a outra conta.'; END IF;
  DELETE FROM public.vinculos WHERE user_id = v_uid;
  INSERT INTO public.vinculos (user_id, aluno_id, personal_id) VALUES (v_uid, v_aluno_id, v_personal_id);
  RETURN v_aluno_id;
END;
$$;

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
  IF NOT v_is_owner THEN
    IF p_is_reposicao THEN RAISE EXCEPTION 'Aluno não pode alterar presença de reposição.'; END IF;
    IF p_data < v_today THEN RAISE EXCEPTION 'Não é permitido alterar datas passadas.'; END IF;
    IF p_status IS NOT NULL AND p_status <> 'j' THEN RAISE EXCEPTION 'Aluno só pode avisar ou desfazer falta antecipada.'; END IF;
  END IF;
  IF p_status IS NULL THEN
    DELETE FROM public.presencas WHERE aluno_id = p_aluno_id AND data = p_data AND date_trunc('minute', hora) = date_trunc('minute', p_hora) AND is_reposicao = p_is_reposicao;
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
      WHERE aluno_id = p_aluno_id AND falta_data = p_data AND (falta_hora IS NULL OR date_trunc('minute', falta_hora) = date_trunc('minute', p_hora)) AND data IS NULL;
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
  IF NOT v_is_owner AND v_rep.data IS NOT NULL AND v_rep.data < v_today THEN RAISE EXCEPTION 'Não é possível desmarcar reposição de data passada.'; END IF;
  IF v_rep.data IS NOT NULL AND v_rep.hora IS NOT NULL THEN
    DELETE FROM public.presencas WHERE aluno_id = v_rep.aluno_id AND data = v_rep.data AND hora = v_rep.hora AND is_reposicao = true;
  END IF;
  UPDATE public.reposicoes SET data = NULL, hora = NULL WHERE id = p_reposicao_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.validar_codigo_aluno(p_aluno_id uuid, p_codigo text)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_uid uuid := auth.uid(); v_clean text := regexp_replace(COALESCE(p_codigo, ''), '\D', '', 'g');
BEGIN
  IF v_uid IS NULL OR length(v_clean) <> 6 THEN RETURN false; END IF;
  IF NOT EXISTS (SELECT 1 FROM public.vinculos WHERE user_id = v_uid AND aluno_id = p_aluno_id) THEN RETURN false; END IF;
  RETURN EXISTS (SELECT 1 FROM public.codigos_acesso WHERE aluno_id = p_aluno_id AND codigo = v_clean);
END;
$$;

CREATE OR REPLACE FUNCTION public.redefinir_senha_por_codigo(p_email text, p_codigo text, p_nova_senha text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, extensions AS $$
DECLARE v_user_id uuid; v_clean text := regexp_replace(COALESCE(p_codigo, ''), '\D', '', 'g');
BEGIN
  IF length(COALESCE(p_nova_senha, '')) < 6 THEN RAISE EXCEPTION 'A nova senha deve ter pelo menos 6 caracteres.'; END IF;
  IF length(v_clean) <> 6 THEN RAISE EXCEPTION 'Código inválido.'; END IF;
  SELECT u.id INTO v_user_id FROM auth.users u
  JOIN public.vinculos v ON v.user_id = u.id
  JOIN public.codigos_acesso ca ON ca.aluno_id = v.aluno_id
  WHERE lower(u.email) = lower(trim(COALESCE(p_email, ''))) AND ca.codigo = v_clean LIMIT 1;
  IF v_user_id IS NULL THEN RAISE EXCEPTION 'E-mail ou código inválido.'; END IF;
  UPDATE auth.users SET encrypted_password = crypt(p_nova_senha, gen_salt('bf')), updated_at = now() WHERE id = v_user_id;
END;
$$;

CREATE OR REPLACE FUNCTION public.notificar_personal(p_aluno_id uuid, p_texto text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_uid uuid := auth.uid(); v_nome text; v_personal_id uuid; v_raw text; v_arr jsonb := '[]'::jsonb; v_ev jsonb; v_hm text;
BEGIN
  IF v_uid IS NULL THEN RETURN; END IF;
  SELECT a.nome, a.personal_id INTO v_nome, v_personal_id FROM public.alunos a
  WHERE a.id = p_aluno_id AND (a.personal_id = v_uid OR EXISTS (SELECT 1 FROM public.vinculos v WHERE v.user_id = v_uid AND v.aluno_id = a.id));
  IF v_personal_id IS NULL THEN RETURN; END IF;
  SELECT valor INTO v_raw FROM public.app_config WHERE personal_id = v_personal_id AND chave = 'aluno_feed';
  IF v_raw IS NOT NULL AND v_raw <> '' THEN
    BEGIN v_arr := v_raw::jsonb; IF jsonb_typeof(v_arr) <> 'array' THEN v_arr := '[]'::jsonb; END IF;
    EXCEPTION WHEN OTHERS THEN v_arr := '[]'::jsonb; END;
  END IF;
  v_hm := to_char(now() AT TIME ZONE 'America/Sao_Paulo', 'DD/MM HH24:MI');
  v_ev := jsonb_build_object('id', 'n_' || floor(extract(epoch from now()) * 1000)::text || '_' || substr(md5(random()::text), 1, 4), 'aluno', v_nome, 'msg', COALESCE(p_texto, ''), 'hora', v_hm, 'read', false);
  v_arr := jsonb_build_array(v_ev) || v_arr;
  SELECT COALESCE(jsonb_agg(elem), '[]'::jsonb) INTO v_arr FROM (SELECT elem FROM jsonb_array_elements(v_arr) WITH ORDINALITY AS t(elem, ord) WHERE ord <= 40) sub;
  INSERT INTO public.app_config (personal_id, chave, valor) VALUES (v_personal_id, 'aluno_feed', v_arr::text)
  ON CONFLICT (personal_id, chave) DO UPDATE SET valor = EXCLUDED.valor;
END;
$$;

CREATE OR REPLACE FUNCTION public.agenda_ocupacao_personal()
RETURNS TABLE(kind text, data date, dow int, hora text)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
DECLARE v_uid uuid := auth.uid(); v_personal_id uuid; v_today date := (now() AT TIME ZONE 'America/Sao_Paulo')::date;
BEGIN
  IF v_uid IS NULL THEN RETURN; END IF;
  SELECT personal_id INTO v_personal_id FROM public.vinculos WHERE user_id = v_uid LIMIT 1;
  IF v_personal_id IS NULL THEN RETURN; END IF;
  RETURN QUERY
  SELECT 'fixa'::text, NULL::date, au.dow::int, to_char(au.hora, 'HH24:MI')
  FROM public.aulas au JOIN public.alunos al ON al.id = au.aluno_id
  WHERE au.personal_id = v_personal_id AND COALESCE(al.tipo, 'presencial') <> 'online'
  UNION ALL
  SELECT 'rep'::text, r.data, NULL::int, to_char(r.hora, 'HH24:MI')
  FROM public.reposicoes r JOIN public.alunos al ON al.id = r.aluno_id
  WHERE r.personal_id = v_personal_id AND r.data >= v_today AND COALESCE(al.tipo, 'presencial') <> 'online'
  UNION ALL
  SELECT 'liberada'::text, p.data, NULL::int, to_char(p.hora, 'HH24:MI')
  FROM public.presencas p JOIN public.alunos al ON al.id = p.aluno_id
  WHERE p.personal_id = v_personal_id AND p.data >= v_today AND p.status = 'j' AND COALESCE(al.tipo, 'presencial') <> 'online';
END;
$$;

GRANT EXECUTE ON FUNCTION public.criar_perfil_personal(text, text, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.atualizar_perfil_personal(text, text, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_resumo_personais() TO authenticated;
GRANT EXECUTE ON FUNCTION public.claim_code(text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.registrar_presenca(uuid, date, time, text, boolean) TO authenticated;
GRANT EXECUTE ON FUNCTION public.agendar_reposicao(uuid, date, time) TO authenticated;
GRANT EXECUTE ON FUNCTION public.desmarcar_reposicao(uuid) TO authenticated;
GRANT EXECUTE ON FUNCTION public.validar_codigo_aluno(uuid, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.redefinir_senha_por_codigo(text, text, text) TO anon, authenticated;
GRANT EXECUTE ON FUNCTION public.notificar_personal(uuid, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.agenda_ocupacao_personal() TO authenticated;
-- ============================================================================
-- 8. GERAÇÃO AUTOMÁTICA DO CÓDIGO DE 6 DÍGITOS AO CRIAR ALUNO
-- ============================================================================
CREATE OR REPLACE FUNCTION public.trg_gerar_codigo_aluno()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_code text;
BEGIN
  LOOP
    v_code := lpad(floor(random() * 1000000)::text, 6, '0');
    EXIT WHEN NOT EXISTS (SELECT 1 FROM codigos_acesso WHERE codigo = v_code);
  END LOOP;
  INSERT INTO codigos_acesso (aluno_id, codigo) VALUES (NEW.id, v_code);
  RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS after_aluno_insert ON public.alunos;
CREATE TRIGGER after_aluno_insert AFTER INSERT ON public.alunos
FOR EACH ROW EXECUTE FUNCTION public.trg_gerar_codigo_aluno();

-- ============================================================================
-- 9. PERMISSÕES DE EXECUÇÃO (migration limpeza_seguranca, 2026-11-30)
-- Nenhuma função fica aberta para anon, exceto redefinir_senha_por_codigo.
-- Funções de trigger não são executáveis via API.
-- ============================================================================
REVOKE EXECUTE ON ALL FUNCTIONS IN SCHEMA public FROM PUBLIC, anon;
REVOKE EXECUTE ON FUNCTION public.handle_new_personal_user()    FROM authenticated;
REVOKE EXECUTE ON FUNCTION public.sync_personal_id_from_aluno() FROM authenticated;
REVOKE EXECUTE ON FUNCTION public.trg_gerar_codigo_aluno()      FROM authenticated;
GRANT EXECUTE ON FUNCTION public.meu_aluno_id() TO authenticated;
GRANT EXECUTE ON FUNCTION public.is_personal()  TO authenticated;
GRANT EXECUTE ON FUNCTION public.redefinir_senha_por_codigo(text, text, text) TO anon, authenticated;
ALTER DEFAULT PRIVILEGES IN SCHEMA public REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC, anon;

-- ============================================================================
-- 10. ASSINATURAS VIA KIWIFY (migration assinaturas_kiwify, 2026-11-30)
-- Edge Function: supabase/functions/kiwify-webhook (verify_jwt = false)
-- ============================================================================
-- Regra de acesso do Personal (calculada no front, função accessInfo() em /login/index.html):
--   super admin                      -> liberado
--   ativo = false                    -> bloqueado (chave manual do admin)
--   assinatura_ate >= hoje           -> liberado (assinatura paga, já com carência)
--   piloto_ate >= hoje               -> liberado (teste grátis)
--   caso contrário                   -> bloqueado (dados preservados)

-- 1) Colunas de assinatura no perfil do Personal
ALTER TABLE public.personais ADD COLUMN IF NOT EXISTS plano text NOT NULL DEFAULT 'piloto';
ALTER TABLE public.personais ADD COLUMN IF NOT EXISTS assinatura_status text;
ALTER TABLE public.personais ADD COLUMN IF NOT EXISTS assinatura_ate date;
ALTER TABLE public.personais ADD COLUMN IF NOT EXISTS gateway_customer_id text;
ALTER TABLE public.personais ADD COLUMN IF NOT EXISTS gateway_subscription_id text;
ALTER TABLE public.personais ADD COLUMN IF NOT EXISTS assinatura_atualizada_em timestamptz;

DO $$ BEGIN
  ALTER TABLE public.personais ADD CONSTRAINT personais_plano_check CHECK (plano IN ('piloto','mensal','anual'));
EXCEPTION WHEN duplicate_object THEN NULL; END $$;

-- 2) Compras feitas antes de o Personal criar a conta (casadas pelo e-mail no cadastro)
CREATE TABLE IF NOT EXISTS public.assinaturas_pendentes (
  email text PRIMARY KEY,
  plano text NOT NULL CHECK (plano IN ('mensal','anual')),
  assinatura_status text,
  assinatura_ate date,
  gateway_customer_id text,
  gateway_subscription_id text,
  atualizado_em timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.assinaturas_pendentes ENABLE ROW LEVEL SECURITY; -- sem políticas: só service_role

-- 3) Registro de todos os webhooks recebidos (auditoria / suporte)
CREATE TABLE IF NOT EXISTS public.kiwify_eventos (
  id bigserial PRIMARY KEY,
  recebido_em timestamptz NOT NULL DEFAULT now(),
  evento text,
  order_id text,
  email text,
  resultado text,
  payload jsonb
);
CREATE INDEX IF NOT EXISTS idx_kiwify_eventos_email ON public.kiwify_eventos(lower(email));
ALTER TABLE public.kiwify_eventos ENABLE ROW LEVEL SECURITY; -- sem políticas: só service_role

-- 4) Aplica um evento de assinatura (chamada só pela Edge Function, com service_role)
--    p_acao: 'ativar'  -> plano/assinatura_ate = max(atual, p_ate)
--            'revogar' -> assinatura_ate = ontem (reembolso / chargeback)
--            'status'  -> só registra o status (cancelada, atrasada), mantém o período já pago
CREATE OR REPLACE FUNCTION public.aplicar_evento_assinatura(
  p_email text, p_acao text, p_plano text, p_ate date, p_status text,
  p_customer_id text, p_subscription_id text
)
RETURNS text LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_email text := lower(trim(COALESCE(p_email, '')));
  v_uid uuid;
  v_ontem date := (now() AT TIME ZONE 'America/Sao_Paulo')::date - 1;
BEGIN
  IF v_email = '' THEN RETURN 'sem_email'; END IF;
  IF p_acao NOT IN ('ativar','revogar','status') THEN RETURN 'acao_invalida'; END IF;

  SELECT p.user_id INTO v_uid FROM public.personais p JOIN auth.users u ON u.id = p.user_id
  WHERE lower(u.email) = v_email LIMIT 1;

  IF v_uid IS NOT NULL THEN
    UPDATE public.personais SET
      plano = CASE WHEN p_acao = 'ativar' AND p_plano IN ('mensal','anual') THEN p_plano ELSE plano END,
      assinatura_ate = CASE
        WHEN p_acao = 'ativar'  THEN GREATEST(COALESCE(assinatura_ate, p_ate), p_ate)
        WHEN p_acao = 'revogar' THEN LEAST(COALESCE(assinatura_ate, v_ontem), v_ontem)
        ELSE assinatura_ate END,
      assinatura_status = COALESCE(p_status, assinatura_status),
      gateway_customer_id = COALESCE(p_customer_id, gateway_customer_id),
      gateway_subscription_id = COALESCE(p_subscription_id, gateway_subscription_id),
      assinatura_atualizada_em = now()
    WHERE user_id = v_uid;
    RETURN 'personal_atualizado';
  END IF;

  -- Ainda não tem conta de Personal com esse e-mail: guarda para aplicar no cadastro
  INSERT INTO public.assinaturas_pendentes AS ap (email, plano, assinatura_status, assinatura_ate, gateway_customer_id, gateway_subscription_id)
  VALUES (v_email, CASE WHEN p_plano IN ('mensal','anual') THEN p_plano ELSE 'mensal' END, p_status,
          CASE WHEN p_acao = 'ativar' THEN p_ate WHEN p_acao = 'revogar' THEN v_ontem ELSE NULL END,
          p_customer_id, p_subscription_id)
  ON CONFLICT (email) DO UPDATE SET
    plano = CASE WHEN p_acao = 'ativar' AND p_plano IN ('mensal','anual') THEN p_plano ELSE ap.plano END,
    assinatura_ate = CASE
      WHEN p_acao = 'ativar'  THEN GREATEST(COALESCE(ap.assinatura_ate, p_ate), p_ate)
      WHEN p_acao = 'revogar' THEN LEAST(COALESCE(ap.assinatura_ate, v_ontem), v_ontem)
      ELSE ap.assinatura_ate END,
    assinatura_status = COALESCE(p_status, ap.assinatura_status),
    gateway_customer_id = COALESCE(p_customer_id, ap.gateway_customer_id),
    gateway_subscription_id = COALESCE(p_subscription_id, ap.gateway_subscription_id),
    atualizado_em = now();
  RETURN 'pendente_sem_conta';
END;
$$;
REVOKE EXECUTE ON FUNCTION public.aplicar_evento_assinatura(text, text, text, date, text, text, text) FROM PUBLIC, anon, authenticated;
GRANT  EXECUTE ON FUNCTION public.aplicar_evento_assinatura(text, text, text, date, text, text, text) TO service_role;

-- 5) Ao criar o perfil de Personal, aplica uma compra feita antes do cadastro
CREATE OR REPLACE FUNCTION public.aplicar_assinatura_pendente()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_email text; v_ap record;
BEGIN
  SELECT lower(email) INTO v_email FROM auth.users WHERE id = NEW.user_id;
  IF v_email IS NULL THEN RETURN NEW; END IF;
  SELECT * INTO v_ap FROM public.assinaturas_pendentes WHERE email = v_email;
  IF NOT FOUND THEN RETURN NEW; END IF;
  UPDATE public.personais SET
    plano = v_ap.plano,
    assinatura_ate = v_ap.assinatura_ate,
    assinatura_status = v_ap.assinatura_status,
    gateway_customer_id = v_ap.gateway_customer_id,
    gateway_subscription_id = v_ap.gateway_subscription_id,
    assinatura_atualizada_em = now()
  WHERE user_id = NEW.user_id;
  DELETE FROM public.assinaturas_pendentes WHERE email = v_email;
  RETURN NEW;
END;
$$;
REVOKE EXECUTE ON FUNCTION public.aplicar_assinatura_pendente() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS trg_aplicar_assinatura_pendente ON public.personais;
CREATE TRIGGER trg_aplicar_assinatura_pendente AFTER INSERT ON public.personais
FOR EACH ROW EXECUTE FUNCTION public.aplicar_assinatura_pendente();

-- 6) O Personal não pode alterar os próprios campos de assinatura.
--    (Hoje não há política de UPDATE em personais para authenticated; o perfil é
--    alterado só via atualizar_perfil_personal, que não toca nessas colunas.)

-- ============================================================================
-- 11. LIMITE DE TENTATIVAS DO CÓDIGO DE 6 DÍGITOS (migration limite_tentativas_codigo)
-- ============================================================================
--
-- Regra: 5 códigos errados em 15 minutos bloqueiam a conta/e-mail por 15 minutos;
--        20 códigos errados em 15 minutos bloqueiam o IP por 15 minutos.
--
-- Por que funções novas (_v2): um RAISE EXCEPTION desfaz a transação inteira,
-- inclusive o registro da tentativa errada. Por isso as versões novas devolvem o
-- erro como valor (sem RAISE) e o registro da tentativa fica gravado.
-- As funções antigas (claim_code, redefinir_senha_por_codigo) são removidas numa
-- migration seguinte, depois que o app passar a usar as _v2.

-- 1) Registro de tentativas erradas
CREATE TABLE IF NOT EXISTS public.tentativas_codigo (
  id bigserial PRIMARY KEY,
  chave text NOT NULL,           -- 'reset:email:<email>', 'reset:ip:<ip>', 'claim:user:<uid>', 'claim:ip:<ip>', 'validar:user:<uid>'
  criado_em timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS idx_tentativas_codigo_chave ON public.tentativas_codigo(chave, criado_em DESC);
ALTER TABLE public.tentativas_codigo ENABLE ROW LEVEL SECURITY; -- sem políticas: só funções SECURITY DEFINER

-- 2) Auxiliares (não expostas na API)
CREATE OR REPLACE FUNCTION public._ip_requisicao()
RETURNS text LANGUAGE plpgsql STABLE SET search_path = public AS $$
DECLARE v_h json; v_ip text;
BEGIN
  BEGIN
    v_h := current_setting('request.headers', true)::json;
  EXCEPTION WHEN OTHERS THEN RETURN NULL;
  END;
  IF v_h IS NULL THEN RETURN NULL; END IF;
  v_ip := COALESCE(v_h->>'cf-connecting-ip', split_part(COALESCE(v_h->>'x-forwarded-for', ''), ',', 1), v_h->>'x-real-ip');
  v_ip := NULLIF(trim(v_ip), '');
  RETURN v_ip;
END;
$$;

CREATE OR REPLACE FUNCTION public._codigo_bloqueado(p_chave text, p_limite int)
RETURNS boolean LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT p_chave IS NOT NULL AND (
    SELECT count(*) FROM public.tentativas_codigo
    WHERE chave = p_chave AND criado_em > now() - interval '15 minutes'
  ) >= p_limite;
$$;

CREATE OR REPLACE FUNCTION public._registrar_tentativa(p_chaves text[])
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  INSERT INTO public.tentativas_codigo (chave)
  SELECT c FROM unnest(p_chaves) AS c WHERE c IS NOT NULL;
  -- limpeza oportunista
  DELETE FROM public.tentativas_codigo WHERE criado_em < now() - interval '1 day';
END;
$$;

REVOKE EXECUTE ON FUNCTION public._ip_requisicao()                 FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION public._codigo_bloqueado(text, int)     FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION public._registrar_tentativa(text[])     FROM PUBLIC, anon, authenticated;

-- 3) Redefinir senha por código (tela "esqueci a senha", sem login)
--    Retorna NULL em caso de sucesso, ou a mensagem de erro.
CREATE OR REPLACE FUNCTION public.redefinir_senha_por_codigo_v2(p_email text, p_codigo text, p_nova_senha text)
RETURNS text LANGUAGE plpgsql SECURITY DEFINER SET search_path = public, extensions AS $$
DECLARE
  v_user_id uuid;
  v_clean text := regexp_replace(COALESCE(p_codigo, ''), '\D', '', 'g');
  v_email text := lower(trim(COALESCE(p_email, '')));
  v_ip text := public._ip_requisicao();
  k_email text := 'reset:email:' || v_email;
  k_ip text := CASE WHEN v_ip IS NULL THEN NULL ELSE 'reset:ip:' || v_ip END;
BEGIN
  IF length(COALESCE(p_nova_senha, '')) < 6 THEN RETURN 'A nova senha deve ter pelo menos 6 caracteres.'; END IF;
  IF v_email = '' THEN RETURN 'Informe o seu e-mail.'; END IF;
  IF length(v_clean) <> 6 THEN RETURN 'Código inválido.'; END IF;
  IF public._codigo_bloqueado(k_email, 5) OR public._codigo_bloqueado(k_ip, 20) THEN
    RETURN 'Muitas tentativas com código errado. Aguarde 15 minutos e tente novamente.';
  END IF;

  SELECT u.id INTO v_user_id FROM auth.users u
  JOIN public.vinculos v ON v.user_id = u.id
  JOIN public.codigos_acesso ca ON ca.aluno_id = v.aluno_id
  WHERE lower(u.email) = v_email AND ca.codigo = v_clean LIMIT 1;

  IF v_user_id IS NULL THEN
    PERFORM public._registrar_tentativa(ARRAY[k_email, k_ip]);
    RETURN 'E-mail ou código inválido.';
  END IF;

  UPDATE auth.users SET encrypted_password = crypt(p_nova_senha, gen_salt('bf')), updated_at = now() WHERE id = v_user_id;
  RETURN NULL;
END;
$$;
REVOKE EXECUTE ON FUNCTION public.redefinir_senha_por_codigo_v2(text, text, text) FROM PUBLIC;
GRANT  EXECUTE ON FUNCTION public.redefinir_senha_por_codigo_v2(text, text, text) TO anon, authenticated;

-- 4) Vincular conta de aluno pelo código (usuário logado)
--    Retorna {"aluno_id": "<uuid>"} em caso de sucesso, ou {"erro": "<mensagem>"}.
CREATE OR REPLACE FUNCTION public.claim_code_v2(p_codigo text)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_aluno_id uuid;
  v_personal_id uuid;
  v_clean text := regexp_replace(COALESCE(p_codigo, ''), '\D', '', 'g');
  v_ip text := public._ip_requisicao();
  k_user text;
  k_ip text := CASE WHEN v_ip IS NULL THEN NULL ELSE 'claim:ip:' || v_ip END;
BEGIN
  IF v_uid IS NULL THEN RETURN jsonb_build_object('erro', 'Usuário não autenticado.'); END IF;
  k_user := 'claim:user:' || v_uid::text;
  IF EXISTS (SELECT 1 FROM public.personais WHERE user_id = v_uid) THEN
    RETURN jsonb_build_object('erro', 'Contas de Personal Trainer não podem ser vinculadas como aluno.');
  END IF;
  IF length(v_clean) <> 6 THEN RETURN jsonb_build_object('erro', 'Código deve ter 6 dígitos.'); END IF;
  IF public._codigo_bloqueado(k_user, 5) OR public._codigo_bloqueado(k_ip, 20) THEN
    RETURN jsonb_build_object('erro', 'Muitas tentativas com código errado. Aguarde 15 minutos e tente novamente.');
  END IF;

  SELECT ca.aluno_id, a.personal_id INTO v_aluno_id, v_personal_id
  FROM public.codigos_acesso ca JOIN public.alunos a ON a.id = ca.aluno_id
  WHERE ca.codigo = v_clean LIMIT 1;

  IF v_aluno_id IS NULL THEN
    PERFORM public._registrar_tentativa(ARRAY[k_user, k_ip]);
    RETURN jsonb_build_object('erro', 'Código inválido.');
  END IF;
  IF EXISTS (SELECT 1 FROM public.vinculos WHERE aluno_id = v_aluno_id AND user_id <> v_uid) THEN
    RETURN jsonb_build_object('erro', 'Este código já foi vinculado a outra conta.');
  END IF;

  DELETE FROM public.vinculos WHERE user_id = v_uid;
  INSERT INTO public.vinculos (user_id, aluno_id, personal_id) VALUES (v_uid, v_aluno_id, v_personal_id);
  RETURN jsonb_build_object('aluno_id', v_aluno_id);
END;
$$;
REVOKE EXECUTE ON FUNCTION public.claim_code_v2(text) FROM PUBLIC, anon;
GRANT  EXECUTE ON FUNCTION public.claim_code_v2(text) TO authenticated;

-- 5) Validar código do próprio aluno (troca de senha logado). Já retorna boolean,
--    então ganha o limite no lugar: errado -> registra e retorna false;
--    bloqueado -> erro com mensagem (nada a registrar).
CREATE OR REPLACE FUNCTION public.validar_codigo_aluno(p_aluno_id uuid, p_codigo text)
RETURNS boolean LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_clean text := regexp_replace(COALESCE(p_codigo, ''), '\D', '', 'g');
  k_user text;
BEGIN
  IF v_uid IS NULL OR length(v_clean) <> 6 THEN RETURN false; END IF;
  IF NOT EXISTS (SELECT 1 FROM public.vinculos WHERE user_id = v_uid AND aluno_id = p_aluno_id) THEN RETURN false; END IF;
  k_user := 'validar:user:' || v_uid::text;
  IF public._codigo_bloqueado(k_user, 5) THEN
    RAISE EXCEPTION 'Muitas tentativas com código errado. Aguarde 15 minutos e tente novamente.';
  END IF;
  IF EXISTS (SELECT 1 FROM public.codigos_acesso WHERE aluno_id = p_aluno_id AND codigo = v_clean) THEN
    RETURN true;
  END IF;
  PERFORM public._registrar_tentativa(ARRAY[k_user]);
  RETURN false;
END;
$$;

-- ============================================================================
-- 12. REMOÇÃO DAS RPCs SEM LIMITE (migration remove_rpcs_sem_limite)
-- ============================================================================
-- O app passou a usar redefinir_senha_por_codigo_v2 e claim_code_v2 (PR #4).
DROP FUNCTION IF EXISTS public.claim_code(text);
DROP FUNCTION IF EXISTS public.redefinir_senha_por_codigo(text, text, text);

-- ============================================================================
-- 13. BLOQUEIO DO PERSONAL NO BANCO (migration bloqueio_personal_no_banco) — substitui políticas de escrita e as RPCs registrar_presenca / agendar_reposicao / desmarcar_reposicao acima
-- ============================================================================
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

-- ============================================================================
-- 14. E-MAILS DO PERSONAL (migration emails_personal)
-- ============================================================================
--   1) Boas-vindas ao criar a conta (teste de 7 dias) -> disparado por trigger em personais
--   2) Assinatura confirmada no primeiro pagamento     -> disparado pela Edge Function kiwify-webhook
-- Os dois passam pela Edge Function emails-personal (templates + envio pelo Resend).
-- A chave que autentica o trigger na Edge Function fica no Vault (nome 'webhook_key'),
-- com o mesmo valor do secret WEBHOOK_KEY das Edge Functions. Ela é criada fora desta
-- migration (SELECT vault.create_secret('<valor>', 'webhook_key')) para não ir ao Git.

CREATE EXTENSION IF NOT EXISTS pg_net;

-- 1) Controle para não enviar o mesmo e-mail duas vezes
ALTER TABLE public.personais ADD COLUMN IF NOT EXISTS email_boas_vindas_em timestamptz;
ALTER TABLE public.personais ADD COLUMN IF NOT EXISTS email_assinatura_em timestamptz;

-- 2) Dados do Personal pelo id ou pelo e-mail (só service_role / Edge Functions)
CREATE OR REPLACE FUNCTION public.personal_para_email(p_user_id uuid DEFAULT NULL, p_email text DEFAULT NULL)
RETURNS TABLE(user_id uuid, email text, nome_profissional text, piloto_ate date, plano text, assinatura_ate date,
              is_super_admin boolean, email_boas_vindas_em timestamptz, email_assinatura_em timestamptz)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT p.user_id, u.email::text, p.nome_profissional, p.piloto_ate, p.plano, p.assinatura_ate,
         p.is_super_admin, p.email_boas_vindas_em, p.email_assinatura_em
  FROM public.personais p JOIN auth.users u ON u.id = p.user_id
  WHERE (p_user_id IS NOT NULL AND p.user_id = p_user_id)
     OR (p_email IS NOT NULL AND lower(u.email) = lower(trim(p_email)))
  LIMIT 1;
$$;
REVOKE EXECUTE ON FUNCTION public.personal_para_email(uuid, text) FROM PUBLIC, anon, authenticated;
GRANT  EXECUTE ON FUNCTION public.personal_para_email(uuid, text) TO service_role;

-- 3) Trigger: novo Personal -> pede o e-mail de boas-vindas (assíncrono, não atrasa o cadastro)
CREATE OR REPLACE FUNCTION public.disparar_email_boas_vindas()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_key text;
BEGIN
  IF NEW.is_super_admin THEN RETURN NEW; END IF;
  SELECT decrypted_secret INTO v_key FROM vault.decrypted_secrets WHERE name = 'webhook_key' LIMIT 1;
  IF v_key IS NULL THEN RETURN NEW; END IF;
  PERFORM net.http_post(
    url := 'https://jiudjwiicarrzrcpdknt.supabase.co/functions/v1/emails-personal',
    body := jsonb_build_object('tipo', 'boas_vindas', 'user_id', NEW.user_id),
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-webhook-key', v_key)
  );
  RETURN NEW;
EXCEPTION WHEN OTHERS THEN
  RETURN NEW; -- e-mail nunca pode impedir o cadastro
END;
$$;
REVOKE EXECUTE ON FUNCTION public.disparar_email_boas_vindas() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS trg_email_boas_vindas ON public.personais;
CREATE TRIGGER trg_email_boas_vindas AFTER INSERT ON public.personais
FOR EACH ROW EXECUTE FUNCTION public.disparar_email_boas_vindas();

-- ============================================================================
-- 15. NOTIFICAÇÕES PUSH (migration push_notificacoes) — substitui notificar_personal acima
-- ============================================================================
-- Quando um aluno avisa falta / desfaz o aviso / agenda ou desmarca reposição, o app chama
-- notificar_personal(); além de gravar no feed, ela agora pede à Edge Function push-personal
-- que envie a notificação para todos os aparelhos inscritos do Personal.
-- Chaves VAPID no Vault (criadas fora desta migration, para não irem ao Git):
--   vault 'vapid_public_key'  (também no front: VAPID_PUBLIC_KEY em /login/index.html)
--   vault 'vapid_private_key'

-- 1) Aparelhos inscritos
CREATE TABLE IF NOT EXISTS public.push_inscricoes (
  endpoint text PRIMARY KEY,
  user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
  p256dh text NOT NULL,
  auth text NOT NULL,
  user_agent text,
  criado_em timestamptz NOT NULL DEFAULT now(),
  ultimo_envio_ok_em timestamptz
);
CREATE INDEX IF NOT EXISTS idx_push_inscricoes_user ON public.push_inscricoes(user_id);
ALTER TABLE public.push_inscricoes ENABLE ROW LEVEL SECURITY;
DROP POLICY IF EXISTS "push_select_own" ON public.push_inscricoes;
CREATE POLICY "push_select_own" ON public.push_inscricoes FOR SELECT TO authenticated USING (user_id = auth.uid());

-- 2) Inscrever / remover este aparelho (o mesmo aparelho pode trocar de conta)
CREATE OR REPLACE FUNCTION public.registrar_push(p_endpoint text, p_p256dh text, p_auth text, p_user_agent text DEFAULT NULL)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_uid uuid := auth.uid();
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Usuário não autenticado.'; END IF;
  IF coalesce(p_endpoint,'') !~ '^https://' OR coalesce(p_p256dh,'') = '' OR coalesce(p_auth,'') = '' THEN
    RAISE EXCEPTION 'Inscrição inválida.';
  END IF;
  INSERT INTO public.push_inscricoes (endpoint, user_id, p256dh, auth, user_agent)
  VALUES (p_endpoint, v_uid, p_p256dh, p_auth, left(p_user_agent, 300))
  ON CONFLICT (endpoint) DO UPDATE SET user_id = v_uid, p256dh = EXCLUDED.p256dh, auth = EXCLUDED.auth,
    user_agent = EXCLUDED.user_agent, criado_em = now();
END;
$$;

CREATE OR REPLACE FUNCTION public.remover_push(p_endpoint text)
RETURNS void LANGUAGE sql SECURITY DEFINER SET search_path = public AS $$
  DELETE FROM public.push_inscricoes WHERE endpoint = p_endpoint AND user_id = auth.uid();
$$;

-- 3) Disparo (interno): pede à Edge Function o envio para os aparelhos de um usuário
CREATE OR REPLACE FUNCTION public._disparar_push(p_user_id uuid, p_titulo text, p_corpo text, p_tag text DEFAULT NULL)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_key text;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.push_inscricoes WHERE user_id = p_user_id) THEN RETURN; END IF;
  SELECT decrypted_secret INTO v_key FROM vault.decrypted_secrets WHERE name = 'webhook_key' LIMIT 1;
  IF v_key IS NULL THEN RETURN; END IF;
  PERFORM net.http_post(
    url := 'https://jiudjwiicarrzrcpdknt.supabase.co/functions/v1/push-personal',
    body := jsonb_build_object('user_id', p_user_id, 'title', p_titulo, 'body', p_corpo, 'tag', p_tag),
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-webhook-key', v_key)
  );
EXCEPTION WHEN OTHERS THEN
  RETURN; -- push nunca pode impedir a ação do aluno
END;
$$;
REVOKE EXECUTE ON FUNCTION public._disparar_push(uuid, text, text, text) FROM PUBLIC, anon, authenticated;

-- 4) Teste: o próprio usuário manda um push para os seus aparelhos
CREATE OR REPLACE FUNCTION public.testar_push()
RETURNS integer LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_uid uuid := auth.uid(); n int;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Usuário não autenticado.'; END IF;
  SELECT count(*) INTO n FROM public.push_inscricoes WHERE user_id = v_uid;
  PERFORM public._disparar_push(v_uid, 'Diário do Personal', 'Tudo certo! Você vai receber aqui os avisos de falta e reposição dos seus alunos. 💪', 'teste');
  RETURN n;
END;
$$;

-- 5) Chaves VAPID para a Edge Function (só service_role)
CREATE OR REPLACE FUNCTION public.vapid_chaves()
RETURNS TABLE(public_key text, private_key text) LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT (SELECT decrypted_secret FROM vault.decrypted_secrets WHERE name = 'vapid_public_key' LIMIT 1),
         (SELECT decrypted_secret FROM vault.decrypted_secrets WHERE name = 'vapid_private_key' LIMIT 1);
$$;
REVOKE EXECUTE ON FUNCTION public.vapid_chaves() FROM PUBLIC, anon, authenticated;
GRANT  EXECUTE ON FUNCTION public.vapid_chaves() TO service_role;

GRANT EXECUTE ON FUNCTION public.registrar_push(text, text, text, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.remover_push(text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.testar_push() TO authenticated;

-- 6) notificar_personal: mesma lógica de antes + push quando quem age é o aluno
CREATE OR REPLACE FUNCTION public.notificar_personal(p_aluno_id uuid, p_texto text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_uid uuid := auth.uid(); v_nome text; v_personal_id uuid; v_raw text; v_arr jsonb := '[]'::jsonb; v_ev jsonb; v_hm text;
BEGIN
  IF v_uid IS NULL THEN RETURN; END IF;
  SELECT a.nome, a.personal_id INTO v_nome, v_personal_id FROM public.alunos a
  WHERE a.id = p_aluno_id AND (a.personal_id = v_uid OR EXISTS (SELECT 1 FROM public.vinculos v WHERE v.user_id = v_uid AND v.aluno_id = a.id));
  IF v_personal_id IS NULL THEN RETURN; END IF;
  SELECT valor INTO v_raw FROM public.app_config WHERE personal_id = v_personal_id AND chave = 'aluno_feed';
  IF v_raw IS NOT NULL AND v_raw <> '' THEN
    BEGIN v_arr := v_raw::jsonb; IF jsonb_typeof(v_arr) <> 'array' THEN v_arr := '[]'::jsonb; END IF;
    EXCEPTION WHEN OTHERS THEN v_arr := '[]'::jsonb; END;
  END IF;
  v_hm := to_char(now() AT TIME ZONE 'America/Sao_Paulo', 'DD/MM HH24:MI');
  v_ev := jsonb_build_object('id', 'n_' || floor(extract(epoch from now()) * 1000)::text || '_' || substr(md5(random()::text), 1, 4), 'aluno', v_nome, 'msg', COALESCE(p_texto, ''), 'hora', v_hm, 'read', false);
  v_arr := jsonb_build_array(v_ev) || v_arr;
  SELECT COALESCE(jsonb_agg(elem), '[]'::jsonb) INTO v_arr FROM (SELECT elem FROM jsonb_array_elements(v_arr) WITH ORDINALITY AS t(elem, ord) WHERE ord <= 40) sub;
  INSERT INTO public.app_config (personal_id, chave, valor) VALUES (v_personal_id, 'aluno_feed', v_arr::text)
  ON CONFLICT (personal_id, chave) DO UPDATE SET valor = EXCLUDED.valor;

  IF v_uid <> v_personal_id THEN
    PERFORM public._disparar_push(v_personal_id, COALESCE(v_nome, 'Aluno'), left(COALESCE(p_texto, ''), 180), 'aluno-' || p_aluno_id::text);
  END IF;
END;
$$;

-- ============================================================================
-- 16. REVISÃO DE SEGURANÇA 2026-12-01 (migration revisao_seguranca)
-- ============================================================================

-- Item 3) Funções do push estavam executáveis por PUBLIC/anon.
-- Causa: "ALTER DEFAULT PRIVILEGES ... IN SCHEMA public REVOKE ..." não remove o privilégio
-- global padrão do PostgreSQL (EXECUTE para PUBLIC); só o default GLOBAL (sem IN SCHEMA) remove.
REVOKE EXECUTE ON FUNCTION public.registrar_push(text, text, text, text) FROM PUBLIC, anon;
REVOKE EXECUTE ON FUNCTION public.remover_push(text) FROM PUBLIC, anon;
REVOKE EXECUTE ON FUNCTION public.testar_push() FROM PUBLIC, anon;
-- Daqui em diante, funções criadas pelo papel postgres não nascem executáveis por PUBLIC.
ALTER DEFAULT PRIVILEGES FOR ROLE postgres REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC;

-- Item 4) Alunos vinculados liam todas as colunas de personais (ids da Kiwify, datas de e-mails...).
-- Passa a liberar só as colunas que o app usa. A RLS (personais_select_self_or_linked) continua valendo.
REVOKE SELECT ON public.personais FROM anon, authenticated;
GRANT SELECT (user_id, nome_profissional, whatsapp, pix_key, piloto_ate, ativo, is_super_admin,
              plano, assinatura_ate, assinatura_status)
  ON public.personais TO authenticated;

-- ============================================================================
-- 17. BOAS-VINDAS SÓ APÓS CONFIRMAR O E-MAIL (migration boas_vindas_apos_confirmacao)
-- ============================================================================
-- Com "Confirm email" ligado no Supabase Auth, o cadastro cria auth.users e personais ANTES
-- da confirmação. Para não mandar e-mail a endereços que a pessoa não comprovou ser dona:
--   * ao criar o perfil (personais), só envia se o e-mail já estiver confirmado;
--   * ao confirmar o e-mail (auth.users.email_confirmed_at passa de NULL para valor), envia.
-- Com a confirmação desligada (auto-confirm), o e-mail já nasce confirmado e o envio
-- continua acontecendo na criação do perfil. A Edge Function não repete o envio
-- (personais.email_boas_vindas_em).

CREATE OR REPLACE FUNCTION public._pedir_email_boas_vindas(p_user_id uuid)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_key text;
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.personais WHERE user_id = p_user_id AND NOT is_super_admin AND email_boas_vindas_em IS NULL) THEN
    RETURN;
  END IF;
  SELECT decrypted_secret INTO v_key FROM vault.decrypted_secrets WHERE name = 'webhook_key' LIMIT 1;
  IF v_key IS NULL THEN RETURN; END IF;
  PERFORM net.http_post(
    url := 'https://jiudjwiicarrzrcpdknt.supabase.co/functions/v1/emails-personal',
    body := jsonb_build_object('tipo', 'boas_vindas', 'user_id', p_user_id),
    headers := jsonb_build_object('Content-Type', 'application/json', 'x-webhook-key', v_key)
  );
EXCEPTION WHEN OTHERS THEN
  RETURN; -- e-mail nunca pode impedir cadastro ou confirmação
END;
$$;
REVOKE EXECUTE ON FUNCTION public._pedir_email_boas_vindas(uuid) FROM PUBLIC, anon, authenticated;

-- Criação do perfil: só envia se o e-mail já está confirmado
CREATE OR REPLACE FUNCTION public.disparar_email_boas_vindas()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF NEW.is_super_admin THEN RETURN NEW; END IF;
  IF EXISTS (SELECT 1 FROM auth.users WHERE id = NEW.user_id AND email_confirmed_at IS NOT NULL) THEN
    PERFORM public._pedir_email_boas_vindas(NEW.user_id);
  END IF;
  RETURN NEW;
EXCEPTION WHEN OTHERS THEN
  RETURN NEW;
END;
$$;
REVOKE EXECUTE ON FUNCTION public.disparar_email_boas_vindas() FROM PUBLIC, anon, authenticated;

-- Confirmação do e-mail: envia as boas-vindas
CREATE OR REPLACE FUNCTION public.disparar_boas_vindas_na_confirmacao()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF OLD.email_confirmed_at IS NULL AND NEW.email_confirmed_at IS NOT NULL THEN
    PERFORM public._pedir_email_boas_vindas(NEW.id);
  END IF;
  RETURN NEW;
EXCEPTION WHEN OTHERS THEN
  RETURN NEW;
END;
$$;
REVOKE EXECUTE ON FUNCTION public.disparar_boas_vindas_na_confirmacao() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS on_auth_user_confirmed_boas_vindas ON auth.users;
CREATE TRIGGER on_auth_user_confirmed_boas_vindas
AFTER UPDATE OF email_confirmed_at ON auth.users
FOR EACH ROW EXECUTE FUNCTION public.disparar_boas_vindas_na_confirmacao();

-- ============================================================================
-- 18. AVISO DIÁRIO DE VENCIMENTOS (migrations aviso_vencimentos + aviso_vencimentos_data_opcional)
-- ============================================================================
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
      AND coalesce(al.valor, 0) > 0 -- sem mensalidade (Monte sua semana): sem aviso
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

-- =============================================================================
-- 19. SENHA POR E-MAIL (migration remove_senha_por_codigo, 2026-12-01) — remove as RPCs da seção 11
-- =============================================================================
-- "Esqueci a senha" agora é link por e-mail (Supabase Auth) e "Trocar senha" logado usa updateUser.
-- O código de 6 dígitos só vincula aluno (claim_code_v2). Nenhuma função de public fica executável por anon.
DROP FUNCTION IF EXISTS public.redefinir_senha_por_codigo_v2(text, text, text);
DROP FUNCTION IF EXISTS public.validar_codigo_aluno(uuid, text);

-- =============================================================================
-- 20. DESEMPENHO DAS POLÍTICAS RLS (migration rls_desempenho, 2026-12-01)
-- =============================================================================
-- Substitui as políticas das seções anteriores pelas versões com (SELECT auth.uid()) e separa
-- as "*_write_personal" (FOR ALL) em *_ins / *_upd / *_del. Mesmas regras de acesso
-- (conferido em transação desfeita: cada usuário vê e altera exatamente as mesmas linhas).
-- Texto completo: supabase/migrations/20261201_rls_desempenho.sql
-- ---------- leitura ----------
DROP POLICY IF EXISTS alunos_select_tenant ON public.alunos;
CREATE POLICY alunos_select_tenant ON public.alunos FOR SELECT TO authenticated
  USING (personal_id = (SELECT auth.uid()) OR id = (SELECT public.meu_aluno_id()));

DROP POLICY IF EXISTS aulas_select_tenant ON public.aulas;
CREATE POLICY aulas_select_tenant ON public.aulas FOR SELECT TO authenticated
  USING (personal_id = (SELECT auth.uid()) OR aluno_id = (SELECT public.meu_aluno_id()));

DROP POLICY IF EXISTS reposicoes_select_tenant ON public.reposicoes;
CREATE POLICY reposicoes_select_tenant ON public.reposicoes FOR SELECT TO authenticated
  USING (personal_id = (SELECT auth.uid()) OR aluno_id = (SELECT public.meu_aluno_id()));

DROP POLICY IF EXISTS presencas_select_tenant ON public.presencas;
CREATE POLICY presencas_select_tenant ON public.presencas FOR SELECT TO authenticated
  USING (personal_id = (SELECT auth.uid()) OR aluno_id = (SELECT public.meu_aluno_id()));

DROP POLICY IF EXISTS pagamentos_select_tenant ON public.pagamentos;
CREATE POLICY pagamentos_select_tenant ON public.pagamentos FOR SELECT TO authenticated
  USING (personal_id = (SELECT auth.uid()) OR aluno_id = (SELECT public.meu_aluno_id()));

DROP POLICY IF EXISTS contatos_select_personal ON public.contatos;
CREATE POLICY contatos_select_personal ON public.contatos FOR SELECT TO authenticated
  USING (personal_id = (SELECT auth.uid()));

DROP POLICY IF EXISTS codigos_select_personal ON public.codigos_acesso;
CREATE POLICY codigos_select_personal ON public.codigos_acesso FOR SELECT TO authenticated
  USING (personal_id = (SELECT auth.uid()));

DROP POLICY IF EXISTS vinculos_select_tenant ON public.vinculos;
CREATE POLICY vinculos_select_tenant ON public.vinculos FOR SELECT TO authenticated
  USING (personal_id = (SELECT auth.uid()) OR user_id = (SELECT auth.uid()));

DROP POLICY IF EXISTS app_config_select_tenant ON public.app_config;
CREATE POLICY app_config_select_tenant ON public.app_config FOR SELECT TO authenticated
  USING (personal_id = (SELECT auth.uid())
         OR (chave = 'rep_slots_dow' AND EXISTS (SELECT 1 FROM public.vinculos v
               WHERE v.user_id = (SELECT auth.uid()) AND v.personal_id = app_config.personal_id)));

DROP POLICY IF EXISTS personais_select_self_or_linked ON public.personais;
CREATE POLICY personais_select_self_or_linked ON public.personais FOR SELECT TO authenticated
  USING (user_id = (SELECT auth.uid())
         OR EXISTS (SELECT 1 FROM public.vinculos v
               WHERE v.user_id = (SELECT auth.uid()) AND v.personal_id = personais.user_id));

DROP POLICY IF EXISTS push_select_own ON public.push_inscricoes;
CREATE POLICY push_select_own ON public.push_inscricoes FOR SELECT TO authenticated
  USING (user_id = (SELECT auth.uid()));

-- ---------- escrita do Personal (exige estar em dia) ----------
DROP POLICY IF EXISTS alunos_insert_personal ON public.alunos;
CREATE POLICY alunos_insert_personal ON public.alunos FOR INSERT TO authenticated
  WITH CHECK (personal_id = (SELECT auth.uid()) AND (SELECT public.is_personal()) AND (SELECT public.personal_em_dia()));
DROP POLICY IF EXISTS alunos_update_personal ON public.alunos;
CREATE POLICY alunos_update_personal ON public.alunos FOR UPDATE TO authenticated
  USING (personal_id = (SELECT auth.uid()) AND (SELECT public.personal_em_dia()))
  WITH CHECK (personal_id = (SELECT auth.uid()) AND (SELECT public.personal_em_dia()));
DROP POLICY IF EXISTS alunos_delete_personal ON public.alunos;
CREATE POLICY alunos_delete_personal ON public.alunos FOR DELETE TO authenticated
  USING (personal_id = (SELECT auth.uid()) AND (SELECT public.personal_em_dia()));

DROP POLICY IF EXISTS vinculos_delete_personal ON public.vinculos;
CREATE POLICY vinculos_delete_personal ON public.vinculos FOR DELETE TO authenticated
  USING (personal_id = (SELECT auth.uid()) AND (SELECT public.personal_em_dia()));

-- As antigas "*_write_personal" (FOR ALL) viram três políticas com a mesma regra
DO $$
DECLARE t text; p text;
BEGIN
  FOR t, p IN SELECT * FROM (VALUES
    ('aulas','aulas_write_personal'), ('reposicoes','reposicoes_write_personal'),
    ('presencas','presencas_write_personal'), ('pagamentos','pagamentos_write_personal'),
    ('contatos','contatos_write_personal'), ('codigos_acesso','codigos_write_personal'),
    ('app_config','app_config_write_personal')) AS x(t, p)
  LOOP
    EXECUTE format('DROP POLICY IF EXISTS %I ON public.%I', p, t);
    EXECUTE format('DROP POLICY IF EXISTS %I ON public.%I', p || '_ins', t);
    EXECUTE format('DROP POLICY IF EXISTS %I ON public.%I', p || '_upd', t);
    EXECUTE format('DROP POLICY IF EXISTS %I ON public.%I', p || '_del', t);
    EXECUTE format('CREATE POLICY %I ON public.%I FOR INSERT TO authenticated WITH CHECK (personal_id = (SELECT auth.uid()) AND (SELECT public.personal_em_dia()))', p || '_ins', t);
    EXECUTE format('CREATE POLICY %I ON public.%I FOR UPDATE TO authenticated USING (personal_id = (SELECT auth.uid()) AND (SELECT public.personal_em_dia())) WITH CHECK (personal_id = (SELECT auth.uid()) AND (SELECT public.personal_em_dia()))', p || '_upd', t);
    EXECUTE format('CREATE POLICY %I ON public.%I FOR DELETE TO authenticated USING (personal_id = (SELECT auth.uid()) AND (SELECT public.personal_em_dia()))', p || '_del', t);
  END LOOP;
END $$;

-- ---------- índices ----------
CREATE INDEX IF NOT EXISTS idx_contatos_personal ON public.contatos (personal_id);
CREATE INDEX IF NOT EXISTS idx_codigos_personal ON public.codigos_acesso (personal_id);
CREATE INDEX IF NOT EXISTS idx_presencas_personal_data ON public.presencas (personal_id, data);

-- =============================================================================
-- 21. REVISÃO DE SEGURANÇA 2 (migration revisao_seguranca_2, 2026-12-02)
-- =============================================================================
-- Privilégios de tabela enxutos (anon sem tabelas; sem TRUNCATE/TRIGGER/REFERENCES),
-- registrar_presenca e agendar_reposicao com validação completa para o aluno, e
-- notificar_personal com limite de tamanho e de frequência.
-- Texto completo (substitui as versões anteriores dessas funções):
-- supabase/migrations/20261202_revisao_seguranca_2.sql

-- =====================================================================
-- 22) Crédito manual de aula (migration creditos_manuais, 2026-12-02)
-- =====================================================================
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

-- =====================================================================
-- 23) Isolamento também no UPDATE + limite de créditos manuais (migration isolamento_update, 2026-12-02)
-- =====================================================================
-- Revisão de segurança após o crédito manual (2026-12-02).
-- 1) O gatilho que amarra personal_id ao dono do aluno rodava só no INSERT. Num UPDATE, o Personal
--    conseguia trocar o aluno_id das próprias linhas para um aluno de OUTRO personal (mantendo o
--    próprio personal_id), e a linha passava a aparecer no app desse aluno. Agora o gatilho roda
--    também no UPDATE de aluno_id/personal_id: o personal_id vira o do dono do aluno e a política
--    de escrita (personal_id = auth.uid()) recusa a troca.
-- 2) Limite de 60 créditos manuais em aberto (não agendados) por aluno.

DROP TRIGGER IF EXISTS trg_sync_pid_aulas ON public.aulas;
CREATE TRIGGER trg_sync_pid_aulas BEFORE INSERT OR UPDATE OF aluno_id, personal_id ON public.aulas
  FOR EACH ROW EXECUTE FUNCTION public.sync_personal_id_from_aluno();
DROP TRIGGER IF EXISTS trg_sync_pid_codigos ON public.codigos_acesso;
CREATE TRIGGER trg_sync_pid_codigos BEFORE INSERT OR UPDATE OF aluno_id, personal_id ON public.codigos_acesso
  FOR EACH ROW EXECUTE FUNCTION public.sync_personal_id_from_aluno();
DROP TRIGGER IF EXISTS trg_sync_pid_contatos ON public.contatos;
CREATE TRIGGER trg_sync_pid_contatos BEFORE INSERT OR UPDATE OF aluno_id, personal_id ON public.contatos
  FOR EACH ROW EXECUTE FUNCTION public.sync_personal_id_from_aluno();
DROP TRIGGER IF EXISTS trg_sync_pid_pagamentos ON public.pagamentos;
CREATE TRIGGER trg_sync_pid_pagamentos BEFORE INSERT OR UPDATE OF aluno_id, personal_id ON public.pagamentos
  FOR EACH ROW EXECUTE FUNCTION public.sync_personal_id_from_aluno();
DROP TRIGGER IF EXISTS trg_sync_pid_presencas ON public.presencas;
CREATE TRIGGER trg_sync_pid_presencas BEFORE INSERT OR UPDATE OF aluno_id, personal_id ON public.presencas
  FOR EACH ROW EXECUTE FUNCTION public.sync_personal_id_from_aluno();
DROP TRIGGER IF EXISTS trg_sync_pid_reposicoes ON public.reposicoes;
CREATE TRIGGER trg_sync_pid_reposicoes BEFORE INSERT OR UPDATE OF aluno_id, personal_id ON public.reposicoes
  FOR EACH ROW EXECUTE FUNCTION public.sync_personal_id_from_aluno();
DROP TRIGGER IF EXISTS trg_sync_pid_vinculos ON public.vinculos;
CREATE TRIGGER trg_sync_pid_vinculos BEFORE INSERT OR UPDATE OF aluno_id, personal_id ON public.vinculos
  FOR EACH ROW EXECUTE FUNCTION public.sync_personal_id_from_aluno();

CREATE OR REPLACE FUNCTION public.conceder_creditos(p_aluno_id uuid, p_qtd integer, p_validade date, p_motivo text DEFAULT NULL)
RETURNS integer LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_hoje date := (now() AT TIME ZONE 'America/Sao_Paulo')::date;
  v_motivo text := nullif(btrim(coalesce(p_motivo, '')), '');
  v_abertos int;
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
  SELECT count(*) INTO v_abertos FROM public.reposicoes
  WHERE aluno_id = p_aluno_id AND origem = 'manual' AND data IS NULL AND validade >= v_hoje;
  IF v_abertos + p_qtd > 60 THEN
    RAISE EXCEPTION 'Este aluno já tem % crédito(s) em aberto. O limite é 60.', v_abertos;
  END IF;
  IF v_motivo IS NOT NULL THEN v_motivo := left(v_motivo, 80); END IF;
  INSERT INTO public.reposicoes (personal_id, aluno_id, falta_data, falta_hora, origem, validade, motivo)
  SELECT v_uid, p_aluno_id, NULL, NULL, 'manual', p_validade, v_motivo FROM generate_series(1, p_qtd);
  RETURN p_qtd;
END;
$$;
REVOKE EXECUTE ON FUNCTION public.conceder_creditos(uuid, integer, date, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.conceder_creditos(uuid, integer, date, text) TO authenticated;


-- =====================================================================
-- 24) Motivo do crédito manual só para o Personal (migration motivo_privado, 2026-12-02)
-- =====================================================================
-- O motivo do crédito manual é só do Personal (2026-12-02). O aluno vê apenas "Aula extra".
-- Antes o motivo ficava em reposicoes.motivo, e o aluno lê a própria linha de reposicoes
-- (política de SELECT e Realtime). Agora fica em creditos_motivos: só o Personal dono lê, e a
-- escrita é só pela RPC conceder_creditos (SECURITY DEFINER). Apagar o crédito apaga o motivo.
-- reposicoes.motivo passa a ficar sempre vazia (CHECK); a coluna sai numa migration futura,
-- depois que o app novo (que não lê mais a coluna) estiver no ar.

CREATE TABLE IF NOT EXISTS public.creditos_motivos (
  reposicao_id uuid PRIMARY KEY REFERENCES public.reposicoes(id) ON DELETE CASCADE,
  personal_id uuid NOT NULL,
  motivo text NOT NULL CHECK (char_length(motivo) BETWEEN 1 AND 80),
  created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS creditos_motivos_personal_idx ON public.creditos_motivos (personal_id);

ALTER TABLE public.creditos_motivos ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.creditos_motivos FROM PUBLIC, anon, authenticated;
GRANT SELECT ON public.creditos_motivos TO authenticated;
DROP POLICY IF EXISTS creditos_motivos_select_dono ON public.creditos_motivos;
CREATE POLICY creditos_motivos_select_dono ON public.creditos_motivos FOR SELECT TO authenticated
  USING (personal_id = (SELECT auth.uid()));

-- leva os motivos já gravados e esvazia a coluna antiga
INSERT INTO public.creditos_motivos (reposicao_id, personal_id, motivo)
SELECT id, personal_id, left(btrim(motivo), 80) FROM public.reposicoes
WHERE origem = 'manual' AND motivo IS NOT NULL AND btrim(motivo) <> ''
ON CONFLICT (reposicao_id) DO NOTHING;
UPDATE public.reposicoes SET motivo = NULL WHERE motivo IS NOT NULL;
ALTER TABLE public.reposicoes DROP CONSTRAINT IF EXISTS reposicoes_motivo_tamanho;
ALTER TABLE public.reposicoes DROP CONSTRAINT IF EXISTS reposicoes_motivo_vazio;
ALTER TABLE public.reposicoes ADD CONSTRAINT reposicoes_motivo_vazio CHECK (motivo IS NULL);

CREATE OR REPLACE FUNCTION public.conceder_creditos(p_aluno_id uuid, p_qtd integer, p_validade date, p_motivo text DEFAULT NULL)
RETURNS integer LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_hoje date := (now() AT TIME ZONE 'America/Sao_Paulo')::date;
  v_motivo text := nullif(btrim(coalesce(p_motivo, '')), '');
  v_abertos int;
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
  SELECT count(*) INTO v_abertos FROM public.reposicoes
  WHERE aluno_id = p_aluno_id AND origem = 'manual' AND data IS NULL AND validade >= v_hoje;
  IF v_abertos + p_qtd > 60 THEN
    RAISE EXCEPTION 'Este aluno já tem % crédito(s) em aberto. O limite é 60.', v_abertos;
  END IF;
  IF v_motivo IS NOT NULL THEN v_motivo := left(v_motivo, 80); END IF;
  -- o crédito vai para reposicoes (o aluno vê "Aula extra"); o motivo, para creditos_motivos (só o Personal)
  WITH novos AS (
    INSERT INTO public.reposicoes (personal_id, aluno_id, falta_data, falta_hora, origem, validade)
    SELECT v_uid, p_aluno_id, NULL, NULL, 'manual', p_validade FROM generate_series(1, p_qtd)
    RETURNING id
  )
  INSERT INTO public.creditos_motivos (reposicao_id, personal_id, motivo)
  SELECT id, v_uid, v_motivo FROM novos WHERE v_motivo IS NOT NULL;
  RETURN p_qtd;
END;
$$;
REVOKE EXECUTE ON FUNCTION public.conceder_creditos(uuid, integer, date, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.conceder_creditos(uuid, integer, date, text) TO authenticated;

-- 25) Revisão de segurança 4 (migrations perfil_privado_parte1 e perfil_privado_parte2, 2026-12-03)
-- Revisão de segurança 4 (2026-12-03), parte 1.
-- 1) Remove reposicoes.motivo: desde a migration motivo_privado ficava sempre vazia (o motivo do
--    crédito manual mora em creditos_motivos, que só o Personal lê). O app no ar não lê mais a coluna.
-- 2) Cria meu_perfil_personal(): o Personal lê o próprio perfil completo (inclusive teste/assinatura)
--    por esta função. A parte 2 tira do papel "authenticated" a leitura direta das colunas de
--    assinatura, para o aluno não ver o status de assinatura do Personal dele.

ALTER TABLE public.reposicoes DROP CONSTRAINT IF EXISTS reposicoes_motivo_vazio;
ALTER TABLE public.reposicoes DROP COLUMN IF EXISTS motivo;

CREATE OR REPLACE FUNCTION public.meu_perfil_personal()
RETURNS TABLE (
  user_id uuid, nome_profissional text, whatsapp text, pix_key text, piloto_ate date, ativo boolean,
  is_super_admin boolean, plano text, assinatura_ate date, assinatura_status text
)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT p.user_id, p.nome_profissional, p.whatsapp, p.pix_key, p.piloto_ate, p.ativo,
         p.is_super_admin, p.plano, p.assinatura_ate, p.assinatura_status
  FROM public.personais p
  WHERE p.user_id = auth.uid();
$$;
REVOKE EXECUTE ON FUNCTION public.meu_perfil_personal() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.meu_perfil_personal() TO authenticated;

-- Parte 2 (migration perfil_privado_parte2, aplicada em 2026-12-04, com o app novo no ar): o aluno
-- deixa de ler o status de teste/assinatura do Personal. O Personal lê o próprio perfil por
-- meu_perfil_personal(); personal_em_dia() e admin_resumo_personais() são SECURITY DEFINER.
-- Depois disto, "authenticated" só lê de personais: user_id, nome_profissional, whatsapp, pix_key.
REVOKE SELECT (piloto_ate, ativo, is_super_admin, plano, assinatura_ate, assinatura_status)
  ON public.personais FROM authenticated;

-- 26) Revisão de segurança 5 (migration revisao_seguranca_5, 2026-12-04)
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
