# CLAUDE.md — Diário do Personal

## 1. Visão Geral do Projeto
- **Produto:** Diário do Personal (*Gestão & Performance*) — SaaS Web/PWA para Personal Trainers presenciais com agenda cheia.
- **Bordão oficial:** *"Quem trabalha por hora, não tem tempo pra perder!"*
- **Domínio:** `https://www.diariodopersonal.com.br` (GitHub Pages via repositório `teamdaniloluizconsultoria-png/diario-do-personal`, com `CNAME`).
- **Estrutura de Arquivos:**
  - `/index.html` — Site institucional / Página de vendas para tráfego pago (HTML5 + CSS3 + JS Vanilla estático, sem dependência do Supabase). O **preço R$ 19,90/mês fica em evidência** no topo (`.hero-price`) e na oferta (`.offer-price .preco`), com os 7 dias grátis logo abaixo. **Arquivo com CRLF: preservar.** **Meta Pixel** `2326555251465144` no `<head>`: `PageView` e `Lead` (clique em `[data-signup-link]`; o Lead é enviado e a página abre o cadastro 250 ms depois); aviso de privacidade no rodapé. **Todo botão de "7 dias grátis" (topo, hero, meio da página, oferta e os selos verdes `.gratis` / `.gratis-tag`) leva direto ao cadastro** (`/login/?cadastro=personal`, com `data-signup-link`); nenhum CTA só rola para `#assinar` (2026-12-03: antes 3 botões só rolavam a página e o selo verde parecia botão mas não era clicável).
  - **Google / SEO (2026-12-03):** `/robots.txt` (bloqueia `/ferramentas/` e `/supabase/`, aponta o sitemap), `/sitemap.xml` (`/` e `/login/`; atualizar `lastmod` ao mudar as páginas) e `/og-image.jpg` (1200×630, prévia do link no WhatsApp/Instagram/Facebook). No `<head>` de `/index.html`: título e descrição focados em **app para personal trainer: agenda, reposições automáticas e gestão de alunos** (o mercado vende treino; nosso diferencial é reposição e gestão — não prometer treino), `canonical`, Open Graph/Twitter e JSON-LD `SoftwareApplication` (preço 19,90 BRL e `featureList`). `/login/` tem descrição, `canonical` e Open Graph. Google Search Console: propriedade de **Domínio** `diariodopersonal.com.br` (cobre com e sem `www`), verificada em 2026-12-03 por registro **TXT `google-site-verification=...`** na raiz do DNS no Registro.br — **não remover** esse TXT (convive com o TXT do SPF do ImprovMX). Sitemap enviado: `https://www.diariodopersonal.com.br/sitemap.xml`.
  - `/login/index.html` — Aplicação Web / PWA completa (Visão do Personal + Visão do Aluno + Aba Super Admin).
  - `/apple-touch-icon.png` e `/login/apple-touch-icon.png` — Ícone PNG 180×180 para iOS "Adicionar à Tela de Início".
  - `/favicon.ico` (16/32/48), `/favicon.svg` e `/favicon-32x32.png` — logo na aba do navegador e nos Favoritos (2026-12-02). Ligados no `<head>` de `/index.html` e `/login/index.html` (com `apple-touch-icon` e `apple-mobile-web-app-title`). Sem isso o Safari mostrava só a letra "D" nos Favoritos e a aba do computador ficava sem logo. Ao mudar o logo, regenerar os três a partir do SVG.
  - `/login/sw.js`, `/login/manifest.webmanifest`, `/login/icon-192.png`, `/login/icon-512.png` — Service Worker (só notificações push, sem cache) e manifest estático do PWA (o iPhone exige o app instalado na Tela de Início para push).
  - `/login/videos/` — tutoriais em vídeo do Personal (`01`…`08`) e do aluno (`aluno-01`…`aluno-03`), MP4 + capa JPG; scripts de geração em `/ferramentas/videos/`.
  - `/supabase-schema.sql` — Schema consolidado do banco (tabelas, triggers, RLS, Realtime e RPCs). Migrations aplicadas ficam em `/supabase/migrations/`.

---

## 2. Stack e Diretrizes Técnicas Obrigatórias
- **Frontend:** HTML5 + CSS3 + JavaScript Vanilla em **arquivo único por rota** (`/index.html` e `/login/index.html`). **Zero build tools** (sem React, Vite, npm ou bundlers, para deploy imediato no GitHub Pages).
- **Backend:** Supabase (`@supabase/supabase-js` **versão fixa 2.119.0** via jsDelivr com `integrity` SRI + fallback unpkg com o mesmo hash). Para atualizar: escolher versão com 2+ semanas, trocar nas duas URLs e recalcular o hash (`openssl dgst -sha384 -binary dist/umd/supabase.js | openssl base64 -A` do pacote npm) — hash errado = app não carrega.
  - `SUPABASE_URL`: `https://jiudjwiicarrzrcpdknt.supabase.co`
  - `SUPABASE_KEY` (Publishable): `sb_publishable_dnbpFKVkeng3AqfffTNLQg_kXT3C5qQ`
  - Projeto Supabase acessível via MCP (`project_id = jiudjwiicarrzrcpdknt`). Mudanças de banco devem ser feitas como migration e refletidas em `/supabase-schema.sql`.
