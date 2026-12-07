#!/usr/bin/env bash
# Re-runs the FortyGuard Temperature API trial calls.
# Usage:  export FG_API_KEY='your_key'; ./run-api-tests.sh [section]
#   sections: usage | validation | envparams | heatmap | routing | routing-time | premium | all (default)
# Writes a readable log to api-calls.log (appended) and full bodies to responses/.
# NOTE: successful calls consume credits (env_params ~2.1-2.9k, heatmap ~3.5-4.2k, satellite 14.4k, etc. of 1M-5M).
set -u
: "${FG_API_KEY:?Set FG_API_KEY first (see credentials.txt)}"
BASE="https://api.fortyguard.com"
DIR="$(cd "$(dirname "$0")" && pwd)"
LOG="$DIR/api-calls.log"; OUT="$DIR/responses"; mkdir -p "$OUT"
N=0
# call LABEL METHOD PATH [KEYMODE: ok|none|bad] [JSON BODY]
call() {
  local label="$1" method="$2" path="$3" keymode="${4:-ok}" body="${5:-}"
  N=$((N+1)); local id; id="$(date +%H%M%S)-$N"
  local hdr=() shown="curl -s -X $method '$BASE$path'"
  case "$keymode" in
    ok)  hdr=(-H "api-key: $FG_API_KEY"); shown="$shown -H 'api-key: \$FG_API_KEY'";;
    bad) hdr=(-H "api-key: invalid-key-123"); shown="$shown -H 'api-key: invalid-key-123'";;
    none) :;;
  esac
  local args=()
  if [ -n "$body" ]; then args=(-H "Content-Type: application/json" -d "$body"); shown="$shown -H 'Content-Type: application/json' -d '$body'"; fi
  shown="${shown//$FG_API_KEY/\$FG_API_KEY}"   # redact key in logs
  local f="$OUT/$id-$label.json"
  local meta; meta=$(curl -s -o "$f" -w '%{http_code} %{time_total}' -X "$method" "${hdr[@]}" "${args[@]}" "$BASE$path")
  local code=${meta% *} t=${meta#* }
  {
    echo "=== [$id] $label"
    echo "time:    $(date '+%Y-%m-%d %H:%M:%S %Z')"
    echo "command: $shown"
    echo "status:  HTTP $code   latency: ${t}s   size: $(wc -c <"$f") bytes   file: responses/$(basename "$f")"
    echo "body:    $(head -c 700 "$f" | tr '\n' ' ')"
    echo
  } | tee -a "$LOG"
  LAST_FILE="$f"
}
activity_of() { python3 -c 'import json,sys;d=json.load(open(sys.argv[1]));print((d.get("data") or {}).get("activity_id",""))' "$1" 2>/dev/null; }
poll() { # poll ACTIVITY_ID [max_tries]
  local aid="$1" max="${2:-30}" i
  for i in $(seq 1 "$max"); do
    call "status-$aid" GET "/v1/status/$aid" ok
    if grep -qiE '"status": *"(Completed|Failed|succeeded|error)"' "$LAST_FILE"; then return; fi
    sleep 5
  done
}

