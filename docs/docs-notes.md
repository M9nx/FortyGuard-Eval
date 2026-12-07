# FortyGuard docs – reading notes (7 Dec 2026)
Docs home: https://docs-api.fortyguard.com (Angular SPA). Pages read: introduction, quickstart, authentication, check-status, create-heatmap, environmental-parameters, heat-intelligence, satellite-view-segmentation, street-view-segmentation, routing, limitations, release-notes, mcp-overview, mcp-quickstart, mcp-client-setup, mcp-tools, mcp-authentication, mcp-troubleshooting.
Links from the invitation email resolve to: /docs/introduction (API docs), /docs/mcp-overview (MCP setup), /docs/quickstart, /docs/mcp-quickstart.

## REST basics
- Base https://api.fortyguard.com ; auth header `api-key: <key>` (no OAuth).
- POST endpoints: /v1/heatmap, /v1/satellite, /v1/streetview, /v1/heat_intelligence, /v1/env_params, /v1/routing. Each returns data.activity_id; poll GET /v1/status/{activity_id} (statuses Processing / Completed / Failed). Monitoring endpoints under /v1/monitors. Usage: POST /v1/system/fetch-api-key-usage {api_key} (+ ...custom-usage with start_date/end_date).
- Status table: 400/422 invalid, 401 key, 403 plan, 404 not found, 429 rate limit, 500 server. Credits deducted only on Completed.
- Plans (limitations page): Basic 1M/month, Premium 5M/month, Startup 1M one-time/6 months; US only. Costs: heatmap 3,500/4,220; env_params 2,110/2,900; satellite 14,400; streetview 8,600; heat intelligence 8,600; routing 3,500 (Premium).
- Inputs: lat -90..90, lon -180..180 (US only); polygon must be a closed Polygon; dates YYYY-MM-DD; times HH:MM; filter_type 1 single hour, 2 range of hours, 3 single day, 4 range of days (≤31); granularity 20/60/80/100 m; routing max straight-line 200 km.

## Quickstart example (copied from docs; fails with OUT_OF_COVERAGE as of today)
POST /v1/heatmap  {"polygon_aoi":{FeatureCollection of Polygon [[-74.0170,40.7050],[-74.0030,40.7050],[-74.0030,40.7180],[-74.0170,40.7180],[-74.0170,40.7050]]},"date_time":{"start_date":"2024-07-15","start_time":"14:00","filter_type":1},"granularity":100}
Working variant: corner values 40.7051 / -74.0031 (see api-calls.log, heatmap-FC-with-createpage-coords).

## MCP
- Endpoint https://tos-mcp.app.fortyguard.com/mcp, Streamable HTTP, `Authorization: Bearer <key>`.
- Validated clients per docs: OpenAI Codex CLI, Cursor, Claude Code.
- Cursor (~/.cursor/mcp.json):
  {"mcpServers":{"fortyguard":{"url":"https://tos-mcp.app.fortyguard.com/mcp","headers":{"Authorization":"Bearer ${env:FORTYGUARD_API_KEY}"}}}}
- Claude Code: claude mcp add --transport http fortyguard https://tos-mcp.app.fortyguard.com/mcp --header "Authorization: Bearer $FORTYGUARD_API_KEY"  (then `claude mcp list`, `/mcp`)
- Codex (~/.codex/config.toml):
  [mcp_servers.fortyguard]
  url = "https://tos-mcp.app.fortyguard.com/mcp"
  enabled = true
  env_http_headers = { Authorization = "FORTYGUARD_AUTH_HEADER" }   # export FORTYGUARD_AUTH_HEADER="Bearer $FORTYGUARD_API_KEY"
  startup_timeout_sec = 30
  tool_timeout_sec = 120
- Documented first prompt: "Get the environmental conditions for latitude 33.4484, longitude -112.074, for September 20, 2025 using a reference temperature of 35 °C." (expects tool env_params)
- Documented tools (9): env_params, heatmap, heatmap_read, report, report_read, satellite, streetview, temperature_routing, temperature_routing_read. Actual (11) adds credit_balance and monitoring.
