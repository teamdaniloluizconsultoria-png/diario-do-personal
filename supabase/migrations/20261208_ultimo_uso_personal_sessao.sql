-- Também conta a última renovação de sessão (auth.sessions) como uso: um app antigo em cache, sem registrar_uso, não fica "parado".
CREATE OR REPLACE FUNCTION public._personais_inativos(p_dias int DEFAULT 7)
RETURNS TABLE(user_id uuid, dias_sem_uso int) LANGUAGE sql STABLE SECURITY DEFINER SET search_path TO 'public' AS $$
  WITH uso AS (
    SELECT p.user_id, p.aviso_inativo_em,
           greatest(p.ultimo_uso_em,
             (SELECT max(greatest(s.refreshed_at::timestamptz, s.updated_at::timestamptz)) FROM auth.sessions s WHERE s.user_id = p.user_id)) AS ultimo
      FROM public.personais p JOIN auth.users u ON u.id = p.user_id
     WHERE coalesce(p.is_super_admin, false) = false
       AND coalesce(p.ativo, true) = true
       AND u.email_confirmed_at IS NOT NULL
  )
  SELECT uso.user_id, (extract(epoch FROM now() - uso.ultimo) / 86400)::int
    FROM uso
   WHERE uso.ultimo < now() - make_interval(days => p_dias)
     AND (uso.aviso_inativo_em IS NULL OR uso.aviso_inativo_em < uso.ultimo)
     AND public._personal_ativo(uso.user_id);
$$;
REVOKE EXECUTE ON FUNCTION public._personais_inativos(int) FROM PUBLIC, anon, authenticated;
