-- Link de convite para Personais com teste grátis maior (ex.: 30 dias) — 2026-12-05
-- O administrador envia o link /login/?convite=<CÓDIGO>. Quem cria a conta de Personal por esse link ganha os dias
-- do convite (ex.: 30) em vez dos 7 dias normais. O código NÃO fica no repositório (ele é público): é criado direto
-- no banco pelo administrador, por exemplo:
--   INSERT INTO public.convites_personal (codigo, dias, descricao) VALUES ('<CÓDIGO>', 30, 'Convite 30 dias');
--
--   * convites_personal: os códigos (dias, ativo, validade e limite de usos opcionais, quantos já usaram).
--     Só o servidor lê e grava; o app usa as funções abaixo.
--   * personais.convite: o código usado no cadastro (só o painel do administrador vê; o Personal não lê a coluna).
--   * convite_personal_dias(código): a tela de cadastro (ainda sem login) confere o convite e mostra "30 dias grátis".
--     Única função liberada para anon, de propósito: devolve só o número de dias de um convite ativo (ou nada).
--   * O cadastro (handle_new_personal_user e criar_perfil_personal) lê o convite dos dados da conta
--     (raw_user_meta_data->>'convite'), confere no servidor e conta o uso. Convite inválido ou desativado = 7 dias.
--     Um erro no convite nunca impede o cadastro.
--   * Regra de convite válido: ativo, dentro da validade (se houver) e abaixo do limite de usos (se houver).
--     Ela aparece em convite_personal_dias e em _usar_convite: ao mudar uma, mudar a outra.

-- 1) Convites
CREATE TABLE IF NOT EXISTS public.convites_personal (
  codigo text PRIMARY KEY CHECK (codigo ~ '^[A-Z0-9][A-Z0-9-]{5,39}$'),
  dias integer NOT NULL CHECK (dias BETWEEN 1 AND 90),
  ativo boolean NOT NULL DEFAULT true,
  expira_em date,
  max_usos integer CHECK (max_usos IS NULL OR max_usos > 0),
  usos integer NOT NULL DEFAULT 0,
  descricao text CHECK (descricao IS NULL OR length(descricao) <= 80),
  criado_em timestamptz NOT NULL DEFAULT now()
);
ALTER TABLE public.convites_personal ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON public.convites_personal FROM PUBLIC, anon, authenticated;
GRANT SELECT, INSERT, UPDATE, DELETE ON public.convites_personal TO service_role;

-- 2) Código usado no cadastro. personais usa privilégio por coluna: authenticated não recebe esta coluna.
ALTER TABLE public.personais ADD COLUMN IF NOT EXISTS convite text;

-- 3) Conta um uso do convite e devolve os dias (null se não existe, está desativado, venceu ou esgotou)
CREATE OR REPLACE FUNCTION public._usar_convite(p_codigo text)
RETURNS integer
LANGUAGE plpgsql SET search_path = public AS $$
DECLARE
  v_dias integer;
BEGIN
  IF p_codigo IS NULL OR length(p_codigo) > 60 THEN
    RETURN NULL;
  END IF;
  UPDATE public.convites_personal c
     SET usos = c.usos + 1
   WHERE c.codigo = upper(btrim(p_codigo))
     AND c.ativo
     AND (c.expira_em IS NULL OR c.expira_em >= (now() AT TIME ZONE 'America/Sao_Paulo')::date)
     AND (c.max_usos IS NULL OR c.usos < c.max_usos)
  RETURNING c.dias INTO v_dias;
  RETURN v_dias;
END;
$$;
REVOKE EXECUTE ON FUNCTION public._usar_convite(text) FROM PUBLIC, anon, authenticated;

-- 4) Tela de cadastro: quantos dias o convite dá (null = convite inválido; o cadastro segue com 7 dias)
CREATE OR REPLACE FUNCTION public.convite_personal_dias(p_codigo text)
RETURNS integer
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT c.dias
  FROM public.convites_personal c
  WHERE p_codigo IS NOT NULL AND length(p_codigo) <= 60
    AND c.codigo = upper(btrim(p_codigo))
    AND c.ativo
    AND (c.expira_em IS NULL OR c.expira_em >= (now() AT TIME ZONE 'America/Sao_Paulo')::date)
    AND (c.max_usos IS NULL OR c.usos < c.max_usos);
$$;
REVOKE EXECUTE ON FUNCTION public.convite_personal_dias(text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.convite_personal_dias(text) TO anon, authenticated;

-- 5) Cadastro pelo gatilho de auth.users (caminho normal): + convite
CREATE OR REPLACE FUNCTION public.handle_new_personal_user()
RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_conv text;
  v_dias integer;
