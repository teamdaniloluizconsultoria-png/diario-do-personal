// Diário do Personal — E-mails do Personal (Resend)
// Chamada por:
//   - trigger trg_email_boas_vindas (pg_net)  -> { tipo: "boas_vindas", user_id }
//   - Edge Function kiwify-webhook            -> { tipo: "assinatura", email, plano, ate }
//   - cron emails-teste-gratis (pg_net)       -> { tipo: "teste_d3" | "teste_d5" | "teste_d7" | "teste_fim", user_id }
//     (e-mails durante o teste grátis; cada tipo sai uma vez só, controlado pela tabela emails_enviados)
//   - cron avisos-personais-inativos (pg_net) -> { tipo: "inativo", user_id }
//     (7+ dias sem abrir o app; um por período parado, controlado por personais.aviso_inativo_em)
// Autenticação: header x-webhook-key = secret WEBHOOK_KEY. Deploy com verify_jwt = false.
//
// Secrets:
//   RESEND_API_KEY  obrigatório para enviar (sem ele, a função só registra e não envia)
//   EMAIL_FROM      opcional. Padrão: "Diário do Personal <contato@diariodopersonal.com.br>"
//   EMAIL_REPLY_TO  opcional. E-mail que recebe as respostas dos personais.

import { createClient } from "npm:@supabase/supabase-js@2.45.4";

const APP_URL = "https://www.diariodopersonal.com.br/login";
const PRECO = "R$ 19,90/mês";
const VIDEOS_URL = "https://www.diariodopersonal.com.br/login/videos/";
// Tutoriais em vídeo (os mesmos do app: ☰ Menu → Tutoriais em vídeo)
const VIDEO = {
  cadastro: "01-cadastrar-aluno", horarios: "02-horarios-do-aluno", convite: "03-convite-whatsapp",
  reposicao: "04-horarios-de-reposicao", presenca: "05-marcar-presenca", falta: "06-falta-avisada", pago: "07-mensalidade-paga",
};
const PRECO_ANUAL = "R$ 197/ano";
// Checkouts da Kiwify (os mesmos do app: KIWIFY_CHECKOUT_URL e KIWIFY_CHECKOUT_ANUAL_URL)
const KIWIFY_MENSAL = "https://pay.kiwify.com.br/jerTp8t";
const KIWIFY_ANUAL = "https://pay.kiwify.com.br/RO6J9vb";
const TIPOS_TESTE = ["teste_d3", "teste_d5", "teste_d7", "teste_fim"];
type Progresso = { alunos: number; horarios: number; alunos_no_app: number };

type Personal = {
  user_id: string;
  email: string;
  nome_profissional: string | null;
  piloto_ate: string | null;
  plano: string | null;
  assinatura_ate: string | null;
  is_super_admin: boolean;
  email_boas_vindas_em: string | null;
  email_assinatura_em: string | null;
  dias_teste?: number | null; // 30 normais ou os dias do link de convite
};

function esc(s: string): string {
  return s.replace(/[&<>"']/g, (c) => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" }[c]!));
}

// Primeiro nome sem "Personal", "Prof." etc.: "Personal Carla Dias" → "Carla"; "Carlos Silva / Personal" → "Carlos"
const TITULOS = new Set(["personal", "trainer", "prof", "professor", "professora", "treinador", "treinadora", "coach"]);
function primeiroNome(nome: string | null): string {
  for (const trecho of (nome || "").split(/[\/|]/)) {
    const partes = trecho.trim().split(/\s+/).filter((w) => w && !TITULOS.has(w.toLowerCase().replace(/[.,:;-]+$/, "")));
    if (partes.length) return partes[0].charAt(0).toUpperCase() + partes[0].slice(1);
  }
  return "Personal";
}

function dataBR(iso: string | null): string {
  if (!iso) return "";
  const [y, m, d] = iso.slice(0, 10).split("-");
  return `${d}/${m}/${y}`;
}

function timingSafeEqual(a: string, b: string): boolean {
  if (a.length !== b.length) return false;
  let r = 0;
  for (let i = 0; i < a.length; i++) r |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return r === 0;
}

// ---------- layout ----------
function layout(titulo: string, preheader: string, corpo: string): string {
  return `<!doctype html>
<html lang="pt-BR"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>${esc(titulo)}</title></head>
<body style="margin:0;padding:0;background:#F2F2F7;">
<span style="display:none!important;visibility:hidden;opacity:0;height:0;width:0;overflow:hidden;">${esc(preheader)}</span>
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="background:#F2F2F7;">
<tr><td align="center" style="padding:24px 12px;">
<table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="max-width:600px;background:#FFFFFF;border-radius:20px;overflow:hidden;font-family:-apple-system,BlinkMacSystemFont,'Segoe UI','Helvetica Neue',Arial,sans-serif;color:#111318;">
<tr><td style="background:#111318;padding:24px 28px;">
  <div style="font-size:11px;letter-spacing:.14em;font-weight:700;color:#10B981;">GESTÃO &amp; PERFORMANCE</div>
  <div style="font-size:22px;font-weight:800;color:#FFFFFF;margin-top:4px;">Diário do Personal</div>
</td></tr>
<tr><td style="padding:28px;font-size:16px;line-height:1.6;">
${corpo}
</td></tr>
<tr><td style="padding:18px 28px 26px;border-top:1px solid #E5E5EA;font-size:13px;line-height:1.5;color:#6E6E73;">
  <b style="color:#111318;">Quem trabalha por hora, não tem tempo pra perder!</b><br>
  Diário do Personal · <a href="https://www.diariodopersonal.com.br" style="color:#059669;">diariodopersonal.com.br</a>
</td></tr>
</table>
</td></tr></table>
</body></html>`;
}

