# AGENTS.md

> 给任何 AI coding agent 的入口。30 秒读完。

这个仓库是一个**每天自动跑的 AI 科技日报**（抓取 → 打分筛选 → 富化 → 双语 → 发邮件）。基于 [Thysrael/Horizon](https://github.com/Thysrael/Horizon)，加了 GitHub Trending 源、prompt 缓存预热、token 瘦身和一套可移植的定时方案。

## 用户让你"装这个 / 布置好 / 跑起来"时

1. **打开 [`INSTALL-FOR-AI.md`](INSTALL-FOR-AI.md)，从第 0 节开始按顺序做。** 那份文档是完整操作手册，包含命令、文件内容、验收标准。
2. **第 0 节的四个坑必读**——尤其是「`~/Documents` 下 launchd 一定失败」和「uv 缓存会被拒写」。跳过它们会白折腾半小时。
3. 装完**按第 6 节验收清单逐条打钩**，再去跟用户说"装好了"。没打钩的项不算完成。

## 硬约束

- 不要提交 `.env`、`data/config.json`、`data/summaries/`（已在 `.gitignore`）
- 不要把用户的 API key / 邮箱写进任何会被提交的文件
- 不要为了"跑得干净"关掉报错的数据源；OSS Insight 的 SSL 报错是网络问题，不影响主流程
- 定时任务装完必须**实际触发一次**确认日志，不能只看配置文件生成成功

## 仓库地图

| 路径 | 作用 |
|---|---|
| `INSTALL-FOR-AI.md` | **AI 安装手册（从这里开始）** |
| `templates/config.example.json` | 脱敏的完整配置 |
| `scripts/install.sh` | 一键装依赖 + 生成配置骨架（macOS / Linux） |
| `INSTALL-WINDOWS.md` | **Windows 用户的完整说明（原生，无需 WSL）** |
| `scripts/install.ps1` | Windows 版安装器（对应 install.sh） |
| `scripts/run-daily.ps1` | Windows 版每日运行脚本 |
| `scripts/install-schtasks.ps1` | Windows 任务计划（对应 launchd） |
| `scripts/install-launchd.sh` | macOS 定时任务（仅当宿主没有调度器时用） |
| `src/scrapers/` | 各数据源抓取器 |
| `profiles/` | 打分/富化的 prompt 配置 |
| `data/config.json` | 实际配置（不入库） |
| `FORK.md` | 相对上游改了什么、为什么 |
