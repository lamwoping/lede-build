#!/bin/sh
# 「额外补丁」步骤执行：在「更新并安装 feeds」之后、「写 .config」之前跑。
#   1) tools/erofs-utils 切 GitHub git 源（kernel.org 对该 snapshot 一律 403）
#   2) 让 design 成为默认主题（lusion 的 85_ 首启脚本会覆盖 design 的 30_ 设置）
#   3) 给 luci-app-wifihistory 补中文（上游整包没有 po 目录，界面只会是英文）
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
# 自检：立刻重扫包元数据，确认 i18n 包真的被识别（不通过就在这里报错，省掉十几分钟）
echo "[i] 预扫包元数据，确认 luci-i18n-wifihistory-zh-cn 是否被识别"
make prepare-tmpinfo >/dev/null 2>&1 || true
if grep -q "luci-i18n-wifihistory-zh-cn" tmp/.packageinfo 2>/dev/null; then
	echo "[i] 确认：luci-i18n-wifihistory-zh-cn 已在包元数据中"
elif [ -s tmp/.packageinfo ]; then
	echo "::error::luci-i18n-wifihistory-zh-cn 未出现在包元数据里：po 注入没被 luci.mk 采纳，plugins.conf 里这行会让校验失败"
	exit 1
else
	echo "::warning::预扫没产出 tmp/.packageinfo，跳过自检（不影响后续 make defconfig）"
fi

exit 0
UCI
chmod 755 "$UD/99-zzz-luci-theme-design"
echo "[i] 已写入首启脚本 $UD/99-zzz-luci-theme-design（默认主题 design）"
### 3) luci-app-wifihistory 中文 ----------------------------------------------
# 上游 luci-openwrt-25.12 的 luci-app-wifihistory 整包没有 po 目录 → 不会生成
# luci-i18n-wifihistory-zh-cn，界面 21 条串全是英文。这里补一份 po；zh-cn 与
# zh_Hans 两个目录名都放（luci.mk 里 LUCI_PO_DIR_ALIAS 两条路径都能命中）。
# 关键：新增 po 目录不会让 scan.mk 重扫包元数据（它只比 Makefile 的时间戳），
# 必须删掉 tmp/.packageinfo，否则 make defconfig 里根本没有
# luci-i18n-wifihistory-zh-cn —— feeds.pl 的 refresh_config 里也是同一句 workaround。
WH=feeds/luci/applications/luci-app-wifihistory
INST=package/feeds/luci/luci-app-wifihistory
PO_TMP="$(mktemp)"
cat > "$PO_TMP" <<'PO'
msgid ""
msgstr ""
"Language: zh_Hans\n"
"MIME-Version: 1.0\n"
"Content-Type: text/plain; charset=UTF-8\n"
"Content-Transfer-Encoding: 8bit\n"

msgid "Cancel"
msgstr "取消"

msgid "Clear"
msgstr "清空"

msgid "Clear History"
msgstr "清空记录"

msgid "Clear Station History"
msgstr "清空站点历史"

msgid "Connected"
msgstr "已连接"

msgid "dBm"
msgstr "dBm"

msgid "Disconnected"
msgstr "已断开"

msgid "First seen"
msgstr "首次发现"

msgid "Host"
msgstr "主机"

msgid "Last seen"
msgstr "最近发现"

msgid "MAC address"
msgstr "MAC 地址"

msgid "Network"
msgstr "网络"

msgid "No"
msgstr "否"

msgid "No station history available"
msgstr "暂无站点历史"

msgid "Noise"
msgstr "噪声"

msgid "Signal"
msgstr "信号"

msgid "SNR"
msgstr "信噪比"

msgid "Station History"
msgstr "站点历史"

msgid "This page displays a history of all WiFi stations that have connected to this device, including currently connected and previously seen devices."
msgstr "本页显示所有曾连接本设备的无线站点历史，包含当前在线与历史上出现过的设备。"

msgid "This will permanently delete all recorded station history. Are you sure?"
msgstr "将永久删除所有已记录的站点历史，确定继续？"

msgid "Yes"
msgstr "是"
PO
po_ok=0
for d in "$WH" "$INST"; do
	[ -d "$d" ] || continue
	mkdir -p "$d/po/zh-cn" "$d/po/zh_Hans"
	cp "$PO_TMP" "$d/po/zh-cn/wifihistory.po"
	cp "$PO_TMP" "$d/po/zh_Hans/wifihistory.po"
	echo "[i] 写入 $d/po/{zh-cn,zh_Hans}/wifihistory.po"
	po_ok=1
done
rm -f "$PO_TMP"
if [ "$po_ok" != 1 ]; then
	echo "::error::找不到 luci-app-wifihistory（feeds/luci 或 package/feeds/luci），无法注入中文 po"
	exit 1
fi
rm -f tmp/.packageinfo tmp/.packages tmp/.packagedeps
echo "[i] 已删除包元数据缓存，make defconfig 会重扫并生成 luci-i18n-wifihistory-zh-cn"

# 自检：立刻重扫包元数据，确认 i18n 包真的被识别（不通过就在这里报错，省掉十几分钟）
echo "[i] 预扫包元数据，确认 luci-i18n-wifihistory-zh-cn 是否被识别"
make prepare-tmpinfo >/dev/null 2>&1 || true
if grep -q "luci-i18n-wifihistory-zh-cn" tmp/.packageinfo 2>/dev/null; then
	echo "[i] 确认：luci-i18n-wifihistory-zh-cn 已在包元数据中"
elif [ -s tmp/.packageinfo ]; then
	echo "::error::luci-i18n-wifihistory-zh-cn 未出现在包元数据里：po 注入没被 luci.mk 采纳，plugins.conf 里这行会让校验失败"
	exit 1
else
	echo "::warning::预扫没产出 tmp/.packageinfo，跳过自检（不影响后续 make defconfig）"
fi

exit 0