- **Regras de UI/JS:**
  - **Nunca** usar `alert()` ou `confirm()` nativos do navegador; usar sempre o modal customizado `showMsg(txt, onOk)`.
  - **Nunca** abreviar código ao editar os arquivos HTML; manter tudo funcional e autocontido.
  - Sempre prevenir overflow horizontal no iOS Safari (`overflow-x: clip`, `minmax(0, 1fr)` nos CSS Grids, `font-size: 16px` em `input, select` para impedir auto-zoom no iPhone).
  - Sempre atualizar o `<header>` mantendo `top: 0; padding-top: calc(env(safe-area-inset-top, 0px) + 8px);` para não criar faixa esfumaçada na barra de status do iOS PWA.
  - **Tela de abertura** (`#splash` em `/login/index.html`): HTML/CSS puro no topo do `<body>` (logo com o check girando uma vez, "Diário do Personal", "Gestão & Performance" e barrinha de carregamento), aparece na hora ao abrir o app (Personal, aluno e login) e some com `esconderSplash()` no fim do `boot()`, quando a primeira tela está pronta. Fica no mínimo 0,9 s desde a abertura e no máximo 10 s (`setTimeout` de segurança em script próprio, independente do supabase-js); `showMsg` também a esconde. O tema salvo é aplicado por um script no `<head>` antes da primeira pintura.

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
  - `personais` (`user_id` PK, `nome_profissional`, `whatsapp`, `pix_key`, `piloto_ate`, `ativo`, `is_super_admin`, `created_at`, `plano`, `assinatura_status`, `assinatura_ate`, `gateway_customer_id`, `gateway_subscription_id`, `assinatura_atualizada_em`)
  - `alunos` (`id`, `personal_id`, `nome`, `tipo`, `valor`, `venc`)
  - `aulas` (`id`, `personal_id`, `aluno_id`, `dow`, `hora`)
  - `reposicoes` (`id`, `personal_id`, `aluno_id`, `falta_data`, `falta_hora`, `data`, `hora`)
  - `presencas` (`personal_id`, `aluno_id`, `data`, `hora`, `status`, `is_reposicao`)
  - `pagamentos` (`personal_id`, `aluno_id`, `mes`)
  - `vinculos` (`user_id`, `aluno_id`, `personal_id`)
  - `contatos` (`personal_id`, `aluno_id`, `telefone`)
  - `codigos_acesso` (`personal_id`, `aluno_id`, `codigo`) — código único de 6 dígitos gerado automaticamente pelo trigger `after_aluno_insert` (`trg_gerar_codigo_aluno`) ao criar aluno.
  - `assinaturas_pendentes` (`email` PK, ...) — compras feitas antes de o Personal criar a conta; aplicadas pelo trigger `trg_aplicar_assinatura_pendente` ao criar o perfil. Só `service_role`.
  - `kiwify_eventos` — log de todos os webhooks recebidos da Kiwify. Só `service_role`.
  - `creditos_motivos` (`reposicao_id` PK → `reposicoes.id` ON DELETE CASCADE, `personal_id`, `motivo`) — motivo do crédito manual, **só o Personal dono lê** (RLS de SELECT; sem escrita pela API, grava só a RPC `conceder_creditos`). Fora do Realtime.
  - `app_config` (`personal_id`, `chave`, `valor`, PK `(personal_id, chave)`) — armazena `rep_slots_dow` (horários de reposição por dia da semana) e `aluno_feed` (últimas 40 notificações).
- **RLS + Triggers:**
  - Trigger `sync_personal_id_from_aluno` garante `personal_id` consistente em todas as tabelas filhas.
  - Trigger `handle_new_personal_user` em `auth.users` cria automaticamente o perfil em `personais` quando `raw_user_meta_data->>'role' = 'personal'`.
  - Alunos **nunca** leem dados de outros alunos nem de outros personais; a disponibilidade de horários do personal é exposta de forma anônima (apenas data/hora) pela RPC `agenda_ocupacao_personal()`.
