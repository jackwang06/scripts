#!/usr/bin/env bash

set -euo pipefail

usage() {
    cat <<'EOF'
用法：gitup.sh

交互式选择当前 Git 仓库中的变更，提交并推送到 origin。
已有暂存内容会被保留，不会再自动执行 git reset。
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

print_divider() {
    echo "--------------------------------------------------"
}

append_candidate() {
    local candidate="$1"
    local existing

    for existing in "${CANDIDATE_FILES[@]}"; do
        [[ "$existing" == "$candidate" ]] && return
    done
    CANDIDATE_FILES+=("$candidate")
}

is_sensitive_path() {
    local path_lower="${1,,}"
    local base_name="${path_lower##*/}"

    case "$base_name" in
        .env|.env.*|*.pem|*.key|*.p12|*.pfx|id_rsa*|id_ed25519*|credentials*|secrets*|.npmrc|.pypirc|.netrc)
            return 0
            ;;
    esac
    return 1
}

stage_files() {
    if (( $# > 0 )); then
        git add -- "$@"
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

if ! command -v git >/dev/null 2>&1; then
    echo "❌ 未找到 git 命令。"
    exit 1
fi

echo "📍 当前路径: $PWD"
if ! confirm "是否对当前文件夹执行 Git 提交并推送操作？" "N"; then
    echo "ℹ️ 已取消，没有执行任何 Git 操作。"
    exit 0
fi

if [[ "$PWD" == "$HOME" ]]; then
    echo "🚨 拒绝在主目录执行提交和推送。"
    exit 1
fi

if ! git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    echo "❌ 当前目录不是 Git 仓库。"
    exit 1
fi

if ! git remote get-url origin >/dev/null 2>&1; then
    echo "❌ 当前仓库未配置 origin。"
    exit 1
fi

PROJECT_NAME="$(basename "$PWD")"
CURRENT_BRANCH="$(git branch --show-current)"

if [[ -z "$CURRENT_BRANCH" ]]; then
    echo "❌ 当前处于 detached HEAD，已停止。"
    exit 1
fi

STAGED_FILES=()
STAGED_SENSITIVE_FILES=()
CANDIDATE_FILES=()

while IFS= read -r -d '' file; do
    STAGED_FILES+=("$file")
done < <(git diff --cached --name-only -z)

while IFS= read -r -d '' file; do
    append_candidate "$file"
done < <(git diff --name-only -z)

while IFS= read -r -d '' file; do
    append_candidate "$file"
done < <(git ls-files --others --exclude-standard -z)

if (( ${#STAGED_FILES[@]} == 0 && ${#CANDIDATE_FILES[@]} == 0 )); then
    echo "✅ 没有检测到任何变更。"
    exit 0
fi

echo "📦 当前项目: $PROJECT_NAME"
echo "🌿 当前分支: $CURRENT_BRANCH"
print_divider

if (( ${#STAGED_FILES[@]} > 0 )); then
    echo "📌 保留已有暂存内容："
    printf ' + %s\n' "${STAGED_FILES[@]}"

    for file in "${STAGED_FILES[@]}"; do
        if is_sensitive_path "$file"; then
            STAGED_SENSITIVE_FILES+=("$file")
        fi
    done

    if (( ${#STAGED_SENSITIVE_FILES[@]} > 0 )); then
        echo "🚨 已有暂存内容中包含可能存放凭据的文件："
        printf ' ! %s\n' "${STAGED_SENSITIVE_FILES[@]}"
        if ! confirm "是否保留这些敏感文件并继续？" "N"; then
            echo "已停止；原暂存区保持不变。"
            exit 1
        fi
    fi
    print_divider
fi

ZIP_FILES=()
IMAGE_FILES=()
BINARY_FILES=()
SENSITIVE_FILES=()
NORMAL_FILES=()

for file in "${CANDIDATE_FILES[@]}"; do
    if is_sensitive_path "$file"; then
        SENSITIVE_FILES+=("$file")
        continue
    fi

    extension="${file##*.}"
    extension="${extension,,}"

    case "$extension" in
        zip|rar|7z|tar|gz|bz2|xz)
            ZIP_FILES+=("$file")
            ;;
        png|jpg|jpeg|gif|bmp|webp|svg|tiff)
            IMAGE_FILES+=("$file")
            ;;
        pdf|mp4|mov|avi|mkv|mp3|wav|flac|pt|pth|ckpt|onnx|bin|dat|npy|npz|pkl|pickle)
            BINARY_FILES+=("$file")
            ;;
        *)
            NORMAL_FILES+=("$file")
            ;;
    esac
done

if (( ${#NORMAL_FILES[@]} > 0 )); then
    echo "✅ 加入普通文件："
    printf ' + %s\n' "${NORMAL_FILES[@]}"
    stage_files "${NORMAL_FILES[@]}"
    print_divider
fi

if (( ${#SENSITIVE_FILES[@]} > 0 )); then
    echo "🚨 检测到可能包含凭据的文件，默认不加入："
    printf ' - %s\n' "${SENSITIVE_FILES[@]}"
    for file in "${SENSITIVE_FILES[@]}"; do
        if confirm "仍要加入敏感文件名对应的文件 '$file'？" "N"; then
            git add -- "$file"
        fi
    done
    print_divider
fi

if (( ${#ZIP_FILES[@]} > 0 )); then
    echo "📦 检测到压缩包："
    printf ' - %s\n' "${ZIP_FILES[@]}"
    if confirm "是否加入全部压缩包？" "N"; then
        stage_files "${ZIP_FILES[@]}"
    fi
    print_divider
fi

for category in image binary; do
    if [[ "$category" == "image" ]]; then
        CATEGORY_LABEL="图片"
        CATEGORY_FILES=("${IMAGE_FILES[@]}")
    else
        CATEGORY_LABEL="其他二进制/大文件"
        CATEGORY_FILES=("${BINARY_FILES[@]}")
    fi

    (( ${#CATEGORY_FILES[@]} > 0 )) || continue

    echo "检测到${CATEGORY_LABEL}："
    printf ' - %s\n' "${CATEGORY_FILES[@]}"
    echo "  1) 全部加入"
    echo "  2) 全部跳过"
    echo "  3) 逐个确认"
    read -r -p "请选择 [1/2/3]，默认 2: " choice || true
    choice="${choice:-2}"

    case "$choice" in
        1)
            stage_files "${CATEGORY_FILES[@]}"
            ;;
        3)
            for file in "${CATEGORY_FILES[@]}"; do
                if confirm "是否加入 '$file'？" "N"; then
                    git add -- "$file"
                fi
            done
            ;;
        *)
            echo "⏭️ 已跳过。"
            ;;
    esac
    print_divider
done

if git diff --cached --quiet; then
    echo "⚠️ 最终没有暂存内容，本次取消提交。"
    exit 0
fi

echo "📌 本次将提交："
git diff --cached --name-only | sed 's/^/ + /'
print_divider

SECRET_PATTERN='ghp_[[:alnum:]]{20,}|github_pat_[[:alnum:]_]{20,}|AKIA[0-9A-Z]{16}|BEGIN (RSA |OPENSSH |EC )?PRIVATE KEY'
if git grep --cached -I -q -E "$SECRET_PATTERN" --; then
    echo "🚨 暂存内容疑似包含 Token、云密钥或私钥。"
    if ! confirm "仍要继续提交？" "N"; then
        echo "已停止；暂存内容保持不变，便于你检查。"
        exit 1
    fi
fi

if ! confirm "确认提交并推送以上文件？" "N"; then
    echo "已取消；暂存内容保持不变。"
    exit 0
fi

read -r -p "📝 提交说明（留空自动生成）: " COMMIT_MSG || true
COMMIT_MSG="${COMMIT_MSG:-update: $(date '+%Y-%m-%d %H:%M:%S')}"

git commit -m "$COMMIT_MSG"

echo "🚀 正在推送到 origin..."
if git rev-parse --abbrev-ref --symbolic-full-name '@{u}' >/dev/null 2>&1; then
    git push
else
    git push -u origin "$CURRENT_BRANCH"
fi

print_divider
echo "✅ 推送完成"
echo "🔗 远程仓库: $(git remote get-url origin)"
