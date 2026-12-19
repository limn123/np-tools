#!/usr/bin/env bash
# np-tools / update.sh —— 服务器安全更新（所有用 geto 装的服务器都建议跑）
# 用法（root 运行）：
#   bash <(curl -fsSL https://raw.githubusercontent.com/limn123/np-tools/main/update.sh)
# 做三件事：
#   1. 关闭内核 MPTCP（2026-10 曝出：Linux 内核监听 IPv4 MPTCP 可被远程拿 root；Go 1.24+ 程序默认开 MPTCP），重启后依然关闭；
#   2. Xray 低于 v26.10.31（官方紧急安全修复版）就升级到最新版；升级前备份，配置检查不过或起不来自动回滚；
#   3. 检查系统内核 / 待装安全更新，给出提示（不自动升级系统，避免中途卡住或意外重启）。
# 可重复运行：已经是新版、已经关闭的就跳过。
PATH=${NP_TEST_PATH:+$NP_TEST_PATH:}/usr/local/sbin:/usr/local/bin:/usr/sbin:/usr/bin:/sbin:/bin:$PATH
MIN_XRAY=${NP_MIN_XRAY:-26.10.31}
XRAY=${NP_XRAY_BIN:-/usr/local/bin/xray}
CONF=${NP_XRAY_CONF:-/usr/local/etc/xray/config.json}
SYSCTL_FILE=${NP_SYSCTL_FILE:-/etc/sysctl.d/99-np-no-mptcp.conf}
XRAY_INSTALL_URL=https://github.com/XTLS/Xray-install/raw/main/install-release.sh

if [ "$(id -u)" != "0" ]; then echo "请用 root 运行（先执行 sudo -i）"; exit 1; fi
trap '' HUP   # SSH 断开（比如网页 SSH 也走这台代理、Xray 重启时）也继续跑完，不会把 Xray 停在半路
ok()   { echo "  [好] $*"; }
warn() { echo "  [注意] $*"; }
bad()  { echo "  [失败] $*"; }

echo "== 1/3 关闭内核 MPTCP"
if sysctl -n net.mptcp.enabled >/dev/null 2>&1; then
  sysctl -w net.mptcp.enabled=0 >/dev/null 2>&1
  mkdir -p "$(dirname "$SYSCTL_FILE")"
  echo "net.mptcp.enabled = 0" > "$SYSCTL_FILE"
  if [ "$(sysctl -n net.mptcp.enabled 2>/dev/null)" = "0" ]; then
    ok "MPTCP 已关闭（重启后也保持关闭：$SYSCTL_FILE）"
  else
    bad "没能关闭 MPTCP，请把这段输出发给维护的人"
  fi
else
  ok "这台服务器的内核没有 MPTCP，不受影响"
fi

echo "== 2/3 检查 Xray 版本（要求 ≥ v$MIN_XRAY）"
xray_ver() { "$XRAY" version 2>/dev/null | head -1 | awk '{print $2}' | sed 's/^v//'; }
ver_ge() { [ "$(printf '%s\n%s\n' "$2" "$1" | sort -V | head -1)" = "$2" ]; }   # $1 >= $2 ?
if [ ! -x "$XRAY" ]; then
  warn "没找到 Xray（$XRAY），跳过。先用 geto 安装节点。"
else
  OLD=$(xray_ver)
  if [ -n "$OLD" ] && ver_ge "$OLD" "$MIN_XRAY"; then
    ok "Xray v$OLD，已经是安全版本"
  else
    warn "Xray v${OLD:-未知} 低于 v$MIN_XRAY，开始升级（期间代理会断几秒）"
    WAS_ACTIVE=0; systemctl is-active --quiet xray && WAS_ACTIVE=1
    BAK="$XRAY.bak-${OLD:-old}"
    cp -p "$XRAY" "$BAK"
    [ -f "$CONF" ] && cp -p "$CONF" "$CONF.bak-$(date +%Y%m%d%H%M%S)"
    rollback() {
      bad "$1，回滚到 v${OLD:-旧版}"
      cp -p "$BAK" "$XRAY"
      if [ "$WAS_ACTIVE" = 1 ]; then
        systemctl restart xray >/dev/null 2>&1
        systemctl is-active --quiet xray && ok "已回滚，Xray 正常运行" || bad "回滚后 Xray 仍没起来，请检查：systemctl status xray"
      else
        ok "已回滚（升级前它本来就没在运行，保持不启动）"
      fi
    }
    INST=$(curl -fsSL "$XRAY_INSTALL_URL" 2>/dev/null)
    if [ -z "$INST" ]; then
      bad "下载 Xray 官方安装脚本失败（服务器连不上 GitHub？），没有做任何改动，稍后再跑一次"
    elif ! bash -c "$INST" @ install >/tmp/np-xray-upgrade.log 2>&1; then
      rollback "官方安装脚本执行失败（日志：/tmp/np-xray-upgrade.log）"
    else
      NEW=$(xray_ver)
      if [ -z "$NEW" ] || ! ver_ge "$NEW" "$MIN_XRAY"; then
        rollback "升级后版本是 v${NEW:-未知}，仍低于 v$MIN_XRAY（日志：/tmp/np-xray-upgrade.log）"
      elif [ -f "$CONF" ] && ! "$XRAY" run -test -config "$CONF" >/tmp/np-xray-test.log 2>&1; then
        rollback "新版 v$NEW 不认现在的配置（日志：/tmp/np-xray-test.log）"
      elif [ "$WAS_ACTIVE" != 1 ]; then
        ok "Xray 已升级：v${OLD:-?} → v$NEW（升级前它本来就没在运行，所以不启动；旧程序备份在 $BAK）"
      else
        systemctl restart xray >/dev/null 2>&1; sleep 2
        if systemctl is-active --quiet xray; then
          ok "Xray 已升级：v${OLD:-?} → v$NEW，运行正常（旧程序备份在 $BAK）"
        else
          rollback "新版 v$NEW 启动失败"
        fi
      fi
    fi
  fi
fi

echo "== 3/3 检查系统内核与安全更新"
echo "  当前内核：$(uname -r)"
N=$(apt list --upgradable 2>/dev/null | grep -c upgradable || true)
if [ "${N:-0}" -gt 0 ] 2>/dev/null; then
  warn "有 $N 个系统更新没装（可能包含内核安全修复）。找个空档执行："
  echo "        apt update && apt upgrade -y && reboot"
  echo "        （会断开一两分钟；重启后端口加固规则会自动恢复）"
else
  ok "系统更新列表里没有待装项（如很久没执行过 apt update，结果可能不准）"
fi
if [ -f /var/run/reboot-required ]; then warn "系统提示需要重启才能用上新内核：找个空档执行 reboot"; fi
echo "安全更新完成。"