- **Tempo Real:** `REPLICA IDENTITY FULL` + `supabase_realtime` ativo nas tabelas + listener `postgres_changes` no front + refresh em `visibilitychange`/`focus` + polling fallback de `30s` (era 8s; o realtime já cobre o instantâneo).
- **Desempenho (2026-12-01):** o projeto Supabase fica em `us-east-1` (cada requisição ~0,2–0,4 s do Brasil). Regras:
  - `refreshAll()` dispara as consultas independentes **juntas** (`Promise.all`): 2–3 rodadas em vez de ~13 em fila (teste com 300 ms/requisição: 3,4 s → 0,7 s para abrir).
  - Toques que gravam (`setReg`, `togglePay`) atualizam a tela **antes** (otimista), salvam em seguida, desfazem se der erro e chamam `refreshAll()` sem `await`.
  - `presencas` só dos **últimos 3 meses** (`gte('data', presDesde)`), para a carga não crescer para sempre.
  - RLS sempre com `(SELECT auth.uid())` / `(SELECT public.meu_aluno_id())` / `(SELECT public.personal_em_dia())` e escrita em políticas separadas por comando (INSERT/UPDATE/DELETE), nunca `FOR ALL` (migration `rls_desempenho`; o advisor de performance do Supabase deve ficar limpo).

---

## 5. Regras de Negócio Implementadas (Preservar)
1. **Visão do Personal:**
   - Cabeçalho exibe: `[Logo]` + `GESTÃO & PERFORMANCE` + `Diário do Personal`; à direita, botão de tema e botão **☰ Menu** (substituiu o "Sair").
   - **Menu lateral** (abre da direita para a esquerda; `openDrawer()` / `closeDrawer()` / `renderDrawer()`, elemento `#drawer`):
     - **Mensagens rápidas** (`QM` em `/login/index.html`): escolhe o modelo → escolhe o aluno → abre o WhatsApp com o texto pronto (`enviarQM`). Modelos: **Convite para o app** (link de login + código do aluno + link do vídeo "primeiro acesso" `login/videos/aluno-03-primeiro-acesso.mp4`, que abre sem login), **Mensalidade em atraso** (respeitoso, com a chave Pix; lista só alunos atrasados) e **Aulas para repor** (créditos válidos e prazo de 15 dias; lista só quem tem crédito). Para criar um modelo novo, adicionar uma entrada em `QM` (`ic`, `t`, `d`, `vazio`, `alunos()`, `info(a)`, `msg(a)`).
     - **Tutoriais em vídeo** (`TUTORIAIS`, `abrirTutorial(i)`, `tutView(i)`): 8 vídeos verticais narrados em `/login/videos/` (`.mp4` + capa `.jpg`): cadastrar aluno, horários do aluno, convite pelo WhatsApp, horários de reposição, presença, falta avisada, mensalidade paga e **conceder crédito de aula** (`08-conceder-credito`: narra os 3 motivos — aulas de antes do app, aulas extras pagas à parte e acordo para repor após os 15 dias — com cartões em destaque, e que o motivo fica só com o Personal). Player dentro do menu com Anterior/Próximo; `renderDrawer()` **não** redesenha enquanto o mesmo tutorial está aberto (o vídeo não reinicia nos refreshes) e `closeDrawer()` pausa o vídeo. Para regenerar: `/ferramentas/videos/LEIA-ME.md`.
     - **Meu perfil profissional** (`perfilCard`) e **Avisos no celular** (`pushCard`), que saíram da aba Alunos.
     - **Instalar o app**: passo a passo iPhone (Safari) e Android (Chrome) (`installCard`).
     - **Trocar senha** e **Sair da conta**.
   - **Agenda:** Marcação em 1 toque (`Presente`, `Faltou`, `Falta avisada`) + painel para liberar horários disponíveis de reposição por dia da semana.
   - **Alunos:** Card de edição do próprio Perfil Profissional (`Nome`, `WhatsApp`, `Chave Pix`), cadastro/edição de alunos, grade semanal, código de 6 dígitos e botão rápido de WhatsApp.
   - **Reposições:**
     - Card **Horários livres** (Personal e aluno): data em destaque, aviso de qual reposição está sendo agendada, dia sem vaga mostra caixa "Nenhum horário livre neste dia" + **atalhos para os próximos dias com vaga** (`pickDayFull`, respeita 12h e o prazo de 15 dias para o aluno) e, só para o Personal, "Ou marque em outro horário" (horário extra).
     - `A agendar`: **recolhida por padrão** para o Personal (`ui.pendOpen`; o aluno sempre vê aberta). Lista faltas avisadas ainda ativas (`isPendAtiva(r)` cruza `reposicoes` com `presencas` para sumir em tempo real se o aluno cancelar o aviso de falta) e **some sozinha após os 15 dias** da falta (`repPrazo(r) >= hoje`).
     - **Swipe para a esquerda** em `A agendar` oculta o card **apenas visualmente da tela do Personal** (`localStorage`), mantendo o crédito ativo no banco pelos 15 dias do aluno.
     - `Agendadas`: Mostra reposições marcadas e permite desmarcar.
     - **Crédito manual de aula** (migration `creditos_manuais`): card recolhível **➕ Conceder crédito de aula** no topo da aba Reposições do Personal (`concederCard`/`concederCredito` → RPC `conceder_creditos(aluno, qtd 1–20, validade, motivo)`). Fica em `reposicoes` com `origem = 'manual'`, sem `falta_data`/`falta_hora` (agora opcionais só para manual) e com `validade` (15/30/60/90 dias). O **motivo** (opcional, até 80, escrito pelo Personal — sem botões prontos) fica em `creditos_motivos` (migration `motivo_privado`): **o aluno nunca vê o motivo**, só "Aula extra"; o Personal vê com 🔒 no card de `A agendar` (consulta `creditos_motivos` no `refreshAll`, só quando `OWNER`). A coluna antiga `reposicoes.motivo` foi apagada (migration `perfil_privado_parte1`, 2026-12-03). No app: `r.manual`, `repPrazo(r)` usa a validade, `isPendAtiva` sempre ativa enquanto não agendado; o aluno vê "Aula extra" e agenda pelo mesmo fluxo (`agendar_reposicao` respeita a validade em vez dos 15 dias; 12h e horários livres valem igual). O Personal remove um crédito manual não agendado com **Remover crédito** (`remover_credito`). `registrar_presenca` só apaga crédito de `origem = 'falta'`. A mensagem pronta **Aulas para repor** lista também as aulas extras, **sem** o motivo.
   - **Pagamentos:** Caixa **💰 Cobrar hoje** no topo (`cobrarHojeCard()`; alunos presenciais com vencimento hoje e não pagos, botões **Cobrar** → WhatsApp e **Pago** → `togglePay`), soma de `Recebido no mês` vs `Em aberto`, ordenação por urgência/atraso e botão `Cobrar no WhatsApp` com mensagem pronta. Os avisos de pagamento (vence hoje / atrasados) aparecem **só na aba Pagamentos**; a Agenda e as outras abas ficam limpas.
   - **Aviso diário de vencimento** (migration `aviso_vencimentos`): `pg_cron` job `aviso-vencimentos-do-dia` às 11:00 UTC (08:00 em São Paulo) roda `notificar_vencimentos_do_dia()` → para cada Personal, um item por aluno em "Últimas atualizações" (`_feed_adicionar`) + **uma** notificação push com os nomes (`_disparar_push`, tag `vencimentos`). Dia de vencimento = `least(coalesce(venc,10),28)` (igual a `pay()`), só presenciais e não pagos no mês; não repete no dia (`app_config.venc_aviso_data`). Para testar/reprocessar: `notificar_vencimentos_do_dia('AAAA-MM-DD')`.
   - **Últimas Atualizações (`🕒` flutuante):** Sincronizado via `notificar_personal` + `detectChanges`. **Não possui botão de limpar**, apenas **Marcar como visualizado** / **Marcar tudo como visualizado**.
   - **Aba Exclusiva Super Admin (`📊 Personais`):** Visível apenas quando `is_super_admin = true` (Danilo), chamando `admin_resumo_personais()` para listar os personais cadastrados e quantos alunos cada um cadastrou.