function botao(texto: string, href: string): string {
  return `<table role="presentation" cellpadding="0" cellspacing="0" style="margin:22px 0;"><tr><td style="background:#10B981;border-radius:999px;">
<a href="${href}" style="display:inline-block;padding:14px 26px;font-weight:800;font-size:16px;color:#051B11;text-decoration:none;">${esc(texto)}</a>
</td></tr></table>`;
}

function passo(n: number, titulo: string, texto: string): string {
  return `<table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="margin:0 0 16px;"><tr>
<td valign="top" width="36" style="padding-top:2px;"><div style="width:28px;height:28px;border-radius:999px;background:#DCFCE7;color:#059669;font-weight:800;font-size:14px;line-height:28px;text-align:center;">${n}</div></td>
<td valign="top"><div style="font-weight:700;">${titulo}</div><div style="color:#3A3A3C;font-size:15px;">${texto}</div></td>
</tr></table>`;
}

function linkVideo(arquivo: string, texto = "Ver vídeo (30 s)"): string {
  return `<a href="${VIDEOS_URL}${arquivo}.mp4" style="display:inline-block;margin-top:6px;color:#059669;font-weight:700;font-size:14px;text-decoration:none;">▶ ${esc(texto)}</a>`;
}

function caixa(conteudo: string): string {
  return `<div style="background:#F2F2F7;border-radius:14px;padding:14px 16px;margin:8px 0 18px;font-size:15px;color:#111318;">${conteudo}</div>`;
}