BEGIN
  IF COALESCE(NEW.raw_user_meta_data->>'role', '') = 'personal' THEN
    v_conv := NULLIF(upper(btrim(left(COALESCE(NEW.raw_user_meta_data->>'convite', ''), 60))), '');
    IF v_conv IS NOT NULL AND NOT EXISTS (SELECT 1 FROM public.personais WHERE user_id = NEW.id) THEN
      BEGIN
        v_dias := public._usar_convite(v_conv);
      EXCEPTION WHEN others THEN
        v_dias := NULL;
      END;
    END IF;
    INSERT INTO public.personais (user_id, nome_profissional, whatsapp, pix_key, piloto_ate, ativo, is_super_admin, convite)
    VALUES (
      NEW.id,
      COALESCE(NULLIF(left(trim(NEW.raw_user_meta_data->>'nome_profissional'), 80), ''), 'Personal Trainer'),
      left(regexp_replace(COALESCE(NEW.raw_user_meta_data->>'whatsapp', ''), '\D', '', 'g'), 15),
      left(COALESCE(trim(NEW.raw_user_meta_data->>'pix_key'), ''), 140),
      ((now() AT TIME ZONE 'America/Sao_Paulo')::date + COALESCE(v_dias, 7)),
      true,
      false,
      CASE WHEN v_dias IS NOT NULL THEN v_conv END
    )
    ON CONFLICT (user_id) DO NOTHING;
  END IF;
  RETURN NEW;
END;
$$;
REVOKE EXECUTE ON FUNCTION public.handle_new_personal_user() FROM PUBLIC, anon, authenticated;

-- 6) Cadastro pelo app (caminho de reserva, depois do login): + convite gravado nos dados da conta
CREATE OR REPLACE FUNCTION public.criar_perfil_personal(p_nome_profissional text, p_whatsapp text, p_pix_key text)
RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_uid uuid := auth.uid();
  v_conv text;
  v_dias integer;
BEGIN
  IF v_uid IS NULL THEN RAISE EXCEPTION 'Usuário não autenticado.'; END IF;
  IF EXISTS (SELECT 1 FROM public.vinculos WHERE user_id = v_uid) THEN RAISE EXCEPTION 'Esta conta já está vinculada como aluno.'; END IF;
  IF EXISTS (SELECT 1 FROM public.personais WHERE user_id = v_uid) THEN RETURN; END IF;
  SELECT NULLIF(upper(btrim(left(COALESCE(u.raw_user_meta_data->>'convite', ''), 60))), '') INTO v_conv
  FROM auth.users u WHERE u.id = v_uid;
  IF v_conv IS NOT NULL THEN
    BEGIN
      v_dias := public._usar_convite(v_conv);
    EXCEPTION WHEN others THEN
      v_dias := NULL;
    END;
  END IF;
  INSERT INTO public.personais (user_id, nome_profissional, whatsapp, pix_key, piloto_ate, ativo, is_super_admin, convite)
  VALUES (
    v_uid,
    COALESCE(NULLIF(left(trim(p_nome_profissional), 80), ''), 'Personal Trainer'),
    left(regexp_replace(COALESCE(p_whatsapp, ''), '\D', '', 'g'), 15),
    left(COALESCE(trim(p_pix_key), ''), 140),
    ((now() AT TIME ZONE 'America/Sao_Paulo')::date + COALESCE(v_dias, 7)),
    true,
    false,
    CASE WHEN v_dias IS NOT NULL THEN v_conv END
  )
  ON CONFLICT (user_id) DO NOTHING;
END;
$$;
REVOKE EXECUTE ON FUNCTION public.criar_perfil_personal(text, text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.criar_perfil_personal(text, text, text) TO authenticated;

-- 7) Painel 📊 Personais: lista de convites e ligar/desligar (só o administrador principal)
CREATE OR REPLACE FUNCTION public.admin_convites()
RETURNS TABLE(codigo text, dias integer, ativo boolean, expira_em date, max_usos integer, usos integer,
              descricao text, criado_em timestamptz, assinantes bigint)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.personais pa WHERE pa.user_id = auth.uid() AND pa.is_super_admin = true) THEN
    RAISE EXCEPTION 'Acesso restrito ao administrador principal.';
  END IF;
  RETURN QUERY
  SELECT c.codigo, c.dias, c.ativo, c.expira_em, c.max_usos, c.usos, c.descricao, c.criado_em,
         (SELECT count(*) FROM public.personais p
            WHERE p.convite = c.codigo AND p.assinatura_ate >= (now() AT TIME ZONE 'America/Sao_Paulo')::date)
  FROM public.convites_personal c
  ORDER BY c.criado_em DESC;
END;
$$;
REVOKE EXECUTE ON FUNCTION public.admin_convites() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_convites() TO authenticated;

