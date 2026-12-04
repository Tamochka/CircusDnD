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

export const MAX_REQUEST_BODY_BYTES = MAX_BODY_BYTES;

export function createConfig(env = {}) {
  return {
    apiKey: env.GROQ_API_KEY ?? "",
    baseUrl: (env.GROQ_BASE_URL || DEFAULT_GROQ_URL).replace(/\/$/, ""),
    model: env.GROQ_MODEL || DEFAULT_MODEL,
    timeoutMs: readPositiveInt(env.GROQ_TIMEOUT_MS, DEFAULT_TIMEOUT_MS),
  };
}

export async function handleDialogueRequest(
  { method, path, bodyText = null },
  { env = {}, fetchImpl = fetch } = {},
) {
  if (method === "OPTIONS") {
    return new Response(null, { status: 204, headers: corsHeaders() });
  }

  const config = createConfig(env);
  if (method === "GET" && path === "/healthz") {
    return jsonResponse(200, {
      ok: true,
      provider: "groq",
      model: config.model,
      configured: Boolean(config.apiKey),
    });
  }

  if (method === "POST" && path === "/v1/dialogue/generate") {
    if (bodyText === null || utf8Bytes(bodyText) > MAX_BODY_BYTES) {
      return jsonResponse(413, { error: "request_too_large" });
    }

    let task;
    try {
      task = JSON.parse(bodyText);
    } catch {
      return jsonResponse(400, { error: "invalid_json" });
    }

    const validationError = validateTask(task);
    if (validationError) {
      return jsonResponse(400, { error: validationError });
    }
    if (!config.apiKey) {
      return jsonResponse(503, { error: "backend_missing_groq_api_key" });
    }

    const result = await generateDialogue(task, config, fetchImpl);
    return jsonResponse(result.status, result.body);
  }

  return jsonResponse(404, { error: "not_found" });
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
  if (utf8Bytes(JSON.stringify(task)) > MAX_CONTEXT_BYTES) return "context_too_large";
  return null;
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

function utf8Bytes(value) {
  return new TextEncoder().encode(value).byteLength;
}

function corsHeaders() {
  return {
    "Access-Control-Allow-Origin": "*",
    "Access-Control-Allow-Headers": "Content-Type",
    "Access-Control-Allow-Methods": "GET,POST,OPTIONS",
  };
}

function jsonResponse(status, payload) {
  return new Response(JSON.stringify(payload), {
    status,
    headers: {
      ...corsHeaders(),
      "Content-Type": "application/json; charset=utf-8",
    },
  });
}
