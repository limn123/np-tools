#!/usr/bin/env bash
# np-tools / harden.sh —— geto 装完「1) Reality」和「5) SOCKS5」之后的一键加固
# 用法（root 运行）：
#   bash <(curl -fsSL https://raw.githubusercontent.com/limn123/np-tools/main/harden.sh)
# 作用：把明文 SOCKS5 端口和 geto 的 http 明文订阅端口改成只允许服务器本机访问；
#       经 Reality 进到服务器再连 SOCKS5 不受影响。可重复运行，开机自动生效。
# 下面会把加固脚本写到 /usr/local/sbin/np-harden.sh（开机任务要用它），然后立即运行一次。
set -e
if [ "$(id -u)" != "0" ]; then echo "请用 root 运行（先执行 sudo -i）"; exit 1; fi
DEST=${NP_DEST:-/usr/local/sbin/np-harden.sh}
mkdir -p "$(dirname "$DEST")"
cat > "$DEST" <<'NP_HARDEN_EOF'
#!/bin/sh
# np-harden.sh —— geto 装完「1) Reality」和「5) SOCKS5」后的一键加固
# 作用：把「明文 SOCKS5 端口」和「http 明文订阅端口」改成只允许服务器本机访问。
#   - 外部（包括防火墙探测）连不上这两个端口；
#   - 经 Reality（加密）进到服务器、再在本机连 SOCKS5 不受影响（AegisRoute 的「前置 = Reality」就是这样走的）。
# 端口自动识别：SOCKS5 端口读 xray 配置，订阅端口读 geto 的 sub.json；每台服务器不同也没关系。
# 规则放在 raw 表 PREROUTING（比 geto 自己加的 INPUT 放行规则更早生效，以后再跑 geto 也顶不掉）。
# 可重复运行；会登记开机任务，服务器重启后自动再加一次。
PATH=/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin:$PATH
CONF=${NP_XRAY_CONF:-/usr/local/etc/xray/config.json}
SUB=${NP_SUB_CONF:-/usr/local/nodeprotocol/sub.json}
SELF=${NP_SELF:-/usr/local/sbin/np-harden.sh}

SOCKS=$(python3 -c "import json,sys
c=json.load(open(sys.argv[1]))
print(' '.join(sorted({str(i['port']) for i in c.get('inbounds',[]) if i.get('protocol')=='socks'})))" "$CONF" 2>/dev/null)
SUBP=$(python3 -c "import json,sys; print(json.load(open(sys.argv[1])).get('port',''))" "$SUB" 2>/dev/null)

drop() { # $1=iptables|ip6tables  $2=tcp|udp  $3=端口
  command -v "$1" >/dev/null 2>&1 || return 0
  # 有的 iptables 版本在规则已存在时会把它打印出来，这里连同正常输出一起屏蔽
  "$1" -t raw -C PREROUTING -p "$2" --dport "$3" ! -i lo -j DROP >/dev/null 2>&1 && return 0
  if [ "$1" = ip6tables ]; then
    "$1" -t raw -I PREROUTING -p "$2" --dport "$3" ! -i lo -j DROP 2>/dev/null
  else
    "$1" -t raw -I PREROUTING -p "$2" --dport "$3" ! -i lo -j DROP
  fi
}

for p in $SOCKS; do
  for t in iptables ip6tables; do drop "$t" tcp "$p"; drop "$t" udp "$p"; done
done
if [ -n "$SUBP" ]; then
  for t in iptables ip6tables; do drop "$t" tcp "$SUBP"; done
fi

# 开机自动再执行一次（iptables 规则重启会丢）；顺带清掉以前手动加的同类开机行，避免重复
if [ -x "$SELF" ]; then
  (crontab -l 2>/dev/null | grep -v -e np-harden -e '! -i lo -j DROP'; echo "@reboot sleep 20; $SELF >/dev/null 2>&1") | crontab -
fi

echo "明文 SOCKS5 端口: ${SOCKS:-没找到（没装 5 号 SOCKS5？）}"
echo "http 订阅端口  : ${SUBP:-没找到}"
echo "当前拦截规则（raw 表）:"
iptables -t raw -S PREROUTING | grep -- '-j DROP'
NP_HARDEN_EOF
chmod +x "$DEST"
echo "已写入 $DEST，开始加固……"
NP_SELF="$DEST" "$DEST"
