-- Último uso do app pelo Personal + aviso automático depois de 7 dias sem abrir (2026-12-08, pedido do Danilo).
-- Guarda só QUANDO o Personal abriu o app pela última vez (não o que ele fez).

ALTER TABLE public.personais ADD COLUMN IF NOT EXISTS ultimo_uso_em timestamptz;
ALTER TABLE public.personais ADD COLUMN IF NOT EXISTS aviso_inativo_em timestamptz;

-- Ponto de partida: a última renovação de sessão (auth.sessions) ou o último login; senão, o cadastro.
UPDATE public.personais p
   SET ultimo_uso_em = greatest(
         p.created_at,
         (SELECT max(greatest(s.refreshed_at::timestamptz, s.updated_at::timestamptz, s.created_at::timestamptz)) FROM auth.sessions s WHERE s.user_id = p.user_id),
         (SELECT u.last_sign_in_at FROM auth.users u WHERE u.id = p.user_id))
 WHERE p.ultimo_uso_em IS NULL;

-- Chamada pelo app ao abrir/voltar (no máximo 1 gravação por hora). Só faz algo para Personal.
CREATE OR REPLACE FUNCTION public.registrar_uso()
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public' AS $$
BEGIN
  UPDATE public.personais
     SET ultimo_uso_em = now()
   WHERE user_id = (SELECT auth.uid())
     AND (ultimo_uso_em IS NULL OR ultimo_uso_em < now() - interval '1 hour');
END;
$$;
REVOKE EXECUTE ON FUNCTION public.registrar_uso() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.registrar_uso() TO authenticated;

-- Quem deve receber o aviso: 7+ dias sem abrir, com acesso em dia (teste ou assinatura), e-mail confirmado,
-- nunca o administrador, e um aviso só por período parado (aviso_inativo_em anterior ao último uso).
CREATE OR REPLACE FUNCTION public._personais_inativos(p_dias int DEFAULT 7)
RETURNS TABLE(user_id uuid, dias_sem_uso int) LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'public' AS $$
  SELECT p.user_id, (extract(epoch FROM now() - p.ultimo_uso_em) / 86400)::int
    FROM public.personais p JOIN auth.users u ON u.id = p.user_id
   WHERE p.ultimo_uso_em < now() - make_interval(days => p_dias)
     AND (p.aviso_inativo_em IS NULL OR p.aviso_inativo_em < p.ultimo_uso_em)
     AND coalesce(p.is_super_admin, false) = false
     AND coalesce(p.ativo, true) = true
     AND u.email_confirmed_at IS NOT NULL
     AND public._personal_ativo(p.user_id);
$$;
REVOKE EXECUTE ON FUNCTION public._personais_inativos(int) FROM PUBLIC, anon, authenticated;

-- Envia o aviso (notificação no celular + e-mail) e marca para não repetir.
CREATE OR REPLACE FUNCTION public.avisos_personais_inativos()
RETURNS int LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public' AS $$
DECLARE r record; v_n int := 0;
BEGIN
  FOR r IN SELECT * FROM public._personais_inativos(7) LOOP
    UPDATE public.personais SET aviso_inativo_em = now() WHERE user_id = r.user_id;
    PERFORM public._disparar_push(r.user_id, 'Sua agenda está te esperando 📅',
      'Não abandone sua agenda: a gestão dos seus alunos na palma da mão. Toque para voltar ao Diário do Personal.',
      'inativo', '/login/');
    PERFORM public._pedir_email(r.user_id, 'inativo');
    v_n := v_n + 1;
  END LOOP;
  RETURN v_n;
END;
$$;
REVOKE EXECUTE ON FUNCTION public.avisos_personais_inativos() FROM PUBLIC, anon, authenticated;

-- Todo dia às 10:00 em São Paulo (13:00 UTC).
SELECT cron.schedule('avisos-personais-inativos', '0 13 * * *', $c$SELECT public.avisos_personais_inativos()$c$);

-- Painel 📊 Personais: nova coluna ultimo_uso_em.
DROP FUNCTION IF EXISTS public.admin_funil_personais();
CREATE FUNCTION public.admin_funil_personais()
 RETURNS TABLE(user_id uuid, nome_profissional text, whatsapp text, created_at timestamp with time zone, email_confirmado boolean, total_alunos bigint, total_aulas bigint, alunos_no_app bigint, piloto_ate date, assinatura_ate date, plano text, ativo boolean, is_super_admin boolean, alunos_com_whats bigint, alunos_convidados bigint, app_instalado boolean, avisos_ativos boolean, reposicao_liberada boolean, perfil_completo boolean, convite text, ultimo_uso_em timestamptz)
 LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'public'
AS $function$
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
         p.convite,
         p.ultimo_uso_em
  FROM public.personais p LEFT JOIN auth.users u ON u.id = p.user_id
  ORDER BY p.is_super_admin DESC, p.created_at DESC;
END;
$function$;
REVOKE EXECUTE ON FUNCTION public.admin_funil_personais() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.admin_funil_personais() TO authenticated;
