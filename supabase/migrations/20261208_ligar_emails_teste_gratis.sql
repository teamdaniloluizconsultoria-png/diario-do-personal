-- Liga o envio diário dos e-mails do teste grátis (aprovado pelo Danilo em 2026-12-08).
-- 12:00 UTC = 09:00 em São Paulo. Aplicado direto pelo SQL (cron.schedule não é DDL).
SELECT cron.schedule('emails-teste-gratis', '0 12 * * *', $$SELECT public.emails_teste_do_dia()$$);