CREATE OR REPLACE FUNCTION public.admin_convite_ativo(p_codigo text, p_ativo boolean)
RETURNS boolean
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.personais pa WHERE pa.user_id = auth.uid() AND pa.is_super_admin = true) THEN
    RAISE EXCEPTION 'Acesso restrito ao administrador principal.';
  END IF;
  UPDATE public.convites_personal SET ativo = COALESCE(p_ativo, false)
   WHERE codigo = upper(btrim(COALESCE(p_codigo, '')));
  RETURN FOUND;
END;
$$;
REVOKE EXECUTE ON FUNCTION public.admin_convite_ativo(text, boolean) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_convite_ativo(text, boolean) TO authenticated;

-- 8) Funil do painel: + o convite usado no cadastro (o tipo de retorno mudou, por isso DROP + CREATE)
DROP FUNCTION IF EXISTS public.admin_funil_personais();
CREATE FUNCTION public.admin_funil_personais()
RETURNS TABLE(user_id uuid, nome_profissional text, whatsapp text, created_at timestamptz, email_confirmado boolean,
              total_alunos bigint, total_aulas bigint, alunos_no_app bigint,
              piloto_ate date, assinatura_ate date, plano text, ativo boolean, is_super_admin boolean,
              alunos_com_whats bigint, alunos_convidados bigint,
              app_instalado boolean, avisos_ativos boolean, reposicao_liberada boolean,
              perfil_completo boolean, convite text)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public AS $$
BEGIN
  IF NOT EXISTS (SELECT 1 FROM public.personais pa WHERE pa.user_id = auth.uid() AND pa.is_super_admin = true) THEN
    RAISE EXCEPTION 'Acesso restrito ao administrador principal.';
  END IF;
  RETURN QUERY
  SELECT p.user_id, p.nome_profissional, p.whatsapp, p.created_at, (u.email_confirmed_at IS NOT NULL),
         (SELECT count(*) FROM public.alunos a WHERE a.personal_id = p.user_id),
         (SELECT count(*) FROM public.aulas au WHERE au.personal_id = p.user_id),
         (SELECT count(DISTINCT v.aluno_id) FROM public.vinculos v WHERE v.personal_id = p.user_id),
         p.piloto_ate, p.assinatura_ate, p.plano, p.ativo, p.is_super_admin,
         (SELECT count(*) FROM public.alunos a
            WHERE a.personal_id = p.user_id
              AND EXISTS (SELECT 1 FROM public.contatos ct WHERE ct.aluno_id = a.id AND coalesce(btrim(ct.telefone), '') <> '')),
         (SELECT count(*) FROM public.alunos a
            WHERE a.personal_id = p.user_id
              AND (a.convite_em IS NOT NULL OR EXISTS (SELECT 1 FROM public.vinculos v2 WHERE v2.aluno_id = a.id))),
         EXISTS (SELECT 1 FROM public.metas_concluidas m WHERE m.user_id = p.user_id AND m.meta = 'app_instalado'),
         EXISTS (SELECT 1 FROM public.push_inscricoes ps WHERE ps.user_id = p.user_id),
         public._tem_horario_reposicao(p.user_id),
         (coalesce(btrim(p.whatsapp), '') <> '' AND coalesce(btrim(p.pix_key), '') <> ''),
         p.convite
  FROM public.personais p LEFT JOIN auth.users u ON u.id = p.user_id
  ORDER BY p.is_super_admin DESC, p.created_at DESC;
END;
$$;
REVOKE EXECUTE ON FUNCTION public.admin_funil_personais() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_funil_personais() TO authenticated;

-- 9) E-mail de boas-vindas com os dias certos do teste (7 ou os do convite)
DROP FUNCTION IF EXISTS public.personal_para_email(uuid, text);
CREATE FUNCTION public.personal_para_email(p_user_id uuid DEFAULT NULL, p_email text DEFAULT NULL)
RETURNS TABLE(user_id uuid, email text, nome_profissional text, piloto_ate date, plano text, assinatura_ate date,
              is_super_admin boolean, email_boas_vindas_em timestamptz, email_assinatura_em timestamptz,
              dias_teste integer)
LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public AS $$
  SELECT p.user_id, u.email::text, p.nome_profissional, p.piloto_ate, p.plano, p.assinatura_ate,
         p.is_super_admin, p.email_boas_vindas_em, p.email_assinatura_em,
         (p.piloto_ate - (p.created_at AT TIME ZONE 'America/Sao_Paulo')::date)
  FROM public.personais p JOIN auth.users u ON u.id = p.user_id
  WHERE (p_user_id IS NOT NULL AND p.user_id = p_user_id)
     OR (p_email IS NOT NULL AND lower(u.email) = lower(trim(p_email)))
  LIMIT 1;
$$;
REVOKE EXECUTE ON FUNCTION public.personal_para_email(uuid, text) FROM PUBLIC, anon, authenticated;
GRANT EXECUTE ON FUNCTION public.personal_para_email(uuid, text) TO service_role;