2. **Visão do Aluno:**
   - Cabeçalho exibe: `[Logo]` + `DIÁRIO DO PERSONAL` + `nome_profissional` do personal vinculado; à direita, tema e **☰ Menu**.
   - **Menu lateral do aluno** (`drawerAluno()`): Minha conta (nome, e-mail, personal, **Trocar senha** — nova senha 2×, `updateUser`), **Tutoriais em vídeo** (`TUTORIAIS_ALUNO`: avisar falta e agendar reposição; o de primeiro acesso fica só no link do convite, porque no menu o aluno já está logado; `listaTutoriais()` escolhe a lista pelo perfil e o mesmo player `tutView`), **Instalar o app** (iPhone/Android) e **Sair da conta**. Não há mais rodapé "Trocar senha · Sair" nas páginas.
   - Tela de cadastro com seletor `Sou Aluno` / `Sou Personal`. No modo Personal exibe "7 dias grátis com acesso completo, sem cartão". `/login/?cadastro=personal` abre direto o cadastro de Personal (link usado pela página de vendas).
   - Vinculação via código de 6 dígitos (`claim_code_v2`), com limite de tentativas.
   - **Senha (Personal e aluno):** "Esqueci a senha" no login envia link por e-mail (`enviarLinkSenha` → `resetPasswordForEmail`, mensagem igual exista ou não a conta); o link volta para `/login/` (`AUTH_RETORNO.recuperacao` / evento `PASSWORD_RECOVERY`) e abre "Defina sua nova senha" (`openChangePassModal(true)` → `submitChangePass` → `updateUser`). "Trocar senha" logado fica no ☰ Menu dos dois. Modelo do e-mail "Reset Password" em `/supabase/templates/redefinir-senha.html` (assunto "Redefinir senha · Diário do Personal"). O código de 6 dígitos **não** troca mais senha (migration `remove_senha_por_codigo`).
   - **Início:** Card Hero Obsidian `Treino de hoje` (com botão **Avisar que vou faltar** / **Falta avisada · desfazer** só quando há treino fixo ainda por vir hoje; usa `stBtns`/`setReg`, igual à aba Aulas), card de `Frequência e constância`, card `Mensalidade` com **Chave Pix do Personal** + botão copiar, e regras. Botão flutuante de WhatsApp abre conversa com o personal vinculado.
   - **Aulas:** Barra semanal arrastável (Dom → Sáb), Status do mês, Próximas aulas para avisar/desfazer falta, e **Histórico do mês anterior** (100% somente leitura, bloqueando alterações retroativas).
   - **Reposições:** Regra de **validade de 15 dias corridos** a partir da falta (`falta_data`, inclusive cruzando a virada do mês) e **antecedência mínima de 12 horas** para agendar (validado no frontend e na RPC `agendar_reposicao`).

