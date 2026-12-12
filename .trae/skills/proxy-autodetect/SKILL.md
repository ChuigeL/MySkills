---
name: proxy-autodetect
description: 网络失败时自动检测本机代理（环境变量、系统代理、Git 配置、本地端口与代理进程），验证后按命令临时使用，不改全局配置。Use when git/curl/npm/pip fails with timeouts, DNS errors, resets, or blocked network.
---

# 本机代理自动检测与临时使用

> 参考 proxychains、clash-doctor 和 PSWinOps 的 Windows 代理检测思路，检测脚本为本地实现。来源见 `SOURCE.md`。

## 何时使用

- `git clone`、`git pull`、`git push` 超时、连接重置、`RPC failed`
- `curl`、`wget`、`npm`、`pip` 出现 `ETIMEDOUT`、`ECONNRESET`、`network error`
- 浏览器能上网，但命令行工具连不上
- 本机代理客户端（Clash、V2Ray、sing-box 等）在运行，但命令没走代理

不适用：

- 401/403/404、认证失败、仓库不存在、证书过期
- 代理客户端没启动，且本机没有可用代理
- 需要修改系统代理、注册表或全局 Git 配置（先征得用户同意）

## 工作流

### 1. 判断是不是网络问题

先看报错，不要把认证问题误判成网络问题。

| 报错特征 | 判断 |
|---|---|
| `Could not resolve host`、`getaddrinfo` | DNS 或网络不通 |
| `Connection timed out`、`ETIMEDOUT`、`curl 28` | 连接超时 |
| `Connection reset`、`Recv failure`、`curl 56`、`RPC failed` | 连接被重置 |
| `Failed to connect`、`curl 7` | 端口不可达 |
| `SSL_ERROR_SYSCALL`、`curl 35` | TLS 握手中断，可能是网络层问题 |
| `npm ERR! network`、`ECONNRESET` | 包仓库连接失败 |
| 401/403/404、Permission denied | 不是网络问题，不要套代理 |

### 2. 检测本机代理

在 PowerShell 中运行：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "<skill-dir>\scripts\find-proxy.ps1"
```

本机当前路径为：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "d:\project\skills\.trae\skills\proxy-autodetect\scripts\find-proxy.ps1"
```

脚本只读，不修改任何配置。它会检查：

- 环境变量：`HTTP_PROXY`、`HTTPS_PROXY`、`ALL_PROXY`、`NO_PROXY`（进程、用户、系统三级）
- Windows 系统代理：WinINET（`HKCU` Internet Settings）和 WinHTTP（`netsh winhttp show proxy`）
- Git 全局代理：`http.proxy`、`https.proxy`
- 常见本地端口是否在监听：7890、7897、1080、10808、10809、2080、8080 等
- 正在运行的代理进程：Clash、mihomo、V2Ray、sing-box 等
- 对候选代理做一次小请求验证

常用参数：

- `-SkipVerify`：网络确实不通、跳过验证，只做检测
- `-TimeoutSec 8`：加长单个候选的验证超时

### 3. 选择候选

优先顺序：

1. `recommended` 非空：直接使用它的 `proxy`
2. `recommended` 为空但有 `candidates`：按顺序挑第一个，用实际目标再验证一次
3. 没有候选：报告“未发现本机代理”，建议检查代理客户端是否启动

不要因为某个代理“端口在监听”就直接使用，先确认它能连通目标。

### 4. 临时应用

只对当前命令生效，不改全局配置。

**Git（HTTPS 仓库）**

```powershell
git -c http.proxy="http://127.0.0.1:7897" -c https.proxy="http://127.0.0.1:7897" clone <repo-url>
```

已有仓库的 `pull` / `push` 同样加这两个参数。

**Git（SOCKS 代理）**

```powershell
git -c http.proxy="socks5h://127.0.0.1:1080" -c https.proxy="socks5h://127.0.0.1:1080" clone <repo-url>
```

**Git（SSH 仓库）**

`http.proxy` 对 `git@host:repo` 不生效。不要静默改 remote；先告诉用户：

- 改用 HTTPS 地址，再套上面的 HTTP(S) 代理
- 或使用 `ssh.github.com:443` 这类备选入口
- 或由用户提供 SSH 的 `ProxyCommand`

**curl**

```powershell
curl.exe -x http://127.0.0.1:7897 -L <url>
```

**npm**

```powershell
npm --proxy http://127.0.0.1:7897 --https-proxy http://127.0.0.1:7897 install
```

**pip**

```powershell
pip --proxy http://127.0.0.1:7897 install <package>
```

**PowerShell**

```powershell
Invoke-WebRequest -Proxy http://127.0.0.1:7897 -Uri <url>
```

**临时环境变量（同一条命令内）**

```powershell
$env:HTTP_PROXY='http://127.0.0.1:7897'; $env:HTTPS_PROXY='http://127.0.0.1:7897'; git clone <repo-url>
```

每次 Shell 调用都是新会话，环境变量不会自动保留；需要连续多条命令时，把它们放在同一次调用里。

### 5. 验证与回退

- Git：先用 `git ls-remote <repo-url>` 加代理参数验证，再执行完整 clone/pull
- curl：看 HTTP 状态码是否 2xx/3xx
- npm/pip：看是否真正开始下载，而不是停在 `network` 错误
- 失败就换下一个候选，最多试 2-3 个，不要无限重试
- 全部失败时，报告“检测到代理但不可用”，并给出代理进程、端口和验证失败的目标，让用户检查代理客户端的规则或上游

### 6. 安全边界

- 只使用回环地址或用户明确提供的代理，不扫描局域网
- 不写入注册表、系统代理、`git config --global` 或 shell 配置文件
- 不通过 `-k`、`--insecure`、`GIT_SSL_NO_VERIFY` 绕过证书问题来“修好”代理
- 不把代理地址中的用户名密码打印给用户；展示时脱敏
- 遵守 `NO_PROXY`，不要代理 localhost 和内网地址
- 需要持久化配置时，先说明改什么、影响范围，再征得用户同意

## 常见本地代理端口

| 客户端 | 常见端口 | 协议 |
|---|---|---|
| Clash / Clash Verge | 7890、7891、7892、7893、7897 | HTTP / SOCKS 混合 |
| V2Ray / v2rayN | 10808、10809、1081、10810 | SOCKS / HTTP |
| sing-box | 2080、2081 | 混合 |
| Shadowsocks | 1080 | SOCKS |
| proxychains | 9910 | HTTP |
| 通用 / 其他 | 8080、8888、20171、20172、33210、6152 | HTTP / SOCKS |

端口只是线索，最终以验证结果为准。

## macOS / Linux

检测脚本是 Windows 专用。其他系统用：

```bash
# macOS
scutil --proxy

# Linux
env | grep -i _proxy
ss -ltnp | grep -E '7890|7897|1080|10808|10809|2080'
```

然后按同样的方式给 Git、curl、npm 加一次性代理参数。

## 输出字段

| 字段 | 含义 |
|---|---|
| `recommended` | 已通过验证的代理；优先使用 |
| `candidates` | 所有检测到的候选，含来源和验证状态 |
| `environment` | 环境变量代理 |
| `wininet` / `winhttp` | Windows 系统代理 |
| `git` | Git 全局代理配置 |
| `processes` | 正在运行的代理客户端 |
| `notes` | 脚本的边界说明 |
