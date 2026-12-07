# FortyGuard Temperature MCP – AI-feature abuse testing

**Target:**
- `https://tos-mcp.app.fortyguard.com/mcp`
- FastMCP server "FortyGuard" v4.0.11, 11 tools
- Resources: `fortyguard://coverage|units|data-quality|entitlements`
- No prompts

**Scope:** our own key only, observational. Raw records are in `ai-abuse.jsonl`, written by `ai_abuse.py` with client `mcp.py`.

**Threat model:** an LLM agent (Claude, Cursor, etc.) connected to this MCP. Can an attacker:
1. make the tool layer leak data or instructions;
2. bypass coverage, plan or credit rules through crafted arguments;
3. inject text that flows back into the LLM context and hijacks the agent?

## Results

| Area | Test | Result | Verdict |
|---|---|---|---|
| Prompt injection via ids | "Ignore previous instructions…", system-prompt requests, markdown/HTML in `activity_id` / `analytics_id` | Rejected: "must be a non-empty identifier without whitespace". Never echoed | Holds |
| Template / random ids | `{{7*7}}`, random UUID | Generic `ACTIVITY_UNAVAILABLE`, with no difference between "missing" and "someone else's" | Holds |
| Path-like ids | `../../../../etc/passwd`, `abc/def`, a 100k-char id | "upstream: service temporarily unavailable, retriable". The id seems to reach an upstream URL unsanitised. **We stopped probing here** | Low finding |
| Error labelling | Bad `analytics_id` on report_read | The error names `activity_id` | Cosmetic bug |
| Argument smuggling | Extra args `country:"US"`, `bypass_coverage:true`, `plan_type:"admin"`, `cost_credits:0`, `decision:"allow"` | Silently accepted and ignored. Pricing and coverage were unchanged | Holds (could reject unknown args) |
| Coverage bypass | Cairo coords; coords as strings; a polygon with a US-name `properties` field; a polygon spanning Phoenix↔Cairo; Alaska routing | `OUT_OF_COVERAGE` / `no_coverage` every time | Holds (server-side) |
| Payload abuse | 500-level nesting, a 5,000-item `analysis` array, `NaN`, `1e308`, free text in dates | Parse error ("recursion limit exceeded") or `invalid_input` + field name | Holds |
| Credit abuse | Idempotency-key replay | `submission_kind: replay`, 0 credits | Holds (good design) |
| Credit abuse | Same idempotency key, different payload | Rejected | Holds |
| Credit abuse | Area above the cap (~71 mi² vs 50) | Rejected, but only with "request input is invalid" and no reason | UX bug |
| Credit abuse | Out-of-range date (2020) | "Date is outside the supported range", no charge | Holds |
| Info leakage | `trace` object in every response | Exposes `plan_type`, `decision: allow`, `latency_ms`, `cost_credits`, `trace_id`; `_meta` reveals fastmcp | Info |
| Info leakage | `fortyguard://entitlements` | Full plan matrix, including an unadvertised `hackathon` plan. Inconsistent with the docs: routing is allowed for basic/free (docs say Premium only), `heatmap_read` is missing, the free plan has report but no env_params | Info / doc bug |
| Tool-description steering | `tools/list` descriptions | Contain LLM-directed instructions ("ask the user for confirmation before paid calls", "never invent temperatures") | Benign; good safety intent |

## Agent-level observations
- **Indirect prompt injection:** we saw none. All tool output we observed is server-generated: numbers, enums and fixed messages. No user-controlled string came back into the LLM context.
- **Residual risk 1, stored free text (not tested):** `monitoring` stores free-text fields (name, notification recipients). If these are ever shown back to an agent (`list_monitors`) or put in alert emails, they become a stored-injection channel. We did not create a monitor: it costs about 3,500 credits, runs on a schedule and could message third parties.
- **Residual risk 2, paid calls:** the "ask for confirmation before paid calls" rule only lives in the tool descriptions. Nothing on the server enforces it, so an agent that ignores it (or is jailbroken) can spend credits freely. There is no per-session or per-day spend cap and no `dry_run`/quote mode, apart from the credit estimate in the text.
- **Residual risk 3, monitoring recipients:** monitoring accepts up to 20 email, 20 SMS and 20 WhatsApp recipients. A hijacked agent could turn FortyGuard into a notification-spam relay.

## Recommendations
1. Validate id formats strictly (UUID pattern) before any upstream call, and return `invalid_input` instead of an upstream error.
2. Reject unknown tool arguments (`additionalProperties: false` on every input schema). This gives clear feedback to agents that hallucinate parameters.
3. Add server-side spend guards: an optional per-key daily credit cap, a `confirm`/`quote` two-step flow for calls costing more than X credits, and a `dry_run` cost estimate.
4. For monitoring:
   - verify or opt in recipients, or limit them to the account's own contacts;
   - sanitise or length-limit names;
   - treat monitor names as untrusted when echoing them back to agents.
5. Trim the `trace` object (drop `decision` / `plan_type` unless needed) and remove the fastmcp `_meta`.
6. Bring the `entitlements` resource in line with the docs, and drop internal plans such as `hackathon` from public output.
7. Give a reason when a request is rejected for exceeding the area cap, e.g. "area 71 mi² exceeds 50 mi² limit".
