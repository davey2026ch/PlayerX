#!/bin/bash
# 审计 PlayerX 全流程运行期间的落盘行为
set -uo pipefail
ROOT=$(cd "$(dirname "$0")/../.." && pwd)
APP="$ROOT/dist/PlayerX.app/Contents/MacOS/PlayerX"
WORK=/tmp/px-audit
rm -rf "$WORK"; mkdir -p "$WORK/out"

MARKER="$WORK/marker"
touch "$MARKER"
sleep 1

DIRS=(
  "$HOME/Library/Caches"
  "$HOME/Library/Application Support"
  "$HOME/Library/Saved Application State"
  "$HOME/Library/Logs"
  "$HOME/Library/HTTPStorages"
  "$HOME/Library/Autosave Information"
  "$HOME/Library/Preferences"
  "$HOME/Library/WebKit"
  "$HOME/Downloads"
  "$HOME/.Trash"
  "$TMPDIR"
)

snapshot() {
  local file="$1"
  : > "$file"
  for d in "${DIRS[@]}"; do
    [ -d "$d" ] || continue
    find "$d" -maxdepth 3 -print 2>/dev/null | sort >> "$file"
  done
}

snapshot "$WORK/before.txt"
ls -la "$HOME/Downloads/PlayerX" 2>/dev/null > "$WORK/dl-before.txt"

PLAYERX_SELFTEST_PHOTOS="$ROOT/samples/photos" \
PLAYERX_SELFTEST_MIXED="$ROOT/samples/mixed" \
PLAYERX_SELFTEST_VIDEOS="$ROOT/samples/videos" \
PLAYERX_SELFTEST_LONG=/tmp/px-test/long.mp4 \
PLAYERX_SELFTEST_OUT="$WORK/out" \
"$APP" > "$WORK/run.log" 2>&1 &
PID=$!
echo "pid=$PID"

: > "$WORK/writes.txt"
: > "$WORK/lsof-raw.txt"
for _ in $(seq 1 200); do
  kill -0 "$PID" 2>/dev/null || break
  lsof -p "$PID" 2>/dev/null >> "$WORK/lsof-raw.txt"
  sleep 0.3
done
wait "$PID"; echo "app_exit=$?"
sleep 1

snapshot "$WORK/after.txt"

echo "=== 运行期间该进程持有的「普通文件」句柄（含打开模式，去重） ==="
awk 'NR>1 && $5 == "REG" { print $4 "\t" $NF }' "$WORK/lsof-raw.txt" | sort -u
echo
echo "=== 其中以写/读写模式打开的 ==="
awk 'NR>1 && $5 == "REG" && $4 ~ /[uw]$/ { print $4 "\t" $NF }' "$WORK/lsof-raw.txt" | sort -u
echo
echo "=== 新增路径（与 app / playerx 相关，或位于下载 / 废纸篓 / 临时目录） ==="
find "${DIRS[@]}" -newer "$MARKER" -print 2>/dev/null | sort -u | grep -iE 'playerx|/Downloads|\.Trash|TemporaryItems' | head -40
echo
echo "=== 关键目录是否存在（应为不存在） ==="
for p in \
  "$HOME/Library/Preferences/com.playerx.app.plist" \
  "$HOME/Library/Saved Application State/com.playerx.app.savedState" \
  "$HOME/Library/Caches/com.playerx.app" \
  "$HOME/Library/Application Support/com.playerx.app" \
  "$HOME/Library/Application Support/PlayerX" \
  "$HOME/Library/HTTPStorages/com.playerx.app" \
  "$HOME/Library/WebKit/com.playerx.app"; do
  if [ -e "$p" ]; then echo "存在: $p"; else echo "没有: $p"; fi
done
echo
echo "=== 下载 / PlayerX 目录 ==="
cat "$WORK/dl-before.txt" 2>/dev/null
echo "--- 运行后 ---"
ls -la "$HOME/Downloads/PlayerX" 2>/dev/null
