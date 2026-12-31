#!/usr/bin/env bash
# 编译入口（2026-12-31 #21 复盘后加的）：
#   1) tools/dwarves 的 cmake 要用 tools/elfutils 提供的 libdw/libelf，但上游 dwarves 的
#      Makefile 没声明这层依赖，并行 make 下它会抢在 elfutils 之前开工，直接
#      "Could NOT find ... ELF and DWARF libraries" 失败 → 先把这两个工具串行编好；
#   2) 全量输出写进 build.log，失败时只回放「失败点 + 末尾 300 行」，否则 GitHub 会因为
#      日志过大截断整个步骤、把真正的 exit 2 埋掉（#21 就是这样看不到根因）。
set -o pipefail
LOG=build.log
rc=0

make tools/elfutils/compile tools/dwarves/compile > "$LOG" 2>&1 || rc=$?
if [ "$rc" -eq 0 ]; then
  make -j"$(nproc)" >> "$LOG" 2>&1 || {
    echo "== 首轮并行编译失败，改串行重跑 =="
    make -j1 V=s >> "$LOG" 2>&1 || rc=$?
  }
fi

if [ "$rc" -eq 0 ]; then
  echo "编译成功（$(date -u +%FT%TZ)）"
  tail -n 20 "$LOG"
  exit 0
fi

echo "===== 失败点（ERROR / failed to build / Error N）====="
grep -nE "^ERROR: |make.*Error [0-9]|failed to build" "$LOG" | tail -n 40 || true
echo "===== build.log 末尾 300 行 ====="
tail -n 300 "$LOG"
if [ -n "$GITHUB_STEP_SUMMARY" ]; then
  {
    echo '### 编译失败 · build.log 末尾 300 行'
    echo '```'
    tail -n 300 "$LOG"
    echo '```'
  } >> "$GITHUB_STEP_SUMMARY"
fi
exit "$rc"
