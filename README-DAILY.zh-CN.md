# 每天早上自动跑 Horizon（macOS launchd）

[English](README-DAILY.md) · [这个 fork 改了什么](FORK.md)

一个 clone、一个 plist，07:00 日报进邮箱。

## 1. 准备

```bash
git clone https://github.com/<you>/horizon-daily.git
cd horizon-daily
uv sync

cp data/config.example.json data/config.json
cp .env.example .env
# 编辑 .env：DEEPSEEK_API_KEY=...、EMAIL_PASSWORD=...
# 编辑 data/config.json：模型、语言、投递方式、数据源
```

先手动跑一次再考虑定时：

```bash
./run-daily.sh
tail -n 40 logs/daily-$(date +%Y%m%d).log
```

看到 `Sent summary to ...` 和 token 统计就算通了。

## 2. 安装每日任务

```bash
./scripts/install-launchd.sh install
```

脚本会把你**当前 clone 的绝对路径**填进 `launchd/top.horizon.daily.plist.template`，写到 `~/Library/LaunchAgents/top.horizon.daily.plist` 并加载。每天 07:00（本地时间）跑一次；**错过的运行不会补跑**——Mac 当时在睡觉，那天就没有日报。

不想等到 07:00，立刻触发：

```bash
launchctl kickstart -k gui/$(id -u)/top.horizon.daily
```

查看状态：

```bash
launchctl print gui/$(id -u)/top.horizon.daily | head -20
```

## 3. 日志

| 文件 | 内容 |
|---|---|
| `logs/daily-YYYYMMDD.log` | 每次运行的完整输出，一天一个，保留最近 30 份 |
| `logs/launchd.out.log` | launchd 层 stdout |
| `logs/launchd.err.log` | launchd 层 stderr，啥都没跑起来时先看这里 |

## 4. 卸载

```bash
./scripts/install-launchd.sh uninstall
```

## 5. 其他触发方式

- **cron**：`0 7 * * * /绝对路径/run-daily.sh`
- **手动 / CI**：`run-daily.sh` 只是 `uv run horizon` 的包装。

## 注意

- 密钥从 `.env` 读，`.env` 已在 `.gitignore` 里；不要把 key 往仓库里塞。
- launchd 给的 `PATH` 很干净。`uv` 装在奇怪位置的话，改 `run-daily.sh` 顶部的 `PATH`。
- 单次成本取决于模型单价；`max_items` 别开太大，剩下的交给 prompt cache。
- 如果 clone 放在 `~/Documents`、`~/Desktop`、`~/Downloads` 下，macOS 可能要求给这个任务 **完全磁盘访问权限**（系统设置 → 隐私与安全性 → 完全磁盘访问权限），否则它会在 `launchd.err.log` 里静默失败。
