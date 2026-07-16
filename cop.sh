#!/usr/bin/env bash

set -euo pipefail

usage() {
    cat <<'EOF'
用法：cop.sh <项目名称> [online|offline]

创建或进入一个 uv Python 项目，并按需安装、启动 JupyterLab。

参数：
  项目名称          仅允许单个文件夹名称
  online            联网安装依赖（默认）
  offline           只使用 uv 本地缓存
EOF
}

confirm() {
    local prompt="$1"
    local default="${2:-N}"
    local answer=""

    if [[ "$default" == "Y" ]]; then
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
        echo "错误：未找到命令 '$command_name'。"
        exit 1
    fi
}

if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
    usage
    exit 0
fi

if [[ $# -lt 1 || $# -gt 2 ]]; then
    usage
    exit 1
fi

PROJECT_NAME="$1"
INSTALL_MODE="${2:-online}"

if [[ -z "$PROJECT_NAME" || "$PROJECT_NAME" == "." || "$PROJECT_NAME" == ".." || "$PROJECT_NAME" == */* ]]; then
    echo "错误：项目名称必须是单个有效的文件夹名称，不能包含路径分隔符。"
    exit 1
fi

case "$INSTALL_MODE" in
    online)
        UV_ARGS=()
        ;;
    offline)
        UV_ARGS=(--offline)
        ;;
    *)
        echo "错误：安装模式只能是 online 或 offline。"
        exit 1
        ;;
esac

require_command uv

echo "当前路径：$PWD"
if confirm "是否在当前文件夹下创建/进入项目 [$PROJECT_NAME]？" "N"; then
    PROJECT_BASE_DIR="$PWD"
else
    PROJECT_BASE_DIR="$HOME"
fi

PROJECT_DIR="$PROJECT_BASE_DIR/$PROJECT_NAME"

if confirm "是否需要安装并启动 JupyterLab？" "Y"; then
    NEED_JLAB="Y"
else
    NEED_JLAB="N"
fi

echo "项目路径：$PROJECT_DIR"
echo "安装模式：$INSTALL_MODE"

BASE_PACKAGES=(numpy pandas matplotlib)
JLAB_PACKAGES=(jupyterlab notebook ipykernel)

if [[ ! -d "$PROJECT_DIR" ]]; then
    echo "正在创建新项目：$PROJECT_DIR"
    if ! uv init "$PROJECT_DIR"; then
        echo "错误：uv init 失败。"
        exit 1
    fi
fi

cd "$PROJECT_DIR"

if [[ ! -f pyproject.toml ]]; then
    echo "错误：目标目录不是有效的 uv 项目（缺少 pyproject.toml）。"
    exit 1
fi

echo "正在安装基础依赖：${BASE_PACKAGES[*]}"
if ! uv add "${BASE_PACKAGES[@]}" "${UV_ARGS[@]}"; then
    echo "基础依赖安装失败。"
    if [[ "$INSTALL_MODE" == "offline" ]]; then
        echo "本地缓存可能不完整，可改用：cop.sh $PROJECT_NAME online"
    fi
    exit 1
fi

if [[ "$NEED_JLAB" == "Y" ]]; then
    echo "正在安装 JupyterLab 相关依赖：${JLAB_PACKAGES[*]}"
    if ! uv add "${JLAB_PACKAGES[@]}" "${UV_ARGS[@]}"; then
        echo "JupyterLab 相关依赖安装失败。"
        exit 1
    fi

    if ! uv run python -m jupyterlab --version >/dev/null 2>&1; then
        echo "错误：JupyterLab 未正确安装。"
        exit 1
    fi

    if confirm "是否将当前环境注册为用户级 Jupyter 内核？" "N"; then
        KERNEL_NAME="${PROJECT_NAME}_kernel"
        uv run python -m ipykernel install \
            --user \
            --name "$KERNEL_NAME" \
            --display-name "Python ($PROJECT_NAME)"
    fi
fi

echo
echo "基础环境已准备完成。"
echo "已安装：${BASE_PACKAGES[*]}"

if [[ "$NEED_JLAB" == "Y" ]]; then
    echo "正在启动 JupyterLab；按 Ctrl-C 可停止。"
    uv run python -m jupyterlab --no-browser --ip=127.0.0.1
else
    echo "未安装或启动 JupyterLab。"
fi
