#!/usr/bin/env bash
# np-tools / setup.sh —— 安全更新 + 端口加固，一行搞定
# 适用：服务器给 AegisRoute 用（电脑经 Reality 前置，再在服务器本机连 SOCKS5）。
# 用法（root 运行，geto 装完 1 和 5 之后）：
#   bash <(curl -fsSL https://raw.githubusercontent.com/limn123/np-tools/main/setup.sh)
# 注意：如果这台服务器的 SOCKS5 要给「指纹浏览器」直接连，不要跑这个（加固后外面连不上 SOCKS5），
#       只跑安全更新：bash <(curl -fsSL https://raw.githubusercontent.com/limn123/np-tools/main/update.sh)
if [ "$(id -u)" != "0" ]; then echo "请用 root 运行（先执行 sudo -i）"; exit 1; fi
trap '' HUP   # SSH 断开（比如网页 SSH 也走这台代理、Xray 重启时）也继续跑完，不会把 Xray 停在半路
BASE=${NP_BASE:-https://raw.githubusercontent.com/limn123/np-tools/main}
U=$(curl -fsSL "$BASE/update.sh") && H=$(curl -fsSL "$BASE/harden.sh")
if [ -z "$U" ] || [ -z "$H" ]; then echo "下载 np-tools 脚本失败（服务器连不上 GitHub？），什么都没改"; exit 1; fi
echo "########## 第一部分：安全更新 ##########"
bash -c "$U"
echo
echo "########## 第二部分：端口加固 ##########"
bash -c "$H"
