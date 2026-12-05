# CircusDnD dialogue backend

Backend-прокси для генерации сюжетных реплик через Groq Free Tier.
Ключ Groq хранится только на backend и не попадает в Godot-клиент.

По умолчанию используется `qwen/qwen3.8-27b`, потому что Groq поддерживает для
него строгий JSON Schema-вывод. Модель можно заменить через `GROQ_MODEL`.

## Запуск

1. Создать бесплатный API key в Groq Console.
2. Запустить backend:

```sh
cd backend
export GROQ_API_KEY="..."
npm start
```

Backend слушает `http://127.0.0.1:8787`.

Настройки:

- `GROQ_API_KEY` — секретный ключ, только на backend;
- `GROQ_MODEL` — по умолчанию `qwen/qwen3.8-27b`;
- `GROQ_TIMEOUT_MS`, `HOST`, `PORT`.

Для бесплатного тарифа Groq публикует лимиты этой модели: 30 запросов в минуту,
1000 запросов в день, 8000 токенов в минуту и 200000 токенов в день. При `429`
игра оставляет задачу retryable и может предложить fallback.

## Деплой в Cloudflare Workers

Cloudflare Worker не требует держать компьютер или отдельную виртуальную машину
включёнными. Worker принимает запросы игры и хранит Groq-ключ в зашифрованном
secret binding.

1. Установить Wrangler и войти в Cloudflare:

```sh
cd backend
npx wrangler@latest login
```

2. Загрузить ключ только в Cloudflare Secrets:

```sh
npx wrangler@latest secret put GROQ_API_KEY
```

3. Опубликовать Worker:

```sh
npx wrangler@latest deploy
```

После деплоя Cloudflare покажет URL вида
`https://circusdnd-dialogue-backend.<account>.workers.dev`. Для Godot нужен полный
endpoint:

```text
https://circusdnd-dialogue-backend.<account>.workers.dev/v1/dialogue/generate
```

Перед подключением игры можно проверить состояние Worker:

```sh
curl https://circusdnd-dialogue-backend.<account>.workers.dev/healthz
```

Для локального запуска Worker используется `npm run worker:dev`. Конфигурация
лежит в `wrangler.toml`, а секреты локальной разработки — в `.dev.vars`;
оба варианта уже добавлены в `.gitignore`.

Ограничения бесплатного тарифа и secrets: [Cloudflare Workers limits](https://developers.cloudflare.com/workers/platform/limits/), [Cloudflare Workers secrets](https://developers.cloudflare.com/workers/configuration/secrets/).

## Тесты

```sh
npm test
```

## Защита (джем-сборка)

- `POST /v1/run/start {"run_id"}` → `{"pass"}` — пропуск на прохождение. Игра берёт его один раз и шлёт в `Authorization: Bearer`.
- `/v1/dialogue/generate` требует пропуск, если задан секрет `RUN_PASS_SECRET` (`npx wrangler secret put RUN_PASS_SECRET`). Без секрета пропуск не проверяется (локальная разработка).
- `/v1/dialogue/chatter` — живая болтовня Дракона, без пропуска.
- Лимит на IP: binding `IP_LIMITER` в `wrangler.toml` (60 запросов в минуту).
- Бюджет задач на прохождение (`RUN_TASK_LIMIT`) и дневной потолок (`DAILY_REQUEST_LIMIT`) считаются в KV `COUNTERS`. Пока KV не подключён, они не проверяются.
- Ответ модели проверяется на сервере и в игре одинаково: число реплик, длина, запрещённые слова.
- Адрес сервера в игре: настройка проекта `ai_dialogue/backend_url` или переменная `AI_DIALOGUE_BACKEND_URL`.
