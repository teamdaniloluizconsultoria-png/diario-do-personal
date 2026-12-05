// Diário do Personal — Envio de notificações push (Web Push / VAPID) para Personal e aluno
// Chamada por public._disparar_push() via pg_net:
//   POST { user_id, title, body, tag, url }  com header x-webhook-key = WEBHOOK_KEY
//   url (opcional): só "/login/" ou "/login/?aba=<letras>" (abre a aba certa do app ao tocar na notificação)
// Envia para todos os aparelhos em public.push_inscricoes do usuário e remove inscrições
// que o navegador já invalidou (HTTP 404/410). Deploy com verify_jwt = false.
// Chaves VAPID vêm do Vault via RPC vapid_chaves() (só service_role).

import { createClient } from "npm:@supabase/supabase-js@2.45.4";
import webpush from "npm:web-push@3.6.7";

const SUBJECT = "mailto:contato@diariodopersonal.com.br";

function timingSafeEqual(a: string, b: string): boolean {
  if (a.length !== b.length) return false;
  let r = 0;
  for (let i = 0; i < a.length; i++) r |= a.charCodeAt(i) ^ b.charCodeAt(i);
  return r === 0;
}

Deno.serve(async (req) => {
  if (req.method !== "POST") return new Response("ok");
  const key = Deno.env.get("WEBHOOK_KEY") || "";
  const got = req.headers.get("x-webhook-key") || "";
  if (!key || !timingSafeEqual(got, key)) return new Response("unauthorized", { status: 401 });

  let body: Record<string, unknown>;
  try { body = await req.json(); } catch { return new Response("invalid json", { status: 400 }); }
  const userId = String(body.user_id || "");
  if (!userId) return Response.json({ ok: false, resultado: "sem_user_id" }, { status: 400 });

  const sb = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });

  const { data: chaves, error: errChaves } = await sb.rpc("vapid_chaves");
  const ch = (chaves as { public_key: string; private_key: string }[] | null)?.[0];
  if (errChaves || !ch?.public_key || !ch?.private_key) {
    return new Response("erro: chaves VAPID ausentes", { status: 500 });
  }
  webpush.setVapidDetails(SUBJECT, ch.public_key, ch.private_key);

  const { data: subs, error } = await sb.from("push_inscricoes").select("endpoint,p256dh,auth").eq("user_id", userId);
  if (error) return new Response("erro: " + error.message, { status: 500 });
  if (!subs || !subs.length) return Response.json({ ok: true, resultado: "sem_aparelhos" });

  const urlPedida = typeof body.url === "string" ? body.url : "";
  const payload = JSON.stringify({
    title: String(body.title || "Diário do Personal").slice(0, 80),
    body: String(body.body || "").slice(0, 240),
    tag: body.tag ? String(body.tag).slice(0, 64) : undefined,
    url: /^\/login\/(\?aba=[a-z]{2,12})?$/.test(urlPedida) ? urlPedida : "/login/",
  });

  let enviados = 0, removidos = 0, falhas = 0;
  for (const s of subs) {
    try {
      await webpush.sendNotification(
        { endpoint: s.endpoint, keys: { p256dh: s.p256dh, auth: s.auth } },
        payload,
        { TTL: 60 * 60 * 12, urgency: "high" },
      );
      enviados++;
      await sb.from("push_inscricoes").update({ ultimo_envio_ok_em: new Date().toISOString() }).eq("endpoint", s.endpoint);
    } catch (e) {
      const status = (e as { statusCode?: number })?.statusCode;
      if (status === 404 || status === 410) {
        await sb.from("push_inscricoes").delete().eq("endpoint", s.endpoint);
        removidos++;
      } else {
        falhas++;
      }
    }
  }
  return Response.json({ ok: true, resultado: { enviados, removidos, falhas } });
});
