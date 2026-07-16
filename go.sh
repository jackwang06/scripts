#!/usr/bin/env bash

set -euo pipefail

SCRIPT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"

usage() {
    cat <<'EOF'
用法：go.sh

安全地准备当前项目、创建 GitHub 仓库，并调用 gitup.sh 选择、提交和推送文件。
新建 GitHub 仓库时默认选择私有仓库，公开仓库需要明确选择并输入仓库名确认。
EOF
}

ask_yes_no() {
    local prompt="$1"
    local default="${2:-n}"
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

require_command() {
    local command_name="$1"
    if ! command -v "$command_name" >/dev/null 2>&1; then
        echo "❌ 未找到命令 '$command_name'。"
        exit 1
    fi
}

append_if_missing() {
    local line="$1"
    local file="$2"
    grep -qxF "$line" "$file" || printf '%s\n' "$line" >> "$file"
}

choose_project_from_home() {
    local project_dir
    local project_dirs

    cd "$HOME"
    shopt -s nullglob
    project_dirs=(*/)
    shopt -u nullglob

    if (( ${#project_dirs[@]} == 0 )); then
        echo "❌ 主目录下没有可选择的项目文件夹。"
        exit 1
    fi

    echo "📂 请选择项目文件夹："
    select project_dir in "${project_dirs[@]}"; do
        if [[ -n "$project_dir" ]]; then
            cd "$project_dir"
            return
        fi
        echo "❌ 无效选择，请重试。"
    done

    echo "❌ 未选择项目。"
    exit 1
}

if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
    usage
    exit 0
fi

if (( $# > 0 )); then
    usage
    exit 1
fi

require_command git

echo "📍 当前路径: $PWD"
if [[ "$PWD" != "$HOME" ]] && ask_yes_no "是否直接准备当前文件夹并同步到 GitHub？" "n"; then
    :
else
    choose_project_from_home
fi

if [[ "$PWD" == "$HOME" ]]; then
    echo "🚨 拒绝在主目录执行。"
    exit 1
fi

PROJECT_NAME="$(basename "$PWD")"
if [[ ! "$PROJECT_NAME" =~ ^[A-Za-z0-9._-]+$ ]]; then
    echo "❌ 文件夹名 '$PROJECT_NAME' 不能直接用作 GitHub 仓库名。"
    exit 1
fi

echo "🚀 目标项目: $PROJECT_NAME"
echo "📍 当前路径: $PWD"

if [[ ! -f pyproject.toml ]] && ask_yes_no "未检测到 Python 项目，是否使用 uv 初始化？" "n"; then
    require_command uv
    uv init

    if ask_yes_no "是否安装 numpy、pandas、matplotlib 和 JupyterLab？" "n"; then
        uv add numpy pandas matplotlib jupyterlab notebook ipykernel
    fi
fi

touch .gitignore

BASE_IGNORE_RULES=(
    '__pycache__/'
    '*.py[cod]'
    '.ipynb_checkpoints/'
    '.venv/'
    'env/'
    'venv/'
    '.env'
    '.env.*'
    '*.pem'
    '*.key'
    '*.p12'
    '*.pfx'
    '.npmrc'
    '.pypirc'
    '.netrc'
    '.DS_Store'
    '.vscode/'
    '.idea/'
    '.claude/'
    '.codex/'
    '.agents/'
)

for rule in "${BASE_IGNORE_RULES[@]}"; do
    append_if_missing "$rule" .gitignore
done

if ask_yes_no "是否忽略常见压缩包？" "y"; then
    for rule in '*.zip' '*.rar' '*.7z' '*.tar.gz'; do
        append_if_missing "$rule" .gitignore
    done
fi

if ask_yes_no "是否忽略常见生成结果目录？" "y"; then
    for rule in 'outputs/' 'results/' 'dist/' 'build/'; do
        append_if_missing "$rule" .gitignore
    done
fi

if ask_yes_no "是否忽略常见大数据文件？" "n"; then
    for rule in '*.jsonl' '*.csv' '*.parquet' '*.npy' '*.npz'; do
        append_if_missing "$rule" .gitignore
    done
fi

echo "📄 当前 .gitignore："
sed 's/^/  /' .gitignore

if ! git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    echo "🌱 初始化 Git 仓库，默认分支为 main。"
    git init
    git symbolic-ref HEAD refs/heads/main
fi

if ! git remote get-url origin >/dev/null 2>&1; then
    require_command gh
    if ! gh auth status >/dev/null 2>&1; then
        echo "❌ GitHub CLI 尚未登录，请先执行：gh auth login"
        exit 1
    fi

    echo "请选择新仓库可见性："
    echo "  1) 公开"
    echo "  2) 私有（默认）"
    read -r -p "请选择 [1/2]: " visibility_choice || true
    visibility_choice="${visibility_choice:-2}"

    if [[ "$visibility_choice" == "1" ]]; then
        VISIBILITY_FLAG="--public"
        VISIBILITY_LABEL="公开"
    else
        VISIBILITY_FLAG="--private"
        VISIBILITY_LABEL="私有"
    fi

    echo "即将在当前 GitHub 账号下创建${VISIBILITY_LABEL}仓库：$PROJECT_NAME"
    read -r -p "请输入仓库名 '$PROJECT_NAME' 以确认创建: " CREATE_CONFIRM || true
    if [[ "$CREATE_CONFIRM" != "$PROJECT_NAME" ]]; then
        echo "确认不匹配，已取消创建 GitHub 仓库。"
        exit 0
    fi

    gh repo create "$PROJECT_NAME" --source=. "$VISIBILITY_FLAG" --remote=origin
    echo "✅ GitHub 仓库已创建并配置为 origin，尚未提交或推送文件。"
fi

echo
echo "下一步将由 gitup.sh 逐类选择文件，并在最终提交、推送前再次确认。"
"$SCRIPT_DIR/gitup.sh"
