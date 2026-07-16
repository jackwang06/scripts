#!/usr/bin/env bash

set -euo pipefail

usage() {
    cat <<'EOF'
用法：hermes.sh

在 tmux 中启动 Hermes CLI、Hermes Desktop 开发服务器和快捷键说明。

可选环境变量：
  HERMES_DESKTOP_DIR   Hermes Desktop 项目目录
                       默认：$HOME/hermes-desktop
EOF
}

require_command() {
    local command_name="$1"
    if ! command -v "$command_name" >/dev/null 2>&1; then
        echo "❌ 未找到命令 '$command_name'。"
        exit 1
    fi
}

if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
    usage
    exit 0
fi

if (( $# > 0 )); then
    usage
    exit 1
fi

HERMES_DESKTOP_DIR="${HERMES_DESKTOP_DIR:-$HOME/hermes-desktop}"
ORIG_DIR="$PWD"
SESSION="hermes-$$"

require_command tmux
require_command npm

if [[ -x "$ORIG_DIR/hermes" ]]; then
    HERMES_CMD="$ORIG_DIR/hermes"
elif command -v hermes >/dev/null 2>&1; then
    HERMES_CMD="$(command -v hermes)"
else
    echo "❌ 当前目录及 PATH 中均未找到 hermes 可执行文件。"
    exit 1
fi

if [[ ! -d "$HERMES_DESKTOP_DIR" ]]; then
    echo "❌ 未找到 Hermes Desktop 目录: $HERMES_DESKTOP_DIR"
    echo "可通过 HERMES_DESKTOP_DIR 指定正确路径。"
    exit 1
fi

if [[ ! -f "$HERMES_DESKTOP_DIR/package.json" ]]; then
    echo "❌ Hermes Desktop 目录中缺少 package.json: $HERMES_DESKTOP_DIR"
    exit 1
fi

printf -v ORIG_DIR_Q '%q' "$ORIG_DIR"
printf -v HERMES_CMD_Q '%q' "$HERMES_CMD"

HERMES_BODY="cd $ORIG_DIR_Q && $HERMES_CMD_Q; status=\$?; printf '\\n%s\\n' '[hermes 已退出，按任意键关闭]'; read -r -n 1; exit \$status"
NPM_BODY="npm run dev; status=\$?; printf '\\n%s\\n' '[npm run dev 已退出，按任意键关闭]'; read -r -n 1; exit \$status"
SHORTCUTS_BODY="printf '%s\\n' 'tmux 快捷键提示：' '  Ctrl-b 后按 Ctrl-↑/Ctrl-↓：调整上下分屏比例' '  Ctrl-b + ↑/↓：切换到上/下分屏' '  Ctrl-b + [：进入滚动/复制模式' '  滚动模式中：方向键/PageUp/PageDown 滚动，q 退出' '  Ctrl-b + z：当前分屏最大化/恢复' '  Ctrl-b + d：后台保留会话并退出 tmux' ''; exec \"\${SHELL:-bash}\""

printf -v HERMES_TMUX_CMD 'exec bash -lc %q' "$HERMES_BODY"
printf -v NPM_TMUX_CMD 'exec bash -lc %q' "$NPM_BODY"
printf -v SHORTCUTS_TMUX_CMD 'exec bash -lc %q' "$SHORTCUTS_BODY"

echo "📍 当前路径: $ORIG_DIR"
echo "🖥️ Hermes Desktop: $HERMES_DESKTOP_DIR"

if [[ -n "${TMUX:-}" ]]; then
    echo "🔀 已在 tmux 内，将在当前窗口分屏。"
    TOP_PANE="$(tmux display-message -p '#{pane_id}')"
    tmux send-keys "$HERMES_TMUX_CMD" C-m
    tmux split-window -v -l 50% -c "$HERMES_DESKTOP_DIR" "$NPM_TMUX_CMD"
    tmux split-window -v -l 50% -c "$ORIG_DIR" "$SHORTCUTS_TMUX_CMD"
    tmux select-pane -t "$TOP_PANE"
else
    echo "🚀 启动 tmux 会话: $SESSION"
    tmux new-session -d -s "$SESSION" -c "$ORIG_DIR" "$HERMES_TMUX_CMD"
    tmux split-window -v -l 50% -t "$SESSION" -c "$HERMES_DESKTOP_DIR" "$NPM_TMUX_CMD"
    tmux split-window -v -l 50% -t "$SESSION":0.1 -c "$ORIG_DIR" "$SHORTCUTS_TMUX_CMD"
    tmux select-pane -t "$SESSION":0.0
    tmux attach-session -t "$SESSION"
fi
