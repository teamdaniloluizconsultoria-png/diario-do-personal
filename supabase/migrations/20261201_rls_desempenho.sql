-- Desempenho das políticas RLS (2026-12-01) — mesmas regras, escritas para escalar
-- 1) auth.uid() / meu_aluno_id() passam a ser (SELECT ...): avaliados UMA vez por consulta, não por linha
--    (aviso auth_rls_initplan do Supabase).
-- 2) As políticas de escrita "FOR ALL" também valiam para SELECT, somando-se às de leitura
--    (aviso multiple_permissive_policies). Viram INSERT / UPDATE / DELETE separadas.
--    A leitura do Personal já era coberta pela política *_select_* (personal_id = uid), então nada muda.
-- 3) Índices por personal_id que faltavam e (personal_id, data) em presencas (o app passou a ler só
--    os últimos meses de presença).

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
