-- O aluno vinculado passa a ler também 'lembretes_alunos' (quais lembretes o Personal deixou ligados:
-- {"aula","credito","mensalidade"}, só true/false). Assim o app do aluno não pede "Ativar lembretes"
-- quando o Personal desligou todos, e o texto lista só os lembretes que vão chegar.
-- Continua igual: o aluno não lê nenhuma outra chave (feed, marcas de envio etc.) nem de outro Personal.
DROP POLICY IF EXISTS app_config_select_tenant ON public.app_config;
CREATE POLICY app_config_select_tenant ON public.app_config
  FOR SELECT TO authenticated
  USING (
    personal_id = (SELECT auth.uid())
    OR (
      chave = ANY (ARRAY['rep_slots_dow'::text, 'vagas_horario'::text, 'lembretes_alunos'::text])
      AND EXISTS (
        SELECT 1 FROM public.vinculos v
        WHERE v.user_id = (SELECT auth.uid()) AND v.personal_id = app_config.personal_id
      )
    )
  );
