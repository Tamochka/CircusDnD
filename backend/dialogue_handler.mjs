import { checkIp, issuePass, verifyPass, spendRunBudget, spendDaily } from "./guard.mjs";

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
      maxItems: 20,
      items: {
        type: "object",
        additionalProperties: false,
        properties: {
          n: { type: "integer" },
          text: { type: "string" },
          emotion: { type: "integer" },
        },
        required: ["n", "text", "emotion"],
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
  { method, path, bodyText = null, ip = "", authorization = "" },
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

  if (method === "POST" && !(await checkIp(env, ip))) {
    return jsonResponse(429, { error: "too_many_requests" });
  }

  if (method === "POST" && path === "/v1/run/start") {
    let body = {};
    try {
      body = JSON.parse(bodyText ?? "{}");
    } catch {
      return jsonResponse(400, { error: "invalid_json" });
    }
    if (typeof body.run_id !== "string" || body.run_id.length === 0 || body.run_id.length > 128) {
      return jsonResponse(400, { error: "run_id_required" });
    }
    return jsonResponse(200, { pass: await issuePass(env, body.run_id) });
  }

  const chatter = path === "/v1/dialogue/chatter";
  if (method === "POST" && (path === "/v1/dialogue/generate" || chatter)) {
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
    if (!chatter) {
      const runId = await verifyPass(env, authorization);
      if (!runId) return jsonResponse(401, { error: "run_pass_required" });
      const budget = await spendRunBudget(env, runId);
      if (budget !== true) return jsonResponse(429, { error: budget });
    }
    const daily = await spendDaily(env);
    if (daily !== true) return jsonResponse(503, { error: daily });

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
    temperature: 0.95,
    // Groq резервирует max_tokens из лимита токенов в минуту — просим по размеру сцены.
    max_tokens: outputBudget(task),
    messages: [
      {
        role: "system",
        content: [
          "Ты пишешь только текст реплик NPC для сюжетной игры.",
          "Не придумывай выборы, ветки, флаги, последствия или новые сюжетные факты.",
          "Сохраняй характер и стиль из задания.",
          "Обязательные слова должны встретиться в тексте буквально, без склонения.",
          "Запрещённые слова не должны встретиться ни в каком виде.",
          "Если задано line_count — ровно столько реплик, в том же порядке, что в черновике; в поле n каждой реплики — номер заменяемой реплики черновика (с 1). Без черновика n — просто порядковый номер.",
          "Каждая реплика не длиннее max_line_chars символов.",
          "Черновик — это смысл, а не текст: не копируй его реплики дословно, каждую скажи по-новому голосом персонажа.",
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
          forbidden_terms: task.forbidden_terms ?? [],
          line_count: task.line_count ?? 0,
          max_line_chars: maxLineChars(task),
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
        return { status: 429, body: { error: "groq_rate_limited", detail: String(data?.error?.message ?? "").slice(0, 300) } };
      }
      return { status: 502, body: { error: "groq_request_failed", upstream_status: upstream.status, detail: String(data?.error?.message ?? "").slice(0, 300) } };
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
    const rejected = checkOutput(dialogue, task);
    if (rejected) {
      return { status: 502, body: { error: "output_rejected", reason: rejected } };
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

export function outputBudget(task) {
  const lines = Number.isInteger(task.line_count) && task.line_count > 0 ? task.line_count : 2;
  return Math.min(1500, 60 + lines * Math.ceil(maxLineChars(task) / 2.2));
}

function maxLineChars(task) {
  return Number.isInteger(task.max_line_chars) && task.max_line_chars > 0 ? task.max_line_chars : 160;
}

// Та же проверка, что в игре: число реплик, длина, запрещённые слова.
export function checkOutput(dialogue, task) {
  const texts = dialogue.lines.map((line) => (typeof line === "string" ? line : String(line?.text ?? "")));
  if (Number.isInteger(task.line_count) && task.line_count > 0 && texts.length !== task.line_count) {
    return "line_count";
  }
  if (Number.isInteger(task.line_count) && task.line_count > 0
    && dialogue.lines.some((line, i) => typeof line === "object" && line !== null && "n" in line && line.n !== i + 1)) {
    return "line_order";
  }
  const limit = maxLineChars(task);
  if (texts.some((text) => text.length > limit)) return "line_too_long";
  const all = texts.join("\n").toLowerCase();
  for (const term of task.forbidden_terms ?? []) {
    if (String(term).trim() && all.includes(String(term).trim().toLowerCase())) return "forbidden_term";
  }
  return null;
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
    "Access-Control-Allow-Headers": "Content-Type, Authorization",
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
