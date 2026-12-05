#!/usr/bin/env bash
# Horizon daily run — manual, cron or launchd entry point.
# Logs to logs/daily-YYYYMMDD.log and keeps the last 30 runs.
set -u

cd "$(dirname "$0")" || exit 1

# Make sure uv and homebrew tools are found when launched by launchd/cron,
# which get a minimal PATH. Adjust if your tools live elsewhere.
export PATH="${HOME}/.local/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"

# Load secrets (DEEPSEEK_API_KEY, EMAIL_PASSWORD, ...) from .env
if [ -f .env ]; then
  set -a
  # shellcheck disable=SC1091
  . ./.env
  set +a
fi

# Optional per-machine uv settings (cache dir, mirrors, ...) kept out of git
if [ -f .env-uv.sh ]; then
  # shellcheck disable=SC1091
  . ./.env-uv.sh
fi

# The project imports as `src.*`, so the repo root must be on sys.path
export PYTHONPATH="$(pwd)"

mkdir -p logs
LOG="logs/daily-$(date +%Y%m%d).log"

{
  echo "===== $(date '+%Y-%m-%d %H:%M:%S') start ====="
  uv run horizon --log-level INFO
  echo "===== exit=$? ====="
} >> "$LOG" 2>&1

# Keep only the 30 most recent daily logs
ls -1t logs/daily-*.log 2>/dev/null | tail -n +31 | while IFS= read -r old; do
  rm -f "$old"
done
