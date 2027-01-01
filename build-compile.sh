#!/usr/bin/env bash
# 编译入口。
#   1) 预热 host 工具：elfutils 总是编（dwarves 的 libdw 来自它）；dwarves 只在
#      .config 里真的开了 DWARVES 时才预热（BTF 关掉后它根本不在 tools-y 里）。
#      预热失败不终止整轮 —— 它只是「提前编依赖」，真正的失败交给全量编译报。
#   2) 全量输出写 build.log；失败先并行，只有「并行日志里拿不到确定失败点」时才串行 V=s 复跑。
#      像 opkg trying to overwrite、ERROR: xxx failed to build、Hash mismatch 这类确定性失败，
#      复跑只会再花 1~2 小时并得到完全相同的报错，所以直接跳过复跑。
#   3) 失败时把「失败点 + 末尾 300 行」回放，并发 GitHub **注解（annotation）**：
#      注解在 run 页面匿名可见，不受日志截断、API 配额和登录态限制。
set -o pipefail
LOG=build.log
rc=0
pre_rc=0

# 确定性失败点：命中这些就不用串行复跑
PAT_STRONG='^ERROR: |failed to build|No rule to make target|CMake Error|Hash mismatch|ERROR: Download|Download failed|Could NOT find|trying to overwrite'

# 把 stdin 的多行压成一行，换行转成 %0A（GitHub 注解的换行写法）
encode() { sed -e 's/%/%25/g' -e 's/\r$//' | awk 'NF||NR>1{printf "%s%s", (NR>1?"%0A":""), $0}'; }

PRE="tools/elfutils/compile"
if [ -f .config ] && grep -q '^CONFIG_DWARVES=y' .config; then
  PRE="$PRE tools/dwarves/compile"
  echo "== .config 启用了 DWARVES，串行预热 elfutils + dwarves =="
else
  echo "== 未启用 DWARVES，只预热 elfutils（跳过 dwarves/pahole）=="
fi

echo "== 预热：$PRE =="
make $PRE > "$LOG" 2>&1 || pre_rc=$?
if [ "$pre_rc" -ne 0 ]; then
  echo "== 预热失败（rc=${pre_rc}），不终止：继续全量编译，真失败会在下面报 =="
  echo "===== 预热阶段末尾 40 行 ====="
  tail -n 40 "$LOG"
  pre_msg=$(tail -n 10 "$LOG" | encode)
  echo "::warning title=预热 tools 失败 rc=${pre_rc}（继续编译）::${pre_msg}"
fi

echo "== 全量编译（-j$(nproc)）=="
# 记下并行编译前的行数：只看本轮新增的日志判断失败点，别被预热阶段的旧报错误导
lines_before=$(wc -l < "$LOG" 2>/dev/null || echo 0)
make -j"$(nproc)" >> "$LOG" 2>&1 || {
  if tail -n +"$((lines_before + 1))" "$LOG" | grep -qE "$PAT_STRONG"; then
    echo "== 并行日志里已有确定失败点，跳过串行 V=s 重跑（省 1~2 小时） =="
    tail -n +"$((lines_before + 1))" "$LOG" | grep -nE "$PAT_STRONG" | tail -n 5 || true
    rc=1
  else
    echo "== 首轮并行编译失败且日志里没有确定失败点，改串行 V=s 重跑 =="
    make -j1 V=s >> "$LOG" 2>&1 || rc=$?
  fi
}

if [ "$rc" -eq 0 ]; then
  echo "编译成功（$(date -u +%FT%TZ)）"
  tail -n 20 "$LOG"
  exit 0
fi

PAT="^ERROR: |failed to build|No rule to make target|make.*Error [0-9]|CMake Error|Hash mismatch|Download failed|ERROR: Download|Could NOT find|error: "
echo "===== 失败点（ERROR / failed to build / Error N / 下载 / cmake）====="
grep -nE "$PAT" "$LOG" | tail -n 40 || true
echo "===== build.log 末尾 300 行 ====="
tail -n 300 "$LOG"

key=$(grep -E "$PAT" "$LOG" | tail -n 6 | encode)
[ -n "$key" ] && echo "::error title=编译失败点 rc=${rc}::${key}"
tailmsg=$(tail -n 12 "$LOG" | encode)
[ -n "$tailmsg" ] && echo "::error title=build.log 末尾 12 行 rc=${rc}::${tailmsg}"

if [ -n "$GITHUB_STEP_SUMMARY" ]; then
  {
    echo '### 编译失败 · build.log 末尾 300 行'
    echo '```'
    tail -n 300 "$LOG"
    echo '```'
  } >> "$GITHUB_STEP_SUMMARY"
fi
exit "$rc"