// ---------- e-mail 1: boas-vindas (teste de 30 dias, ou os dias do link de convite) ----------
function emailBoasVindas(p: Personal): { subject: string; html: string; text: string } {
  const nome = primeiroNome(p.nome_profissional);
  const ate = dataBR(p.piloto_ate);
  const dias = Number(p.dias_teste) > 0 && Number(p.dias_teste) <= 120 ? Number(p.dias_teste) : 30;
  const msgAluno =
    "Oi! A partir de agora vou organizar nossos treinos pelo Diário do Personal. Por lá você vê seus horários, avisa quando não puder vir e remarca a reposição sozinho(a). " +
    "1) Acesse www.diariodopersonal.com.br/login  2) Toque em \"Primeiro acesso · Criar conta\" e escolha \"Sou Aluno\"  3) Digite o seu código: XXXXXX";

  const corpo = `
<h1 style="font-size:24px;line-height:1.25;margin:0 0 12px;">Bem-vindo(a), ${esc(nome)}! 💪</h1>
<p style="margin:0 0 12px;">Que bom ter você no <b>Diário do Personal</b>. Desejamos uma ótima experiência: a ideia é você gastar menos tempo no WhatsApp e mais tempo treinando seus alunos.</p>
<p style="margin:0 0 4px;">Seu <b>teste grátis de ${dias} dias</b> já começou${ate ? ` e vai até <b>${ate}</b>` : ""}, com acesso completo e sem cartão.</p>
${botao("Abrir o Diário do Personal", APP_URL)}

<table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="margin:6px 0 4px;background:#F2F2F7;border-radius:16px;"><tr>
<td width="112" style="padding:14px 0 14px 14px;" valign="top"><a href="${VIDEOS_URL}${VIDEO.cadastro}.mp4"><img src="${VIDEOS_URL}${VIDEO.cadastro}.jpg" width="98" alt="Tutorial em vídeo" style="display:block;width:98px;height:auto;border-radius:12px;border:0;"></a></td>
<td style="padding:14px 16px;" valign="middle"><div style="font-weight:800;font-size:16px;">🎬 Prefere ver em vídeo?</div>
<div style="color:#3A3A3C;font-size:14.5px;margin-top:2px;">Preparamos vídeos curtos, de 30 segundos, mostrando cada passo. Toque em <b>▶ Ver vídeo</b> em cada item abaixo. Eles também ficam no app, em <b>☰ Menu → Tutoriais em vídeo</b>.</div>
${linkVideo(VIDEO.cadastro, "Começar pelo 1º vídeo")}</td>
</tr></table>

<h2 style="font-size:19px;margin:26px 0 14px;">Passo a passo para começar</h2>
${passo(1, "Complete seu perfil profissional", "Toque no <b>☰ Menu</b> (canto superior direito), em <b>Meu perfil profissional</b> → <b>Editar meus dados profissionais</b>, e preencha seu nome, WhatsApp e Chave Pix. É isso que seus alunos vão ver no app deles.")}
${passo(2, "Cadastre seus alunos", "Ainda na aba <b>Alunos</b>, no card <b>Novo aluno</b>, informe nome, WhatsApp, valor da mensalidade e dia do vencimento. Toque em <b>Salvar aluno</b>. Cada aluno ganha automaticamente um <b>código de 6 dígitos</b>, que aparece no card dele.<br>" + linkVideo(VIDEO.cadastro))}
${passo(3, "Monte os horários de cada aluno", "No card do aluno, escolha o <b>dia da semana</b> e o <b>horário</b> e toque em <b>Adicionar horário</b>. Repita para cada dia em que ele treina. Pronto: as aulas passam a aparecer sozinhas na sua <b>Agenda</b>.<br>" + linkVideo(VIDEO.horarios))}
${passo(4, "Libere os horários de reposição", "Na aba <b>Agenda</b>, desça até <b>Horários disponíveis para reposição</b>. Escolha o dia da semana e toque nos horários em que você <b>realmente tem espaço livre na rotina</b>. Só esses horários aparecem para o aluno remarcar uma falta. Dica: libere poucos horários no começo e vá ajustando conforme sua semana.<br>" + linkVideo(VIDEO.reposicao))}
${passo(5, "Convide seus alunos para o app", "No <b>☰ Menu</b>, em <b>Mensagens rápidas</b>, toque em <b>Convite para o app</b>, escolha o aluno e toque em <b>WhatsApp</b>. A mensagem já vai pronta, com o link e o código dele. Ela fica mais ou menos assim:<br>" + linkVideo(VIDEO.convite))}
${caixa(`<i>${esc(msgAluno)}</i>`)}
${passo(6, "Oriente o aluno no primeiro acesso", `O aluno entra em <b>diariodopersonal.com.br/login</b>, toca em <b>Primeiro acesso · Criar conta</b>, escolhe <b>Sou Aluno</b>, cria e-mail e senha e digita o código de 6 dígitos uma única vez.<br>
Para ficar como app no celular: no <b>iPhone</b>, Safari → botão Compartilhar → <b>Adicionar à Tela de Início</b>; no <b>Android</b>, Chrome → menu ⋮ → <b>Adicionar à tela inicial</b>.<br>
Lá ele vê o treino do dia, <b>avisa falta com antecedência</b> (o que gera um crédito de reposição), <b>agenda a reposição</b> nos horários que você liberou (em até 15 dias e com 12 horas de antecedência) e vê a mensalidade com a sua Chave Pix.`)}
${passo(7, "No dia a dia", "Na <b>Agenda</b>, marque cada aula em 1 toque: <b>Presente</b>, <b>Faltou</b> ou <b>Falta avisada</b>. Em <b>Pagamentos</b>, use <b>Marcar como pago</b> e <b>Cobrar no WhatsApp</b> com a mensagem pronta. O relógio 🕒 mostra tudo o que os alunos fizeram.<br>" +
  linkVideo(VIDEO.presenca, "Vídeo: marcar presença") + " &nbsp; " + linkVideo(VIDEO.falta, "Vídeo: falta avisada") + " &nbsp; " + linkVideo(VIDEO.pago, "Vídeo: mensalidade paga"))}

<p style="margin:22px 0 0;color:#3A3A3C;font-size:15px;">Ao fim dos ${dias} dias, se quiser continuar, é só assinar direto no app: <b>${PRECO}</b> ou <b>${PRECO_ANUAL}</b> (2 meses grátis), sem fidelidade. Seus alunos e todo o histórico continuam salvos.</p>
<p style="margin:12px 0 0;">Bons treinos!<br><b>Equipe Diário do Personal</b></p>`;

  const text = [
    `Bem-vindo(a), ${nome}!`,
    `Seu teste grátis de ${dias} dias já começou${ate ? ` e vai até ${ate}` : ""}. Acesse: ${APP_URL}`,
    "",
    "Vídeos de 30 s de cada passo: no app, em Menu > Tutoriais em vídeo.",
    "",
    "1) Perfil: Menu > Meu perfil profissional > Editar meus dados profissionais (nome, WhatsApp, Chave Pix).",
    `2) Alunos: aba Alunos > Novo aluno > Salvar aluno. Cada aluno ganha um código de 6 dígitos. Vídeo: ${VIDEOS_URL}${VIDEO.cadastro}.mp4`,
    `3) Horários: no card do aluno, escolha dia e horário > Adicionar horário. Vídeo: ${VIDEOS_URL}${VIDEO.horarios}.mp4`,
    `4) Reposição: aba Agenda > Horários disponíveis para reposição > escolha o dia e toque nos horários livres da sua rotina. Vídeo: ${VIDEOS_URL}${VIDEO.reposicao}.mp4`,
    `5) Convide: Menu > Mensagens rápidas > Convite para o app > escolha o aluno > WhatsApp. Vídeo: ${VIDEOS_URL}${VIDEO.convite}.mp4. A mensagem fica assim:`,
    `   "${msgAluno}"`,
    "6) Primeiro acesso do aluno: diariodopersonal.com.br/login > Primeiro acesso · Criar conta > Sou Aluno > código. Depois, Adicionar à Tela de Início.",
    "7) Dia a dia: marque Presente / Faltou / Falta avisada na Agenda; Pagamentos > Marcar como pago / Cobrar no WhatsApp.",
    "",
    `Depois dos ${dias} dias: ${PRECO} ou ${PRECO_ANUAL} (2 meses grátis), direto no app, sem fidelidade.`,
    "Equipe Diário do Personal",
  ].join("\n");

  return { subject: `Bem-vindo(a) ao Diário do Personal! Seus ${dias} dias grátis começaram`, html: layout("Bem-vindo(a) ao Diário do Personal", `Seu teste grátis de ${dias} dias começou. Veja o passo a passo para começar.`, corpo), text };
}

