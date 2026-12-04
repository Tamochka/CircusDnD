import test from "node:test";
import assert from "node:assert/strict";
import { createServer } from "./server.mjs";

async function withServer(fetchImpl, callback) {
  const server = createServer({
    env: {
      GROQ_API_KEY: "test-key",
      GROQ_BASE_URL: "https://api.groq.test/openai/v1",
      GROQ_MODEL: "qwen/qwen3.8-27b",
      GROQ_TIMEOUT_MS: "1000",
    },
    fetchImpl,
  });
  await new Promise((resolve) => server.listen(0, "127.0.0.1", resolve));
  const address = server.address();
  try {
    return await callback(`http://127.0.0.1:${address.port}`);
  } finally {
    await new Promise((resolve, reject) => server.close((error) => error ? reject(error) : resolve()));
  }
}

const task = {
  task_id: "doll_intro",
  speaker_id: "doll",
  context: { role: "victim", scene: "doll_chambers" },
  style: "capricious and theatrical",
  required_terms: ["Кукла", "Фокусница"],
  required_facts: ["doll_is_victim"],
};

test("health endpoint reports configured Groq model", async () => {
  await withServer(async () => new Response("{}"), async (baseUrl) => {
    const response = await fetch(`${baseUrl}/healthz`);
    assert.equal(response.status, 200);
    assert.deepEqual(await response.json(), {
      ok: true,
      provider: "groq",
      model: "qwen/qwen3.8-27b",
      configured: true,
    });
  });
});

test("dialogue endpoint sends strict Groq request and returns structured package", async () => {
  let received;
  const fetchImpl = async (url, options) => {
    received = { url, options, body: JSON.parse(options.body) };
    return new Response(JSON.stringify({
      choices: [{
        message: {
          role: "assistant",
          content: JSON.stringify({
            lines: [{ text: "Кукла знает, что Фокусница рядом.", emotion: 1 }],
            covered_facts: ["doll_is_victim"],
          }),
        },
      }],
    }), { status: 200, headers: { "Content-Type": "application/json" } });
  };
  await withServer(fetchImpl, async (baseUrl) => {
    const response = await fetch(`${baseUrl}/v1/dialogue/generate`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify(task),
    });
    assert.equal(response.status, 200);
    assert.deepEqual(await response.json(), {
      lines: [{ text: "Кукла знает, что Фокусница рядом.", emotion: 1 }],
      covered_facts: ["doll_is_victim"],
    });
  });
  assert.equal(received.url, "https://api.groq.test/openai/v1/chat/completions");
  assert.equal(received.options.headers.Authorization, "Bearer test-key");
  assert.equal(received.body.model, "qwen/qwen3.8-27b");
  assert.equal(received.body.stream, false);
  assert.equal(received.body.response_format.type, "json_schema");
  assert.equal(received.body.response_format.json_schema.strict, true);
  assert.equal(received.body.response_format.json_schema.schema.additionalProperties, false);
});

test("invalid task is rejected before Groq request", async () => {
  let calls = 0;
  await withServer(async () => {
    calls += 1;
    return new Response("{}", { status: 500 });
  }, async (baseUrl) => {
    const response = await fetch(`${baseUrl}/v1/dialogue/generate`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ task_id: "broken" }),
    });
    assert.equal(response.status, 400);
    assert.deepEqual(await response.json(), { error: "speaker_id_required" });
  });
  assert.equal(calls, 0);
});
