# Run Horizon every morning (macOS launchd)

[中文版](README-DAILY.zh-CN.md) · [What's different in this fork](FORK.md)

One clone, one plist, one digest in your inbox at 07:00.

## 1. Prepare the clone

```bash
git clone https://github.com/<you>/horizon-daily.git
cd horizon-daily
uv sync

cp data/config.example.json data/config.json
cp .env.example .env
# edit .env: DEEPSEEK_API_KEY=..., EMAIL_PASSWORD=...
# edit data/config.json: model, language(s), delivery, sources
```

Try one run before scheduling anything:

```bash
./run-daily.sh
tail -n 40 logs/daily-$(date +%Y%m%d).log
```

Look for `Sent summary to ...` and the token-usage line.

## 2. Install the daily job

```bash
./scripts/install-launchd.sh install
```

The script renders `launchd/top.horizon.daily.plist.template` with **your** clone path, copies it to `~/Library/LaunchAgents/top.horizon.daily.plist`, and bootstraps it. It runs at 07:00 local time, and **missed runs are not replayed** — if the Mac was asleep, the digest simply does not happen that day.

Trigger it immediately without waiting for 07:00:

```bash
launchctl kickstart -k gui/$(id -u)/top.horizon.daily
```

Check state:

```bash
launchctl print gui/$(id -u)/top.horizon.daily | head -20
```

## 3. Logs

| File | Content |
|---|---|
| `logs/daily-YYYYMMDD.log` | full run output, one file per day, last 30 kept |
| `logs/launchd.out.log` | launchd-level stdout |
| `logs/launchd.err.log` | launchd-level stderr — check here first when nothing runs |

## 4. Uninstall

```bash
./scripts/install-launchd.sh uninstall
```

## 5. Alternatives

- **cron** (no LaunchAgent needed): `0 7 * * * /absolute/path/to/run-daily.sh`
- **manual / CI**: `run-daily.sh` is just a wrapper around `uv run horizon`.

## Notes

- `run-daily.sh` loads secrets from `.env`; nothing secret belongs in git. `.env` is already ignored.
- The job runs with a minimal `PATH`. If `uv` lives somewhere unusual, edit the `PATH` line at the top of `run-daily.sh`.
- A run costs whatever your model charges; keep `max_items` modest and let prompt caching do the rest.
- macOS may require granting the job **Full Disk Access** if your clone sits under `~/Documents`, `~/Desktop` or `~/Downloads` (System Settings → Privacy & Security → Full Disk Access). Without it the job fails silently in `launchd.err.log`.
