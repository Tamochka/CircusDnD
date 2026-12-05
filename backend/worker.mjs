import { handleDialogueRequest } from "./dialogue_handler.mjs";

export function createWorker(fetchImpl = fetch) {
  return {
    async fetch(request, env) {
      const url = new URL(request.url);
      const bodyText = request.method === "POST" ? await request.text() : null;
      return handleDialogueRequest(
        {
          method: request.method,
          path: url.pathname,
          bodyText,
          ip: request.headers.get("CF-Connecting-IP") ?? "",
          authorization: request.headers.get("Authorization") ?? "",
        },
        { env, fetchImpl },
      );
    },
  };
}

export default createWorker();
