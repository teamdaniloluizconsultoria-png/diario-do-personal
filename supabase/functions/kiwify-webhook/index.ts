// Diário do Personal — Webhook da Kiwify
// URL: https://jiudjwiicarrzrcpdknt.supabase.co/functions/v1/kiwify-webhook?key=<WEBHOOK_KEY>
// Deploy com verify_jwt = false (a Kiwify não envia JWT do Supabase).
//
// Secrets (Supabase → Edge Functions → Secrets):
//   WEBHOOK_KEY        obrigatório. Chave aleatória que vai na URL cadastrada na Kiwify.
//   KIWIFY_TOKEN       opcional. Token do webhook exibido na Kiwify. Se definido, confere o
//                      parâmetro ?signature= = HMAC-SHA1(hex) do corpo bruto com esse token e
//                      registra o resultado no log (assinatura:ok / falhou / ausente).
//   KIWIFY_EXIGIR_ASSINATURA  "1" para RECUSAR (401) eventos sem assinatura válida. Só ligar depois
//                      de ver "assinatura:ok" no log com um evento real da Kiwify.
//   KIWIFY_PRODUTO_ANUAL opcional. product_id (ou parte do nome) do produto/plano anual.
//   SUPABASE_URL / SUPABASE_SERVICE_ROLE_KEY são injetados automaticamente.
//
// Regras:
//   compra aprovada / assinatura renovada -> libera até a próxima cobrança + 3 dias de carência
//   reembolso / chargeback                -> encerra o acesso (assinatura_ate = ontem)
//   compra aprovada (1ª vez)              -> também pede o e-mail "assinatura confirmada" (emails-personal)
//   assinatura cancelada / atrasada       -> só registra o status; vale o período já pago
//   demais eventos (pix/boleto gerado...) -> só registra no log
// Log (kiwify_eventos): só campos mínimos (payloadMinimo), retenção de 180 dias.

import { createClient } from "npm:@supabase/supabase-js@2.45.4";

const CARENCIA_DIAS = 3;

type Json = Record<string, unknown>;

function pick(obj: unknown, ...paths: string[]): unknown {
  for (const path of paths) {
    let cur: unknown = obj;
    for (const k of path.split(".")) {
      if (cur && typeof cur === "object" && k in (cur as Json)) cur = (cur as Json)[k];
      else { cur = undefined; break; }
    }
    if (cur !== undefined && cur !== null && cur !== "") return cur;
  }
  return undefined;
}

function str(v: unknown): string | null {
  return v === undefined || v === null || v === "" ? null : String(v);
}

function hojeSP(): Date {
  const s = new Date().toLocaleDateString("en-CA", { timeZone: "America/Sao_Paulo" });
  return new Date(s + "T00:00:00Z");
}

function addDias(d: Date, n: number): Date {
  return new Date(d.getTime() + n * 86400000);
}

function isoDate(d: Date): string {
  return d.toISOString().slice(0, 10);
}

function parseData(v: unknown): Date | null {
  const s = str(v);
  if (!s) return null;
  const m = s.match(/^(\d{4})-(\d{2})-(\d{2})/);
  if (!m) return null;
  return new Date(`${m[1]}-${m[2]}-${m[3]}T00:00:00Z`);
}

function timingSafeEqual(a: string, b: string): boolean {
  if (a.length !== b.length) return false;
  let r = 0;
  for (let i = 0; i < a.length; i++) r |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return r === 0;
}

async function hmacSha1Hex(key: string, body: string): Promise<string> {
  const k = await crypto.subtle.importKey("raw", new TextEncoder().encode(key), { name: "HMAC", hash: "SHA-1" }, false, ["sign"]);
  const sig = await crypto.subtle.sign("HMAC", k, new TextEncoder().encode(body));
  return Array.from(new Uint8Array(sig)).map((b) => b.toString(16).padStart(2, "0")).join("");
}

function detectarPlano(p: Json): "mensal" | "anual" {
  const anualCfg = (Deno.env.get("KIWIFY_PRODUTO_ANUAL") || "").trim().toLowerCase();
  const freq = String(pick(p, "Subscription.plan.frequency", "Subscription.frequency", "subscription.plan.frequency") || "").toLowerCase();
  const nomes = [
    pick(p, "Subscription.plan.name"), pick(p, "Product.product_name"), pick(p, "Product.name"),
    pick(p, "Product.product_id"), pick(p, "Subscription.plan.id"),
  ].map((x) => String(x || "").toLowerCase()).join(" | ");
  if (anualCfg && nomes.includes(anualCfg)) return "anual";
  if (/(year|annual|anual)/.test(freq)) return "anual";
  if (/\banual\b|annual|yearly/.test(nomes)) return "anual";
  return "mensal";
}

function classificar(p: Json): { evento: string; acao: "ativar" | "revogar" | "status" | "ignorar"; status: string | null } {
  const tipo = String(pick(p, "webhook_event_type", "event", "trigger") || "").toLowerCase();
  const orderStatus = String(pick(p, "order_status") || "").toLowerCase();
  const subStatus = str(pick(p, "Subscription.status", "subscription.status"));

  if (/refund|reembols/.test(tipo) || orderStatus === "refunded") return { evento: tipo || orderStatus, acao: "revogar", status: "refunded" };
  if (/chargeback/.test(tipo) || orderStatus === "chargedback") return { evento: tipo || orderStatus, acao: "revogar", status: "chargedback" };
  if (/subscription_cancel|cancel/.test(tipo)) return { evento: tipo, acao: "status", status: "canceled" };
  if (/subscription_late|late|atras/.test(tipo)) return { evento: tipo, acao: "status", status: "late" };
  if (/order_approved|subscription_renewed|approved|renewed|aprovad|renovad/.test(tipo) || (!tipo && orderStatus === "paid")) {
    return { evento: tipo || orderStatus, acao: "ativar", status: subStatus || "active" };
  }
  return { evento: tipo || orderStatus || "desconhecido", acao: "ignorar", status: subStatus };
}

