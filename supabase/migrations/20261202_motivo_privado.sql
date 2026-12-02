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
