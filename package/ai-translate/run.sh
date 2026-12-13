#!/bin/sh
# NickelMenu 選字選單「AI 翻譯」呼叫的入口：借用 KOReader 的 luajit 執行 translate.lua
KO=/mnt/onboard/.adds/koreader
HERE=/mnt/onboard/.adds/ai-translate
LOG="$HERE/last.log"

# 紀錄只留最後 200 行
[ -f "$LOG" ] && tail -n 200 "$LOG" > "$LOG.tmp" 2>/dev/null && mv "$LOG.tmp" "$LOG"
echo "$(date '+%m-%d %H:%M:%S') run.sh start, text length ${#1}" >> "$LOG"

if [ ! -f "$KO/luajit" ]; then
    echo "找不到 KOReader，請先用安裝包安裝。"
    echo "  luajit missing" >> "$LOG"
    exit 0
fi
cd "$KO" || { echo "無法進入 KOReader 資料夾。"; exit 0; }

OUT=$(LD_LIBRARY_PATH="$KO/libs" ./luajit "$HERE/translate.lua" "$1" 2>"$HERE/stderr.tmp")
RC=$?
ERR=$(cat "$HERE/stderr.tmp" 2>/dev/null); rm -f "$HERE/stderr.tmp"
echo "  luajit exit $RC" >> "$LOG"
[ -n "$ERR" ] && echo "  stderr: $ERR" >> "$LOG"

if [ -n "$OUT" ]; then
    echo "$OUT"
elif [ -n "$ERR" ]; then
    echo "AI 翻譯發生錯誤："
    echo "$ERR" | head -n 5
else
    echo "AI 翻譯沒有輸出（代碼 $RC）。"
fi
exit 0  # 一律回傳成功，NickelMenu 才會顯示訊息
