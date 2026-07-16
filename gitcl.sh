#!/usr/bin/env bash

set -euo pipefail

usage() {
    cat <<'EOF'
用法：gitcl.sh [仓库地址] [目标文件夹名]

克隆 Git 仓库。确认位置时直接回车表示 yes；目标文件夹名直接
回车时沿用仓库名称。
EOF
}

ask_yes_no() {
    local prompt="$1"
    local default="${2:-y}"
    local answer=""

    if [[ "$default" == "y" ]]; then
        read -r -p "$prompt [Y/n]: " answer || true
        answer="${answer:-Y}"
    else
        read -r -p "$prompt [y/N]: " answer || true
        answer="${answer:-N}"
    fi

    [[ "$answer" =~ ^([Yy]|[Yy][Ee][Ss])$ ]]
}

repo_name_from_url() {
    local repo_url="$1"
    local repo_name

    repo_url="${repo_url%%\?*}"
    repo_url="${repo_url%%#*}"
    repo_url="${repo_url%/}"
    repo_name="${repo_url##*/}"
    repo_name="${repo_name##*:}"
    repo_name="${repo_name%.git}"

    printf '%s\n' "$repo_name"
}

valid_relative_directory() {
    local directory_name="$1"

    [[ -n "$directory_name" ]] || return 1
    [[ "$directory_name" != /* ]] || return 1
    [[ "$directory_name" != "." && "$directory_name" != ".." ]] || return 1

    case "/$directory_name/" in
        */../*|*/./*) return 1 ;;
    esac

    return 0
}

if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
    usage
    exit 0
fi

if (( $# > 2 )); then
    usage
    exit 1
fi

if ! command -v git >/dev/null 2>&1; then
    echo "❌ 未找到 git 命令。"
    exit 1
fi

echo "📍 当前路径: $PWD"
if ask_yes_no "是否在当前文件夹下创建目录并克隆项目？" "y"; then
    BASE_DIR="$PWD"
else
    BASE_DIR="$HOME"
fi

REPO_URL="${1:-}"
if [[ -z "$REPO_URL" ]]; then
    read -r -p "🔗 请输入 Git 仓库地址: " REPO_URL || true
fi

if [[ -z "$REPO_URL" ]]; then
    echo "❌ 仓库地址不能为空。"
    exit 1
fi

REPO_NAME="$(repo_name_from_url "$REPO_URL")"
if [[ -z "$REPO_NAME" || "$REPO_NAME" == "." || "$REPO_NAME" == ".." ]]; then
    echo "❌ 无法从地址中获取有效的仓库名称。"
    exit 1
fi

DIR_NAME="${2:-}"
while true; do
    if [[ -z "$DIR_NAME" ]]; then
        read -r -p "📂 目标文件夹（直接回车使用 $REPO_NAME）: " DIR_NAME || true
        DIR_NAME="${DIR_NAME:-$REPO_NAME}"
    fi

    if ! valid_relative_directory "$DIR_NAME"; then
        echo "❌ 请输入位于目标位置之下的相对文件夹名，不能使用 . 或 ..。"
        if (( $# >= 2 )); then
            exit 1
        fi
        DIR_NAME=""
        continue
    fi

    TARGET_DIR="$BASE_DIR/$DIR_NAME"

    if [[ -e "$TARGET_DIR" && ! -d "$TARGET_DIR" ]]; then
        echo "❌ 目标已存在但不是文件夹: $TARGET_DIR"
    elif [[ -d "$TARGET_DIR" && -n "$(ls -A "$TARGET_DIR")" ]]; then
        echo "❌ 目标文件夹已存在且不为空: $TARGET_DIR"
    else
        break
    fi

    if (( $# >= 2 )); then
        exit 1
    fi
    DIR_NAME=""
done

echo "🚀 正在克隆到 $TARGET_DIR"
if ! git clone "$REPO_URL" "$TARGET_DIR"; then
    echo "❌ 克隆失败，请检查仓库地址、网络和访问权限。"
    exit 1
fi

echo "✨ 完成！项目已存放于 $TARGET_DIR"
