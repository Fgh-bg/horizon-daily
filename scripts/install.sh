#!/usr/bin/env bash
# Horizon 日报 · 一键安装器
#
# 用法:
#   ./scripts/install.sh --check   # 只检查环境，不改任何东西
#   ./scripts/install.sh           # 装依赖 + 生成配置骨架
#
# 装完还需要你手工填 .env 和 data/config.json，脚本末尾会列出来。

set -euo pipefail

PROJECT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$PROJECT_DIR"

CHECK_ONLY=0
for arg in "$@"; do
  case "$arg" in
    --check) CHECK_ONLY=1 ;;
    -h|--help) sed -n '1,12p' "$0"; exit 0 ;;
    *) echo "未知参数: $arg" >&2; exit 1 ;;
  esac
done

ok()   { printf '  \033[32mOK\033[0m   %s\n' "$1"; }
warn() { printf '  \033[33mWARN\033[0m %s\n' "$1"; }
bad()  { printf '  \033[31mFAIL\033[0m %s\n' "$1"; }

MISSING=0

echo "== 1. 环境 =="

if command -v git >/dev/null 2>&1; then
  ok "git $(git --version | awk '{print $3}')"
else
  bad "缺少 git"; MISSING=1
fi

if command -v uv >/dev/null 2>&1; then
  ok "uv $(uv --version 2>/dev/null | awk '{print $2}')"
else
  bad "缺少 uv —— 装它: curl -LsSf https://astral.sh/uv/install.sh | sh"; MISSING=1
fi

if command -v python3 >/dev/null 2>&1; then
  PY_VER="$(python3 -c 'import sys;print("%d.%d"%sys.version_info[:2])')"
  PY_MAJOR="${PY_VER%%.*}"; PY_MINOR="${PY_VER##*.}"
  if [ "$PY_MAJOR" -eq 3 ] && [ "$PY_MINOR" -ge 11 ]; then
    ok "python3 $PY_VER"
  else
    bad "python3 $PY_VER 太老，需要 3.11+"; MISSING=1
  fi
else
  bad "缺少 python3"; MISSING=1
fi

if [ "$MISSING" -ne 0 ]; then
  echo
  bad "先把上面 FAIL 的项装好，再重新跑一次。"
  exit 1
fi

# uv 的默认缓存/解释器目录在家目录，某些沙箱环境不可写 —— 一律导到项目内
export UV_CACHE_DIR="$PROJECT_DIR/.uv-cache"
export UV_PYTHON_INSTALL_DIR="$PROJECT_DIR/.uv-python"

echo
echo "== 2. 配置骨架 =="

if [ "$CHECK_ONLY" -eq 1 ]; then
  [ -f data/config.json ] && ok "data/config.json 已存在" || warn "data/config.json 还没有（install 会从模板生成）"
  [ -f .env ] && ok ".env 已存在" || warn ".env 还没有（install 会生成空骨架）"
  [ -f data/subscribers.json ] && ok "data/subscribers.json 已存在" || warn "data/subscribers.json 还没有"
  echo
  echo "（--check 模式，什么都没改）"
  exit 0
fi

mkdir -p data logs

if [ -f data/config.json ]; then
  ok "data/config.json 已存在，保留不动"
else
  cp templates/config.example.json data/config.json
  warn "已从模板生成 data/config.json —— 记得改 email.email_address"
fi

if [ -f data/subscribers.json ]; then
  ok "data/subscribers.json 已存在，保留不动"
else
  printf '[]\n' > data/subscribers.json
  warn "已生成空的 data/subscribers.json —— 记得填收件人"
fi

if [ -f .env ]; then
  ok ".env 已存在，保留不动"
else
  cat > .env <<'ENVEOF'
# 填完这两行再跑
DEEPSEEK_API_KEY=
EMAIL_PASSWORD=
ENVEOF
  warn "已生成 .env 骨架 —— 需要填 DEEPSEEK_API_KEY 和 EMAIL_PASSWORD"
fi
chmod 600 .env

echo
echo "== 3. 依赖 =="
uv sync --locked
ok "依赖就绪（uv.lock 锁定版本）"

echo
echo "== 4. 还差什么 =="

NEEDS=0
if grep -qE '^DEEPSEEK_API_KEY=.+$' .env; then
  ok "DEEPSEEK_API_KEY 已填"
else
  warn "DEEPSEEK_API_KEY 还是空的"; NEEDS=1
fi

if grep -qE '^EMAIL_PASSWORD=.+$' .env; then
  ok "EMAIL_PASSWORD 已填"
else
  warn "EMAIL_PASSWORD 还是空的（QQ 邮箱要用 SMTP 授权码，不是登录密码）"; NEEDS=1
fi

if grep -q 'you@qq.com' data/config.json; then
  warn "data/config.json 里 email.email_address 还是占位符 you@qq.com"; NEEDS=1
else
  ok "发件邮箱已设置"
fi

if [ "$(tr -d '[]" \n' < data/subscribers.json)" = "" ]; then
  warn "data/subscribers.json 是空的"; NEEDS=1
else
  ok "收件人已设置"
fi

echo
if [ "$NEEDS" -eq 1 ]; then
  echo "填完上面 WARN 的项，然后跑:"
  echo "  export PYTHONPATH=\"\$PWD\" && uv run horizon --log-level INFO"
else
  echo "配置齐了。跑一次试跑:"
  echo "  export PYTHONPATH=\"\$PWD\" && uv run horizon --log-level INFO"
  echo
  echo "成功标志: 日志里出现 '✅ Sent summary to <邮箱>' 且退出码 0。"
  echo "然后按 INSTALL-FOR-AI.md 第 5 节装定时任务。"
fi
