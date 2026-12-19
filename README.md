# np-tools

用 [geto](https://github.com/xiajin88/geto) 装完节点之后的服务器一键工具：**安全更新** + **端口加固**。geto 原样使用，不做修改。

## 先选用法

| 这台服务器给谁用 | 运行哪个（root） |
|---|---|
| **AegisRoute**（电脑经 Reality 前置，再在服务器本机连 SOCKS5） | `setup.sh` = 安全更新 + 端口加固 |
| **指纹浏览器**等要从外面**直接**连 SOCKS5 的 | 只运行 `update.sh`（**不要**加固，否则外面连不上 SOCKS5） |

```bash
# AegisRoute 用法：安全更新 + 端口加固
bash <(curl -fsSL https://raw.githubusercontent.com/limn123/np-tools/main/setup.sh)
```

```bash
# 只做安全更新
bash <(curl -fsSL https://raw.githubusercontent.com/limn123/np-tools/main/update.sh)
```

```bash
# 只做端口加固
bash <(curl -fsSL https://raw.githubusercontent.com/limn123/np-tools/main/harden.sh)
```

都可以重复运行：已经做过的会自动跳过。

## update.sh：安全更新

1. **关闭内核 MPTCP**，并写入 `/etc/sysctl.d/99-np-no-mptcp.conf`，重启后也保持关闭。
   背景：2026-10 曝出 Linux 内核监听 IPv4 MPTCP 可被远程拿 root；Go 1.24+ 编译的程序（Xray、Hysteria 等）默认开 MPTCP。
2. **Xray 低于 v26.10.31（官方紧急安全修复版）就升级到最新版**。geto 只在没装 Xray 时才装最新版，已装的不会自动升级。
   升级前备份程序和配置；新版不认现有配置或启动失败会**自动回滚**；连不上 GitHub 则不做任何改动。升级时代理会断几秒。
3. **检查系统更新**：只提示，不自动升级系统（避免中途卡住或意外重启）。看到提示后找空档执行 `apt update && apt upgrade -y && reboot`。

## harden.sh：端口加固

- 自动找出 **明文 SOCKS5 端口**（读 Xray 配置）和 geto 自带的 **http 明文订阅端口**（读 geto 的 `sub.json`）。
- 把这两个端口改成 **只允许服务器本机访问**（TCP + UDP，IPv4 + IPv6）：外部连不上、扫不到；经 Reality 进到服务器、再在本机连 SOCKS5 不受影响。
- 规则放在 `raw` 表 `PREROUTING`，比 geto 自己加的 `INPUT` 放行规则更早生效，以后再运行 geto 也顶不掉。
- 把脚本存到 `/usr/local/sbin/np-harden.sh`，并登记开机任务（`@reboot`），服务器重启后自动再加一次。

正常输出：

```
已写入 /usr/local/sbin/np-harden.sh，开始加固……
明文 SOCKS5 端口: 8443
http 订阅端口  : 4xxxx
当前拦截规则（raw 表）:
-A PREROUTING ! -i lo -p tcp -m tcp --dport 4xxxx -j DROP
-A PREROUTING ! -i lo -p udp -m udp --dport 8443 -j DROP
-A PREROUTING ! -i lo -p tcp -m tcp --dport 8443 -j DROP
```

## 客户端注意

geto 用的是最新 Xray，Reality 需要 X25519MLKEM768：

- **Clash Verge / mihomo**：在节点的 `reality-opts` 里加 `support-x25519mlkem768: true`，否则一直 `REALITY authentication failed`（geto 输出的 Clash 配置里没有这一项）。
- **v2rayN**（Xray 内核）、**新版 AegisRoute**：不用改。

## 撤销

- 端口加固：`crontab -e` 删掉含 `np-harden` 的行；照着 `iptables -t raw -S PREROUTING` 列出的每条 DROP，把开头的 `-A` 换成 `iptables -t raw -D` 执行（IPv6 同理用 `ip6tables`）；`rm /usr/local/sbin/np-harden.sh`。
- MPTCP：`rm /etc/sysctl.d/99-np-no-mptcp.conf && sysctl -w net.mptcp.enabled=1`。
- Xray 回到升级前：`cp -p /usr/local/bin/xray.bak-旧版本号 /usr/local/bin/xray && systemctl restart xray`。
