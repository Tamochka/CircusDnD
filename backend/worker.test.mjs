import test from "node:test";
import assert from "node:assert/strict";
import { createWorker } from "./worker.mjs";

const env = {
  GROQ_API_KEY: "test-key",
  GROQ_BASE_URL: "https://api.groq.test/openai/v1",
  GROQ_MODEL: "qwen/qwen3.8-27b",
  GROQ_TIMEOUT_MS: "1000",
};

const task = {
  task_id: "dragon_walk",
  speaker_id: "dragon",
  context: { role: "witness", scene: "corridor" },
  style: "rambling and observant",
  required_terms: ["Дракон"],
  required_facts: ["dragon_is_witness"],
};

test("Cloudflare Worker serves health endpoint", async () => {
  const worker = createWorker();
  const response = await worker.fetch(new Request("https://dialogue.test/healthz"), env);
  assert.equal(response.status, 200);
  assert.deepEqual(await response.json(), {
    ok: true,
    provider: "groq",
    model: "qwen/qwen3.8-27b",
    configured: true,
  });
});

test("Cloudflare Worker preserves dialogue contract and Groq request", async () => {
  let received;
  const worker = createWorker(async (url, options) => {
    received = { url, options, body: JSON.parse(options.body) };
    return new Response(JSON.stringify({
      choices: [{
        message: {
          content: JSON.stringify({
            lines: [{ text: "Дракон бормочет о коридоре.", emotion: 0 }],
            covered_facts: ["dragon_is_witness"],
          }),
        },
      }],
    }), { status: 200 });
  });

  const response = await worker.fetch(
    new Request("https://dialogue.test/v1/dialogue/generate", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify(task),
    }),
    env,
  );
  assert.equal(response.status, 200);
  assert.deepEqual(await response.json(), {
    lines: [{ text: "Дракон бормочет о коридоре.", emotion: 0 }],
    covered_facts: ["dragon_is_witness"],
  });
  assert.equal(received.url, "https://api.groq.test/openai/v1/chat/completions");
  assert.equal(received.options.headers.Authorization, "Bearer test-key");
  assert.equal(received.body.response_format.type, "json_schema");
  assert.equal(received.body.response_format.json_schema.strict, true);
});