// ---------- e-mail 2: assinatura confirmada ----------
function emailAssinatura(p: Personal | null, plano: string, ate: string | null): { subject: string; html: string; text: string } {
  const nome = primeiroNome(p?.nome_profissional ?? null);
  const nomePlano = plano === "anual" ? "Plano Anual" : "Plano Mensal";
  const ateBR = dataBR(ate);
  const semConta = !p;

  const corpo = `
<h1 style="font-size:24px;line-height:1.25;margin:0 0 12px;">Assinatura confirmada${semConta ? "" : `, ${esc(nome)}`}! ✅</h1>
<p style="margin:0 0 12px;">Obrigado por assinar o <b>Diário do Personal</b>. Seu <b>${nomePlano}</b> está ativo${ateBR ? ` e o acesso está garantido até <b>${ateBR}</b>, renovando automaticamente` : ""}.</p>
${semConta
    ? `<p style="margin:0 0 12px;">Ainda não encontramos uma conta de Personal com este e-mail. Para liberar o acesso, crie sua conta usando <b>exatamente este mesmo e-mail</b>. A assinatura é aplicada automaticamente.</p>${botao("Criar minha conta de Personal", APP_URL + "/?cadastro=personal")}`
    : `<p style="margin:0 0 12px;">Está tudo liberado: seus alunos, a agenda e todo o histórico continuam exatamente como estavam.</p>${botao("Abrir o Diário do Personal", APP_URL)}`}
<p style="margin:0 0 8px;color:#3A3A3C;font-size:15px;">O comprovante de pagamento e o gerenciamento da assinatura (troca de cartão, cancelamento) ficam com a Kiwify, que enviou um e-mail separado.</p>
<p style="margin:12px 0 0;">Bons treinos!<br><b>Equipe Diário do Personal</b></p>`;

  const text = [
    "Assinatura confirmada!",
    `Seu ${nomePlano} está ativo${ateBR ? ` até ${ateBR}, renovando automaticamente` : ""}.`,
    semConta
      ? `Crie sua conta de Personal com este mesmo e-mail para liberar o acesso: ${APP_URL}/?cadastro=personal`
      : `Acesse: ${APP_URL}`,
    "O comprovante e o gerenciamento da assinatura ficam com a Kiwify.",
    "Equipe Diário do Personal",
  ].join("\n");

  return { subject: "Assinatura confirmada: Diário do Personal", html: layout("Assinatura confirmada", "Sua assinatura do Diário do Personal está ativa.", corpo), text };
}

// ---------- e-mails 3 a 6: durante o teste grátis ----------
//   teste_d3  (3º dia desde o cadastro): dica conforme o que o Personal já fez
//   teste_d5  (5º dia, faltam 3): o que já organizou + como continuar
//   teste_d7  (último dia antes do fim): o teste termina amanhã
//   teste_fim (dia seguinte ao fim): os dados continuam salvos
function botaoSecundario(texto: string, href: string): string {
  return `<table role="presentation" cellpadding="0" cellspacing="0" style="margin:0 0 22px;"><tr><td style="border:2px solid #111318;border-radius:999px;">
<a href="${href}" style="display:inline-block;padding:12px 24px;font-weight:800;font-size:15px;color:#111318;text-decoration:none;">${esc(texto)}</a>
</td></tr></table>`;
}

function plural(n: number, um: string, varios: string): string {
  return `${n} ${n === 1 ? um : varios}`;
}

function resumoProgresso(pr: Progresso): string {
  const item = (ic: string, txt: string) =>
    `<td align="center" valign="top" style="padding:12px 4px;"><div style="font-size:22px;line-height:1.2;">${ic}</div><div style="font-weight:800;font-size:15px;margin-top:4px;">${txt}</div></td>`;
  return `<table role="presentation" width="100%" cellpadding="0" cellspacing="0" style="background:#F2F2F7;border-radius:16px;margin:6px 0 18px;"><tr>
${item("👥", plural(pr.alunos, "aluno", "alunos"))}${item("🗓", plural(pr.horarios, "horário", "horários"))}${item("📲", `${pr.alunos_no_app} no app`)}
</tr></table>`;
}

