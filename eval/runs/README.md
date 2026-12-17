# Eval runs

Each run of `eval/run.ps1` writes `<date>-<time>-<model>-<effort>.json` here (every question, answer, tool call, check, cost and time) and adds a row to `RESULTS.md`. Both are committed, so results can be compared over time. Server logs (`*.log`) are not.

No real-model runs yet: they need Claude credentials on this machine (`ant auth login`, or `ANTHROPIC_API_KEY` in `server/.env`). See [docs/05-evaluation.md](../../docs/05-evaluation.md).
