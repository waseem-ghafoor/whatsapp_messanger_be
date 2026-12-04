# WhatsApp Messanger — Backend

Rails API backend for the WhatsApp Messanger platform.

---

## Ruby version

See `.ruby-version` (currently managed by `rbenv` / `asdf`).

---

## Setup

```bash
bundle install
bin/rails db:create db:migrate
```

Copy and fill in the environment file:

```bash
cp .env.example .env
```

---

## Environment variables

| Variable | Required | Description |
|---|---|---|
| `DATABASE_URL` | Yes | PostgreSQL connection URL |
| `SECRET_KEY_BASE` | Yes | Rails secret key base |
| `DEVISE_JWT_SECRET_KEY` | Yes | JWT signing key |
| `ENCRYPTION_KEY` | Yes | 32-byte key for `attr_encrypted` columns |
| `ENCRYPTION_SALT` | Yes | 64-character hex salt for encryption |
| `FRONTEND_URL` | Yes | CORS-allowed origin (e.g. `http://localhost:5173`) |
| `META_WEBHOOK_VERIFY_TOKEN` | Yes | Token set in Meta App Dashboard for webhook verification |
| `REDIS_URL` | Yes | Redis URL for Sidekiq |
| `API_RATE_LIMIT_PER_MINUTE` | No | Public API rate limit (default: 120) |

---

## Telegram Bot configuration

Telegram uses the **Bot API** — no OAuth, no business dashboard. You talk to
Telegram through a bot that you own. The steps below take roughly five minutes.

---

### Step 1 — Create a bot with @BotFather

1. Open Telegram and search for **@BotFather** (the official blue-tick bot).
2. Send the command:
   ```
   /newbot
   ```
3. BotFather will ask for two things in sequence:
   - **A display name** — the human-readable name shown in chats (e.g. `My Support Bot`).
   - **A username** — must end in `bot`, must be unique across Telegram
     (e.g. `my_support_bot`).
4. BotFather replies with your **bot token**, which looks like:
   ```
   123456789:ABCdefGHIjklMNOpqrsTUVwxyz
   ```
   Copy it — you will paste it into the app in Step 3.

> **Keep the token secret.** Anyone who has it can impersonate your bot and
> read every message it receives.  If a token is ever exposed, revoke it
> immediately with `/revoke` in BotFather and generate a new one.

---

### Step 2 — (Optional) Configure the bot

While still in BotFather you can set a description and profile photo that
users will see before they start a chat:

```
/setdescription   → short text shown on the bot's profile
/setabouttext     → text shown in the "About" section
/setuserpic       → upload a logo image
```

For a support-style bot, also disable the ability for users to add it to
groups (keeps it focused on direct messages):

```
/setjoingroups → Disable
```

---

### Step 3 — Connect the bot in this application

1. Sign in to the app and go to **Settings → Telegram Bots**.
2. Click **Connect Bot**.
3. Fill in:
   - **Account Name** — a label used only inside this app (e.g. `Customer Support Bot`).
   - **Bot Token** — paste the token from BotFather.
4. Click **Connect Bot**.

The app calls Telegram's `getMe` endpoint to verify the token, then saves the
bot's numeric ID and username. The account status will show **connected** on
success.

---

### Step 4 — Register a webhook so Telegram pushes messages to you

Telegram needs to know the HTTPS URL it should `POST` incoming messages to.
There are two ways to register it:

#### Option A — Automatic (recommended for production)

Set the environment variable before starting the server:

```bash
TELEGRAM_WEBHOOK_HOST=https://your-domain.com
```

The app registers the webhook automatically the first time you connect a bot
(or when you re-run **Test Connection**).

#### Option B — Manual (useful for local development or if the env var was not set)

1. In the app go to **Settings → Telegram Bots** and click **Webhook** on the
   account card.
2. Enter your full webhook URL:
   ```
   https://your-domain.com/api/webhooks/telegram/bot
   ```
3. Click **Register Webhook**.

The app calls Telegram's `setWebhook` API with a randomly-generated
`secret_token` that is stored encrypted on the account record.  Every future
update from Telegram includes this token in the
`X-Telegram-Bot-Api-Secret-Token` header so the app can route the message to
the right bot.

