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

### 构建 unpacked（便携目录）

`dsh-desktop` 只负责上游的 JS/Electron 构建；如果需要直接运行、无需安装器的 Windows x64 unpacked 目录，使用 `dsh-portable`：

```bash
# 检查构建前提
bash scripts/xmake-dsh.sh dsh-portable --check

# 构建 unpacked 目录
bash scripts/xmake-dsh.sh dsh-portable

# 复用已有 JS 构建结果
bash scripts/xmake-dsh.sh dsh-portable --skip-build
```

输出统一写入仓库根目录的 `build/`：

```text
build/dsh/win-unpacked/
```

该流程不依赖 MSVC 或 NSIS，但需要 MSYS2 UCRT64/MINGW64 的 `g++`/`dlltool`、.NET SDK、DSH 树的 `.env.windows`，以及官方 DSH Desktop 的预构建 `app-cast` helper（可通过 `DSH_PREBUILT_ROOT` 指定）。

DSH 上游的 JS/原生中间产物仍由上游脚本写在 DSH 源码树中；最终的 unpacked 应用目录统一落在本仓库的 `build/dsh/`。

## 构建 MSYS2 runtime

构建脚本使用 xmake 调用 MSYS2 官方 `msys2-runtime` PKGBUILD，并把仓库内的 DSH 私有对象命名空间补丁应用进去。必须从 MSYS2 UCRT64 Bash 运行：

```bash
# 检查工具链和依赖包
bash scripts/xmake-msys2-runtime.sh --check

# 开发构建：跟随 MSYS2-packages 默认分支的最新版本，并记录实际解析结果
bash scripts/xmake-msys2-runtime.sh

# 指定 MSYS2-packages 的 commit、tag 或 branch 进行构建
bash scripts/xmake-msys2-runtime.sh --pin fbf43fa2d0695b72f2157c80368aded4f7f8e28e

# 开发构建成功后，把本次解析到的版本写入 msys2-runtime.lock.json
bash scripts/xmake-msys2-runtime.sh --update-lock

# 指定一个 MSYS2-packages revision，并把解析后的版本锁定
bash scripts/xmake-msys2-runtime.sh --pin <ref> --update-lock

# 发布构建：必须使用已提交的 msys2-runtime.lock.json，并生成对应源码归档
bash scripts/xmake-msys2-runtime.sh --release

# 构建诊断版、指定构建目录
bash scripts/xmake-msys2-runtime.sh --variant dev --build-root /tmp/dsh-runtime-build

# 构建后部署到隔离 MSYS2 root
bash scripts/xmake-msys2-runtime.sh --runtime-root C:/msys2-dsh-fresh --install

# 单独部署（可先 dry-run）
bash scripts/deploy-msys2-runtime.sh --build-root /tmp/dsh-runtime-build --root C:/msys2-dsh-fresh --dry-run
```

开发构建默认滚动跟随上游最新源码，实际解析到的 MSYS2-packages/runtime commit、版本和补丁哈希会写入 `build/msys2/manifest.json`。只有在显式传入 `--update-lock` 时，才会修改并提交仓库根目录的 `msys2-runtime.lock.json`。

`--pin <ref>` 用于开发阶段指定 `MSYS2-packages` 的 commit、tag 或 branch；实际的 runtime commit 和 `pkgver` 仍从该 revision 的 `msys2-runtime` recipe 中读取并记录。它不能与 `--release` 同时使用；发布构建永远以 `msys2-runtime.lock.json` 为准。如果要指定一个旧版本，请先取得对应的 `MSYS2-packages` revision（或已有 lock 中的 commit），再用 `--pin <ref> --update-lock` 生成锁文件。

发布构建必须满足：

- `msys2-runtime.lock.json` 存在；
- 拉取到锁定 commit 的 MSYS2-packages recipe；
- runtime commit、recipe 版本和当前补丁哈希都与 lock 一致；
- 构建成功后自动生成 `build/sources/msys2-runtime-sources-<version>-<shortcommit>.tar.gz` 及 `.sha256`，作为 GPL 对应源码归档。

补丁和探针位于 `scripts/msys2-runtime/`；构建目录默认统一到 `build/msys2/`，已被 git 忽略。构建需要 MSYS2 UCRT64 工具链、xmake，以及脚本 `--check` 检查的 PKGBUILD 依赖；脚本不会自动注入代理，如需代理请通过标准环境变量或 `--proxy` / `--http-proxy` / `--https-proxy` / `--all-proxy` / `--no-proxy` 参数设置。

## 当前状态

已建立 DSH seam 与 MSYS2 runtime 两个 xmake 构建入口；整合包内容正在逐步整理中。
