# DSH 雨霁

**DSH 雨霁 · Windows 整合包**  
仓库名：`dsh-windows-bundle`

> 社区非官方整合包，基于 DeepSeek Harness（DSH）构建；与 DeepSeek 官方无关联。

本仓库用于承载 DSH 在 Windows 上的整合发行内容，包括 DSH 运行时、多个插件以及配套的构建、启动和运行时补丁。具体组件清单将在后续提交中补充。

## 构建 DSH seam 分支

构建脚本使用 xmake 驱动上游 DSH Desktop 的 Node/pnpm 构建流程，目标源码是 `dsh-provider-seam` 分支。

源码默认放在 `vendor/deepseek-harness`，也可以通过 `DSH_SOURCE_ROOT` 指向已有 checkout：

```bash
git clone --branch dsh-provider-seam <dsh-seam-repository-url> vendor/deepseek-harness
```

在 MSYS2 UCRT64 Bash 中运行：

```bash
# 检查 Node、pnpm、Git 和 DSH 源码是否可用
bash scripts/xmake-dsh.sh dsh-desktop --check

# 安装依赖并构建 DSH Desktop
bash scripts/xmake-dsh.sh dsh-desktop --install
bash scripts/xmake-dsh.sh dsh-desktop

# 其他模式
bash scripts/xmake-dsh.sh dsh-desktop --dev
bash scripts/xmake-dsh.sh dsh-desktop --start
bash scripts/xmake-dsh.sh dsh-desktop --package
```

要求：Windows、MSYS2 UCRT64 Bash、`xmake`、Git、Node.js `^24.22.3 || >=26.13.1`，以及可用的 pnpm CLI（默认寻找 MSYS2 全局 pnpm，也支持 `PNPM_CLI` 或 DSH 源码树内的 pnpm）。

构建产物、临时文件与 xmake 缓存写入仓库的 `tmp/` 和 `.xmake/`，不提交到 git。

## 当前状态

已建立 xmake 构建入口；整合包内容正在逐步整理中。
