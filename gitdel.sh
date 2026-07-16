#!/usr/bin/env bash

set -euo pipefail

usage() {
    cat <<'EOF'
用法：gitdel.sh

列出并永久删除当前 GITHUB_TOKEN 所属账号拥有的 GitHub 仓库。
删除前必须依次通过三次确认。

需要：
  python3
  GITHUB_TOKEN（必须拥有目标仓库的删除权限）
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

python3 /dev/fd/3 3<<'PY'
import json
import os
import re
import sys
import urllib.error
import urllib.parse
import urllib.request

API_ROOT = "https://api.github.com"
TOKEN = os.environ["GITHUB_TOKEN"]


class ApiError(RuntimeError):
    def __init__(self, status, message):
        super().__init__(message)
        self.status = status


def api_request(method, path, query=None):
    url = API_ROOT + path
    if query:
        url += "?" + urllib.parse.urlencode(query)

    request = urllib.request.Request(
        url,
        method=method,
        headers={
            "Accept": "application/vnd.github+json",
            "Authorization": f"Bearer {TOKEN}",
            "X-GitHub-Api-Version": "2022-11-28",
            "User-Agent": "open-source-shell-scripts",
        },
    )

    try:
        with urllib.request.urlopen(request, timeout=30) as response:
            if response.status == 204:
                return None
            return json.load(response)
    except urllib.error.HTTPError as error:
        message = f"GitHub API 返回 HTTP {error.code}"
        try:
            payload = json.load(error)
            if payload.get("message"):
                message += f"：{payload['message']}"
        except Exception:
            pass
        raise ApiError(error.code, message) from error
    except urllib.error.URLError as error:
        raise ApiError(0, f"无法连接 GitHub API：{error.reason}") from error


def read_input(prompt):
    try:
        return input(prompt).strip()
    except (EOFError, KeyboardInterrupt):
        print("\n操作已取消。")
        sys.exit(0)


try:
    profile = api_request("GET", "/user")
    login = profile["login"]

    repositories = []
    page = 1
    while True:
        batch = api_request(
            "GET",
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
except (ApiError, KeyError, TypeError, ValueError) as error:
    print(f"❌ {error}", file=sys.stderr)
    sys.exit(1)

print(f"\n🔍 {login} 拥有的 GitHub 仓库（共 {len(repositories)} 个）：")
for repository in repositories:
    visibility = "私有" if repository.get("private") else "公开"
    language = repository.get("language") or "-"
    print(f"  - {repository['name']} [{visibility}, {language}]")

repo_name = read_input("\n🗑️ 请输入要永久删除的仓库名称（留空取消）: ")
if not repo_name:
    print("操作已取消。")
    sys.exit(0)

if not re.fullmatch(r"[A-Za-z0-9._-]+", repo_name):
    print("❌ 仓库名称包含无效字符。", file=sys.stderr)
    sys.exit(1)

encoded_login = urllib.parse.quote(login, safe="")
encoded_repo = urllib.parse.quote(repo_name, safe="")
repo_path = f"/repos/{encoded_login}/{encoded_repo}"

try:
    repository = api_request("GET", repo_path)
except ApiError as error:
    print(f"❌ 无法验证目标仓库：{error}", file=sys.stderr)
    sys.exit(1)

owner_login = repository.get("owner", {}).get("login", "")
if owner_login.casefold() != login.casefold():
    print("❌ 目标仓库不属于当前认证账号，已拒绝删除。", file=sys.stderr)
    sys.exit(1)

full_name = repository["full_name"]
visibility = "私有" if repository.get("private") else "公开"
print(f"\n目标仓库：{full_name}")
print(f"可见性：{visibility}")
print(f"默认分支：{repository.get('default_branch') or '-'}")
print(f"描述：{repository.get('description') or '--'}")

try:
    contents = api_request("GET", repo_path + "/contents")
except ApiError as error:
    if error.status == 404:
        contents = []
    else:
        print(f"❌ 无法读取仓库内容：{error}", file=sys.stderr)
        sys.exit(1)

if isinstance(contents, list) and contents:
    print("仓库顶层内容：")
    for item in contents[:100]:
        print(f"  - {item.get('name', '?')}")
    if len(contents) > 100:
        print(f"  ... 另有 {len(contents) - 100} 项未显示")
else:
    print("仓库为空，或默认分支没有可显示的内容。")

print("\n🚨 这是不可逆的永久删除操作。")

first = read_input(f"第一次确认：请输入完整仓库名 {full_name}: ")
if first != full_name:
    print("确认不匹配，操作已取消。")
    sys.exit(0)

second = read_input("第二次确认：请输入大写 DELETE: ")
if second != "DELETE":
    print("确认不匹配，操作已取消。")
    sys.exit(0)

third = read_input("第三次确认：确定永久删除？请输入 y: ")
if third != "y":
    print("操作已取消。")
    sys.exit(0)

try:
    api_request("DELETE", repo_path)
except ApiError as error:
    print(f"❌ 删除失败：{error}", file=sys.stderr)
    sys.exit(1)

print(f"✅ 已永久删除仓库：{full_name}")
PY
