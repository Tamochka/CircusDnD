import { pathToFileURL } from "node:url";
import http from "node:http";

const DEFAULT_GROQ_URL = "https://api.groq.com/openai/v1";
const DEFAULT_MODEL = "qwen/qwen3.8-27b";
const DEFAULT_TIMEOUT_MS = 30_000;
const MAX_BODY_BYTES = 128 * 1024;
const MAX_CONTEXT_BYTES = 64 * 1024;

const DIALOGUE_SCHEMA = {
  type: "object",
  additionalProperties: false,
  properties: {
    lines: {
      type: "array",
      minItems: 1,
      maxItems: 8,
      items: {
        type: "object",
        additionalProperties: false,
        properties: {
          text: { type: "string" },
          emotion: { type: "integer" },
        },
        required: ["text", "emotion"],
      },
    },
    covered_facts: {
      type: "array",
      items: { type: "string" },
    },
  },
  required: ["lines", "covered_facts"],
};

export function createServer({ env = process.env, fetchImpl = fetch } = {}) {
  const config = {
    apiKey: env.GROQ_API_KEY ?? "",
    baseUrl: (env.GROQ_BASE_URL || DEFAULT_GROQ_URL).replace(/\/$/, ""),
    model: env.GROQ_MODEL || DEFAULT_MODEL,
    timeoutMs: readPositiveInt(env.GROQ_TIMEOUT_MS, DEFAULT_TIMEOUT_MS),
  };

  return http.createServer(async (request, response) => {
    applyCors(response);
    if (request.method === "OPTIONS") {
      response.writeHead(204);
      response.end();
      return;
    }

    try {
      if (request.method === "GET" && request.url === "/healthz") {
        sendJson(response, 200, {
          ok: true,
          provider: "groq",
          model: config.model,
          configured: Boolean(config.apiKey),
        });
        return;
      }
      if (request.method === "POST" && request.url === "/v1/dialogue/generate") {
        const task = await readJsonBody(request);
        const validationError = validateTask(task);
        if (validationError) {
          sendJson(response, 400, { error: validationError });
          return;
        }
        if (!config.apiKey) {
          sendJson(response, 503, { error: "backend_missing_groq_api_key" });
          return;
        }
        const result = await generateDialogue(task, config, fetchImpl);
        sendJson(response, result.status, result.body);
        return;
      }
      sendJson(response, 404, { error: "not_found" });
    } catch (error) {
      if (error?.code === "request_too_large") {
        sendJson(response, 413, { error: "request_too_large" });
        return;
      }
      if (error?.code === "invalid_json") {
        sendJson(response, 400, { error: "invalid_json" });
        return;
      }
      console.error(error);
      sendJson(response, 500, { error: "backend_internal_error" });
    }
  });
}

async function generateDialogue(task, config, fetchImpl) {
  const controller = new AbortController();
  const timeout = setTimeout(() => controller.abort(), config.timeoutMs);
  const payload = {
    model: config.model,
    stream: false,
    temperature: 0.8,
    max_tokens: 400,
    messages: [
      {
        role: "system",
        content: [
          "Ты пишешь только текст реплик NPC для сюжетной игры.",
          "Не придумывай выборы, ветки, флаги, последствия или новые сюжетные факты.",
          "Сохраняй характер и стиль из задания.",
          "Обязательные слова должны встретиться в тексте буквально, без склонения.",
          "Верни только JSON по заданной схеме.",
        ].join(" "),
      },
      {
        role: "user",
        content: JSON.stringify({
          speaker_id: task.speaker_id,
          context: task.context,
          style: task.style,
          required_terms: task.required_terms,
          required_facts: task.required_facts,
          line_limit: 8,
        }),
      },
    ],
    response_format: {
      type: "json_schema",
      json_schema: {
        name: "dialogue_package",
        strict: true,
        schema: DIALOGUE_SCHEMA,
      },
    },
  };

  try {
    const upstream = await fetchImpl(`${config.baseUrl}/chat/completions`, {
      method: "POST",
      headers: {
        "Content-Type": "application/json",
        Authorization: `Bearer ${config.apiKey}`,
      },
      body: JSON.stringify(payload),
      signal: controller.signal,
    });
    const data = await readUpstreamJson(upstream);
    if (!upstream.ok) {
      if (upstream.status === 429) {
        return { status: 429, body: { error: "groq_rate_limited" } };
      }
      return { status: 502, body: { error: "groq_request_failed", upstream_status: upstream.status } };
    }
    const content = data?.choices?.[0]?.message?.content;
    if (typeof content !== "string" || content.trim().length === 0) {
      return { status: 502, body: { error: "groq_empty_output" } };
    }
    let dialogue;
    try {
      dialogue = JSON.parse(content);
    } catch {
      return { status: 502, body: { error: "groq_output_is_not_json" } };
    }
    if (!dialogue || !Array.isArray(dialogue.lines) || !Array.isArray(dialogue.covered_facts)) {
      return { status: 502, body: { error: "groq_output_has_invalid_shape" } };
    }
    return { status: 200, body: dialogue };
  } catch (error) {
    if (error?.name === "AbortError") {
      return { status: 504, body: { error: "groq_request_timeout" } };
    }
    return { status: 502, body: { error: "groq_network_error" } };
  } finally {
    clearTimeout(timeout);
  }
}

function validateTask(task) {
  if (!task || typeof task !== "object" || Array.isArray(task)) return "task_is_not_object";
  if (typeof task.task_id !== "string" || task.task_id.length === 0) return "task_id_required";
  if (typeof task.speaker_id !== "string" || task.speaker_id.length === 0) return "speaker_id_required";
  if (!task.context || typeof task.context !== "object" || Array.isArray(task.context)) return "context_required";
  if (typeof task.style !== "string") return "style_required";
  if (!Array.isArray(task.required_terms)) return "required_terms_required";
  if (!Array.isArray(task.required_facts)) return "required_facts_required";
  if (Buffer.byteLength(JSON.stringify(task), "utf8") > MAX_CONTEXT_BYTES) return "context_too_large";
  return null;
}

async function readJsonBody(request) {
  const chunks = [];
  let size = 0;
  for await (const chunk of request) {
    size += chunk.length;
    if (size > MAX_BODY_BYTES) {
      const error = new Error("request_too_large");
      error.code = "request_too_large";
      throw error;
    }
    chunks.push(chunk);
  }
  try {
    return JSON.parse(Buffer.concat(chunks).toString("utf8"));
  } catch {
    const error = new Error("invalid_json");
    error.code = "invalid_json";
    throw error;
  }
}

async function readUpstreamJson(response) {
  try {
    return await response.json();
  } catch {
    return {};
  }
}

function readPositiveInt(value, fallback) {
  const parsed = Number.parseInt(value ?? "", 10);
  return Number.isFinite(parsed) && parsed > 0 ? parsed : fallback;
}

function applyCors(response) {
  response.setHeader("Access-Control-Allow-Origin", "*");
  response.setHeader("Access-Control-Allow-Headers", "Content-Type");
  response.setHeader("Access-Control-Allow-Methods", "GET,POST,OPTIONS");
}

function sendJson(response, status, payload) {
  const text = JSON.stringify(payload);
  response.writeHead(status, { "Content-Type": "application/json; charset=utf-8" });
  response.end(text);
}

if (import.meta.url === pathToFileURL(process.argv[1] ?? "").href) {
  const host = process.env.HOST || "127.0.0.1";
  const port = readPositiveInt(process.env.PORT, 8787);
  const server = createServer();
  server.listen(port, host, () => {
    console.log(`CircusDnD dialogue backend listening on http://${host}:${port}`);
  });
}
