#!/bin/sh
# 「额外补丁」步骤执行：在「更新并安装 feeds」之后、「写 .config」之前跑。
#   1) tools/erofs-utils 切 GitHub git 源（kernel.org 对该 snapshot 一律 403）
#   2) 让 design 成为默认主题（lusion 的 85_ 首启脚本会覆盖 design 的 30_ 设置）
#   3) 关掉内核 BTF，避免为 pahole 编译 tools/dwarves（其源码站已上反爬）
#   4) 删掉 lusion 主题自带的 /usr/libexec/luci-arp（与 luci-mod-status 撞车）
set -e

### 1) erofs-utils ------------------------------------------------------------
F=tools/erofs-utils/Makefile
if [ ! -f "$F" ]; then
	echo "[i] 无 $F，跳过 erofs-utils"
elif grep -q '^PKG_SOURCE_PROTO:=git' "$F"; then
	echo "[i] $F 已是 git 源，跳过"
else
	sed -i \
		-e '/^PKG_SOURCE:=/d' \
		-e '/^PKG_HASH:=/d' \
		-e 's|^PKG_SOURCE_URL=.*|PKG_SOURCE_URL:=https://github.com/erofs/erofs-utils.git|' \
		"$F"
	sed -i '/^PKG_RELEASE:=/a PKG_SOURCE_PROTO:=git\nPKG_SOURCE_VERSION:=51b5939b5f783221310d25146e6a2019ba8129b6' "$F"

	grep -q '^PKG_SOURCE_PROTO:=git' "$F" || { echo "::error::erofs-utils 补丁未生效（未写入 PKG_SOURCE_PROTO）"; exit 1; }
	grep -q '^PKG_SOURCE_VERSION:=51b5939b' "$F" || { echo "::error::erofs-utils 补丁未生效（未写入 PKG_SOURCE_VERSION）"; exit 1; }
	if grep -q '^PKG_HASH' "$F"; then
		echo "::error::erofs-utils 补丁未生效（仍残留 PKG_HASH）"
		exit 1
	fi
	echo "[i] erofs-utils 已切到 git 源：v1.8.10 @ 51b5939b（GitHub）"
fi

### 2) 默认主题固定 design ----------------------------------------------------
# 首启时 /etc/uci-defaults 里的脚本按文件名排序执行：
#   luci-theme-maofan  30-luci-theme-maofan   只注册主题，不激活
#   luci-theme-design  30_luci-theme-design   写入 mediaurlbase=/luci-static/design
#   luci-theme-lusion  85_luci-theme-lusion   无条件写入 mediaurlbase=/luci-static/lusion
# 85_ 排在 30_ 之后 → 默认主题被 lusion 抢走。这里用 99_ 在最后写回 design，
# 三套主题仍保留，可在「系统 / 语言和界面」里随时切换。
UD=package/base-files/files/etc/uci-defaults
mkdir -p "$UD"
cat > "$UD/99-zzz-luci-theme-design" <<'UCI'
#!/bin/sh
# 默认主题固定为 design（在 lusion 的 85_ 之后执行，覆盖它写下的 mediaurlbase）
[ "$PKG_UPGRADE" = 1 ] && exit 0
uci -q get luci.themes.Design >/dev/null 2>&1 || uci -q set luci.themes.Design=/luci-static/design
uci -q set luci.main.mediaurlbase=/luci-static/design
uci -q commit luci
rm -rf /tmp/luci-indexcache* /tmp/luci-modulecache 2>/dev/null
UCI
chmod 755 "$UD/99-zzz-luci-theme-design"
echo "[i] 已写入首启脚本 $UD/99-zzz-luci-theme-design（默认主题 design）"

### 3) 关掉内核 BTF，摘掉 tools/dwarves(pahole) --------------------------------
# 为什么：tools/dwarves 的源码站在 fedorapeople.org，该站已上 Anubis 反爬，
# curl 拿到的是 "Making sure you're not a bot!" 的 HTML 而不是 dwarves-1.27.tar.bz2
# → 哈希必然不符 → tools/dwarves 编译失败 → world 直接 Error 1（#24/#25 就死在这）。
# 谁拉进来的：config/Config-kernel.in 的 KERNEL_DEBUG_INFO_BTF 默认 y 时
# select DWARVES，pahole 只用于把内核 DWARF 转成 BTF。把它默认值改成 n，
# 这条依赖链就整条消失（路由器上没有消费 BTF 的东西，代价只是 bpftrace/bcc
# 这类 BPF CO-RE 工具失去内核类型信息）。
K=config/Config-kernel.in
if [ ! -f "$K" ]; then
	echo "[i] 无 $K，跳过 BTF"
elif ! grep -q '^config KERNEL_DEBUG_INFO_BTF$' "$K"; then
	echo "[i] $K 里没有 KERNEL_DEBUG_INFO_BTF，跳过"
else
	awk '
		/^config /                     { inblk = ($0 == "config KERNEL_DEBUG_INFO_BTF") }
		inblk && /^[ \t]*default y if !SMALL_FLASH[ \t]*$/ { print "\tdefault n"; next }
		{ print }
	' "$K" > "$K.new" && mv "$K.new" "$K"

	# 自检：BTF 块里必须是 default n，且不再默认 y
	blk=$(awk '/^config KERNEL_DEBUG_INFO_BTF$/{f=1} f&&/^config /&&!/KERNEL_DEBUG_INFO_BTF$/{f=0} f' "$K")
	if printf '%s\n' "$blk" | grep -q 'default n' && ! printf '%s\n' "$blk" | grep -qE '^[ \t]*default y'; then
		echo "[i] 已把 KERNEL_DEBUG_INFO_BTF 默认值改为 n（不再 select DWARVES）"
	else
		echo "::error::BTF 补丁没生效，dwarves 仍会被拉进来编译并必然失败"
		exit 1
	fi
	# 提示：如果上游以后在别处再次默认开启，这里会漏，编译阶段会再报 dwarves
fi

### 4) 去掉 lusion 自带的 /usr/libexec/luci-arp --------------------------------
# luci-mod-status（feeds/luci）在 26.365 之后也装了同一路径，两包内容等价
# （都是 cat /proc/net/arp），同时安装时 opkg 报：
#   ERROR: luci-theme-lusion: trying to overwrite usr/libexec/luci-arp owned by luci-mod-status
# → package/install Error 1 → world Error 2，镜像出不来（#26 就死在这，编译已跑完 1h39m）。
# 这里删掉主题自带的那一份：路径照样存在，主题 ACL 里对它的 exec 授权也照样有效，
# 仪表盘的「客户端」列表不受影响。
D=package/luci-theme-lusion
if [ ! -d "$D" ]; then
	echo "[i] 无 $D，跳过 lusion luci-arp"
else
	rm -f "$D/root/usr/libexec/luci-arp"
	if [ -e "$D/root/usr/libexec/luci-arp" ]; then
		echo "::error::lusion 的 luci-arp 没删掉，package/install 会继续报 trying to overwrite"
		exit 1
	fi
	echo "[i] 已删除 $D/root/usr/libexec/luci-arp（改由 luci-mod-status 提供）"
fi

exit 0
