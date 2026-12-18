# Eval runs

Each run of `eval/run.ps1` writes `<date>-<time>-<model>-<effort>.json` here (every question, answer, tool call, check, cost and time) and adds a row to `RESULTS.md`. Both are committed, so results can be compared over time. Server logs (`*.log`) are not.

The first full run (Claude Opus 5.5, medium effort) is in `RESULTS.md`; how it was run is in [docs/05-evaluation.md](../../docs/05-evaluation.md#results). Running `eval/run.ps1` needs Claude credentials on this machine (`ant auth login`, or `ANTHROPIC_API_KEY` in `server/.env`).
