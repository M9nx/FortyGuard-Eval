# FortyGuard Temperature MCP: first-hand run in Cursor

I ran the FortyGuard Temperature MCP myself in Cursor. The server showed up as `fortyguard-temperature`, connected, and listed 11 tools. Plan was `premium`, and I started with 898,880 credits.

I did it in two sessions. The first was a normal functional run. The second was about coverage and limits. Everything below came from Cursor's MCP calls on my own account. No credentials are in this file.

## Session A: functional run

| Step | Tool | Input | Credits | Result |
|---|---|---|---|---|
| 1 | `credit_balance` | none | 0 | 898,880 available |
| 2 | `env_params` | Phoenix AZ (33.4484, -112.074), 2025-07-15 14:00 local, reference temperature 40.1 °C (taken from the Open-Meteo archive, because `env_params` needs one) | 2,900 | Completed in the same call. Heat index 39.8 °C, apparent 40.7 °C, wet-bulb 23.1 °C, humidity 21%, AQI (US) 61.1, clear-sky solar GHI 926.63 / DNI 874.97 / DHI 117.9 W/m², elevation 333 m, cloud cover 7 octas |
| 3 | `heatmap` | small Tempe box, 33.420,-111.945 to 33.430,-111.935 | 4,220 | `processing` plus an `activity_id` |
| 4 | `heatmap_read` (first) | the id from step 3 | 0 | Still processing |
| 5 | `heatmap_read` (about 25 s later) | same id | 0 | Completed. Mean 39.718 °C, min 39.701, max 39.788, standard deviation 0.0157 |
| 6 | `temperature_routing` | Phoenix, 33.448,-112.074 to 33.500,-112.030 | 3,500 | `processing` plus an `activity_id` |
| 7 | `temperature_routing_read` (first) | the id from step 6 | 0 | Still processing |
| 8 | `temperature_routing_read` (second) | same id | 0 | Completed. One route: 10.664 km, 8.58 min, mean 41.884 °C, peak 41.95 °C, threshold 32 °C, whole drive above it, `no_cooling_available` true, `distinct_routes` 1, `n_candidates` 5 |
| 9 | `credit_balance` | none | 0 | 888,260 available |

The second balance was exactly 10,620 below the first, which is 2,900 + 4,220 + 3,500.

## Session B: coverage and limits run

Every call below was rejected. The balance was 888,260 before and after each one. The error traces leave out `cost_credits` and show `decision: allow` and `status: error`, so the free balance reads are what show the charge was zero.

| Step | Tool | Input | Rejection | Credits |
|---|---|---|---|---|
| 1 | `env_params` | London (51.5074, -0.1278) | `no_coverage`, `OUT_OF_COVERAGE`, field `latitude`, clear message about supported US regions | 0 |
| 2 | `heatmap` | oversized box, 33.20,-112.30 to 33.70,-111.80 (roughly 1,000 sq mi, cap is 50) | `invalid_input`, code `invalid_input`, "The request input is invalid." No mention of the cap. The 4,220 charge was not reserved | 0 |
| 3 | `heatmap` | box across Nogales AZ and Nogales Sonora, 31.34,-110.97 to 31.30,-110.90 (about 11 sq mi) | `no_coverage`, `OUT_OF_COVERAGE`, field `polygon_aoi`, clear message | 0 |
| 4a | `env_params` | Phoenix, date `2025-02-30` | `invalid_input`, field `date_time.start_date`, generic message, no `code`, `latency_ms` 0 | 0 |
| 4b | `env_params` | Phoenix, time `25:61` | `invalid_input`, field `date_time.start_time`, generic message, no `code`, `latency_ms` 0 | 0 |
| 5 | `temperature_routing` | origin equal to destination (33.448, -112.074) | `invalid_input`, generic message, no field and no `code`, `latency_ms` 0 | 0 |

## What I took from it

- **Billing:** the three paid calls charged the moment they were invoked. There was no confirmation step on the server. Reads were free.
- **Billing, the good part:** every rejected call cost 0 credits, and the oversized heatmap reserved nothing.
- **Async flow:** submit returns `processing` and an `activity_id`, and the read tools completed on the second read about 25 s later.
- **Coverage errors:** clear, with a helpful message and the offending field.
- **Validation errors:** the area cap, the bad date, the bad time and identical endpoints all return "The request input is invalid." The shape isn't consistent. The area-cap error has a `code` and no field, the date and time errors have a field and no `code`, and the identical-route error has neither. None of them says what's wrong.
- **Data:** the Tempe heatmap was nearly flat (about 0.09 °C range, standard deviation 0.016 °C). The route had no cooler alternative and came out about 2 °C above the 40.1 °C reference temperature. Solar was clear-sky next to a cloud cover of 7 octas.

To repeat it, connect Cursor to `https://tos-mcp.app.fortyguard.com/mcp` with your own key as a Bearer token (see `docs/docs-notes.md`) and send the calls above. The paid calls cost 10,620 credits in total.