function emailTeste(tipo: string, p: Personal, pr: Progresso): { subject: string; html: string; text: string } {
  const nome = primeiroNome(p.nome_profissional);
  const ate = dataBR(p.piloto_ate);
  const h1 = (t: string) => `<h1 style="font-size:24px;line-height:1.25;margin:0 0 12px;">${t}</h1>`;
  const par = (t: string) => `<p style="margin:0 0 12px;">${t}</p>`;
  const assinar = `${botao(`Assinar mensal · ${PRECO}`, KIWIFY_MENSAL)}${botaoSecundario(`Assinar anual · ${PRECO_ANUAL}`, KIWIFY_ANUAL)}` +
    `<p style="margin:-10px 0 16px;color:#3A3A3C;font-size:15px;">No anual, você ganha 2 meses grátis: sai por R$ 16,42 por mês.</p>`;
  const avisoEmail = `<p style="margin:0 0 12px;color:#3A3A3C;font-size:15px;">Importante: no pagamento, use o mesmo e-mail desta conta (<b>${esc(p.email)}</b>). A liberação é automática.</p>`;
  const resumoTxt = `${plural(pr.alunos, "aluno", "alunos")} · ${plural(pr.horarios, "horário", "horários")} · ${pr.alunos_no_app} no app`;
  let subject = "", pre = "", corpo = "";
  let text: string[] = [];

  if (tipo === "teste_d3" && (pr.alunos === 0 || pr.horarios === 0)) {
    subject = `${nome}, sua semana pronta em 3 minutos`;
    pre = "O app pergunta horário por horário e você digita só o nome do aluno.";
    corpo = h1(`${esc(nome)}, que tal deixar sua semana pronta hoje? 📅`) +
      par(`Você está no 3º dia do teste grátis${ate ? ` (vai até <b>${ate}</b>)` : ""}. O jeito mais rápido de começar é o <b>Monte sua semana</b>:`) +
      passo(1, "Abra o menu", "No app, toque no <b>☰ Menu</b> (canto superior direito) e em <b>Monte sua semana</b>.") +
      passo(2, "Escolha os dias e o horário", "Marque os dias em que você atende e o primeiro e o último horário do dia.") +
      passo(3, "Digite só os nomes", "O app pergunta <b>“Segunda, 6h — quem você atende?”</b> e você digita o nome do aluno. Horário vazio fica livre. Telefone e mensalidade você completa depois.") +
      par("Em uns 3 minutos a sua semana inteira fica pronta, e as aulas passam a aparecer sozinhas na Agenda, todo dia.") +
      botao("Montar minha semana", APP_URL);
    text = [
      `${nome}, que tal deixar sua semana pronta hoje?`,
      `Você está no 3º dia do teste grátis${ate ? ` (vai até ${ate})` : ""}. O jeito mais rápido de começar é o Monte sua semana:`,
      "1) No app, toque no Menu (canto superior direito) e em Monte sua semana.",
      "2) Marque os dias em que você atende e o primeiro e o último horário do dia.",
      "3) O app pergunta \"Segunda, 6h — quem você atende?\" e você digita só o nome do aluno.",
      "Em uns 3 minutos a sua semana inteira fica pronta.",
      `Abrir o app: ${APP_URL}`,
    ];
  } else if (tipo === "teste_d3" && pr.alunos_no_app === 0) {
    subject = `${nome}, falta só convidar seus alunos`;
    pre = "Com os alunos no app, eles mesmos avisam a falta e remarcam a reposição.";
    corpo = h1(`Sua agenda já está montada, ${esc(nome)}! 👏`) +
      resumoProgresso(pr) +
      par("Agora vem o passo que mais economiza tempo: <b>convidar seus alunos</b>. Com eles no app, cada aluno avisa a falta com antecedência e remarca a reposição sozinho, nos horários que você liberou. Você para de responder mensagem por mensagem.") +
      passo(1, "Mande o convite pronto", "No <b>☰ Menu</b> → <b>Mensagens rápidas</b> → <b>Convite para o app</b>, escolha o aluno e toque em <b>WhatsApp</b>. A mensagem já vai com o link e o código dele.<br>" + linkVideo(VIDEO.convite)) +
      passo(2, "Libere os horários de reposição", "Na aba <b>Agenda</b>, em <b>Horários disponíveis para reposição</b>, marque os horários em que você tem espaço. Só eles aparecem para o aluno remarcar.<br>" + linkVideo(VIDEO.reposicao)) +
      botao("Convidar meus alunos", APP_URL);
    text = [
      `Sua agenda já está montada, ${nome}! (${resumoTxt})`,
      "Agora convide seus alunos: com eles no app, cada um avisa a falta e remarca a reposição sozinho.",
      `1) Menu > Mensagens rápidas > Convite para o app > escolha o aluno > WhatsApp. Vídeo: ${VIDEOS_URL}${VIDEO.convite}.mp4`,
      `2) Agenda > Horários disponíveis para reposição: marque os horários com espaço. Vídeo: ${VIDEOS_URL}${VIDEO.reposicao}.mp4`,
      `Abrir o app: ${APP_URL}`,
    ];
  } else if (tipo === "teste_d3") {
    subject = `${nome}, seus alunos já estão no app 💪`;
    pre = "Três dicas para aproveitar o resto do seu teste.";
    corpo = h1(`Seus alunos já estão no app, ${esc(nome)}! 💪`) +
      resumoProgresso(pr) +
      par("Três dicas para aproveitar o resto do teste:") +
      passo(1, "Saiba na hora quando alguém avisar falta", "No <b>☰ Menu</b> → <b>Notificações</b>, toque em <b>Ativar avisos no celular</b>. No iPhone, adicione antes o app à Tela de Início.") +
      passo(2, "Peça para os alunos ativarem os lembretes", "No app deles, o botão <b>Ativar lembretes</b> faz o celular avisar o treino na véspera e a reposição perto de vencer. Menos falta esquecida, menos remarcação.") +
      passo(3, "Cobre em 1 toque", "Na aba <b>Pagamentos</b>, o card <b>💰 Cobrar hoje</b> mostra quem vence no dia, com a mensagem pronta para o WhatsApp.<br>" + linkVideo(VIDEO.pago)) +
      botao("Abrir o Diário do Personal", APP_URL);
    text = [
      `Seus alunos já estão no app, ${nome}! (${resumoTxt})`,
      "1) Menu > Notificações > Ativar avisos no celular: saiba na hora quando alguém avisar falta.",
      "2) Peça para os alunos tocarem em Ativar lembretes: o celular avisa o treino na véspera e a reposição perto de vencer.",
      "3) Pagamentos > Cobrar hoje: quem vence no dia, com a mensagem pronta para o WhatsApp.",
      `Abrir o app: ${APP_URL}`,
    ];
  } else if (tipo === "teste_d5") {
    const vazio = pr.alunos === 0 && pr.horarios === 0;
    subject = "Faltam 3 dias do seu teste grátis";
    pre = `Seu teste vai até ${ate}. Veja como continuar.`;
    corpo = h1(`${esc(nome)}, faltam 3 dias do seu teste ⏳`) +
      par(`Seu teste grátis vai até <b>${ate}</b>. ${vazio ? "Ainda dá tempo de ver o app funcionando com a sua rotina:" : "Até agora você organizou:"}`) +
      (vazio
        ? passo(1, "Monte sua semana em 3 minutos", "No <b>☰ Menu</b> → <b>Monte sua semana</b>, o app pergunta horário por horário e você digita só o nome do aluno.")
        : resumoProgresso(pr)) +
      par(`Para continuar depois do teste, é só assinar direto no app: <b>${PRECO}</b> ou <b>${PRECO_ANUAL}</b> (2 meses grátis), sem fidelidade. Seus alunos, horários e histórico continuam salvos.`) +
      botao("Abrir o Diário do Personal", APP_URL);
    text = [
      `${nome}, faltam 3 dias do seu teste grátis (vai até ${ate}).`,
      vazio ? "Ainda dá tempo: Menu > Monte sua semana, horário por horário, só o nome do aluno." : `Até agora você organizou: ${resumoTxt}.`,
      `Para continuar: ${PRECO} ou ${PRECO_ANUAL} (2 meses grátis), direto no app, sem fidelidade.`,
      `Abrir o app: ${APP_URL}`,
    ];
  } else if (tipo === "teste_d7") {
    subject = "Seu teste grátis termina amanhã";
    pre = `Seu teste vai até amanhã, ${ate}. Assine para continuar sem interrupção.`;
    corpo = h1(`Seu teste termina amanhã, ${esc(nome)}`) +
      par(`Seu teste grátis vai até amanhã, <b>${ate}</b>. Para continuar com a agenda, as reposições e os pagamentos organizados, sem interrupção, assine agora:`) +
      assinar + avisoEmail +
      par("Seus alunos e todo o histórico continuam salvos.");
    text = [
      `Seu teste grátis termina amanhã (${ate}), ${nome}.`,
      `Assinar mensal (${PRECO}): ${KIWIFY_MENSAL}`,
      `Assinar anual (${PRECO_ANUAL}, 2 meses grátis): ${KIWIFY_ANUAL}`,
      `Importante: no pagamento, use o mesmo e-mail desta conta (${p.email}). A liberação é automática.`,
    ];
  } else {
    subject = "Seu teste terminou, mas seus dados continuam salvos";
    pre = "Seus alunos, horários e histórico estão guardados. Assine para voltar a usar.";
    const guardado = pr.alunos > 0 ? `seus <b>${plural(pr.alunos, "aluno", "alunos")}</b>, os horários e todo o histórico` : "tudo o que você cadastrou";
    corpo = h1(`Seu teste terminou, ${esc(nome)}`) +
      par(`O teste grátis do Diário do Personal terminou em <b>${ate}</b>. Fique tranquilo(a): ${guardado} continuam salvos${pr.alunos_no_app > 0 ? ", e seus alunos continuam usando o app normalmente" : ""}.`) +
      par("Para voltar a usar, é só assinar:") +
      assinar + avisoEmail +
      par("Ficou alguma dúvida, ou algo não funcionou como você esperava? <b>Responda este e-mail</b>: queremos ouvir você.");
    text = [
      `Seu teste terminou em ${ate}, ${nome}, mas seus dados continuam salvos.`,
      `Assinar mensal (${PRECO}): ${KIWIFY_MENSAL}`,
      `Assinar anual (${PRECO_ANUAL}, 2 meses grátis): ${KIWIFY_ANUAL}`,
      `Importante: no pagamento, use o mesmo e-mail desta conta (${p.email}). A liberação é automática.`,
      "Ficou alguma dúvida? Responda este e-mail.",
    ];
  }
  const motivo = tipo === "teste_fim"
    ? "Você recebe este e-mail porque testou o Diário do Personal."
    : "Você recebe este e-mail porque está testando o Diário do Personal.";
  corpo += `<p style="margin:12px 0 0;">Bons treinos!<br><b>Equipe Diário do Personal</b></p>` +
    `<p style="margin:22px 0 0;color:#8E8E93;font-size:12.5px;">${motivo}</p>`;
  text.push("", "Equipe Diário do Personal", motivo);
  return { subject, html: layout(subject, pre, corpo), text: text.join("\n") };
}

