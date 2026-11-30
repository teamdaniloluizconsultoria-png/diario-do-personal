# CLAUDE.md — Diário do Personal

## 1. Visão Geral do Projeto
- **Produto:** Diário do Personal (*Gestão & Performance*) — SaaS Web/PWA para Personal Trainers presenciais com agenda cheia.
- **Bordão oficial:** *"Quem trabalha por hora, não tem tempo pra perder!"*
- **Domínio:** `https://www.diariodopersonal.com.br` (GitHub Pages via repositório `teamdaniloluizconsultoria-png/diario-do-personal`, com `CNAME`).
- **Estrutura de Arquivos:**
  - `/index.html` — Site institucional / Página de vendas para tráfego pago (HTML5 + CSS3 + JS Vanilla estático, sem dependência do Supabase).
  - `/login/index.html` — Aplicação Web / PWA completa (Visão do Personal + Visão do Aluno + Aba Super Admin).
  - `/apple-touch-icon.png` e `/login/apple-touch-icon.png` — Ícone PNG 180×180 para iOS "Adicionar à Tela de Início".
  - `/supabase-schema.sql` — Schema consolidado do banco (tabelas, triggers, RLS, Realtime e RPCs). A seção 8 lista objetos legados que ainda existem em produção.
  - `/index-*.html` — Versões antigas da página de vendas guardadas como backup (não são servidas por links do site).

---

## 2. Stack e Diretrizes Técnicas Obrigatórias
- **Frontend:** HTML5 + CSS3 + JavaScript Vanilla em **arquivo único por rota** (`/index.html` e `/login/index.html`). **Zero build tools** (sem React, Vite, npm ou bundlers, para deploy imediato no GitHub Pages).
- **Backend:** Supabase (`@supabase/supabase-js@2` via CDN).
  - `SUPABASE_URL`: `https://jiudjwiicarrzrcpdknt.supabase.co`
  - `SUPABASE_KEY` (Publishable): `sb_publishable_dnbpFKVkeng3AqfffTNLQg_kXT3C5qQ`
  - Projeto Supabase acessível via MCP (`project_id = jiudjwiicarrzrcpdknt`). Mudanças de banco devem ser feitas como migration e refletidas em `/supabase-schema.sql`.
- **Regras de UI/JS:**
  - **Nunca** usar `alert()` ou `confirm()` nativos do navegador; usar sempre o modal customizado `showMsg(txt, onOk)`.
  - **Nunca** abreviar código ao editar os arquivos HTML; manter tudo funcional e autocontido.
  - Sempre prevenir overflow horizontal no iOS Safari (`overflow-x: clip`, `minmax(0, 1fr)` nos CSS Grids, `font-size: 16px` em `input, select` para impedir auto-zoom no iPhone).
  - Sempre atualizar o `<header>` mantendo `top: 0; padding-top: calc(env(safe-area-inset-top, 0px) + 8px);` para não criar faixa esfumaçada na barra de status do iOS PWA.

---

## 3. Identidade Visual & Design System ("iOS Precision & Performance")
- **Estilo:** Apple iOS Liquid Glass (`backdrop-filter: blur(24px) saturate(180%)`), bordas especulares e dock inferior flutuante em pílula.
- **Tipografia:** `-apple-system, BlinkMacSystemFont, "SF Pro Text", "SF Pro Display", "Helvetica Neue", system-ui, sans-serif` + `font-variant-numeric: tabular-nums` para horários e valores.
- **Cores Modo Claro (Padrão):**
  - Fundo: `#F2F2F7` | Superfície Glass: `rgba(255,255,255,.78)` | Sólida: `#FFFFFF`
  - Texto Principal (Obsidian Ink): `#111318` | Secundário (Slate Quartz): `#6E6E73`
  - Acento Principal (Volt Emerald): `#10B981` (`#059669` escuro) | Botão Primário: `#111318` com texto `#FFFFFF`
  - Semânticas: Presente/Pago `#16A34A` (`#DCFCE7`) | Falta Avisada `#D97706` (`#FEF3C7`) | Faltou/Atrasado `#DC2626` (`#FEE2E2`)
- **Cores Modo Escuro:**
  - Fundo: `#0B0D11` | Superfície Glass: `rgba(24,27,34,.74)` | Sólida: `#1C1F26`
  - Texto: `#F5F5F7` | Secundário: `#98989F` | Botão Primário: `#10B981` com texto `#051B11`
