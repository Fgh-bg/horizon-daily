# 让 AI 自动装好这套日报

> 这是写给 **AI agent** 的安装手册，不是给人看的教程。
> 用户对你说「装一下这个日报」「按这个仓库布置好」的时候，从这里开始，按顺序做完，最后按验收清单逐条确认再汇报。
> 全程约 15 分钟，其中 3 分钟是等 `uv sync`。

## 你会得到什么

一个每天早上的 AI 科技日报：抓 HN / 8 个精选 RSS / OSS Insight / GitHub Trending → 模型打分筛选 → 富化摘要 → 中英双语 → 发到邮箱 → 同时生成静态站。

单次运行约 **8–11 万 tokens（¥0.3–0.5）**，DeepSeek 计价。

## 0. 四个坑，先看完再动手

这四条是这个仓库被踩出来的血泪，跳过任何一条都会浪费你半小时：

**坑 1 · uv 的家目录缓存会被沙箱拒写**
```
error: Failed to initialize cache at /Users/xxx/.cache/uv: Operation not permitted
```
先导出到项目内再跑任何 uv 命令：
```bash
export UV_CACHE_DIR="$PWD/.uv-cache"
export UV_PYTHON_INSTALL_DIR="$PWD/.uv-python"
```

**坑 2 · 项目放在 `~/Documents` 下时 launchd 一定失败**
macOS 的 TCC 隐私保护不让 launchd 启动的进程读「文稿」目录。症状：
```
/bin/zsh: can't open input file: /Users/xxx/Documents/.../run-daily.sh
```
`launchctl print` 里是 `last exit code = 127`，但文件明明存在、手动能跑。
**对策**：优先用宿主的调度器（DSH 用 `schedule_create`，见第 5 节）；一定要用 launchd 的话，把仓库挪到 `~/Library/Application Support/` 或 `~/opt/`。

**坑 3 · launchd / cron 下 `uv run horizon` 报 `No module named 'src.main'`**
非交互 shell 不把项目根加进 `sys.path`。加一行：
```bash
export PYTHONPATH="$PWD"
```

**坑 4 · 三个数据源在国内基本不可用**
- Telegram（`t.me` / `telegram.me` / `telegram.dog`）全部超时 → 配置里保持 `enabled: false`
- OSS Insight 偶发 `SSL: Hostname mismatch`（DNS 被劫持到 100.22.x.x）→ 会打一行错误，不影响主流程，**不要去修**
- GitHub Trending 网页版直连超时、gh-proxy 404 → 本仓库已改用 `api.github.com` 搜 API，不要改回网页抓取

## 1. 环境检查

> **Windows 用户**：别照下面的 bash 敲。直接看 [`INSTALL-WINDOWS.md`](INSTALL-WINDOWS.md)——PowerShell 版安装器、每日脚本、任务计划方案都在那儿，和这里是 1:1 对应的。

```bash
git --version          # 任意现代版本
uv --version           # 必需；没有就装：curl -LsSf https://astral.sh/uv/install.sh | sh
python3 --version      # 3.11+
```

任意一项缺失，先装完再往下。**不要**用 pip 裸装依赖，这个项目走 uv.lock。

## 2. 克隆与依赖

```bash
git clone https://github.com/Fgh-bg/horizon-daily.git
cd horizon-daily
export UV_CACHE_DIR="$PWD/.uv-cache"
export UV_PYTHON_INSTALL_DIR="$PWD/.uv-python"
uv sync --locked
```

或者直接跑安装脚本，它会把上面几步一起做掉：
```bash
./scripts/install.sh --check     # 只检查，不改任何东西
./scripts/install.sh             # 装依赖 + 生成配置骨架
```

## 3. 配置：三个文件

### 3.1 `.env`（密钥）

```bash
cat > .env <<'EOF'
DEEPSEEK_API_KEY=sk-xxxxxxxx
EMAIL_PASSWORD=xxxxxxxxxxxxxxxx
EOF
chmod 600 .env
```

- `DEEPSEEK_API_KEY`：https://platform.deepseek.com/api_keys
- `EMAIL_PASSWORD`：**SMTP 授权码，不是邮箱登录密码**。QQ 邮箱 → 设置 → 账户 → 开启 SMTP → 生成授权码

### 3.2 `data/config.json`（行为）

```bash
mkdir -p data
cp templates/config.example.json data/config.json
```

然后**只改这三处**，其余保持默认（默认值已经调优过）：

| 位置 | 改成什么 |
|---|---|
| `email.email_address` | 用户自己的发件邮箱 |
| `email.smtp_server` / `smtp_port` | 非 QQ 邮箱时改（Gmail: `smtp.gmail.com:587` + `smtp_use_ssl: false`） |
| `ai.model` | DeepSeek 只认 `deepseek-flash` 或 `deepseek-v4-pro`，写错会 404 |

想省 token：`ai.analysis_concurrency` 降低不会省钱（它的作用是提速）；真正省钱的是调低 `digest.max_items` 和 `github_trending.max_items`。