---

## 6. Assinaturas dos Personais (Kiwify)
- **Plataforma:** Kiwify. **Preços:** Mensal `R$ 19,90/mês` · Anual `R$ 197/ano` (≈ 2 meses grátis, R$ 16,42/mês; definido em 2026-11-30 a partir de pesquisa de mercado: SaaS costuma dar 15–25% no anual, "2 meses grátis" ≈ 17% é o formato mais comum).
- **Plano anual no app:** constantes `KIWIFY_CHECKOUT_ANUAL_URL`, `PRECO_ANUAL`, `PRECO_ANUAL_EQUIV`. Com o link vazio, a opção anual não aparece (`temPlanoAnual()`). O webhook reconhece o anual pela frequência do plano ou pelo nome contendo "Anual".
- **Funil:** teste grátis de **7 dias** com acesso completo e sem cartão (`piloto_ate = hoje + 7`, definido em `handle_new_personal_user` / `criar_perfil_personal`). A venda acontece **dentro do app** (aviso nos últimos 3 dias + tela de bloqueio). A página de vendas leva ao cadastro (`ASSINATURA_URL = '/login/?cadastro=personal'`), não ao checkout.
- **Front (`/login/index.html`):** constantes `KIWIFY_CHECKOUT_URL` e `PRECO_MENSAL`. `pilotInfo()` decide o acesso:
  super admin → liberado · `ativo = false` → bloqueado ("Acesso suspenso") · `assinatura_ate >= hoje` → liberado · `piloto_ate >= hoje` → liberado (teste grátis) · sem nenhuma data → liberado (legado) · senão → bloqueado.
  Bloqueado: `vBloqueio()` substitui todas as abas do Personal (dados preservados; alunos continuam usando o app). Aviso de fim do teste nos últimos 3 dias. Botão "Já paguei, atualizar" chama `refreshAll()`.
- **Webhook:** Edge Function `kiwify-webhook` → `https://jiudjwiicarrzrcpdknt.supabase.co/functions/v1/kiwify-webhook?key=<WEBHOOK_KEY>`.
  Secrets: `WEBHOOK_KEY` (obrigatório), `KIWIFY_TOKEN` (opcional: confere `?signature=` HMAC-SHA1 do corpo e grava `assinatura:ok|falhou|ausente|sem_token` no `resultado` do log), `KIWIFY_EXIGIR_ASSINATURA` (`1` = recusa com 401 o que não for `ok`; ligar só depois de ver `assinatura:ok` num evento real), `KIWIFY_PRODUTO_ANUAL` (opcional).
  Eventos: compra aprovada / renovada → `assinatura_ate = próxima cobrança (ou +30/+365 dias) + 3 dias de carência`; reembolso / chargeback → acesso encerrado (ontem); cancelada / atrasada → só registra status, vale o período pago; demais → só log.
  O casamento é pelo **e-mail do comprador = e-mail da conta**. Compra antes do cadastro fica em `assinaturas_pendentes`.