// ---------- e-mail: 7+ dias sem abrir o app ----------
function emailInativo(p: Personal, pr: Progresso): { subject: string; html: string; text: string } {
  const nome = primeiroNome(p.nome_profissional);
  const subject = `${nome}, não abandone a sua agenda`;
  const pre = "A gestão dos seus alunos na palma da mão: volte a usar o Diário do Personal.";
  const seus = pr.alunos > 0
    ? `Seus <b>${plural(pr.alunos, "aluno", "alunos")}</b>${pr.horarios > 0 ? ` e os <b>${plural(pr.horarios, "horário", "horários")}</b> da semana` : ""} continuam lá, do jeito que você deixou.`
    : "Tudo o que você começou continua salvo, do jeito que você deixou.";
  const corpo =
    `<h1 style="margin:0 0 14px;font-size:24px;line-height:1.25;">Ei, ${esc(nome)}, não abandone a sua agenda!</h1>` +
    `<p style="margin:0 0 14px;">Faz mais de uma semana que você não abre o Diário do Personal. ${seus}</p>` +
    `<p style="margin:0 0 14px;">Tenha a gestão dos seus alunos <b>na palma da mão</b>: presença em 1 toque, reposições que o aluno agenda sozinho e a cobrança do mês pronta no WhatsApp.</p>` +
    botao("Abrir minha agenda", APP_URL + "/") +
    `<p style="margin:0 0 14px;">Travou em alguma parte ou algo não funcionou como você esperava? <b>Responda este e-mail</b> que a gente ajuda.</p>` +
    `<p style="margin:12px 0 0;">Bons treinos!<br><b>Equipe Diário do Personal</b></p>` +
    `<p style="margin:22px 0 0;color:#8E8E93;font-size:12.5px;">Você recebe este e-mail porque tem uma conta no Diário do Personal e está há mais de 7 dias sem abrir o app.</p>`;
  const text = [
    `Ei, ${nome}, não abandone a sua agenda!`,
    "Faz mais de uma semana que você não abre o Diário do Personal. Tudo continua salvo, do jeito que você deixou.",
    "Tenha a gestão dos seus alunos na palma da mão: presença em 1 toque, reposições que o aluno agenda sozinho e a cobrança do mês pronta no WhatsApp.",
    `Abrir minha agenda: ${APP_URL}/`,
    "Travou em alguma parte? Responda este e-mail que a gente ajuda.",
    "", "Equipe Diário do Personal",
  ];
  return { subject, html: layout(subject, pre, corpo), text: text.join("\n") };
}

