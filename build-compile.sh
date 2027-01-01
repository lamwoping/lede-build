#!/usr/bin/env bash
# 编译入口。
#   1) 预热 host 工具：elfutils 总是编（dwarves 的 libdw 来自它）；dwarves 只在
#      .config 里真的开了 DWARVES 时才预热（BTF 关掉后它根本不在 tools-y 里）。
#      预热失败不终止整轮 —— 它只是「提前编依赖」，真正的失败交给全量编译报。
#   2) 全量输出写 build.log；失败先并行，再串行 V=s 复跑。
#   3) 失败时把「失败点 + 末尾 300 行」回放，并发 GitHub **注解（annotation）**：
#      注解在 run 页面匿名可见，不受日志截断、API 配额和登录态限制。
set -o pipefail
LOG=build.log
rc=0
pre_rc=0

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
make -j"$(nproc)" >> "$LOG" 2>&1 || {
  echo "== 首轮并行编译失败，改串行 V=s 重跑 =="
  make -j1 V=s >> "$LOG" 2>&1 || rc=$?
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