- **Checkout Mensal:** `https://pay.kiwify.com.br/jerTp8t` (em `KIWIFY_CHECKOUT_URL` no app). **Checkout Anual:** `https://pay.kiwify.com.br/RO6J9vb` (em `KIWIFY_CHECKOUT_ANUAL_URL`). Produto Kiwify "Diário do Personal — Plano Mensal", entrega "apenas receber pagamentos". Webhook cadastrado na Kiwify com todos os eventos; testado em 2026-11-30 (`billet_created` e `order_approved`).
- **Bloqueio no banco** (migration `bloqueio_personal_no_banco`): `personal_em_dia()` (sem parâmetro, usa `auth.uid()`) repete a regra de `pilotInfo()`. Todas as políticas de **escrita** do Personal exigem `(SELECT public.personal_em_dia())`; a **leitura** continua liberada (dados preservados). As RPCs `registrar_presenca`, `agendar_reposicao` e `desmarcar_reposicao` barram o **dono** bloqueado; o **aluno** segue usando normalmente. Ao mudar a regra de acesso, mudar nos dois lugares (`pilotInfo()` e `personal_em_dia()`).
- **E-mails próprios (Resend)** — Edge Function `emails-personal` (templates + envio; `verify_jwt = false`, header `x-webhook-key` = `WEBHOOK_KEY`):
  - **Boas-vindas** do Personal (teste de 7 dias + passo a passo: perfil, alunos, horários, horários de reposição, mensagem pronta para convidar alunos, primeiro acesso do aluno, dia a dia). Tem o bloco **"Prefere ver em vídeo?"** (capa do 1º tutorial) e um link **▶ Ver vídeo** em cada passo, apontando para os MP4 em `https://www.diariodopersonal.com.br/login/videos/` (constantes `VIDEOS_URL` / `VIDEO`; ao renomear um vídeo, mudar aqui e em `TUTORIAIS` no app). Sai **só com o e-mail confirmado**: na criação do perfil (`trg_email_boas_vindas`, se já confirmado) ou na confirmação (`on_auth_user_confirmed_boas_vindas` em `auth.users`), ambos via `_pedir_email_boas_vindas()` → `pg_net`; a chave vem do Vault (`webhook_key`, mesmo valor de `WEBHOOK_KEY`).
  - **Assinatura confirmada** na primeira compra aprovada (não nas renovações), disparado pelo `kiwify-webhook`. Se ainda não houver conta com o e-mail, o texto pede para criar a conta com o mesmo e-mail.
  - Não repete: colunas `personais.email_boas_vindas_em` / `email_assinatura_em`. Sem `RESEND_API_KEY` a função responde `sem_resend_api_key` e não envia.
  - Secrets: `RESEND_API_KEY` (obrigatório), `EMAIL_FROM` (padrão `Diário do Personal <contato@diariodopersonal.com.br>`), `EMAIL_REPLY_TO` (opcional). Domínio verificado no Resend.
  - Prévia sem enviar: `POST .../emails-personal?preview=1` com o header da chave.
  - Teste: `POST .../emails-personal` com `{"tipo":"teste","to":"<email>","nome":"<nome>"}` envia os dois modelos com dados de exemplo e "[TESTE]" no assunto, sem ler nem gravar no banco. Domínio `diariodopersonal.com.br` verificado no Resend em 2026-11-30 (registros DKIM/SPF/DMARC no Registro.br).
  - **Caixa de entrada do domínio:** ImprovMX (grátis) encaminha `*@diariodopersonal.com.br` (ex.: `contato@`) para `diariodopersonal@hotmail.com`. DNS no Registro.br: MX `10 mx1.improvmx.com` / `20 mx2.improvmx.com` e TXT raiz `v=spf1 include:spf.improvmx.com ~all`. **Não** ligar "Enable receiving" no Resend (conflitaria com esses MX). Secret recomendado: `EMAIL_REPLY_TO = diariodopersonal@hotmail.com`.

---

## 6.1 Notificações Push no celular do Personal
- **Quando:** aluno avisa falta, desfaz o aviso, agenda ou desmarca reposição. O app já chama `notificar_personal()` nesses casos; ela grava no feed (🕒) e, **se quem age é o aluno** (`auth.uid() <> personal_id`), chama `_disparar_push()` → `pg_net` → Edge Function `push-personal`.
- **Tabela `push_inscricoes`** (`endpoint` PK, `user_id`, `p256dh`, `auth`, ...): só leitura do próprio usuário via RLS; escrita só por `registrar_push()` / `remover_push()`. `testar_push()` manda uma notificação de teste para os aparelhos do próprio usuário.
- **Chaves VAPID:** pública no front (`VAPID_PUBLIC_KEY` em `/login/index.html`) e no Vault (`vapid_public_key`); privada só no Vault (`vapid_private_key`), lida pela Edge Function via `vapid_chaves()` (só `service_role`). Se trocar o par, trocar nos dois lugares e todos precisarão reativar.
- **Edge Function `push-personal`** (`verify_jwt = false`, header `x-webhook-key` = `WEBHOOK_KEY`): usa `npm:web-push`; remove inscrições que respondem 404/410.
- **Front:** card "🔔 Avisos no celular" na aba Alunos (abaixo do perfil): Ativar / Enviar teste / Desativar. No iPhone só funciona com o app adicionado à Tela de Início (iOS 16.4+); o card orienta. Ao sair da conta, o aparelho é removido.

