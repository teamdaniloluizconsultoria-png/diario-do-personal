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
