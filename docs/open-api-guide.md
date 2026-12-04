# Open API Integration Guide

This guide walks external integrators through authenticating, sending messages,
handling webhook events, and verifying delivery signatures.

---

## Base URL

```
https://<your-host>/open_api/v1
```

A Swagger UI is available at `/api-docs` once you have deployed the application.

---

## Authentication

Every request (except `GET /ping`) must include a Bearer token in the
`Authorization` header:

```
Authorization: Bearer <your_api_token>
```

Tokens are created via the internal dashboard.  Each token carries one or more
**scopes** that restrict what it can do:

| Scope | Required for |
|---|---|
| `messages:write` | Sending messages |
| `messages:read` | Reading messages |
| `conversations:read` | Listing/reading conversations |
| `whatsapp_accounts:read` | Listing WhatsApp accounts |
| `webhooks:manage` | Full CRUD on webhooks |

---

## Sending your first message

```bash
curl -X POST https://<your-host>/open_api/v1/messages \
  -H "Authorization: Bearer <token>" \
  -H "Content-Type: application/json" \
  -d '{
    "whatsapp_account_id": 1,
    "to": "+15559998888",
    "type": "text",
    "text": { "body": "Hello from the API!" },
    "client_reference": "order-9876"
  }'
```

**Idempotency** — if you supply `client_reference`, repeated calls with the
same value return the original message (HTTP 200) without sending again.

**Success response (HTTP 201):**
```json
{
  "success": true,
  "message": "Action completed successfully.",
  "data": {
    "id": 101,
    "conversation_id": 50,
    "messaging_account_id": 1,
    "external_id": "wamid.abc123",
    "direction": "outbound",
    "message_type": "text",
    "status": "sent",
    "from_phone_number": "+15550001234",
    "to_phone_number": "+15559998888",
    "body": "Hello from the API!",
    "sent_at": "2024-01-01T12:00:00Z",
    "delivered_at": null,
    "read_at": null,
    "failed_at": null,
    "error_code": null,
    "error_message": null,
    "created_at": "2024-01-01T12:00:00Z",
    "updated_at": "2024-01-01T12:00:00Z"
  }
}
```

---

## Event catalogue

The following event types are delivered to registered webhook endpoints:

| Event | Triggered when |
|---|---|
| `message.created` | An outbound or inbound message is recorded |
| `message.status_updated` | A message status changes (sent → delivered → read / failed) |
| `conversation.created` | A new conversation thread is opened |
| `webhook.test` | A test delivery is triggered via `POST /webhooks/:id/test` |

Each delivery carries the full resource in the `data` field (see payload shape
below).

---

## Webhook payload

Every delivery is an HTTP POST to your endpoint with the following JSON body:

```json
{
  "event": "message.status_updated",
  "created_at": "2024-01-01T12:00:00Z",
  "data": {
    "id": 101,
    "conversation_id": 50,
    "messaging_account_id": 1,
    "external_id": "wamid.abc123",
    "direction": "outbound",
    "message_type": "text",
    "status": "delivered",
    "from_phone_number": "+15550001234",
    "to_phone_number": "+15559998888",
    "body": "Hello from the API!",
    "sent_at": "2024-01-01T12:00:00Z",
    "delivered_at": "2024-01-01T12:01:00Z",
    "read_at": null,
    "failed_at": null,
    "error_code": null,
    "error_message": null,
    "created_at": "2024-01-01T12:00:00Z",
    "updated_at": "2024-01-01T12:01:00Z"
  }
}
```

---

## Verifying webhook signatures

Each delivery includes an `X-Webhook-Signature` header:

```
X-Webhook-Signature: t=1704067200,v1=abc123hexhmac
```

The signature is an HMAC-SHA256 over the string `"<timestamp>.<raw_body>"`,
using the secret returned when you created the webhook.  The timestamp in the
header is also compared against the current time; deliveries older than
**300 seconds** are rejected.

This matches the implementation in `app/services/webhooks/signer.rb`.

### Ruby

```ruby
require "openssl"

def verify_signature(secret:, body:, header:, tolerance: 300)
  return false if header.nil? || header.empty?

  parts = header.split(",").each_with_object({}) do |part, h|
    k, v = part.split("=", 2)
    h[k] = v
  end

  timestamp = parts["t"].to_i
  v1        = parts["v1"]
  return false if timestamp.zero? || v1.nil?

  if tolerance
    age = (Time.now.to_i - timestamp).abs
    return false if age > tolerance
  end

  expected = OpenSSL::HMAC.hexdigest("SHA256", secret, "#{timestamp}.#{body}")
  # Constant-time comparison to prevent timing attacks.
  OpenSSL::HMAC.hexdigest("SHA256", "k", expected) ==
    OpenSSL::HMAC.hexdigest("SHA256", "k", v1)
end
```

### Node.js

```js
const crypto = require("crypto");

function verifySignature({ secret, body, header, tolerance = 300 }) {
  if (!header) return false;

  const parts = Object.fromEntries(
    header.split(",").map((p) => p.split("=", 2))
  );

  const timestamp = parseInt(parts.t, 10);
  const v1 = parts.v1;
  if (!timestamp || !v1) return false;

  if (tolerance !== null) {
    const age = Math.abs(Math.floor(Date.now() / 1000) - timestamp);
    if (age > tolerance) return false;
  }

  const expected = crypto
    .createHmac("sha256", secret)
    .update(`${timestamp}.${body}`)
    .digest("hex");

  // Constant-time comparison.
  try {
    return crypto.timingSafeEqual(
      Buffer.from(expected, "hex"),
      Buffer.from(v1, "hex")
    );
  } catch {
    return false;
  }
}
```

### Python

```python
import hashlib
import hmac
import time

def verify_signature(secret: str, body: str, header: str, tolerance: int = 300) -> bool:
    if not header:
        return False

    parts = dict(p.split("=", 1) for p in header.split(","))
    timestamp = int(parts.get("t", 0))
    v1 = parts.get("v1", "")

    if not timestamp or not v1:
        return False

    if tolerance is not None:
        age = abs(int(time.time()) - timestamp)
        if age > tolerance:
            return False

    payload = f"{timestamp}.{body}".encode()
    expected = hmac.new(secret.encode(), payload, hashlib.sha256).hexdigest()

    # Constant-time comparison.
    return hmac.compare_digest(expected, v1)
```

---

## Pagination

Paginated endpoints accept two query parameters:

| Parameter | Default | Maximum |
|---|---|---|
| `page` | 1 | — |
| `per_page` | 25 | 100 |

The `meta` field in every paginated response contains:

```json
{
  "current_page": 1,
  "per_page": 25,
  "total_entries": 42,
  "total_pages": 2
}
```

---

## Rate limits

The API allows **120 requests per minute** per token (or per IP for
unauthenticated requests).  When the limit is exceeded the response is:

```
HTTP 429 Too Many Requests

{
  "success": false,
  "message": "Too many requests.",
  "error": { "code": "RATE_LIMITED", "details": {} },
  "errors": {}
}
```

Implement exponential back-off and honour the HTTP 429 response.

---

## Error format

All error responses share the same envelope:

```json
{
  "success": false,
  "message": "Human-readable description.",
  "error": {
    "code": "MACHINE_READABLE_CODE",
    "details": {}
  },
  "errors": {}
}
```

See the OpenAPI spec (`swagger/v1/openapi.yaml`) for the full error code table.
