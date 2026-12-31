#!/bin/sh
# 修复 tools/erofs-utils 的下载源。
# coolsnowwolf/lede 仍用 kernel.org 的 snapshot tarball（erofs-utils-1.8.10.tar.gz），
# 但 kernel.org 现在对该路径一律返回 403，OpenWrt 的 sources 镜像里也没有这个包（404），
# 四条镜像全挂 → 「ERROR: tools/erofs-utils failed to build」，只有需要打 erofs 镜像的
# Nokia XG-040G-MD 会踩到。
# 这里把它切成 git 源，指向 GitHub（runner 必通），pin 到 v1.8.10 的提交。

set -e

F=tools/erofs-utils/Makefile
[ -f "$F" ] || { echo "[i] 无 tools/erofs-utils/Makefile，跳过"; exit 0; }

if grep -q '^PKG_SOURCE_PROTO:=git' "$F"; then
	echo "[i] tools/erofs-utils 已是 git 源，跳过"
	exit 0
fi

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

echo "[i] tools/erofs-utils 已切到 git 源：v1.8.10 @ 51b5939b（GitHub）"
sed -n '8,16p' "$F"
