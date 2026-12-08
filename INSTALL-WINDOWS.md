# Windows 安装说明

> 原生 Windows 能跑，**不需要 WSL**。核心是跨平台 Python（代码里零平台敏感调用，依赖都有 Windows wheel）。
> 这份文档给人和 AI 都够用；AI 请把它和 [`INSTALL-FOR-AI.md`](INSTALL-FOR-AI.md) 一起读——后者讲「为什么」，这里只讲「Windows 上怎么敲」。

## 前提

- Windows 10 / 11（自带 PowerShell 5.1）
- 磁盘 ~500 MB（依赖 + uv 缓存）
- 能访问 `github.com`、`api.deepseek.com`、`smtp.qq.com`

## 三步装完

在**仓库根目录**打开 PowerShell（右键 → 在终端中打开）：

```powershell
# 1. 装依赖 + 生成配置骨架
powershell -ExecutionPolicy Bypass -File scripts\install.ps1

# 2. 填两个文件（见下一节），然后试跑
$env:PYTHONPATH = $PWD; uv run horizon --log-level INFO

# 3. 装成每天 07:00 的计划任务
powershell -ExecutionPolicy Bypass -File scripts\install-schtasks.ps1
```

只想看环境行不行、不改任何东西：

```powershell
powershell -ExecutionPolicy Bypass -File scripts\install.ps1 -Check
```

`install.ps1` 是幂等的——已存在的 `.env`、`data\config.json` 不会被覆盖。

## 要填的两个文件

### `.env`（用记事本打开就行）

```
DEEPSEEK_API_KEY=sk-xxxxxxxx
EMAIL_PASSWORD=xxxxxxxxxxxxxxxx
```

- `DEEPSEEK_API_KEY`：https://platform.deepseek.com/api_keys
- `EMAIL_PASSWORD`：**SMTP 授权码，不是邮箱登录密码**。QQ 邮箱 → 设置 → 账户 → 开启 SMTP → 生成授权码

### `data\config.json`

只改这两处，其余保持默认：

| 位置 | 改成什么 |
|---|---|
| `email.email_address` | 你的发件邮箱（现在还是 `you@qq.com` 占位符） |
| `email.smtp_server` / `smtp_port` | 非 QQ 邮箱时改（Gmail: `smtp.gmail.com` / `587`） |

然后填收件人：

```powershell
[IO.File]::WriteAllText("$PWD\data\subscribers.json", '["你的邮箱@qq.com"]', (New-Object Text.UTF8Encoding($false)))
```

> 为什么写得这么绕：`Set-Content -Encoding utf8` 在 PowerShell 5.1 下会带 BOM，Python 读 json 直接报 `Unexpected UTF-8 BOM`。

## 定时任务

```powershell
# 默认每天 07:00
powershell -ExecutionPolicy Bypass -File scripts\install-schtasks.ps1

# 换时间
powershell -ExecutionPolicy Bypass -File scripts\install-schtasks.ps1 -Time 08:30

# 装完立刻跑一次验证
powershell -ExecutionPolicy Bypass -File scripts\install-schtasks.ps1 -RunNow

# 看状态
schtasks /Query /TN HorizonDaily

# 删除
powershell -ExecutionPolicy Bypass -File scripts\install-schtasks.ps1 -Uninstall
```

日志在 `logs\daily-YYYYMMDD.log`。

**任务计划的两个坑**：

1. **电脑关机/睡眠时不会跑**。`-StartWhenAvailable` 能让它在开机后补跑一次，但补跑时抓的是「当前 24 小时」而不是原定时间点。
2. **任务在用户未登录时不执行**（因为我们用的是交互式普通权限，没存密码）。想让它在锁屏状态下也跑，得用 `taskschd.msc` 手动改「不管用户是否登录都要运行」并保存密码。

## 和 macOS 版的差异

| 方面 | macOS | Windows |
|---|---|---|
| 安装脚本 | `scripts/install.sh` | `scripts/install.ps1` |
| 每日脚本 | `scripts/daily-run.sh` | `scripts/run-daily.ps1` |
| 定时器 | launchd（`install-launchd.sh`）或 DSH 调度 | 任务计划程序（`install-schtasks.ps1`） |
| 已知坑 | `~/Documents` 下 TCC 拦截 | 无此问题，但要注意 BOM 和「不登录不跑」 |
| 路径 | `/Users/you/...` | `C:\Users\you\...` |

`uv sync`、`horizon` 本身、`data/config.json`、`profiles/` 完全一样，可以直接互相同步。

## 卸载

```powershell
powershell -ExecutionPolicy Bypass -File scripts\install-schtasks.ps1 -Uninstall
Remove-Item -Recurse -Force .venv, .uv-cache, .uv-python
```

---

**状态说明**：这套 Windows 脚本是照着 macOS 版逐条对译的，逻辑一致，但**尚未在 Windows 真机上跑过**（作者只有 Mac）。
用下来有问题请开 issue，把 `install.ps1 -Check` 的完整输出贴上来。

---

## Windows on ARM（Apple Silicon 上的 Parallels、Surface Pro X 等）

**症状**：`uv sync` 报

```
error: Failed to build `brotli==1.2.0`
error: Failed to build `aiohttp==3.13.3`
error: Microsoft Visual C++ 14.0 or greater is required
```

**原因**：`brotli 1.2.0` 和 `aiohttp 3.13.3` 都没有 `win_arm64` 的预编译 wheel，只有 `win_amd64`。ARM64 的 Windows 上 uv 只能退化成源码编译，而源码编译需要 MSVC。

**这不是脚本的问题**——普通 x86 Windows 电脑不会有这个报错。

**两种解法**：

1. **装 MSVC 编译工具**（约 2–3 GB，一次性）：

   ```powershell
   winget install --id Microsoft.VisualStudio.2022.BuildTools -e --override "--add Microsoft.VisualStudio.Workload.VCTools"
   ```

   装完关掉终端重开，再跑 `scripts\install.ps1`。

2. **换一台 x86 的 Windows 机器**——最省事。
