# FortyGuard product evaluation

This is a personal product-evaluation package for FortyGuard's Temperature Dashboard, Temperature API and Temperature MCP. I put it together as evidence for a Software Development Internship application. I ran the trial as a new customer, used US locations only, and stayed on my own account and API key.

I tried the products the way a developer would, then went back and poked at them the way a security person would (an OWASP Top 10 style read-through plus some prompt abuse against the MCP). Everything stayed on my own account. No brute force, no load testing, nothing aimed at other users.

**No credentials are included in this repo.** The API key and dashboard password are not in any file here. In the logs the key is written as `$FG_API_KEY`. The account email and account ID were redacted from screenshots and notes before this was published.

## Where to start

- `FEEDBACK-FINAL.md` / `FortyGuard-Feedback-FINAL.pdf` is the written feedback I'm sending.
- `FortyGuard-Evaluation-Report.md` / `.pdf` is the full trial write-up, with screenshots and a redo-it-yourself guide.
- `evaluation-log.md` is the chronological log, with a timestamp for each step.
- `FORM-ANSWERS.md` / `FortyGuard-Form-Answers.pdf` has the answers I put in the feedback form.
- `cursor-mcp-session.md` is the evidence from running the MCP myself in Cursor (a normal run, then a coverage and limits run), with credit costs.

## What's in the folder

| Path | What it is |
|---|---|
| `api-calls.log` | Every REST call: the command (key redacted), time, status, latency and a trimmed body |
| `responses/` | Full REST response bodies |
| `mcp/` | MCP calls (`mcp-calls.log`), full tool schemas (`tools-list.json`) and response bodies (`out/`) |
| `docs/docs-notes.md` | What the docs say, copied snippets, plus the raw HTML shells |
| `security/` | OWASP and AI-abuse work: `owasp-findings.md`, `ai-abuse-findings.md`, the raw outputs, and the test client and battery scripts (`mcp.py`, `ai_abuse.py`) |
| `screenshots/` | Sign-up, dashboard and chat screenshots |
| `heat-intelligence-nyc-report.pdf` | The PDF the Heat Intelligence endpoint produced |
| `run-api-tests.sh`, `run-mcp-tests.sh` | Scripts to re-run the REST and MCP calls |

## Reproducing it

You need your own FortyGuard API key (the free sign-up works). Put it in an environment variable and run the scripts:

```bash
export FG_API_KEY=your_key_here

./run-api-tests.sh validation      # free, no credits used
./run-api-tests.sh all             # every REST section (usage, validation, envparams, heatmap, routing, routing-time, premium)

./run-mcp-tests.sh                 # MCP calls through the MCP Inspector CLI (needs Node/npx)
./run-mcp-tests.sh async           # just the submit and read-back flow
```

The MCP security batteries are in `security/` (`python3 security/ai_abuse.py`, which reads `FG_API_KEY` too).

Heads up: most of these calls spend credits. My whole run used roughly 100k of the 1M trial credits. The `validation` section is free.

The dashboard part was done by hand in a browser, so there's no script for it. The log and screenshots cover what I did there.

## A note on scope

This is observation and reporting only. Where a test would have meant getting at someone else's data, creating something with side effects (like a monitor that notifies real people) or generating load, I stopped and wrote it down as a recommendation instead.
