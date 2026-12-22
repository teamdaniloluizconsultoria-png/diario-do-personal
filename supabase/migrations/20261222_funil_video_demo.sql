-- Contagem anônima: etapas do vídeo do site e da demonstração (/demo/) — 2026-12-22
ALTER TABLE public.funil_site DROP CONSTRAINT IF EXISTS funil_site_etapa_check;
ALTER TABLE public.funil_site ADD CONSTRAINT funil_site_etapa_check
  CHECK (etapa IN ('visita','ficou','video','video_meio','video_fim','demo','tour','conta_demo','clique','cadastro','digitou','tentou','erro','criou','criou_demo'));

CREATE OR REPLACE FUNCTION public.contar_funil(p_etapa text, p_origem text)
RETURNS void
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
  v_ip text := public._ip_requisicao();
  k_ip text := CASE WHEN v_ip IS NULL THEN NULL ELSE 'funil:ip:' || v_ip END;
  v_orig text := CASE WHEN p_origem IN ('ads','meta','google','wa','convite','direto') THEN p_origem ELSE 'outro' END;
BEGIN
  IF p_etapa IS NULL OR p_etapa NOT IN ('visita','ficou','video','video_meio','video_fim','demo','tour','conta_demo','clique','cadastro','digitou','tentou','erro','criou','criou_demo') THEN RETURN; END IF;
  -- no máximo 120 contagens a cada 15 min pela mesma rede (no 4G muita gente sai pelo mesmo IP);
  -- o IP fica só na tabela do limite, sem ligação com a contagem, e é apagado após 1 dia
  IF public._codigo_bloqueado(k_ip, 120) THEN RETURN; END IF;
  PERFORM public._registrar_tentativa(ARRAY[k_ip]);
  INSERT INTO public.funil_site AS f (dia, etapa, origem, total)
  VALUES ((now() AT TIME ZONE 'America/Sao_Paulo')::date, p_etapa, v_orig, 1)
  ON CONFLICT (dia, etapa, origem) DO UPDATE SET total = f.total + 1;
END;
$$;
REVOKE EXECUTE ON FUNCTION public.contar_funil(text, text) FROM PUBLIC;
GRANT EXECUTE ON FUNCTION public.contar_funil(text, text) TO anon, authenticated;
