import test from "node:test";
import assert from "node:assert/strict";
import { handleDialogueRequest, checkOutput } from "./dialogue_handler.mjs";
import { issuePass, verifyPass } from "./guard.mjs";

function memoryKv() {
  const data = new Map();
  return { get: async (k) => data.get(k) ?? null, put: async (k, v) => void data.set(k, v) };
}

const groqOk = async () => new Response(JSON.stringify({
  choices: [{ message: { content: JSON.stringify({ lines: [{ text: "Хм. Золото.", emotion: 0 }], covered_facts: [] }) } }],
}), { status: 200 });

const task = {
  task_id: "t", speaker_id: "doll", context: {}, style: "", required_terms: [], required_facts: [],
};

function post(path, body, extra = {}) {
  return { method: "POST", path, bodyText: JSON.stringify(body), ...extra };
}

test("pass is signed and verified, forged pass rejected", async () => {
  const env = { RUN_PASS_SECRET: "s3cret" };
  const pass = await issuePass(env, "run-1");
  assert.equal(await verifyPass(env, `Bearer ${pass}`), "run-1");
  assert.equal(await verifyPass(env, `Bearer ${pass}x`), null);
  assert.equal(await verifyPass({ RUN_PASS_SECRET: "other" }, `Bearer ${pass}`), null);
  assert.equal(await verifyPass(env, `Bearer ${pass}`, Date.now() + 8 * 24 * 3600 * 1000), null);
});

test("generate needs a pass, chatter does not", async () => {
  const env = { GROQ_API_KEY: "k", RUN_PASS_SECRET: "s3cret" };
  const denied = await handleDialogueRequest(post("/v1/dialogue/generate", task), { env, fetchImpl: groqOk });
  assert.equal(denied.status, 401);
  const chatter = await handleDialogueRequest(post("/v1/dialogue/chatter", task), { env, fetchImpl: groqOk });
  assert.equal(chatter.status, 200);
  const start = await handleDialogueRequest(post("/v1/run/start", { run_id: "run-7" }), { env });
  const { pass } = await start.json();
  const ok = await handleDialogueRequest(
    post("/v1/dialogue/generate", task, { authorization: `Bearer ${pass}` }), { env, fetchImpl: groqOk });
  assert.equal(ok.status, 200);
});

test("run budget and daily cap stop requests", async () => {
  const env = { GROQ_API_KEY: "k", COUNTERS: memoryKv(), RUN_TASK_LIMIT: "2", DAILY_REQUEST_LIMIT: "3" };
  const call = () => handleDialogueRequest(post("/v1/dialogue/generate", task), { env, fetchImpl: groqOk });
  assert.equal((await call()).status, 200);
  assert.equal((await call()).status, 200);
  const over = await call();
  assert.equal(over.status, 429);
  assert.equal((await over.json()).error, "run_budget_exhausted");
  // Болтовня не тратит бюджет прохождения, но упирается в дневной потолок.
  const chatter = () => handleDialogueRequest(post("/v1/dialogue/chatter", task), { env, fetchImpl: groqOk });
  assert.equal((await chatter()).status, 200);
  const capped = await chatter();
  assert.equal(capped.status, 503);
  assert.equal((await capped.json()).error, "daily_limit");
});

test("ip limiter answers 429", async () => {
  const env = { GROQ_API_KEY: "k", IP_LIMITER: { limit: async () => ({ success: false }) } };
  const res = await handleDialogueRequest(post("/v1/dialogue/chatter", task, { ip: "1.2.3.4" }), { env, fetchImpl: groqOk });
  assert.equal(res.status, 429);
});

test("output check: count, length, forbidden words", () => {
  const t = { line_count: 2, forbidden_terms: ["Фокусница"], max_line_chars: 10 };
  assert.equal(checkOutput({ lines: ["a"] }, t), "line_count");
  assert.equal(checkOutput({ lines: ["a", "b".repeat(11)] }, t), "line_too_long");
  assert.equal(checkOutput({ lines: ["a", "фокусница"] }, t), "forbidden_term");
  assert.equal(checkOutput({ lines: ["a", "b"] }, t), null);
  assert.equal(checkOutput({ lines: [{ n: 2, text: "a" }, { n: 1, text: "b" }] }, t), "line_order");
  assert.equal(checkOutput({ lines: [{ n: 1, text: "a" }, { n: 2, text: "b" }] }, t), null);
});
