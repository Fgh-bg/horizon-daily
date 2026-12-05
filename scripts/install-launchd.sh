#!/usr/bin/env bash
# Install (or reinstall) the daily 07:00 launchd job for this clone.
# Usage: ./scripts/install-launchd.sh [install|uninstall]
set -euo pipefail

ACTION="${1:-install}"
REPO_DIR="$(cd "$(dirname "$0")/.." && pwd)"
LABEL="top.horizon.daily"
AGENTS_DIR="${HOME}/Library/LaunchAgents"
PLIST="${AGENTS_DIR}/${LABEL}.plist"

case "$ACTION" in
  install)
    mkdir -p "$AGENTS_DIR" "$REPO_DIR/logs"
    sed "s|__HORIZON_DIR__|${REPO_DIR}|g" \
      "$REPO_DIR/launchd/${LABEL}.plist.template" > "$PLIST"

    launchctl bootout "gui/$(id -u)/${LABEL}" 2>/dev/null || true
    launchctl bootstrap "gui/$(id -u)" "$PLIST"

    echo "Installed: $PLIST"
    echo "Schedule:  every day at 07:00 (local time)"
    echo "Test now:  launchctl kickstart -k gui/$(id -u)/${LABEL}"
    echo "Logs:      $REPO_DIR/logs/daily-\$(date +%Y%m%d).log"
    ;;
  uninstall)
    launchctl bootout "gui/$(id -u)/${LABEL}" 2>/dev/null || true
    rm -f "$PLIST"
    echo "Removed $LABEL"
    ;;
  *)
    echo "Usage: $0 [install|uninstall]" >&2
    exit 1
    ;;
esac
