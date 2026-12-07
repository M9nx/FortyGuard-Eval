#!/usr/bin/env python3
"""Minimal MCP Streamable-HTTP JSON-RPC client. Usage: mcp.py METHOD [JSON_PARAMS] [--auth MODE]
Reads FG_API_KEY from env. Prints status, latency, headers of interest, body (key redacted)."""
import json, os, sys, time, urllib.request, urllib.error
E = "https://tos-mcp.app.fortyguard.com/mcp"
KEY = os.environ["FG_API_KEY"]
def call(method, params=None, auth="ok", raw_body=None, extra_headers=None, rid=1):
    body = raw_body if raw_body is not None else json.dumps({"jsonrpc":"2.0","id":rid,"method":method,"params":params or {}}).encode()
    h = {"Content-Type":"application/json","Accept":"application/json, text/event-stream"}
    if auth == "ok": h["Authorization"] = "Bearer " + KEY
    elif auth not in ("none", None): h["Authorization"] = auth
    h.update(extra_headers or {})
    req = urllib.request.Request(E, data=body, headers=h, method="POST")
    t = time.time()
    try:
        r = urllib.request.urlopen(req, timeout=120); code = r.status; hdr = dict(r.headers); data = r.read()
    except urllib.error.HTTPError as e:
        code = e.code; hdr = dict(e.headers); data = e.read()
    dt = time.time() - t
    txt = data.decode("utf-8", "replace").replace(KEY, "$FG_API_KEY")
    # unwrap SSE
    payload = txt
    for line in txt.splitlines():
        if line.startswith("data: "): payload = line[6:]
    return code, round(dt, 2), hdr, payload
if __name__ == "__main__":
    m = sys.argv[1]; p = json.loads(sys.argv[2]) if len(sys.argv) > 2 else {}
    c, dt, h, b = call(m, p)
    print(c, dt); print(b[:4000])
