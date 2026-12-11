# Mudança do banco para São Paulo — FEITA em 2026-12-11

**Resultado:** projeto `rncrapyjszmyokpiuaks` (sa-east-1) no ar desde 11/12/2026 ~11h15 (Brasília). Dados conferidos tabela por tabela, teste de ponta a ponta aprovado, e-mail e webhook da Kiwify apontando para o projeto novo, 4 jobs do cron recriados. O projeto antigo `jiudjwiicarrzrcpdknt` ficou congelado (sem escrita do app e sem cron) como cópia de segurança.

---

## Plano original

**Pedido do Danilo (2026-12-08):** deixar o app mais rápido mudando o Supabase de `us-east-1` (EUA) para
`sa-east-1` (São Paulo). Hoje cada requisição leva ~0,2–0,4 s; em São Paulo, ~0,02–0,05 s
(app abre em ~0,2 s em vez de ~0,7 s; toques respondem em < 0,1 s). Ele quer **extremamente bem feito**,
sem se preocupar com custo de tokens. O Supabase não muda a região de um projeto existente:
é preciso criar um projeto novo e migrar tudo.

## Passos do Danilo (painel, ~20 min — guiar um por um)
1. Criar projeto novo no Supabase, região **South America (São Paulo)**, plano grátis (permite 2 projetos).
2. Liberar o acesso do conector do Supabase ao projeto novo.
3. Cadastrar os secrets das Edge Functions (valores só ele tem; **nunca** pedir no chat nem commitar):
   `WEBHOOK_KEY`, `RESEND_API_KEY`, `EMAIL_FROM`, `EMAIL_REPLY_TO`, `KIWIFY_TOKEN`,
   `KIWIFY_EXIGIR_ASSINATURA`, `KIWIFY_PRODUTO_ANUAL` (se houver). Aproveitar para corrigir o
   `EMAIL_REPLY_TO` (em 2026-12-08 estava fora do formato e o Resend recusava com 422).
4. Auth no painel novo: SMTP do Resend (`smtp.resend.com`, 465, usuário `resend`, remetente
   `contato@diariodopersonal.com.br`), Site URL e Redirect URL (`https://www.diariodopersonal.com.br/login/` e `/login/**`),
   "Confirm email" ligado, modelos de e-mail de `/supabase/templates/` (confirmar-email e redefinir-senha).
5. Na Kiwify: trocar a URL do webhook para o projeto novo (mesma `?key=`).

## Passos do Claude (checklist)
1. **Inventário** do projeto atual: tabelas e contagem de linhas, colunas, RLS/políticas, grants por coluna
   (`personais`), funções/RPCs e seus grants (`anon` só em `convite_personal_dias`), gatilhos (inclusive em
   `auth.users`), Realtime/`REPLICA IDENTITY FULL`, extensões (`pg_cron`, `pg_net`), jobs do cron
   (`aviso-vencimentos-do-dia`, `lembretes-alunos`, `emails-teste-gratis`), segredos do Vault
   (`webhook_key`, `vapid_public_key`, `vapid_private_key` — copiar sem expor no chat nem no repo),
   default privileges.
2. Aplicar o schema no projeto novo (a partir das migrations + `supabase-schema.sql`, conferindo contra o inventário).
3. Copiar os dados, **incluindo `auth.users`/`auth.identities` com o hash das senhas** (ninguém cria conta de novo).
   Desligar gatilhos de e-mail/boas-vindas durante a cópia para não disparar e-mails.
4. Publicar as Edge Functions `kiwify-webhook`, `emails-personal`, `push-personal` (`verify_jwt = false`).
5. Conferir: contagem de linhas igual, políticas iguais, advisors (segurança e performance) limpos como antes.
6. Testar uma cópia do app apontando para o projeto novo (Personal e aluno: login, presença, reposição,
   pagamento, avisos push, e-mails em modo prévia, webhook com evento de teste).
7. **Virada à noite:** trocar `SUPABASE_URL`/chave publishable (com o hash SRI intacto) em `/login/index.html`
   e onde mais aparecer; CSP (`connect-src`); CLAUDE.md e `supabase-schema.sql`. Copiar de novo os dados
   alterados entre o teste e a virada.
8. Manter o projeto antigo intacto alguns dias para voltar em minutos se algo falhar; depois apagar
   (só com OK do Danilo).
9. Avisar: todo mundo precisa entrar de novo uma vez; quem ativou avisos no celular pode precisar ativar de novo.
10. Relatório final para o Danilo.