- **Alternância de Tema:** Botão discreto com ícone de sol no canto superior direito, persistido em `localStorage` (`diario_personal_theme`).
- **Logotipo Oficial (Pulse Mark SVG):**
  - Squircle branco/prateado com "D" em `#111318` e ponteiro/check verde esmeralda `#10B981`.
  - Classe `.pulse-clock-hand` gira 360° no sentido horário (`0.95s` com `cubic-bezier(.22,1,.36,1)`) a cada `10s` (`@keyframes clockSweep10s`).
  - Fica posicionado no **canto superior esquerdo do cabeçalho** (tanto na Visão do Personal quanto na Visão do Aluno) e no topo dos cards de Login/Cadastro. **Não** colocar logo no menu inferior.

---

## 4. Arquitetura Multi-Tenant (Multi-Personal) e Segurança
- **Isolamento estrito:** Todo dado de negócio pertence a um `personal_id` (`uuid` referenciando `auth.users.id`).
- **Tabelas no Supabase (`public`):**
  - `personais` (`user_id` PK, `nome_profissional`, `whatsapp`, `pix_key`, `piloto_ate`, `ativo`, `is_super_admin`, `created_at`)
  - `alunos` (`id`, `personal_id`, `nome`, `tipo`, `valor`, `venc`)
  - `aulas` (`id`, `personal_id`, `aluno_id`, `dow`, `hora`)
  - `reposicoes` (`id`, `personal_id`, `aluno_id`, `falta_data`, `falta_hora`, `data`, `hora`)
  - `presencas` (`personal_id`, `aluno_id`, `data`, `hora`, `status`, `is_reposicao`)
  - `pagamentos` (`personal_id`, `aluno_id`, `mes`)
  - `vinculos` (`user_id`, `aluno_id`, `personal_id`)
  - `contatos` (`personal_id`, `aluno_id`, `telefone`)
  - `codigos_acesso` (`personal_id`, `aluno_id`, `codigo`) — código único de 6 dígitos gerado automaticamente pelo trigger `after_aluno_insert` (`trg_gerar_codigo_aluno`) ao criar aluno.
  - `app_config` (`personal_id`, `chave`, `valor`, PK `(personal_id, chave)`) — armazena `rep_slots_dow` (horários de reposição por dia da semana) e `aluno_feed` (últimas 40 notificações).
  - `admins` — **legado** da versão single-tenant (substituído por `personais.is_super_admin`); não usado pelo front.
- **RLS + Triggers:**
  - Trigger `sync_personal_id_from_aluno` garante `personal_id` consistente em todas as tabelas filhas.
  - Trigger `handle_new_personal_user` em `auth.users` cria automaticamente o perfil em `personais` quando `raw_user_meta_data->>'role' = 'personal'`.
  - Alunos **nunca** leem dados de outros alunos nem de outros personais; a disponibilidade de horários do personal é exposta de forma anônima (apenas data/hora) pela RPC `agenda_ocupacao_personal()`.
- **Tempo Real:** `REPLICA IDENTITY FULL` + `supabase_realtime` ativo nas tabelas + listener `postgres_changes` no front + refresh em `visibilitychange`/`focus` + polling fallback de `8s`.

---

## 5. Regras de Negócio Implementadas (Preservar)
1. **Visão do Personal:**
   - Cabeçalho exibe: `[Logo]` + `GESTÃO & PERFORMANCE` + `Diário do Personal`.
   - **Agenda:** Marcação em 1 toque (`Presente`, `Faltou`, `Falta avisada`) + painel para liberar horários disponíveis de reposição por dia da semana.
   - **Alunos:** Card de edição do próprio Perfil Profissional (`Nome`, `WhatsApp`, `Chave Pix`), cadastro/edição de alunos, grade semanal, código de 6 dígitos e botão rápido de WhatsApp.
   - **Reposições:**
     - `A agendar`: Lista faltas avisadas ainda ativas (`isPendAtiva(r)` cruza `reposicoes` com `presencas` para sumir em tempo real se o aluno cancelar o aviso de falta).
     - **Swipe para a esquerda** em `A agendar` oculta o card **apenas visualmente da tela do Personal** (`localStorage`), mantendo o crédito ativo no banco pelos 15 dias do aluno.
     - `Agendadas`: Mostra reposições marcadas e permite desmarcar.
   - **Pagamentos:** Soma de `Recebido no mês` vs `Em aberto`, ordenação por urgência/atraso e botão `Cobrar no WhatsApp` com mensagem pronta.
   - **Últimas Atualizações (`🕒` flutuante):** Sincronizado via `notificar_personal` + `detectChanges`. **Não possui botão de limpar**, apenas **Marcar como visualizado** / **Marcar tudo como visualizado**.
   - **Aba Exclusiva Super Admin (`📊 Personais`):** Visível apenas quando `is_super_admin = true` (Danilo), chamando `admin_resumo_personais()` para listar os personais cadastrados e quantos alunos cada um cadastrou.