---

## 7. Segurança do Banco — Estado Atual
- Migration `limpeza_seguranca` (2026-11-30) removeu os legados `horarios_ocupados`, `my_aluno_id`, `is_admin` e a tabela `admins`.
- Nenhuma função do schema `public` é executável por `anon` (a última exceção, `redefinir_senha_por_codigo_v2`, foi removida com a senha por e-mail). Funções de trigger não são executáveis via API.
  - **Default privileges:** `ALTER DEFAULT PRIVILEGES ... IN SCHEMA public REVOKE` **não** remove o EXECUTE global para PUBLIC; por isso a migration `revisao_seguranca` usou o default **global** (`ALTER DEFAULT PRIVILEGES FOR ROLE postgres REVOKE EXECUTE ON FUNCTIONS FROM PUBLIC`). Mesmo assim, toda RPC nova deve ter `REVOKE EXECUTE ... FROM PUBLIC, anon` + `GRANT EXECUTE ... TO authenticated` explícitos, e conferir com `has_function_privilege('anon', ...)`.
- **`personais` com privilégio por coluna** (migration `revisao_seguranca`): `authenticated` só lê `user_id, nome_profissional, whatsapp, pix_key, piloto_ate, ativo, is_super_admin, plano, assinatura_ate, assinatura_status`. `select('*')` em `personais` no front **falha**; listar as colunas. Coluna nova que o front precise ler exige `GRANT SELECT (coluna) ON public.personais TO authenticated`.
  - **Abertura do app sem cair na caixa do código (2026-12-03):** ao abrir depois de ~1 h, o login guardado expirou e a 1ª consulta sai sem login (visto nos logs: `meu_perfil_personal` com `role` vazio em toda abertura). O `refreshAll()` **não decide o papel com resposta de erro**: com erro em `meu_perfil_personal`/`vinculos`, ou perfil vazio para quem já era Personal neste aparelho (`localStorage` `diario_papel_<uid>`, `lerPapel`/`salvarPapel`), renova o login (`refreshSession`) e tenta de novo até 3 vezes; se continuar falhando, mantém a tela atual ou mostra `telaSemConexao()` e tenta de novo em 6 s. Antes o Personal via a caixa do código de 6 dígitos.
  - **Status de assinatura privado** (revisão de segurança 4, 2026-12-03): o Personal lê o próprio perfil completo pela RPC `meu_perfil_personal()` (no `boot`/`refreshAll`, nunca `from('personais')` para si). O aluno lê do Personal só `user_id, nome_profissional, whatsapp, pix_key`. A migration `perfil_privado_parte2` (aplicar **depois** do app novo no ar) tira de `authenticated` a leitura de `piloto_ate, ativo, is_super_admin, plano, assinatura_ate, assinatura_status`.
