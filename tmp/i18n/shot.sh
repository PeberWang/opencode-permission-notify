#!/bin/zsh
# 用法: shot.sh <输出.png> [额外参数...]  启动设置窗口、截图、留着进程（pid 写到 app.pid）
out=$1; shift
LEDGER="$HOME/Library/Application Support/opencode/permission-notify/ledger.jsonl"
../../bin/permission-settings --settings "$PWD/settings.json" --ledger "$LEDGER" "$@" &
echo $! > app.pid
sleep 1.5
id=$(./winid permission-settings | head -1)
echo "window: $id"
screencapture -o -x -l ${id%% *} $out
