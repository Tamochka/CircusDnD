// Защита от выжигания лимита Groq.
// 1) Лимит запросов на IP (Cloudflare Rate Limiting binding IP_LIMITER).
// 2) Пропуск на прохождение: HMAC-подпись run_id (RUN_PASS_SECRET) и
//    бюджет задач на одно прохождение (RUN_TASK_LIMIT, счётчик в KV COUNTERS).
// 3) Дневной общий потолок (DAILY_REQUEST_LIMIT, счётчик в KV COUNTERS).
// Всё, что не настроено, просто не проверяется (удобно локально).

const PASS_TTL_MS = 7 * 24 * 60 * 60 * 1000;
const DEFAULT_RUN_TASK_LIMIT = 150;

export async function checkIp(env, ip) {
  if (!env.IP_LIMITER?.limit || !ip) return true;
  const { success } = await env.IP_LIMITER.limit({ key: ip });
  return success;
}

export async function issuePass(env, runId, now = Date.now()) {
  if (!env.RUN_PASS_SECRET) return "dev";
  const payload = base64url(JSON.stringify({ r: runId, t: now }));
  return `${payload}.${await sign(env.RUN_PASS_SECRET, payload)}`;
}

// Возвращает run_id или null.
export async function verifyPass(env, authorization, now = Date.now()) {
  if (!env.RUN_PASS_SECRET) return "dev";
  const token = (authorization ?? "").replace(/^Bearer\s+/i, "");
  const [payload, signature] = token.split(".");
  if (!payload || !signature) return null;
  if (signature !== (await sign(env.RUN_PASS_SECRET, payload))) return null;
  try {
    const { r, t } = JSON.parse(atob(payload.replace(/-/g, "+").replace(/_/g, "/")));
    if (typeof r !== "string" || now - t > PASS_TTL_MS) return null;
    return r;
  } catch {
    return null;
  }
}

// true — можно; иначе строка с причиной.
export async function spendRunBudget(env, runId) {
  if (!env.COUNTERS) return true;
  const limit = Number.parseInt(env.RUN_TASK_LIMIT ?? "", 10) || DEFAULT_RUN_TASK_LIMIT;
  const key = `run:${runId}`;
  const used = Number.parseInt((await env.COUNTERS.get(key)) ?? "0", 10);
  if (used >= limit) return "run_budget_exhausted";
  await env.COUNTERS.put(key, String(used + 1), { expirationTtl: 7 * 24 * 3600 });
  return true;
}

export async function spendDaily(env, now = new Date()) {
  const limit = Number.parseInt(env.DAILY_REQUEST_LIMIT ?? "", 10);
  if (!env.COUNTERS || !limit) return true;
  const key = `day:${now.toISOString().slice(0, 10)}`;
  const used = Number.parseInt((await env.COUNTERS.get(key)) ?? "0", 10);
  if (used >= limit) return "daily_limit";
  await env.COUNTERS.put(key, String(used + 1), { expirationTtl: 2 * 24 * 3600 });
  return true;
}

async function sign(secret, data) {
  const key = await crypto.subtle.importKey(
    "raw", new TextEncoder().encode(secret), { name: "HMAC", hash: "SHA-256" }, false, ["sign"],
  );
  const mac = await crypto.subtle.sign("HMAC", key, new TextEncoder().encode(data));
  return bytesToBase64url(new Uint8Array(mac));
}

function base64url(text) {
  return bytesToBase64url(new TextEncoder().encode(text));
}

function bytesToBase64url(bytes) {
  let binary = "";
  for (const b of bytes) binary += String.fromCharCode(b);
  return btoa(binary).replace(/\+/g, "-").replace(/\//g, "_").replace(/=+$/, "");
}
