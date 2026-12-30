#!/bin/bash
# ============================================================
# 外部包补丁：在「放入外部插件」之后、「写入机型配置」之前执行
# 只改 src/ 下已经拷进 package/ 的包，不影响上游源码仓
# ============================================================
set -e

# ------------------------------------------------------------
# luci-theme-lusion (0.3.0)：
#   包自带 root/usr/libexec/luci-arp（一个读 /proc/net/arp 的探针），
#   与 luci-mod-status 提供的同名文件冲突，opkg 安装时报
#   "trying to overwrite usr/libexec/luci-arp"，整个 package/install 失败。
#   处理：改名成 lusion-arp，并把包内所有对 /usr/libexec/luci-arp 的引用同步改掉。
# ------------------------------------------------------------
P=package/luci-theme-lusion
if [ -f "$P/root/usr/libexec/luci-arp" ]; then
  mv "$P/root/usr/libexec/luci-arp" "$P/root/usr/libexec/lusion-arp"
  chmod +x "$P/root/usr/libexec/lusion-arp"
  grep -rl '/usr/libexec/luci-arp' "$P" 2>/dev/null | while IFS= read -r f; do
    sed -i 's#/usr/libexec/luci-arp#/usr/libexec/lusion-arp#g' "$f"
    echo "[patch] 引用已改：$f"
  done
  echo "[patch] luci-theme-lusion: luci-arp -> lusion-arp（避开 luci-mod-status）"
fi