> **Local development with ngrok / Cloudflare Tunnel:** Telegram requires a
> publicly reachable HTTPS URL.  Run an ngrok tunnel:
> ```bash
> ngrok http 3000
> ```
> Then use the ngrok HTTPS URL as your webhook host, e.g.:
> ```
> https://abc123.ngrok-free.app/api/webhooks/telegram/bot
> ```
> Re-register the webhook each time the tunnel URL changes.

---

### Step 5 — Verify the connection

- Click **Test** on the account card.  The app calls `getMe` again and
  displays the bot's username and ID.
- Send a message to your bot from any Telegram account.  After a few seconds
  it should appear as a new conversation in **Conversations**.

---

### Telegram webhook endpoint

```
POST https://<your-host>/api/webhooks/telegram/bot
```

This endpoint:
- Requires no user authentication (Telegram calls it, not your users).
- Verifies the `X-Telegram-Bot-Api-Secret-Token` header to identify and
  authenticate the bot.
- Accepts at most 512 KiB per request.
- Enqueues a background job and returns `200 OK` immediately (Telegram retries
  if it receives anything other than a 2xx response).

---

### New environment variable

| Variable | Required | Description |
|---|---|---|
| `TELEGRAM_WEBHOOK_HOST` | No | Base URL the app registers with Telegram (e.g. `https://your-domain.com`). If blank, webhook registration is skipped on connect and must be done manually. |

---

### Supported message types

| Telegram type | Stored as |
|---|---|
| Text message | `text` |
| Photo | `image` |
| Document / file | `document` |
| Audio / voice note | `audio` |
| Video / video note | `video` |
| Sticker, poll, etc. | `unsupported` (stored, not rendered) |

Outbound messages support `text`, `image`, `document`, `audio`, and `video`.
Telegram does not have WhatsApp-style message templates, so the **Templates**
feature is not applicable to Telegram accounts.

---

### Revoking a bot token

If a token is compromised:

1. Open @BotFather and send `/mybots`.
2. Select the bot → **API Token** → **Revoke current token**.
3. BotFather issues a new token.
4. In the app: disconnect the old account (**Settings → Telegram Bots →
   Disconnect**) and connect again with the new token.

---

## Meta App configuration

1. Create a Meta App at <https://developers.facebook.com/apps/>.
2. Add the **WhatsApp** product.
3. Under **WhatsApp > Configuration**, set:
   - **Webhook URL:** `https://<your-host>/api/webhooks/meta/whatsapp`
   - **Verify Token:** value of `META_WEBHOOK_VERIFY_TOKEN`
   - **Subscribed Fields:** `messages`, `message_status`
4. Generate a System User access token with `whatsapp_business_messaging` and
   `whatsapp_business_management` permissions and store it on the WhatsApp
   account record.

---

## Production webhook URL

```
POST https://<your-host>/api/webhooks/meta/whatsapp
GET  https://<your-host>/api/webhooks/meta/whatsapp   (Meta verification probe)
```

---

## Running the queue

The platform uses **Sidekiq** for background jobs (webhook deliveries, etc.).

```bash
bundle exec sidekiq
```

Ensure Redis is running and `REDIS_URL` is set.

---

## API documentation

The Swagger UI is available at `/api-docs` once the server is running.  The
raw OpenAPI 3.0 spec is at `/api-docs/v1/openapi.yaml`.

The spec is **hand-maintained** in `swagger/v1/openapi.yaml` (Minitest is used
rather than RSpec, so rswag's spec-generation DSL is not available).  The
spec is committed alongside the code; a conformance test verifies that every
documented path is still routable.

See `docs/open-api-guide.md` for the integrator guide (authentication, sending
messages, webhook event catalogue, signature verification).

---

## Test commands

```bash
# Full test suite
bin/rails test

# Just the OpenAPI conformance test
bin/rails test test/integration/open_api/swagger_conformance_test.rb

# Lint
bin/rubocop
```

---

## System dependencies

- PostgreSQL 14+
- Redis 6+
- Ruby (see `.ruby-version`)
