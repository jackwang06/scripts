#!/usr/bin/env bash

set -euo pipefail

usage() {
    cat <<'EOF'
用法：gitls.sh

列出当前 GITHUB_TOKEN 所属账号拥有的 GitHub 仓库。
需要：python3，以及环境变量 GITHUB_TOKEN。
EOF
}

if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
    usage
    exit 0
fi

if (( $# > 0 )); then
    usage
    exit 1
fi

if [[ -z "${GITHUB_TOKEN:-}" ]]; then
    echo "❌ 未检测到环境变量 GITHUB_TOKEN。"
    exit 1
fi

if ! command -v python3 >/dev/null 2>&1; then
    echo "❌ 未找到 python3。"
    exit 1
fi

python3 - <<'PY'
import json
import os
import sys
import urllib.error
import urllib.parse
import urllib.request

API_ROOT = "https://api.github.com"
TOKEN = os.environ["GITHUB_TOKEN"]


def api_get(path, query=None):
    url = API_ROOT + path
    if query:
        url += "?" + urllib.parse.urlencode(query)

    request = urllib.request.Request(
        url,
        headers={
            "Accept": "application/vnd.github+json",
            "Authorization": f"Bearer {TOKEN}",
            "X-GitHub-Api-Version": "2022-11-28",
            "User-Agent": "open-source-shell-scripts",
        },
    )

    try:
        with urllib.request.urlopen(request, timeout=30) as response:
            return json.load(response)
    except urllib.error.HTTPError as error:
        message = f"GitHub API 返回 HTTP {error.code}"
        try:
            payload = json.load(error)
            if payload.get("message"):
                message += f"：{payload['message']}"
        except Exception:
            pass
        raise RuntimeError(message) from error
    except urllib.error.URLError as error:
        raise RuntimeError(f"无法连接 GitHub API：{error.reason}") from error


def compact(text, limit):
    value = " ".join((text or "--").split())
    if len(value) <= limit:
        return value
    return value[: limit - 1] + "…"


try:
    profile = api_get("/user")
    login = profile["login"]

    repositories = []
    page = 1
    while True:
        batch = api_get(
            "/user/repos",
            {
                "affiliation": "owner",
                "per_page": 100,
                "page": page,
                "sort": "updated",
                "direction": "desc",
            },
        )
        repositories.extend(batch)
        if len(batch) < 100:
            break
        page += 1
except (RuntimeError, KeyError, TypeError, ValueError) as error:
    print(f"❌ {error}", file=sys.stderr)
    sys.exit(1)

print(f"🚀 {login} 的 GitHub 仓库（共 {len(repositories)} 个）\n")

if not repositories:
    print("没有找到该账号拥有的仓库。")
    sys.exit(0)

print(f"{'权限':<4} {'仓库':<30} {'语言':<15} 描述")
print("-" * 90)

for repository in repositories:
    visibility = "🔒" if repository.get("private") else "🌍"
    name = compact(repository.get("name"), 30)
    language = compact(repository.get("language") or "-", 15)
    description = compact(repository.get("description"), 60)
    print(f"{visibility:<4} {name:<30} {language:<15} {description}")
PY
