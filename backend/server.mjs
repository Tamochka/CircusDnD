import { pathToFileURL } from "node:url";
import http from "node:http";
import { handleDialogueRequest, MAX_REQUEST_BODY_BYTES } from "./dialogue_handler.mjs";

export function createServer({ env = process.env, fetchImpl = fetch } = {}) {
  return http.createServer(async (request, response) => {
    try {
      const bodyText = request.method === "POST" ? await readBody(request) : null;
      const result = await handleDialogueRequest(
        {
          method: request.method,
          path: new URL(request.url ?? "/", "http://127.0.0.1").pathname,
          bodyText,
          ip: request.socket.remoteAddress ?? "",
          authorization: request.headers.authorization ?? "",
        },
        { env, fetchImpl },
      );
      await writeResponse(response, result);
    } catch (error) {
      if (error?.code === "request_too_large") {
        await writeJson(response, 413, { error: "request_too_large" });
        return;
      }
      console.error(error);
      await writeJson(response, 500, { error: "backend_internal_error" });
    }
  });
}

async function readBody(request) {
  const chunks = [];
  let size = 0;
  for await (const chunk of request) {
    size += chunk.length;
    if (size > MAX_REQUEST_BODY_BYTES) {
      const error = new Error("request_too_large");
      error.code = "request_too_large";
      throw error;
    }
    chunks.push(chunk);
  }
  return Buffer.concat(chunks).toString("utf8");
}

async function writeResponse(response, result) {
  for (const [name, value] of result.headers) {
    response.setHeader(name, value);
  }
  response.writeHead(result.status);
  response.end(await result.text());
}

async function writeJson(response, status, payload) {
  response.setHeader("Access-Control-Allow-Origin", "*");
  response.setHeader("Content-Type", "application/json; charset=utf-8");
  response.writeHead(status);
  response.end(JSON.stringify(payload));
}

if (import.meta.url === pathToFileURL(process.argv[1] ?? "").href) {
  const host = process.env.HOST || "127.0.0.1";
  const port = Number.parseInt(process.env.PORT || "8787", 10);
  const server = createServer();
  server.listen(port, host, () => {
    console.log(`CircusDnD dialogue backend listening on http://${host}:${port}`);
  });
}