### 3.3 `data/subscribers.json`（收件人）

```bash
printf '["%s"]\n' "用户的邮箱" > data/subscribers.json
```

**注意**：`email.email_address`（发件人）和 `subscribers.json`（收件人）可以是同一个，但两个都得填，少一个就不发。

## 4. 试跑一次

```bash
export PYTHONPATH="$PWD"
uv run horizon --log-level INFO
```

**成功的标志**（顺序固定）：
```
📥 Fetched NN items
⭐️ Selected NN
⚖️ 选 N 条
✅ Sent summary to <邮箱>
🧮 Token usage this run: NNNNN tokens
```

退出码 0。日志里出现一次 OSS Insight 的 SSL 报错是正常的，忽略。

想看某个数据源单独有没有问题，看 `logs/run-*.log` 里的 `❌`。

**不要**为了"跑得更干净"去关掉失败的数据源——OSS Insight 失败是网络问题，关掉只是少一个来源。

## 5. 定时任务

### 方案 A · 宿主是 DSH（推荐）

用 `schedule_create` 建一个每天 07:00 的任务，`target: new`（每次开新会话跑，不污染主会话）：

```
title: "跑 Horizon 每日 AI 日报并发邮件"
rrule:
DTSTART;TZID=Asia/Shanghai:20261209T070000
RRULE:FREQ=DAILY
target: new
prompt: |
  跑今天的 Horizon 日报。
  cd <仓库绝对路径>
  export UV_CACHE_DIR="$PWD/.uv-cache" UV_PYTHON_INSTALL_DIR="$PWD/.uv-python" PYTHONPATH="$PWD"
  LOG="logs/daily-$(date +%Y%m%d).log"
  uv run horizon --log-level INFO 2>&1 | tee "$LOG"
  grep -E "Fetched|Selected|选 .* 条|Sent summary|Token usage" "$LOG"
  查余额：curl -s https://api.deepseek.com/user/balance -H "Authorization: Bearer $DEEPSEEK_API_KEY"
  用简短中文汇报：入选几条、发了没、花了多少 token、余额多少。
  失败就报错原文，不重试超过 1 次，不改配置，不重启服务。
```

建完用 `schedule_list` 确认 `nextRun` 是明天 07:00，**再告诉用户装好了**。

### 方案 B · 宿主不是 DSH（macOS launchd / Linux cron）

macOS（仓库不能在 `~/Documents` 下，见坑 2）：
```bash
./scripts/install-launchd.sh install
launchctl print gui/$(id -u)/top.horizon.daily | grep -E "state|runs|exit code"
```
Linux：
```bash
crontab -e
# 0 7 * * * cd /path/to/horizon-daily && ./scripts/run-daily-cron.sh >> logs/cron.log 2>&1
```

装完**必须**手动触发一次验证，不要只看 plist 生成成功就当装好了：
```bash
launchctl kickstart -k gui/$(id -u)/top.horizon.daily
sleep 30 && tail -20 logs/daily-$(date +%Y%m%d).log
```

### 方案 C · Windows（原生，不需要 WSL）

```powershell
powershell -ExecutionPolicy Bypass -File scripts\install-schtasks.ps1 -RunNow
```
完整说明（含 PowerShell 5.1 的 BOM 坑、锁屏不跑的问题）见 [`INSTALL-WINDOWS.md`](INSTALL-WINDOWS.md)。

## 6. 验收清单

逐条打钩，**没打过钩的不要汇报"已完成"**：

- [ ] `uv run horizon --help` 正常输出（依赖装好了）
- [ ] 试跑一次 exit 0，日志里有 `✅ Sent summary to ...`
- [ ] 用户邮箱真的收到了（问用户，别假设）
- [ ] `.env` 权限是 600，且没被提交进 git（`git status` 里看不到）
- [ ] `data/config.json` 里没有残留 `you@qq.com`
- [ ] 定时任务 `nextRun` 已确认是明天早上
- [ ] 告诉了用户：单次成本约 ¥0.3–0.5、余额、以及「DSH 不常驻就不跑」这个前提

## 7. 用户可能接着问的

- **"能不能多推几条 / 少推几条"** → 改 `digest.max_items`、`digest.category_groups.*.limit`
- **"GitHub 那栏门槛太低/太高"** → 改 `sources.github_trending.min_stars`；注意 `window: weekly` 时 1000 星约等于 2–3 条/天
- **"能不能加个源"** → `docs/` 里有各 scraper 的字段说明；RSS 直接往 `sources.rss` 数组加就行，`profile` 选 `tech-news`（快讯）或 `tech-blog`（长文）
- **"为什么重复的东西不推了"** → 跨天去重，`src/scrapers/github_trending.py` 里 `HISTORY_DAYS = 8`
- **"换成别的模型"** → `ai.provider` / `base_url` 指向任意 OpenAI 兼容端点即可

---

本仓库基于 [Thysrael/Horizon](https://github.com/Thysrael/Horizon)，MIT。改动说明见 `FORK.md`。