// ---------- envio ----------
async function enviar(to: string, msg: { subject: string; html: string; text: string }): Promise<string> {
  const key = Deno.env.get("RESEND_API_KEY") || "";
  if (!key) return "sem_resend_api_key";
  const body: Record<string, unknown> = {
    from: Deno.env.get("EMAIL_FROM") || "Diário do Personal <contato@diariodopersonal.com.br>",
    to: [to],
    subject: msg.subject,
    html: msg.html,
    text: msg.text,
  };
  // EMAIL_REPLY_TO: usa só o endereço de e-mail que estiver no valor (ignora nome, aspas, espaços);
  // se não houver um e-mail válido, envia sem ele (em 2026-12-08 um valor fora do formato fez o Resend
  // recusar o e-mail inteiro com 422).
  const replyRaw = Deno.env.get("EMAIL_REPLY_TO") || "";
  const replyTo = replyRaw.match(/[^\s<>"',;:()\[\]]+@[^\s<>"',;:()\[\]@]+\.[A-Za-z]{2,}/)?.[0] || "";
  if (replyTo) body.reply_to = replyTo;
  else if (replyRaw.trim()) console.warn("EMAIL_REPLY_TO sem um e-mail válido; enviando sem reply_to");
  const r = await fetch("https://api.resend.com/emails", {
    method: "POST",
    headers: { "Authorization": `Bearer ${key}`, "Content-Type": "application/json" },
    body: JSON.stringify(body),
  });
  if (!r.ok) throw new Error(`resend ${r.status}: ${(await r.text()).slice(0, 300)}`);
  return "enviado";
}

Deno.serve(async (req) => {
  if (req.method !== "POST") return new Response("ok");
  const key = Deno.env.get("WEBHOOK_KEY") || "";
  const got = req.headers.get("x-webhook-key") || new URL(req.url).searchParams.get("key") || "";
  if (!key || !timingSafeEqual(got, key)) return new Response("unauthorized", { status: 401 });

  let body: Record<string, unknown>;
  try { body = await req.json(); } catch { return new Response("invalid json", { status: 400 }); }

  const sb = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });
  const tipo = String(body.tipo || "");
  const preview = new URL(req.url).searchParams.get("preview") === "1"; // devolve o HTML sem enviar

  try {
    // Teste: envia os dois modelos com dados de exemplo para "to", sem ler nem gravar nada no banco.
    if (tipo === "teste") {
      const to = String(body.to || "").trim();
      if (!/^[^@\s]+@[^@\s]+\.[^@\s]+$/.test(to)) return Response.json({ ok: false, resultado: "to_invalido" }, { status: 400 });
      const hoje = new Date();
      const iso = (d: Date) => d.toISOString().slice(0, 10);
      // {"dias":30}: boas-vindas com outro tamanho de teste (padrão: 30 dias)
      const diasEx = Number(body.dias) > 0 && Number(body.dias) <= 90 ? Number(body.dias) : 30;
      const exemplo: Personal = {
        user_id: "teste", email: to, nome_profissional: String(body.nome || "Personal"),
        piloto_ate: iso(new Date(hoje.getTime() + diasEx * 86400000)), plano: "mensal",
        assinatura_ate: iso(new Date(hoje.getTime() + 33 * 86400000)), is_super_admin: false,
        email_boas_vindas_em: null, email_assinatura_em: null, dias_teste: diasEx,
      };
      // {"modelos":"teste_gratis"}: os e-mails do teste grátis (3 versões do 3º dia + 5º dia + último dia + fim)
      if (body.modelos === "teste_gratis") {
        const fimTeste = { ...exemplo, piloto_ate: iso(new Date(hoje.getTime() + 86400000)) };
        const lista: [string, Personal, Progresso][] = [
          ["teste_d3", exemplo, { alunos: 0, horarios: 0, alunos_no_app: 0 }],
          ["teste_d3", exemplo, { alunos: 8, horarios: 14, alunos_no_app: 0 }],
          ["teste_d3", exemplo, { alunos: 8, horarios: 14, alunos_no_app: 5 }],
          ["teste_d5", exemplo, { alunos: 8, horarios: 14, alunos_no_app: 5 }],
          ["teste_d7", fimTeste, { alunos: 8, horarios: 14, alunos_no_app: 5 }],
          ["teste_fim", { ...exemplo, piloto_ate: iso(new Date(hoje.getTime() - 86400000)) }, { alunos: 8, horarios: 14, alunos_no_app: 5 }],
        ];
        const resultado: string[] = [];
        for (const [t, pe, pr] of lista) {
          const m = emailTeste(t, pe, pr);
          resultado.push(t + ": " + await enviar(to, { ...m, subject: "[TESTE] " + m.subject }));
        }
        return Response.json({ ok: true, resultado });
      }
      // {"modelos":"inativo"}: o aviso de 7+ dias sem abrir o app
      if (body.modelos === "inativo") {
        const m = emailInativo(exemplo, { alunos: 8, horarios: 14, alunos_no_app: 5 });
        return Response.json({ ok: true, resultado: { inativo: await enviar(to, { ...m, subject: "[TESTE] " + m.subject }) } });
      }
      const m1 = emailBoasVindas(exemplo);
      const m2 = emailAssinatura(exemplo, "mensal", exemplo.assinatura_ate);
      const r1 = await enviar(to, { ...m1, subject: "[TESTE] " + m1.subject });
      const r2 = await enviar(to, { ...m2, subject: "[TESTE] " + m2.subject });
      return Response.json({ ok: true, resultado: { boas_vindas: r1, assinatura: r2 } });
    }

    if (tipo === "boas_vindas") {
      const { data, error } = await sb.rpc("personal_para_email", { p_user_id: body.user_id ?? null, p_email: body.email ?? null });
      if (error) throw error;
      const p = (data as Personal[] | null)?.[0];
      if (!p) return Response.json({ ok: true, resultado: "personal_nao_encontrado" });
      const msg = emailBoasVindas(p);
      if (preview) return new Response(msg.html, { headers: { "Content-Type": "text/html; charset=utf-8" } });
      if (p.is_super_admin || p.email_boas_vindas_em) return Response.json({ ok: true, resultado: "ja_enviado_ou_admin" });
      const res = await enviar(p.email, msg);
      if (res === "enviado") await sb.from("personais").update({ email_boas_vindas_em: new Date().toISOString() }).eq("user_id", p.user_id);
      return Response.json({ ok: true, resultado: res });
    }

    if (tipo === "assinatura") {
      const email = String(body.email || "").trim().toLowerCase();
      if (!email) return Response.json({ ok: true, resultado: "sem_email" });
      const { data, error } = await sb.rpc("personal_para_email", { p_user_id: null, p_email: email });
      if (error) throw error;
      const p = (data as Personal[] | null)?.[0] ?? null;
      const msg = emailAssinatura(p, String(body.plano || p?.plano || "mensal"), (body.ate as string) || p?.assinatura_ate || null);
      if (preview) return new Response(msg.html, { headers: { "Content-Type": "text/html; charset=utf-8" } });
      if (p?.email_assinatura_em) return Response.json({ ok: true, resultado: "ja_enviado" });
      const res = await enviar(email, msg);
      if (res === "enviado" && p) await sb.from("personais").update({ email_assinatura_em: new Date().toISOString() }).eq("user_id", p.user_id);
      return Response.json({ ok: true, resultado: res });
    }

    if (TIPOS_TESTE.includes(tipo)) {
      const { data, error } = await sb.rpc("personal_para_email", { p_user_id: body.user_id ?? null, p_email: null });
      if (error) throw error;
      const p = (data as Personal[] | null)?.[0];
      if (!p) return Response.json({ ok: true, resultado: "personal_nao_encontrado" });
      const { data: prog, error: errProg } = await sb.rpc("progresso_personal", { p_user_id: p.user_id });
      if (errProg) throw errProg;
      const linha = (prog as Progresso[] | null)?.[0];
      const pr: Progresso = { alunos: Number(linha?.alunos || 0), horarios: Number(linha?.horarios || 0), alunos_no_app: Number(linha?.alunos_no_app || 0) };
      const msg = emailTeste(tipo, p, pr);
      if (preview) return new Response(msg.html, { headers: { "Content-Type": "text/html; charset=utf-8" } });
      // quem já assinou (ou é o administrador) não recebe
      const hojeSP = new Date().toLocaleDateString("en-CA", { timeZone: "America/Sao_Paulo" });
      if (p.is_super_admin || (p.assinatura_ate && p.assinatura_ate >= hojeSP)) return Response.json({ ok: true, resultado: "assinante_ou_admin" });
      // marca antes de enviar: duas chamadas ao mesmo tempo não mandam o e-mail duas vezes
      const { data: marcado, error: errMarca } = await sb.from("emails_enviados")
        .upsert({ user_id: p.user_id, tipo }, { onConflict: "user_id,tipo", ignoreDuplicates: true }).select("user_id");
      if (errMarca) throw errMarca;
      if (!marcado || !marcado.length) return Response.json({ ok: true, resultado: "ja_enviado" });
      let res = "";
      try {
        res = await enviar(p.email, msg);
      } catch (e) {
        await sb.from("emails_enviados").delete().eq("user_id", p.user_id).eq("tipo", tipo);
        throw e;
      }
      if (res !== "enviado") await sb.from("emails_enviados").delete().eq("user_id", p.user_id).eq("tipo", tipo);
      return Response.json({ ok: true, resultado: res });
    }

    if (tipo === "inativo") {
      const { data, error } = await sb.rpc("personal_para_email", { p_user_id: body.user_id ?? null, p_email: null });
      if (error) throw error;
      const p = (data as Personal[] | null)?.[0];
      if (!p) return Response.json({ ok: true, resultado: "personal_nao_encontrado" });
      const { data: prog, error: errProg } = await sb.rpc("progresso_personal", { p_user_id: p.user_id });
      if (errProg) throw errProg;
      const linha = (prog as Progresso[] | null)?.[0];
      const pr: Progresso = { alunos: Number(linha?.alunos || 0), horarios: Number(linha?.horarios || 0), alunos_no_app: Number(linha?.alunos_no_app || 0) };
      const msg = emailInativo(p, pr);
      if (preview) return new Response(msg.html, { headers: { "Content-Type": "text/html; charset=utf-8" } });
      if (p.is_super_admin) return Response.json({ ok: true, resultado: "admin" });
      return Response.json({ ok: true, resultado: await enviar(p.email, msg) });
    }

    return Response.json({ ok: false, resultado: "tipo_desconhecido" }, { status: 400 });
  } catch (e) {
    return new Response("erro: " + (e instanceof Error ? e.message : String(e)), { status: 500 });
  }
});
