# Shell 工具脚本集

一组用于 Python 项目、JupyterLab 和 GitHub 日常操作的交互式 Bash 脚本。
脚本默认采用保守策略：推送、创建公开仓库和永久删除仓库都需要明确确认。

## 脚本说明

| 脚本 | 用途 | 主要依赖 |
| --- | --- | --- |
| `cop.sh` | 创建 uv Python 项目并按需启动 JupyterLab | Bash、uv |
| `jlab.sh` | 用 uv 临时叠加 Jupyter 组件并加载项目环境 | Bash、uv |
| `gitcl.sh` | 交互式克隆 Git 仓库 | Bash、Git |
| `gitls.sh` | 列出 Token 所属账号拥有的 GitHub 仓库 | Bash、Python 3 |
| `gitdel.sh` | 经过三次确认后永久删除 GitHub 仓库 | Bash、Python 3 |
| `gitup.sh` | 安全选择变更、提交并推送到 origin | Bash 4+、Git |
| `go.sh` | 准备项目、创建 GitHub 仓库并调用 `gitup.sh` | Bash 4+、Git、GitHub CLI；uv 可选 |
| `hermes.sh` | 在 tmux 中启动 Hermes CLI 和 Desktop 开发服务 | Bash、tmux、npm、Hermes |

## 安装

```bash
git clone <repository-url>
cd <repository-directory>
chmod +x ./*.sh
```

可以直接使用相对路径运行：

```bash
./gitcl.sh --help
./gitup.sh
```

也可以将本目录加入 `PATH`，或在 Shell 配置中为常用脚本设置别名。

## GitHub Token

`gitls.sh` 和 `gitdel.sh` 从环境变量读取 Token，不会把 Token 写入文件：

```bash
export GITHUB_TOKEN="your-token"
```

请只授予实际需要的仓库读取或删除权限。不要将 Token 写入脚本、README、
`.env` 或 Shell 历史记录；更推荐使用操作系统密钥管理工具加载环境变量。

## 常用示例

### 创建 Python 项目

```bash
# 默认联网安装
./cop.sh demo

# 只使用 uv 本地缓存
./cop.sh demo offline
```

### 启动 JupyterLab

```bash
./jlab.sh
```

`jlab.sh` 使用 `uv run --with` 从 uv 的共享缓存临时提供 JupyterLab、Notebook
和 ipykernel。它不会把这些工具加入项目依赖，但仍会加载所选 uv 项目的依赖。

### 克隆仓库

```bash
./gitcl.sh https://github.com/example/project.git
```

确认目标位置时直接回车表示 yes；文件夹名直接回车会使用 `project`。

### 列出或删除 GitHub 仓库

```bash
./gitls.sh
./gitdel.sh
```

`gitdel.sh` 会验证仓库所有者，并要求依次输入完整仓库名、`DELETE` 和 `y`。
删除是不可逆操作，请先确认重要仓库已有备份。

### 创建或同步 GitHub 项目

```bash
./go.sh
./gitup.sh
```

`go.sh` 新建仓库时默认选择私有仓库。创建远程仓库后，它会调用
`gitup.sh` 逐类选择文件；已有暂存内容会保留。脚本会对常见凭据文件名和
部分高置信度密钥格式进行检查，但这不能替代专业的 Secret Scanner。

### 启动 Hermes 工作区

```bash
export HERMES_DESKTOP_DIR="$HOME/path/to/hermes-desktop"
./hermes.sh
```

目标目录必须包含 `package.json`。

## 安全说明

- `.claude/`、`.codex/`、`.agents/`、`.env` 和常见密钥文件已在
  `.gitignore` 中排除。
- `gitup.sh` 不会清空已有暂存区。
- 文件名包含空格时会通过 Git 的 NUL 分隔输出安全处理。
- `go.sh` 不再自动执行 `git add .`，实际选择、提交和推送由 `gitup.sh` 完成。
- 自动检查只能降低风险；公开仓库前仍应人工检查 `git status` 和暂存差异。

## License

MIT，详见 [LICENSE](LICENSE)。
