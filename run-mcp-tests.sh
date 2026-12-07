#!/usr/bin/env bash
# Re-runs the FortyGuard MCP trial via the MCP Inspector CLI (needs node/npx). Reads FG_API_KEY from env.
# Usage: export FG_API_KEY='your_key'; ./run-mcp-tests.sh
set -u
: "${FG_API_KEY:?Set FG_API_KEY first (see credentials.txt)}"
E="https://tos-mcp.app.fortyguard.com/mcp"
DIR="$(cd "$(dirname "$0")" && pwd)"; LOG="$DIR/mcp/mcp-calls.log"; mkdir -p "$DIR/mcp/out"; N=0
insp() { npx -y @modelcontextprotocol/inspector --cli "$E" --transport http --header "Authorization: Bearer $FG_API_KEY" "$@"; }
# run LABEL <inspector args...>
run() {
  local label="$1"; shift; N=$((N+1)); local f="$DIR/mcp/out/$N-$label.json" t0 t1
  t0=$(date +%s.%N); insp "$@" >"$f" 2>"$f.err"; local rc=$?; t1=$(date +%s.%N)
  sed -i "s/$FG_API_KEY/\$FG_API_KEY/g" "$f" "$f.err"
  { echo "=== [$N] $label"; echo "time: $(date '+%Y-%m-%d %H:%M:%S %Z')  exit=$rc  elapsed=$(python3 -c "print(round($t1-$t0,1))")s (includes npx startup)"
    echo "command: npx -y @modelcontextprotocol/inspector --cli $E --transport http --header 'Authorization: Bearer \$FG_API_KEY' $*"
    echo "stdout: $(head -c 900 "$f" | tr '\n' ' ')"; [ -s "$f.err" ] && echo "stderr: $(head -c 400 "$f.err" | tr '\n' ' ')"; echo; } | tee -a "$LOG"
}
echo "##### MCP run $(date '+%Y-%m-%d %H:%M:%S %Z')" | tee -a "$LOG"
if [ "${1:-}" != "async" ]; then
  run list-tools --method tools/list
  run credit_balance --method tools/call --tool-name credit_balance
  # Docs' first-request example (Phoenix, 2025-09-20, reference temp 35 C)  [costs 2,900 credits]
  run env_params-phoenix --method tools/call --tool-name env_params --tool-arg latitude=33.4484 --tool-arg longitude=-112.074 --tool-arg temperature=35 --tool-arg 'date_time={"start_date":"2025-09-20","start_time":"14:00","filter_type":1}'
  # Error cases
  run env_params-cairo --method tools/call --tool-name env_params --tool-arg latitude=30.0444 --tool-arg longitude=31.2357 --tool-arg temperature=35 --tool-arg 'date_time={"start_date":"2025-09-20","start_time":"14:00","filter_type":1}'
  run env_params-missing-temperature --method tools/call --tool-name env_params --tool-arg latitude=33.4484 --tool-arg longitude=-112.074 --tool-arg 'date_time={"start_date":"2025-09-20","start_time":"14:00","filter_type":1}'
  run env_params-bad-date --method tools/call --tool-name env_params --tool-arg latitude=33.4484 --tool-arg longitude=-112.074 --tool-arg temperature=35 --tool-arg 'date_time={"start_date":"20-09-2025","start_time":"14:00","filter_type":1}'
  run heatmap_read-unknown --method tools/call --tool-name heatmap_read --tool-arg activity_id=does-not-exist
  run routing_read-unknown --method tools/call --tool-name temperature_routing_read --tool-arg activity_id=does-not-exist
  run unknown-tool --method tools/call --tool-name not_a_tool
fi
if [ "${1:-}" = "async" ] || [ "${1:-}" = "all" ]; then
  # Async tools (cost credits): heatmap -> heatmap_read, temperature_routing -> temperature_routing_read; monitoring list is free
  run monitoring-list --method tools/call --tool-name monitoring --tool-arg operation=list_monitors
  run heatmap-phoenix --method tools/call --tool-name heatmap --tool-arg 'polygon_aoi={"type":"FeatureCollection","features":[{"type":"Feature","properties":{},"geometry":{"type":"Polygon","coordinates":[[[-112.080,33.440],[-112.065,33.440],[-112.065,33.452],[-112.080,33.452],[-112.080,33.440]]]}}]}' --tool-arg 'date_time={"start_date":"2025-09-20","start_time":"14:00","filter_type":1}' --tool-arg granularity=100
  run routing-nyc --method tools/call --tool-name temperature_routing --tool-arg 'origin={"lat":40.7812,"lon":-73.9665}' --tool-arg 'destination={"lat":40.758,"lon":-73.9855}' --tool-arg departure_time=2025-07-15T12:00:00Z
  echo "Now call heatmap_read / temperature_routing_read with the activity_id values printed above:"
  echo "  insp --method tools/call --tool-name heatmap_read --tool-arg activity_id=<ID>"
fi
