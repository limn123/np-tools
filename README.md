# np-tools

[geto](https://github.com/xiajin88/geto) 装完 **1) VLESS + Reality** 和 **5) SOCKS5** 之后的一键加固。

## 用法

在服务器上（root）运行：

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/limn123/np-tools/main/harden.sh)
```

## 它做了什么

- 自动找出 **明文 SOCKS5 端口**（读 Xray 配置）和 geto 自带的 **http 明文订阅端口**（读 geto 的 `sub.json`）。
- 把这两个端口改成 **只允许服务器本机访问**（TCP + UDP，IPv4 + IPv6）：外部连不上、扫不到；经 Reality 进到服务器、再在本机连 SOCKS5 不受影响。
- 规则放在 `raw` 表 `PREROUTING`，比 geto 自己加的 `INPUT` 放行规则更早生效，以后再运行 geto 也顶不掉。
- 把脚本存到 `/usr/local/sbin/np-harden.sh`，并登记开机任务（`@reboot`），服务器重启后自动再加一次。
- 可重复运行，不会重复加规则。

## 正常输出

```
已写入 /usr/local/sbin/np-harden.sh，开始加固……
明文 SOCKS5 端口: 8443
http 订阅端口  : 4xxxx
当前拦截规则（raw 表）:
-A PREROUTING ! -i lo -p tcp -m tcp --dport 4xxxx -j DROP
-A PREROUTING ! -i lo -p udp -m udp --dport 8443 -j DROP
-A PREROUTING ! -i lo -p tcp -m tcp --dport 8443 -j DROP
```

## 撤销

1. `crontab -e`，删掉含 `np-harden` 的那一行。
2. 照着 `iptables -t raw -S PREROUTING` 列出的每条 DROP，把开头的 `-A` 换成 `iptables -t raw -D` 执行（IPv6 同理用 `ip6tables`）。
3. `rm /usr/local/sbin/np-harden.sh`
