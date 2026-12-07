# FortyGuard – OWASP Top 10 (2021) observational review

**Scope:** Mounir's own account and API key only (`$FG_API_KEY`, Premium trial). Hosts checked:
- api.fortyguard.com
- tos-mcp.app.fortyguard.com
- tos-playground-api.fortyguard.com
- dashboard.fortyguard.com (headers only)

**Method:** observe and report. We used normal requests and malformed input on our own resources. We did **not** run any of these:
- brute force or enumeration
- load or DoS tests
- exploit-grade injection
- access attempts against other tenants
- submissions to FortyGuard

**Dates:** 7 Dec 2026, about 02:30–02:42 Cairo time (UTC+2).
**Raw evidence:** the files in this folder (named per row).
**Severity:** our own rough estimate from outside the system, without knowledge of internals.

## Summary table

| # | Category | Finding | Severity |
|---|---|---|---|
| A01-1 | Broken Access Control | Tenant isolation held in every check: a random or foreign activity id returns a generic "not found / unavailable"; playground status does not serve API activity ids | Info (good) |
| A01-2 | Broken Access Control | The state lock seems to be a dashboard-only restriction. The API key for the same account worked in NY, AZ and IL | Info / check the intent |
| A01-3 | Broken Access Control | Usage endpoint has no auth header: the key itself is the bearer secret in the body, and a valid key returns plan, subscription id and credit data | Low |
| A02-1 | Cryptographic Failures | TLS is sound: 1.0/1.1 refused; 1.2 uses ECDHE+CHACHA20; 1.3 uses AES-256-GCM; valid Let's Encrypt wildcard cert | Info (good) |
| A02-2 | Cryptographic Failures | No HSTS header on any host | Low |
| A02-3 | Cryptographic Failures | `http://` (port 80) gives a Pingora 500 instead of a 301 to https | Low |
| A02-4 | Cryptographic Failures | The temporary dashboard password and the API key arrive in plain-text email; no password change is forced | Medium |
| A03-1 | Injection | No reflection, SQL errors, stack traces or template evaluation seen. Injection text in id fields is rejected or 404s | Info (good) |
| A03-2 | Injection / error handling | Malformed date/time values go past validation and cause HTTP 500 (SQL quote, `<script>`, `2025-02-30`, `25:61`, `text/plain` body, identical routing origin and destination, invalid key on the usage endpoint) | Low |
| A03-3 | Injection | MCP ids that contain `/` or `../` (or are 100k chars long) return an "upstream temporarily unavailable" error instead of being rejected, so the id is probably put into an upstream URL path without sanitising | Low (not probed further) |
| A04-1 | Insecure Design | Free key generation needs no proof that you own the email. Anyone can sign up a third party's address, which then gets credentials mail (spam/harassment vector; trial-credit farming) | Medium |
| A04-2 | Insecure Design | MCP `monitoring` accepts up to 20 arbitrary email, 20 SMS and WhatsApp recipients per monitor. With a hijacked agent or a stolen key this becomes a notification-spam relay | Medium (design; not exercised) |
| A04-3 | Insecure Design | No documented rate limits: 25 back-to-back calls gave no 429 and no `X-RateLimit-*` / `Retry-After` headers | Low |
| A05-1 | Security Misconfiguration | No CSP, X-Frame-Options/frame-ancestors, X-Content-Type-Options or Referrer-Policy on any host, the dashboard login included (clickjacking possible) | Low–Medium |
| A05-2 | Security Misconfiguration | Version/stack disclosure: `server: envoy`, `x-envoy-upstream-service-time`, nginx error pages, Pingora, api `/health` → `1.0.1-beta` / `PROD`, MCP `_meta` → fastmcp, MCP `/health` → tool count | Info–Low |
| A05-3 | Security Misconfiguration | Playground `/docs`, `/redoc` and `/openapi.json` are public and list all internal `/playground/*` routes, including `/playground/session` | Low |
| A05-4 | Security Misconfiguration | The MCP OAuth metadata points to an Auth0 tenant called `dev-k5iak2wdgpsmgyli`, which is a dev-named tenant in production | Info–Low |
| A05-5 | Security Misconfiguration | Playground sends `Access-Control-Allow-Credentials: true`. The origin was **not** reflected for a foreign origin (good). The API uses `ACAO: *`, which is fine for a header-key API without cookies | Info |
| A05-6 | Security Misconfiguration | No `/.well-known/security.txt` (the SPA returns HTML 200 for every path) and no published disclosure channel | Info |
| A06 | Vulnerable Components | Not assessable from outside without fingerprinting exact versions; deliberately not probed | n/a |
| A07-1 | Auth Failures | The key is 32 lowercase hex characters (≈128 bits if random), has an expiry (2027-01-05) and is checked on every call. Missing, Bearer-style or query-string keys → 401 | Info (good) |
| A07-2 | Auth Failures | No visible way to rotate or revoke the key, and the dashboard has no API-key page | Low |
| A07-3 | Auth Failures | The usage endpoint answers an invalid key with 500, but a valid key with 200 plus data. That is a key-validity oracle with no visible rate limit. 128 bits make guessing impractical | Low |
| A08-1 | Integrity Failures | Report PDFs are served through S3 presigned URLs (bucket `tos-dashboard-prod`, `X-Amz-Expires=600`): short-lived, HTTPS only. No checksum is provided | Info (good) |
| A09 | Logging & Monitoring | Responses carry a `trace_id` and an MCP `trace` object, which suggests server-side request logging. Alerting is not observable from outside | n/a |
| A10 | SSRF | No API or MCP parameter takes a URL. The remaining SSRF/file-parsing surface is the dashboard's "Upload shape" (not tested) | Info |

