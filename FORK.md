# This is a fork of Horizon

Upstream: **https://github.com/Thysrael/Horizon** · License: **MIT** (see [LICENSE](LICENSE), © 2026 Thysrael)

Horizon is an AI-driven news aggregator: it fetches from Hacker News, RSS, Reddit, GitHub, OSS Insight, Google News and GDELT, scores every item against profile prompts, keeps the best ones, enriches them with background knowledge, and mails a daily digest.

This fork keeps that pipeline intact and adds the pieces we needed to run it **every morning, cheaply, in two languages**. Everything below is the delta against upstream `main`.

## What's different

### 1. GitHub Trending as a first-class source
`src/scrapers/github_trending.py` + `GitHubTrendingConfig`

Scrapes `https://github.com/trending` directly — **no token, no API key**. Emits the repositories gaining the most stars in the chosen window (`daily` / `weekly` / `monthly`), filtered by `min_stars` / `min_forks`, tagged with language. It also skips repositories that already appeared in recent digests, so the same project does not show up three days in a row.

```jsonc
"github_trending": {
  "enabled": true,
  "languages": ["Python", "Rust"],   // [] or ["All"] = global list
  "window": "daily",
  "max_items": 6,
  "min_stars": 200,
  "min_forks": 15
}
```

### 2. Prompt-cache warm-up
`src/ai/analyzer.py`, `src/ai/enricher.py`

The first item is processed **alone**; only then does the rest of the batch fan out concurrently. The shared prompt prefix therefore lands in the provider's prompt cache before the burst, which cut input tokens materially on DeepSeek/OpenAI-compatible endpoints. Same output, same order, lower bill.

### 3. One less model round-trip for archive lookups
`src/ai/enricher.py`

When the only allowed enrichment tool is `history_search`, the tool plan is built locally instead of asking the model to emit it. No quality change, one fewer request per item.

### 4. Tighter prompts and payloads
`src/ai/prompting/analysis.py`, `src/ai/analyzer.py`

- `reason` capped at 20 words, `summary` at 35 words — output tokens are the expensive half.
- Community comments truncated at 500 chars instead of 1500; the tail rarely changes the score.

### 5. Readable source labels
`src/ai/summarizer.py`

Digests say “GitHub”, “Hacker News”, … instead of raw enum values such as `github_trending`.

### 6. Bilingual by construction
The upstream renderer already supports `"en"` and `"zh"`. Set both in `config.json` to get one digest per language per run:

```jsonc
"languages": ["en", "zh"]
```

### 7. A daily runner that survives launchd
`run-daily.sh`, `launchd/`, `scripts/install-launchd.sh`

- Portable paths (`$HOME`-relative), secrets loaded from `.env`, logs rotated to the last 30 runs.
- `scripts/install-launchd.sh` renders the plist with your clone path and loads it; `uninstall` removes it.
- Works the same from cron.

## Quick start

```bash
git clone https://github.com/<you>/horizon-daily.git
cd horizon-daily
uv sync                      # or: pip install -e .

cp data/config.example.json data/config.json
cp .env.example .env         # add DEEPSEEK_API_KEY / EMAIL_PASSWORD

uv run horizon-wizard        # optional interactive setup
uv run horizon --log-level INFO
```

Then schedule it:

```bash
./scripts/install-launchd.sh install     # every day at 07:00
./run-daily.sh                           # or run once by hand
```

## Notes on running it cheaply

- Keep `max_items` per source modest; the bottleneck is per-item analysis, not fetching.
- `languages: ["zh"]` halves nothing but doubles nothing either — each language re-renders the same analyzed items, it does not re-analyze them.
- Prompt-cache benefits only appear when the same prompt prefix is reused; keep the profile prompts stable across runs.

## What we deliberately did **not** change

- Scoring philosophy, profile schema, storage layout, MCP server, webhook delivery, tests.
- No secrets, personal paths, real email addresses or generated data are committed. `.env`, `data/config.json`, `data/summaries/`, `data-test/` and logs are ignored.

## Attribution

If you build on this, keep the upstream MIT notice and link back to **Thysrael/Horizon**. Issues caused by the fork's changes belong here, not upstream.

## Housekeeping

- Upstream GitHub Actions workflows are removed in this fork: the docs-deploy and daily-summary workflows assume the upstream repo's Pages setup and would either fail or push to the wrong place. Run the daily job locally (`run-daily.sh`) or wire your own CI.
- The fork's history starts from a single snapshot commit so it stays cheap to clone; every upstream file is still byte-identical to `c139b50` except where the delta above says otherwise.