2. **Visão do Aluno:**
   - Cabeçalho exibe: `[Logo]` + `DIÁRIO DO PERSONAL` + `nome_profissional` do personal vinculado.
   - Tela de cadastro com seletor `Sou Aluno` / `Sou Personal` (sem mencionar "piloto 30d").
   - Vinculação via código de 6 dígitos (`claim_code`). Troca/redefinição de senha via e-mail + código de 6 dígitos (`validar_codigo_aluno` / `redefinir_senha_por_codigo`).
   - **Início:** Card Hero Obsidian `Treino de hoje`, card de `Frequência e constância`, card `Mensalidade` com **Chave Pix do Personal** + botão copiar, e regras. Botão flutuante de WhatsApp abre conversa com o personal vinculado.
   - **Aulas:** Barra semanal arrastável (Dom → Sáb), Status do mês, Próximas aulas para avisar/desfazer falta, e **Histórico do mês anterior** (100% somente leitura, bloqueando alterações retroativas).
   - **Reposições:** Regra de **validade de 15 dias corridos** a partir da falta (`falta_data`, inclusive cruzando a virada do mês) e **antecedência mínima de 12 horas** para agendar (validado no frontend e na RPC `agendar_reposicao`).

---

## 6. Próximo Passo Planejado (Roadmap Imediato)
Implementar monetização e controle automático de assinaturas para os Personal Trainers:
1. **Planos:** Assinatura **Mensal** e **Anual** (ex.: via Kiwify, Asaas, Mercado Pago ou Stripe).
2. **Cruzamento Automático via Supabase Edge Function (Webhook):**
   - Adicionar colunas em `public.personais`: `plano` (`'mensal' | 'anual' | 'piloto'`), `assinatura_ate` (`date`), `gateway_customer_id` (`text`), `gateway_subscription_id` (`text`).
   - Ao aprovar/renovar pagamento: atualizar `ativo = true` e estender `assinatura_ate` (+30 dias ou +365 dias) pelo e-mail do comprador + disparo de e-mail de confirmação/boas-vindas.
   - Ao cancelar/inadimplir: atualizar `ativo = false` e bloquear a tela do Personal com aviso de renovação (preservando todos os dados dos alunos).
   - Conectar os botões de CTA da página de vendas (`/index.html`, variáveis `APP_LOGIN_URL` e `ASSINATURA_URL`) ao checkout escolhido.

---

## 7. Pendências Técnicas Conhecidas (levantadas na migração, 2026-11-30)
- **Segurança do banco:** `horarios_ocupados(date)` não filtra por `personal_id` e é executável por `anon` (vaza horários de todos os personais). Front não usa → remover.
- Funções legadas sem uso no front: `my_aluno_id()`, `is_admin()` e tabela `admins` → remover.
- Todas as RPCs `SECURITY DEFINER` estão executáveis por `anon` (grant padrão `PUBLIC`). Revogar de `anon`/`PUBLIC`, mantendo `authenticated`, e manter `anon` só em `redefinir_senha_por_codigo`. Funções de trigger (`handle_new_personal_user`, `sync_personal_id_from_aluno`, `trg_gerar_codigo_aluno`) não precisam de `EXECUTE` para ninguém.
- `redefinir_senha_por_codigo` aceita tentativas ilimitadas de código de 6 dígitos (risco de força bruta) → adicionar limite de tentativas.
- Ativar "Leaked Password Protection" no Supabase Auth.