section_usage() {
  call usage-valid POST /v1/system/fetch-api-key-usage none "{\"api_key\":\"$FG_API_KEY\"}"
  call usage-badkey POST /v1/system/fetch-api-key-usage none '{"api_key":"invalid-key-123"}'
}
section_validation() {
  local P='/v1/env_params'
  local OK='{"latitude":33.4484,"longitude":-112.074,"temperature":35,"date_time":{"start_date":"2025-09-20","start_time":"14:00","filter_type":1}}'
  call env-invalid-key POST $P bad "$OK"
  call env-no-key POST $P none "$OK"
  call env-empty-body POST $P ok '{}'
  call env-missing-temperature POST $P ok '{"latitude":33.4484,"longitude":-112.074,"date_time":{"start_date":"2025-09-20","start_time":"14:00","filter_type":1}}'
  call env-lat-out-of-range POST $P ok '{"latitude":123.4,"longitude":-112.074,"temperature":35,"date_time":{"start_date":"2025-09-20","start_time":"14:00","filter_type":1}}'
  call env-non-us-cairo POST $P ok '{"latitude":30.0444,"longitude":31.2357,"temperature":35,"date_time":{"start_date":"2025-09-20","start_time":"14:00","filter_type":1}}'
  call env-non-us-london POST $P ok '{"latitude":51.5072,"longitude":-0.1276,"temperature":20,"date_time":{"start_date":"2025-09-20","start_time":"14:00","filter_type":1}}'
  call env-bad-date-format POST $P ok '{"latitude":33.4484,"longitude":-112.074,"temperature":35,"date_time":{"start_date":"20-09-2025","start_time":"14:00","filter_type":1}}'
  call env-future-date POST $P ok '{"latitude":33.4484,"longitude":-112.074,"temperature":35,"date_time":{"start_date":"2030-01-01","start_time":"14:00","filter_type":1}}'
  call env-bad-analysis-name POST $P ok '{"latitude":33.4484,"longitude":-112.074,"temperature":35,"date_time":{"start_date":"2025-09-20","start_time":"14:00","filter_type":1},"analysis":["nonsense"]}'
  call env-temperature-as-string POST $P ok '{"latitude":33.4484,"longitude":-112.074,"temperature":"hot","date_time":{"start_date":"2025-09-20","start_time":"14:00","filter_type":1}}'
  call status-unknown-id GET /v1/status/does-not-exist ok
  call status-no-key GET /v1/status/does-not-exist none
  call heatmap-open-polygon POST /v1/heatmap ok '{"polygon_aoi":{"type":"FeatureCollection","features":[{"type":"Feature","properties":{},"geometry":{"type":"Polygon","coordinates":[[[-74.017,40.705],[-74.003,40.705],[-74.003,40.718],[-74.017,40.719]]]}}]},"date_time":{"start_date":"2025-07-15","start_time":"14:00","filter_type":1},"granularity":100}'
  call heatmap-bad-granularity POST /v1/heatmap ok '{"polygon_aoi":{"type":"FeatureCollection","features":[{"type":"Feature","properties":{},"geometry":{"type":"Polygon","coordinates":[[[-74.017,40.705],[-74.003,40.705],[-74.003,40.718],[-74.017,40.718],[-74.017,40.705]]]}}]},"date_time":{"start_date":"2025-07-15","start_time":"14:00","filter_type":1},"granularity":42}'
  call routing-same-point POST /v1/routing ok '{"origin":{"lat":40.78,"lon":-73.96},"destination":{"lat":40.78,"lon":-73.96},"departure_time":"2025-07-15T12:00:00Z"}'
}
section_envparams() {
  call env-phoenix-docs-example POST /v1/env_params ok '{"latitude":33.4484,"longitude":-112.074,"temperature":35,"date_time":{"start_date":"2025-09-20","start_time":"14:00","filter_type":1}}'
  call env-nyc-doc-sample POST /v1/env_params ok '{"latitude":40.7128,"longitude":-74.006,"temperature":32.5,"date_time":{"start_date":"2024-07-15","start_time":"14:00","filter_type":1}}'
  call env-nyc-3-params POST /v1/env_params ok '{"latitude":40.7128,"longitude":-74.006,"temperature":32.5,"date_time":{"start_date":"2025-07-15","filter_type":3},"analysis":["apparent_temperature_celsius","relative_humidity_percent","air_quality:idx"]}'
  local aid; aid=$(activity_of "$LAST_FILE"); [ -n "$aid" ] && poll "$aid" 12
}
section_heatmap() {
  call heatmap-nyc-fidi POST /v1/heatmap ok '{"polygon_aoi":{"type":"FeatureCollection","features":[{"type":"Feature","properties":{},"geometry":{"type":"Polygon","coordinates":[[[-74.017,40.705],[-74.003,40.705],[-74.003,40.718],[-74.017,40.718],[-74.017,40.705]]]}}]},"date_time":{"start_date":"2025-07-15","start_time":"14:00","filter_type":1},"granularity":100}'
  local aid; aid=$(activity_of "$LAST_FILE"); [ -n "$aid" ] && poll "$aid" 30
}
section_routing() {
  call routing-nyc POST /v1/routing ok '{"origin":{"lat":40.7812,"lon":-73.9665},"destination":{"lat":40.758,"lon":-73.9855},"departure_time":"2025-07-15T12:00:00Z"}'
  local aid; aid=$(activity_of "$LAST_FILE"); [ -n "$aid" ] && poll "$aid" 30
}
section_routing_time() {
  # Does departure_time change the result? (earlier: 2025-07-15T12:00Z and 2026-10-19T12:00Z gave identical output)
  local t aid
  for t in 2025-01-15T03:00:00Z 2027-06-01T18:00:00Z; do
    call "routing-nyc-$t" POST /v1/routing ok "{\"origin\":{\"lat\":40.7812,\"lon\":-73.9665},\"destination\":{\"lat\":40.758,\"lon\":-73.9855},\"departure_time\":\"$t\"}"
    aid=$(activity_of "$LAST_FILE"); [ -n "$aid" ] && poll "$aid" 30
  done
}
section_premium() {
  call heat-intel-nyc POST /v1/heat_intelligence ok '{"latitude":40.7128,"longitude":-74.006,"temperature":82.4,"date":"2025-07-15","analysis":["environmental"]}'
  local aid; aid=$(activity_of "$LAST_FILE"); [ -n "$aid" ] && poll "$aid" 60   # heat intelligence can take several minutes
  call streetview-nyc POST /v1/streetview ok '{"latitude":40.7128,"longitude":-74.006,"vertical_angle":10,"horizontal_angle":90,"back_view":false}'
  local aidsv; aidsv=$(activity_of "$LAST_FILE"); [ -n "$aidsv" ] && poll "$aidsv" 20
  call satellite-chicago POST /v1/satellite ok '{"sat":{"latitude":41.8463,"longitude":-87.7433},"date_time":{"start_date":"2025-07-15","start_time":"14:00","filter_type":1},"granularity":80}'
  local aid2; aid2=$(activity_of "$LAST_FILE"); [ -n "$aid2" ] && poll "$aid2" 12
}
echo "##### run started $(date '+%Y-%m-%d %H:%M:%S %Z') section=${1:-all}" | tee -a "$LOG"
case "${1:-all}" in
  usage) section_usage;; validation) section_validation;; envparams) section_envparams;;
  heatmap) section_heatmap;; routing) section_routing;; routing-time) section_routing_time;; premium) section_premium;;
  all) section_usage; section_validation; section_envparams; section_heatmap; section_routing; section_premium;;
  *) echo "unknown section"; exit 1;;
esac