// LGPD: o log guarda só o necessário para suporte e auditoria (sem CPF, endereço, telefone,
// IP, cartão ou comissões). Registros com mais de RETENCAO_DIAS dias são apagados.
const RETENCAO_DIAS = 180;
function payloadMinimo(p: Json): Json {
  return {
    webhook_event_type: str(pick(p, "webhook_event_type", "event", "trigger")),
    order_status: str(pick(p, "order_status")),
    payment_method: str(pick(p, "payment_method")),
    approved_date: str(pick(p, "approved_date")),
    created_at: str(pick(p, "created_at")),
    product_id: str(pick(p, "Product.product_id")),
    product_name: str(pick(p, "Product.product_name", "Product.name")),
    subscription_id: str(pick(p, "subscription_id", "Subscription.id")),
    subscription_status: str(pick(p, "Subscription.status")),
    plan_name: str(pick(p, "Subscription.plan.name")),
    plan_frequency: str(pick(p, "Subscription.plan.frequency")),
    next_payment: str(pick(p, "Subscription.next_payment")),
  };
}

Deno.serve(async (req) => {
  if (req.method !== "POST") return new Response("ok", { status: 200 });

  const url = new URL(req.url);
  const webhookKey = Deno.env.get("WEBHOOK_KEY") || "";
  if (!webhookKey || !timingSafeEqual(url.searchParams.get("key") || "", webhookKey)) {
    return new Response("unauthorized", { status: 401 });
  }

  const raw = await req.text();

  // Assinatura da Kiwify: modo "só conferir" até KIWIFY_EXIGIR_ASSINATURA = "1"
  const kiwifyToken = Deno.env.get("KIWIFY_TOKEN") || "";
  let assinatura = "sem_token";
  if (kiwifyToken) {
    const sig = (url.searchParams.get("signature") || "").toLowerCase();
    const esperado = await hmacSha1Hex(kiwifyToken, raw);
    assinatura = !sig ? "ausente" : (timingSafeEqual(sig, esperado) ? "ok" : "falhou");
    if (assinatura !== "ok" && Deno.env.get("KIWIFY_EXIGIR_ASSINATURA") === "1") {
      return new Response("invalid signature", { status: 401 });
    }
  }

  let payload: Json;
  try {
    const parsed = JSON.parse(raw);
    payload = (parsed && typeof parsed === "object" && "order" in parsed && typeof parsed.order === "object") ? parsed.order : parsed;
  } catch {
    return new Response("invalid json", { status: 400 });
  }

  const sb = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, {
    auth: { persistSession: false },
  });

  const email = str(pick(payload, "Customer.email", "customer.email", "Customer.Email", "email"));
  const orderId = str(pick(payload, "order_id", "order_ref", "id"));
  const { evento, acao, status } = classificar(payload);

  let resultado = "ignorado";
  try {
    if (acao !== "ignorar") {
      const plano = detectarPlano(payload);
      let ate: string | null = null;
      if (acao === "ativar") {
        const hoje = hojeSP();
        const proxima = parseData(pick(payload, "Subscription.next_payment", "subscription.next_payment"));
        const base = proxima && proxima > hoje ? proxima : addDias(parseData(pick(payload, "approved_date", "created_at")) || hoje, plano === "anual" ? 365 : 30);
        ate = isoDate(addDias(base, CARENCIA_DIAS));
      }
      const { data, error } = await sb.rpc("aplicar_evento_assinatura", {
        p_email: email,
        p_acao: acao,
        p_plano: plano,
        p_ate: ate,
        p_status: status,
        p_customer_id: str(pick(payload, "Customer.id", "customer.id")) || email,
        p_subscription_id: str(pick(payload, "subscription_id", "Subscription.id", "subscription.id")),
      });
      if (error) throw error;
      resultado = `${acao}:${plano}:${ate ?? "-"}:${data}`;

      // E-mail "assinatura confirmada" só na primeira compra (não nas renovações mensais).
      // Falha no e-mail nunca derruba o webhook.
      if (acao === "ativar" && /order_approved|approved|aprovad/.test(evento) && !/renew|renovad/.test(evento) && email) {
        try {
          const r = await fetch(`${Deno.env.get("SUPABASE_URL")}/functions/v1/emails-personal`, {
            method: "POST",
            headers: { "Content-Type": "application/json", "x-webhook-key": webhookKey },
            body: JSON.stringify({ tipo: "assinatura", email, plano, ate }),
          });
          resultado += ` | email:${r.status}`;
        } catch (e) {
          resultado += ` | email_erro:${e instanceof Error ? e.message : String(e)}`;
        }
      }
    }
  } catch (e) {
    resultado = "erro: " + (e instanceof Error ? e.message : String(e));
  }

  resultado += ` | assinatura:${assinatura}`;
  await sb.from("kiwify_eventos").insert({ evento, order_id: orderId, email, resultado, payload: payloadMinimo(payload) });
  await sb.from("kiwify_eventos").delete().lt("recebido_em", new Date(Date.now() - RETENCAO_DIAS * 86400000).toISOString());

  if (resultado.startsWith("erro")) return new Response(resultado, { status: 500 }); // a Kiwify tenta de novo
  return new Response(JSON.stringify({ ok: true, resultado }), { status: 200, headers: { "Content-Type": "application/json" } });
});