- **LGPD no log da Kiwify:** `kiwify_eventos.payload` guarda só campos mínimos (`payloadMinimo` no `kiwify-webhook`: tipo de evento, status, meio de pagamento, datas, produto, assinatura/plano) — sem CPF, telefone, endereço, IP, cartão ou comissões — e registros com mais de 180 dias são apagados a cada novo evento.
- **Confirmação de e-mail (2026-12-01):** app preparado — `signUp` com `emailRedirectTo = <origem>/login/`, login traduz "Email not confirmed"/"Invalid login credentials" e oferece **Reenviar e-mail de confirmação** (`reenviarConfirmacao`, `sb.auth.resend`). Ao voltar do link do e-mail, `AUTH_RETORNO` (lido antes do `createClient`) mostra "E-mail confirmado!" ou "link expirou/já usado". O callback de `onAuthStateChange` **não** pode aguardar chamadas ao Supabase (trava o supabase-js): ele só agenda `aoMudarSessao` com `setTimeout`. Testado em 2026-12-01: e-mail de confirmação na caixa de entrada do Gmail e boas-vindas logo após confirmar. Modelo em português do e-mail "Confirm signup" em `/supabase/templates/confirmar-email.html`. No painel: SMTP próprio pelo Resend (`smtp.resend.com`, porta 465, usuário `resend`, senha = API key, remetente `contato@diariodopersonal.com.br`), Site URL `https://www.diariodopersonal.com.br/login/` + Redirect URL `https://www.diariodopersonal.com.br/login/**`, e "Confirm email" ligado.
- **Pendências da revisão de 2026-12-01:** (1) ~~confirmação de e-mail~~ (ver acima; conferir se está ligada no painel); (2) ~~assinatura da Kiwify~~ (2026-12-01: `KIWIFY_TOKEN` cadastrado, testes da Kiwify com `assinatura:ok`, `KIWIFY_EXIGIR_ASSINATURA=1` ligado e aviso forjado recusado com 401); (3) ~~senha por código~~ → senha por e-mail (2026-12-01); (4) ~~supabase-js fixo com SRI~~ (2026-12-01); (5) rotacionar `WEBHOOK_KEY` periodicamente (Kiwify URL + secret + Vault `webhook_key`).
- **Revisão de segurança 2 (2026-12-02, migration `revisao_seguranca_2`):**
  - Privilégios de tabela: `anon` sem acesso a nenhuma tabela; `authenticated` sem TRUNCATE/TRIGGER/REFERENCES; `assinaturas_pendentes`, `kiwify_eventos` e `tentativas_codigo` só para o servidor; `personais` e `push_inscricoes` só leitura (escrita pelas RPCs). Default privileges iguais para tabelas novas.
  - `registrar_presenca` (aluno): só avisa falta numa **aula fixa dele** (mesmo dia da semana e horário), com o horário ainda por vir e até **60 dias** à frente. Antes dava para gerar créditos em qualquer data/hora pela API.
  - `agendar_reposicao` (aluno): exige falta ainda avisada e horário **liberado** pelo Personal (`rep_slots_dow`) ou vaga de falta avisada, e **livre** (sem aula fixa nem outra reposição). Ao mudar a regra de horários livres no app (`slotsFor`/`occ`), mudar aqui também.
  - `notificar_personal`: texto até 200 caracteres e no máximo 30 avisos a cada 15 min por usuário (chave `notif:<uid>` em `tentativas_codigo`).
  - Front: removida injeção (XSS) na aba 📊 Personais (o nome do Personal ia dentro de `onclick`; agora vai em `data-url` com `esc`). Regra: **nunca** montar `onclick` com texto vindo de usuário; usar atributo `data-*` com `esc()`.
  - `/login/index.html` tem **CSP** em `<meta>`: scripts só do site + jsDelivr/unpkg + `connect.facebook.net`; conexões só com o Supabase do projeto (https/wss) e a Meta (`www.facebook.com`). Recurso externo novo exige incluir o domínio na CSP.
  - **Meta Pixel no app:** só é carregado em `metaCadastroConcluido()`, no cadastro de **Personal** (`CompleteRegistration`). Nada é enviado à Meta no uso do app nem no cadastro de aluno.
- **Revisão de segurança 3 (2026-12-02, migration `isolamento_update`, após o crédito manual):**
  - Os gatilhos `trg_sync_pid_*` (aulas, codigos_acesso, contatos, pagamentos, presencas, reposicoes, vinculos) agora rodam em `INSERT OR UPDATE OF aluno_id, personal_id`. Antes só no INSERT: num UPDATE o Personal conseguia trocar o `aluno_id` das próprias linhas para um aluno de **outro** personal (a linha aparecia no app desse aluno). Agora o `personal_id` vira o do dono do aluno e a política de escrita recusa. Tabela nova com `aluno_id` deve ganhar o mesmo gatilho em INSERT e UPDATE.
  - `conceder_creditos`: no máximo **60 créditos manuais em aberto** por aluno.
  - O `motivo` do crédito manual é texto do Personal: sempre com `esc()` no HTML. Desde a migration `motivo_privado` ele é **privado do Personal** (tabela `creditos_motivos`, só o dono lê; o aluno não recebe nem pela API nem pelo Realtime). Testado: aluno lê 0 motivos, não consegue gravar; apagar o crédito apaga o motivo.
- **Limite de tentativas do código de 6 dígitos** (migration `limite_tentativas_codigo`): 5 códigos errados em 15 min bloqueiam a conta/e-mail por 15 min; 20 errados em 15 min bloqueiam o IP. Tentativas ficam em `tentativas_codigo` (só funções `SECURITY DEFINER`; limpeza após 1 dia).
  - O app usa `redefinir_senha_por_codigo_v2` (retorna `null` ou a mensagem de erro) e `claim_code_v2` (retorna `{aluno_id}` ou `{erro}`). Elas **não** usam `RAISE` em código errado, porque o `RAISE` desfaria o registro da tentativa. `validar_codigo_aluno` ganhou o limite no lugar (retorna `false` e registra; `RAISE` só quando já bloqueado).
  - As versões sem limite (`claim_code`, `redefinir_senha_por_codigo`) foram removidas (migration `remove_rpcs_sem_limite`).
- **Leaked Password Protection:** só existe no plano **Pro** do Supabase; o projeto está no plano gratuito (verificado em 2026-11-30). Ativar ao migrar para o Pro. Alternativa gratuita (mínimo de 8 caracteres + letras e números) adiada: exige ajustar o app (hoje mínimo 6) e pode gerar `WeakPasswordError` no login de usuários com senha antiga fraca.