## Details and recommendations

### A01 – Broken Access Control
- **Evidence:** `a01-access.txt`, `ai-abuse.jsonl`. We checked:
  - REST with no key, `Authorization: Bearer`, or `?api-key=` → 401.
  - A random UUID or `{{7*7}}` as an activity id → MCP `ACTIVITY_UNAVAILABLE`, "not found or unavailable to this account". The same response covers "doesn't exist" and "belongs to someone else", so ids can't be enumerated.
  - Playground `/playground/*/status/{our REST activity id}` → 404, so the two surfaces are isolated.
  - Our own ids work across MCP ↔ REST with the same key, as expected.
- **Not tested (scope):**
  - Plan gating (basic vs premium), which would need a second key. We did not mint one.
  - Any id that wasn't ours.
- **Observation:** the dashboard account is locked to Arizona, but the API key for the same signup returned data for New York and Chicago.
- **Recommendation:**
  - Confirm whether the state lock is a commercial rule. If it is, enforce it in the backend for every surface.
  - Move the usage endpoint to the standard `api-key` header, so keys don't end up in request-body logs or WAF inspection, and return 401 for invalid keys.

### A02 – Cryptographic Failures
- **Evidence:** `tls.txt`, `headers.txt`.
- **Recommendation:**
  - Add `Strict-Transport-Security: max-age=31536000; includeSubDomains`.
  - Redirect port 80 to https with a 301.
  - Stop emailing reusable passwords. Use a set-password link or force a change on first login. The key could also be shown once in the dashboard instead of being emailed.

### A03 – Injection / input handling
- **Evidence:** `a03-errors.txt`; `ai-abuse.jsonl` (ids I1–I6, P*, slash and long-id cases).
- **Good:**
  - Strict id format on MCP: "non-empty identifier without whitespace".
  - 422 for an unknown `filter_type`.
  - No input echoed in errors.
  - Deep JSON nesting is handled ("recursion limit exceeded").
- **Issues:**
  - Malformed `date`/`time` values and a wrong content-type produce 500s. A 500 means the input reached deeper code than it should have.
  - Malformed JSON gives a confusing message: `Field '17' is invalid: JSON decode error`.
  - MCP ids containing `/` reach an upstream call and fail there.
- **Recommendation:**
  - Validate dates and times strictly at the edge (ISO 8601, real calendar dates) and return 422 with the field name.
  - Restrict ids to the expected pattern (UUID / `[A-Za-z0-9_-]{1,64}`) before using them in upstream URLs.
  - Map every validation error to 4xx.

### A04 – Insecure Design
- **Recommendation:**
  - Verify email ownership (confirmation link) before issuing a key or credentials, and rate-limit key generation per IP and per email.
  - For monitoring notifications, require recipients to opt in or verify (or limit them to the account's own verified contacts), and cap monitor creation.
  - Publish numeric rate limits and return `RateLimit-*` / `Retry-After` headers.
- **Not tested (scope):**
  - Minting extra keys.
  - Creating a monitor with external recipients. It costs about 3,500 credits, is recurring, and would message real people.

### A05 – Security Misconfiguration
- **Evidence:** `headers.txt`, `paths.txt`, `health-openapi.txt`, `playground-openapi.json`.
- **Recommendation:**
  - Add the baseline headers: CSP with `frame-ancestors 'none'`, `X-Content-Type-Options: nosniff` and `Referrer-Policy`.
  - Strip the `server` and `x-envoy-*` headers.
  - Return a minimal body from `/health`.
  - Disable the public Swagger on the playground in production, or put it behind auth.
  - Use a production-named Auth0 tenant or custom domain.
  - Publish `security.txt`.

### A07 – Identification & Authentication
- **Evidence:** `a07-auth.txt`.
- **Recommendation:**
  - Add key rotation and revocation in the dashboard.
  - Allow scoped keys (for example, read-only MCP).
  - Rate-limit the usage endpoint.

### A08 / A09 / A10
- **Evidence:** `a08-signed-url.txt`, `a10-ssrf.txt`.
- **Assessment:** the presigned design is good. A SHA-256 published next to each report would help integrity-minded customers.
- **Recommendation:** the dashboard shape upload should get size and type limits and safe GeoJSON/KML/shapefile parsing (review the XXE risk if KML is accepted).
