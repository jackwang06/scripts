#!/usr/bin/env bash

set -euo pipefail

usage() {
    cat <<'EOF'
用法：jlab.sh

在当前项目或从主目录选择的项目中启动已有的 JupyterLab。
本脚本不会创建虚拟环境或安装依赖。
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

start_jupyter_here() {
    echo "🚀 正在使用项目目录: $PWD"

    if [[ -x ./.venv/bin/jupyter ]]; then
        ./.venv/bin/jupyter lab --no-browser --ip=127.0.0.1
        return
    fi

    if [[ -f pyproject.toml ]] && command -v uv >/dev/null 2>&1; then
        if uv run --no-sync python -m jupyterlab --version >/dev/null 2>&1; then
            uv run --no-sync python -m jupyterlab --no-browser --ip=127.0.0.1
            return
        fi
    fi

    if command -v jupyter >/dev/null 2>&1; then
        jupyter lab --no-browser --ip=127.0.0.1
        return
    fi

    echo "❌ 当前项目中未检测到可用的 JupyterLab。"
    echo "可在 uv 项目中执行：uv add jupyterlab notebook ipykernel"
    exit 1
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

    echo "📂 请选择要启动 JupyterLab 的项目文件夹："
    select project_dir in "${project_dirs[@]}"; do
        if [[ -n "$project_dir" ]]; then
            cd "$project_dir"
            start_jupyter_here
            return
        fi
        echo "❌ 无效选择，请重新输入数字。"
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

echo "📍 当前路径: $PWD"
if [[ "$PWD" != "$HOME" ]] && ask_yes_no "是否直接在当前文件夹打开 JupyterLab？" "n"; then
    start_jupyter_here
else
    choose_project_from_home
fi
