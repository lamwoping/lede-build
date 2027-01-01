#!/bin/sh
# 「额外补丁」步骤执行：在「更新并安装 feeds」之后、「写 .config」之前跑。
#   1) tools/erofs-utils 切 GitHub git 源（kernel.org 对该 snapshot 一律 403）
#   2) 让 design 成为默认主题（lusion 的 85_ 首启脚本会覆盖 design 的 30_ 设置）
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

exit 0
