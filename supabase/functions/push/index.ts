// Sends a new inbox notification (welcome, cheer or follow) to the athlete's phones via
// Firebase Cloud Messaging (HTTP v1).
//
// Called by the `notifications_push` database trigger with a secret header.
// Needs the Edge Function secret FIREBASE_SERVICE_ACCOUNT: the full JSON of a
// Firebase service account key (Firebase console → Project settings → Service accounts).
import { createClient } from "npm:@supabase/supabase-js@2.49.4";

const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, {
  auth: { persistSession: false },
});

type ServiceAccount = { project_id: string; client_email: string; private_key: string };
let cached: { token: string; expires: number } | null = null;

const b64url = (data: Uint8Array | string) =>
  btoa(typeof data === "string" ? data : String.fromCharCode(...data)).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");

async function accessToken(sa: ServiceAccount): Promise<string> {
  const now = Math.floor(Date.now() / 1000);
  if (cached && cached.expires > now + 60) return cached.token;
  const header = b64url(JSON.stringify({ alg: "RS256", typ: "JWT" }));
  const claims = b64url(JSON.stringify({
    iss: sa.client_email,
    scope: "https://www.googleapis.com/auth/firebase.messaging",
    aud: "https://oauth2.googleapis.com/token",
    iat: now,
    exp: now + 3600,
  }));
  const pem = sa.private_key.replace(/-----[^-]+-----/g, "").replace(/\s+/g, "");
  const der = Uint8Array.from(atob(pem), (c) => c.charCodeAt(0));
  const key = await crypto.subtle.importKey("pkcs8", der, { name: "RSASSA-PKCS1-v1_5", hash: "SHA-256" }, false, ["sign"]);
  const sig = new Uint8Array(await crypto.subtle.sign("RSASSA-PKCS1-v1_5", key, new TextEncoder().encode(`${header}.${claims}`)));
  const res = await fetch("https://oauth2.googleapis.com/token", {
    method: "POST",
    headers: { "Content-Type": "application/x-www-form-urlencoded" },
    body: new URLSearchParams({
      grant_type: "urn:ietf:params:oauth:grant-type:jwt-bearer",
      assertion: `${header}.${claims}.${b64url(sig)}`,
    }),
  });
  if (!res.ok) throw new Error(`Google token error ${res.status}: ${await res.text()}`);
  const j = await res.json();
  cached = { token: j.access_token, expires: now + (j.expires_in ?? 3600) };
  return cached.token;
}

Deno.serve(async (req) => {
  if (req.method !== "POST") return new Response("method not allowed", { status: 405 });

  const secret = req.headers.get("x-push-secret") ?? "";
  const { data: ok } = await db.rpc("verify_push_secret", { p_secret: secret });
  if (ok !== true) return new Response("forbidden", { status: 403 });

  const raw = Deno.env.get("FIREBASE_SERVICE_ACCOUNT");
  if (!raw) return Response.json({ skipped: "FIREBASE_SERVICE_ACCOUNT is not set" });
  const sa = JSON.parse(raw) as ServiceAccount;

  const { notification_id } = await req.json();
  const { data: n } = await db.from("notifications").select("id,user_id,actor_id,kind,post_id").eq("id", notification_id).maybeSingle();
  if (!n) return Response.json({ skipped: "notification gone" });

  const [{ data: actor }, { data: post }, { data: tokens }] = await Promise.all([
    db.from("profiles").select("name").eq("id", n.actor_id).maybeSingle(),
    n.post_id ? db.from("posts").select("title").eq("id", n.post_id).maybeSingle() : Promise.resolve({ data: null }),
    db.from("device_tokens").select("token").eq("user_id", n.user_id),
  ]);
  if (!tokens?.length) return Response.json({ sent: 0 });

  const who = actor?.name?.trim() || "An athlete";
  let title: string, body: string, route: string;
  if (n.kind === "welcome") {
    const first = actor?.name?.trim().split(/\s+/)[0];
    title = first ? `Welcome to MuscleX, ${first}! 💪` : "Welcome to MuscleX! 💪";
    body = "Your plan is ready. Start your first workout and build your streak.";
    route = "/home";
  } else if (n.kind === "cheer") {
    title = `${who} cheered your post`;
    body = post?.title ?? "Keep it up!";
    route = "/notifications";
  } else {
    title = `${who} started following you`;
    body = "Tap to see their journey and follow back.";
    route = `/athlete/${n.actor_id}`;
  }

  const token = await accessToken(sa);
  let sent = 0;
  for (const { token: device } of tokens) {
    const res = await fetch(`https://fcm.googleapis.com/v1/projects/${sa.project_id}/messages:send`, {
      method: "POST",
      headers: { Authorization: `Bearer ${token}`, "Content-Type": "application/json" },
      body: JSON.stringify({
        message: {
          token: device,
          notification: { title, body },
          data: { route, title, body, kind: n.kind },
          android: { priority: "high", notification: { channel_id: "social", icon: "ic_stat_notify", color: "#C6F432" } },
          apns: { payload: { aps: { sound: "default" } } },
        },
      }),
    });
    if (res.ok) {
      sent++;
    } else {
      const text = await res.text();
      // Uninstalled app or expired token: forget it.
      if (res.status === 404 || text.includes("UNREGISTERED") || text.includes("registration-token-not-registered")) {
        await db.from("device_tokens").delete().eq("token", device);
      } else {
        console.error("FCM error", res.status, text);
      }
    }
  }
  return Response.json({ sent });
});
