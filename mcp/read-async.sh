#!/usr/bin/env bash
# usage: FG_API_KEY=... mcp/read-async.sh <heatmap_read|temperature_routing_read> <activity_id>
E="https://tos-mcp.app.fortyguard.com/mcp"
npx -y @modelcontextprotocol/inspector --cli "$E" --transport http --header "Authorization: Bearer $FG_API_KEY" --method tools/call --tool-name "$1" --tool-arg activity_id="$2"
