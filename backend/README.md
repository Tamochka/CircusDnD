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

## Тесты

```sh
npm test
```
