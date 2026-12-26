# DSH 雨霁 · Windows 整合包

## 当前分支概述

`main` 面向 Windows x64，把 DeepSeek Harness（DSH）桌面端、两个插件和独立的 MSYS2 UCRT64 环境组装成可解压运行的目录。发布脚本生成 ZIP、校验文件和配套的 MSYS2 运行时源码归档。雨霁是社区项目，与 DeepSeek 官方无关联。

| 组件 | 在整合包中的职责 |
| --- | --- |
| DSH 桌面端（本地源码） | 提供会话、工具审批和 Windows 沙箱所需的扩展点 |
| [dsh-bash-ucrt64](https://github.com/HuanzuoSP/dsh-bash-ucrt64) | 注册 `bash-ucrt64` 预设，让选用它的会话通过包内 Bash 执行命令 |
| [codex-plugin-dsh](https://github.com/HuanzuoSP/codex-plugin-dsh) | 连接本地 Codex App Server，处理模型请求与工具回执 |
| [MSYS2 运行时](msys2-runtime.lock.json) | 提供受限模式所需的补丁版本，发布构建按锁文件校验源码和补丁 |
| [启动器](launch.cmd) | 根据解压位置设置 DSH、Electron 和 MSYS2 路径 |

**版本说明**　整合包通过 [sources.lock.json](sources.lock.json) 固定 Harness、Codex CLI 和两个插件的提交。插件仓库更新后，已有整合包仍使用打包时的版本。本文将内置 `codex.exe` 的构建流程标为“CLI 扩展”，仅适用于带有 `scripts/build-codex-cli.sh` 和对应组装逻辑的工作树。仅使用 `main` 的基础构建时，使用 Codex 需另行提供可用的 CLI。

## 使用发布包

1. 校验发布 ZIP 的 SHA-256，解压到可写的纯 ASCII 路径，例如 `D:\Apps\dsh-windows-bundle`。保留完整目录结构。
2. 在解压目录打开命令提示符，运行 `launch.cmd --print-config`。确认 `APP_EXE` 指向包内桌面程序，`DSH_MSYS2_RUNTIME_ROOT` 指向包内 `msys2` 目录。
3. 双击 `launch.cmd`。新建会话时选择 `bash-ucrt64`，让助手执行 `echo "$MSYSTEM"`。返回 `UCRT64` 表示 Bash 环境已加载。
4. 使用 Codex 时，确认插件能找到预期的 CLI，并完成该 CLI 所需的登录或模型配置。单独使用 Bash 无需配置 Codex。

启动器将 DSH 会话和 Electron 用户数据保存在包内 `data/`。它没有设置 `CODEX_HOME`、`TEMP` 或 `TMP`。并行测试多个版本时，请在启动前分别设置这些目录。升级前请备份 `data/`，分享整合包时请使用全新构建的目录，避免带出个人会话和凭证。

## 验收与 M4 配置

- **文件权限**　在临时工作区中用 `workspace-write` 创建测试文件，再用 `read-only` 尝试修改它。确认第二次写入被拒绝且原内容不变。仅检查 `MSYSTEM` 无法验证沙箱。
- **上下文压缩**　M4 的 Codex 配置使用 `providerManagedCompaction: true`，由模型提供方管理压缩。[初始配置脚本](scripts/finalize-dsh-profile.mjs) 只为 Bash 预设写入运行时路径。采用 M4 配置前，请核对所用插件是否支持该开关，以及该预设下的所有模型提供方能否自行压缩。
- **长会话**　[M4 的 200 轮 Codex 测试](https://github.com/HuanzuoSP/codex-plugin-dsh/blob/main/docs/stability-roadmap.md) 用 `echo` 工具检查了两次压缩和一次桌面重启后的回执连续性。该结果仅覆盖当时的组合。更新子模块或更换 CLI 后，应对新产物重新验收。

## 从源码构建

以下命令默认在仓库根目录的 MSYS2 UCRT64 Bash 中运行。完整命令见[一次完整构建流程](#6-一次完整构建流程)。

## 构建目标

| 目标 | 命令入口 | 产物 |
| --- | --- | --- |
| DSH unpacked 便携目录（默认） | `dsh-portable` | `build/dsh/win-unpacked/` |
| patched Codex CLI（CLI 扩展） | `codex-cli` | `build/codex-cli/codex.exe` |
| 插件包 | `dsh-plugins` | `build/plugins/<name>-<version>.tgz` |
| DSH seam Desktop 上游构建（可选） | `dsh-desktop` | 上游 JS/Electron 构建结果；可选用 `--package` 构建 unsigned 安装器 |
| MSYS2 patched runtime | `msys2-runtime` | 构建树 `build/msys2/`；发布模式下额外生成 `build/sources/` |
| MSYS2 完整隔离根 | `build-msys2-root.sh` | `build/msys2-root/` |
| 最终整合包目录 | `build-dsh-bundle.sh` | `build/bundle/dsh-windows-bundle/` |
| 发布 ZIP 与附件 | `package-dsh-release.sh` | `build/release/` |
| MSYS2 runtime 部署 | `deploy-msys2-runtime.sh` | 写入隔离 MSYS2 root 的 `msys-2.0.dll` / `strace.exe` |

源码和产物的边界：

```text
vendor/deepseek-harness/       # 本地 Harness 源码，Git 忽略此目录
plugins/                       # 插件源码 submodule（dsh-bash-ucrt64、codex-plugin-dsh）
scripts/                       # 本仓库构建、部署、补丁脚本
build/                         # 所有最终构建产物，已被 git 忽略
  dsh/win-unpacked/            # DSH 可运行目录
  codex-cli/                   # CLI 扩展的构建产物
  plugins/                     # 插件 .tgz 包
  msys2/                       # MSYS2 runtime 构建树与 manifest
  msys2-root/                  # 完整隔离 MSYS2 root
  bundle/dsh-windows-bundle/   # 最终整合包目录
  sources/                     # 发布用对应源码归档
tmp/                           # 临时文件和 xmake 缓存
```

仓库不再自动拉取 Harness。桌面构建需要本地源码，最终组装还需读取其许可证和第三方声明。MSYS2 源码不放进 `vendor`；构建时由脚本按版本拉取到 `build/msys2/`。

## 安装 Windows 构建工具链

在 MSYS2 UCRT64 Bash 中进入仓库根目录。已有 xmake 时可直接运行：

```bash
xmake dsh-toolchain --install
xmake dsh-toolchain --check
```

若尚未安装 xmake，运行 `bash scripts/xmake-dsh.sh dsh-toolchain --install`。此入口无需 Node、pnpm 或 Harness 源码。

安装命令仅补齐缺失项。pacman 提供 `mingw-w64-ucrt-x86_64-xmake`、`mingw-w64-ucrt-x86_64-gcc` 和 `mingw-w64-ucrt-x86_64-binutils`。已有可用的 .NET SDK 会继续使用，否则通过 WinGet 安装 `Microsoft.DotNet.SDK.10`（Windows x64）。若没有 WinGet，可手动安装 [.NET 10 SDK](https://dotnet.microsoft.com/download/dotnet/10.0)。首次安装后重新打开 UCRT64 以刷新 PATH。省略参数时仅检查。

## 环境要求

- Windows x64
- MSYS2 UCRT64 Bash
- `xmake`（可通过 `XMAKE_BIN` 指定）
- Git for Windows
- Node.js `^24.22.3` 或 `>=26.13.1`
- 可用的 pnpm CLI（脚本会查找 MSYS2 全局 pnpm，也支持 `PNPM_CLI` 或 DSH 源码树内的 pnpm）
- 构建 Codex CLI 需要 Rust stable 工具链、Cargo，以及 `codex-cli` 源码仓库中锁定的提交
- 构建 DSH unpacked 还需要：
  - MSYS2 UCRT64/MINGW64 的 `g++` 和 `dlltool`
  - .NET SDK（用于 `cua-windows` 和 CUA animator）
  - 便携版可省略 `apps/desktop/.env.windows`，缺省时使用本地未签名配置。上游安装器仍需配置文件或预设。
  - app-cast 需要 MSVC x64 和 Windows SDK，或已安装的官方 DSH Desktop 提供的预编译 helper
- 构建 MSYS2 runtime 还需要脚本 `--check` 检查的 PKGBUILD 依赖

### 从源码编译 app-cast

安装 Visual Studio Build Tools 的 C++ 桌面开发组件（x64 编译器、Windows SDK 和 C++/WinRT）。安装 Harness 工作区依赖后，在 UCRT64 Bash 中运行：

```bash
# 仅编译 app-cast，并验证 SHA-256、SDK 版本和许可证
bash scripts/xmake-dsh.sh dsh-portable --app-cast-only

# 完整便携版构建，要求 app-cast 从源码编译
DSH_APP_CAST_MODE=msvc bash scripts/xmake-dsh.sh dsh-portable --install
```

默认自动检测 MSVC，无可用工具链时复用官方 helper。设置 `DSH_APP_CAST_MODE=prebuilt` 或指定 `DSH_PREBUILT_ROOT`（官方安装目录下的 `resources/app.asar.unpacked`）可选择预编译文件。源码编译失败会直接报错。其他原生模块仍由 UCRT64 和 .NET 构建。

若链接时报 `__std_find_end_1`，请更新 MSVC 工具集，或通过 `DSH_VCVARS64` 指定新版 `vcvars64.bat` 的 Windows 路径。已验证 MSVC 14.50 和 Windows SDK 10.0.26100.0。

## 1. 准备 DSH seam 源码

仅构建插件、MSYS2 或 Codex CLI 时可跳过本节。桌面构建需要兼容的本地 Harness 源码，根目录应包含 `package.json` 和 `apps/desktop/`，无需配置远端。指定已有目录的示例：

```bash
export DSH_SOURCE_ROOT=/path/to/deepseek-harness-seam
```

未设置时，`scripts/xmake-dsh.sh` 依次查找 `vendor/deepseek-harness/` 和 `vendor/deepseek-harness-seam/`。可继续使用旧版原目录。

### 源码版本校验

在仓库根目录执行下列命令。检查只读取本地文件，不下载、切换或清理源码。各 xmake 构建目标仅校验所用组件。插件缺失且未指定本地路径时，构建脚本仍会初始化对应子模块。

```bash
node scripts/sources.mjs --check
node scripts/sources.mjs --check harness codex-cli
```

| 组件 | 默认位置 | 本地路径变量 |
| --- | --- | --- |
| harness | `vendor/deepseek-harness` 或 `vendor/deepseek-harness-seam` | `DSH_SOURCE_ROOT` |
| codex-cli | `../codex-cli` | `CODEX_CLI_SOURCE_ROOT` |
| dsh-bash-ucrt64 | `plugins/dsh-bash-ucrt64` | `DSH_BASH_UCRT64_ROOT` |
| codex-plugin-dsh | `plugins/codex-plugin-dsh` | `CODEX_PLUGIN_DSH_ROOT` |

默认要求本地 Git HEAD 与锁一致，拒绝已跟踪文件的修改及未忽略的新文件。仅换行符差异、CLI 的 `codex-rs/.xmake/` 和 `tmp/xmake-source/` 缓存除外。插件同时核对主仓库索引中的子模块指针。可用 `DSH_SOURCE_GIT` 指定检出源码时使用的 Git 程序。

开发时，如需使用不同提交、未提交改动或无 Git 信息的源码目录，可对单次命令设置 `DSH_ALLOW_LOCAL_SOURCES=1`。日志会标注 LOCAL OVERRIDE，不会修改锁文件。发布前请取消覆盖并重新构建。

```bash
DSH_ALLOW_LOCAL_SOURCES=1 DSH_SOURCE_ROOT=/d/work/harness bash scripts/xmake-dsh.sh dsh-portable --check
```

更新版本时，先在对应源码仓库检出并验证目标提交。更新插件时还需先在整合包仓库执行 `git add plugins/<插件名>`。以下示例仅更新 Harness，更新命令始终要求干净的 Git 源码。审核差异后将锁文件和相关子模块指针一起提交。

```bash
node scripts/sources.mjs --update harness
git diff -- sources.lock.json
```

源码锁不验证已有二进制文件、跳过构建时复用的产物或编译器版本。MSYS2 发布构建继续使用 `msys2-runtime.lock.json`。

## 2. 构建 DSH

未签名 Windows 测试构建可留空 `DSH_DESKTOP_MANDATORY_UPDATE_TEST_ORIGIN`。留空时包内不写入强制更新策略。指定地址时仍校验 HTTPS 和认证来源，生产环境的策略校验保持不变。

### 2.1 默认：构建 unpacked 便携目录

```bash
# 检查 DSH unpacked 构建前提
bash scripts/xmake-dsh.sh dsh-portable --check

# 首次构建：安装冻结依赖并生成 unpacked 目录
bash scripts/xmake-dsh.sh dsh-portable --install

# 后续构建（依赖已安装）
bash scripts/xmake-dsh.sh dsh-portable

# 复用已有 JS 构建结果，跳过部分构建
bash scripts/xmake-dsh.sh dsh-portable --skip-build
```

最终输出：

```text
build/dsh/win-unpacked/DeepSeek Harness.exe
```

该任务通过 `electron-builder --dir` 生成目录，不生成 NSIS 安装器，也不编译依赖 MSVC 的安装器 UI helper。`--check` 会检查 `g++`、`dlltool`、`dotnet` 和 `app-cast` helper；缺项时需要补齐依赖，或设置 `DSH_MINGW_PREFIX` / `DSH_PREBUILT_ROOT`。

### 2.2 可选：上游 DSH Desktop 构建

```bash
# 检查 Node、pnpm、Git 和 DSH 源码
bash scripts/xmake-dsh.sh dsh-desktop --check

# 安装冻结依赖
bash scripts/xmake-dsh.sh dsh-desktop --install

# 构建上游 JS/Desktop 产物
bash scripts/xmake-dsh.sh dsh-desktop

# 其他上游模式
bash scripts/xmake-dsh.sh dsh-desktop --dev      # 启动上游开发构建
bash scripts/xmake-dsh.sh dsh-desktop --start    # 复用已有产物启动
bash scripts/xmake-dsh.sh dsh-desktop --package  # 构建上游 unsigned Windows 安装器
```

`dsh-desktop` 是上游 JS/Electron 构建入口，中间产物写在上游 DSH 源码树内；`--package` 的安装器也遵循上游输出路径。整合包默认使用的可运行目录仍是 `dsh-portable` 的输出。

## 3. 构建插件包

插件源码以 Git submodule 的形式固定在整合包仓库中。默认来源：

- `plugins/dsh-bash-ucrt64`：<https://github.com/HuanzuoSP/dsh-bash-ucrt64>
- `plugins/codex-plugin-dsh`：<https://github.com/HuanzuoSP/codex-plugin-dsh>

首次克隆仓库或进入新的工作区后，先初始化 submodule：

```bash
git submodule update --init --recursive
```

目前构建以下两个包：

| 插件 | 源码 | 构建方式 |
| --- | --- | --- |
| `dsh-bash-ucrt64` | `plugins/dsh-bash-ucrt64` | 直接打包；不需要编译 |
| `codex-plugin-dsh` | `plugins/codex-plugin-dsh` | 安装依赖、类型检查、构建，然后打包 |

```bash
# 检查插件源码和 package 元数据
bash scripts/xmake-dsh.sh dsh-plugins --check

# 首次构建：安装插件构建依赖并打包
bash scripts/xmake-dsh.sh dsh-plugins --install

# 后续打包
bash scripts/xmake-dsh.sh dsh-plugins
```

最终组装整合包时，`build-dsh-bundle.sh` 会把这两个插件包安装进 bundle 自带的 DSH desktop profile；解压后不需要再到 Plugins 页面手动添加插件。

输出：

```text
build/plugins/dsh-bash-ucrt64-0.2.0.tgz
build/plugins/codex-plugin-dsh-0.1.0.tgz
```

`--install` 会为需要编译的插件安装冻结依赖；`dsh-bash-ucrt64` 是纯 JS 包，直接执行 `pnpm pack` 即可。插件源码默认从仓库内的 `plugins/<name>` submodule 读取，也可以通过环境变量指向其他 checkout：

```bash
export DSH_BASH_UCRT64_ROOT=/path/to/dsh-bash-ucrt64
export CODEX_PLUGIN_DSH_ROOT=/path/to/codex-plugin-dsh
```

发布构建使用当前提交固定的 submodule commit；不要在有未提交插件改动的情况下打发布包。开发阶段如需跟随插件仓库最新提交，可以在插件仓库提交并推送后执行：

```bash
git submodule update --remote plugins/dsh-bash-ucrt64 plugins/codex-plugin-dsh
```

更新后运行 `git add plugins/dsh-bash-ucrt64 plugins/codex-plugin-dsh`，再运行 `node scripts/sources.mjs --update dsh-bash-ucrt64 codex-plugin-dsh`，测试后一起提交。

插件运行时的额外要求：

- `dsh-bash-ucrt64` 的 confined 会话需要 seam 构建中的 provider extension point，以及打过补丁的 MSYS2 runtime。
- `codex-plugin-dsh` 需要能启动 `codex app-server`。请检查所用 CLI 的路径与版本。
- 各插件的 `package.json` 对 DSH 版本有自己的 `engines.dsh` 约束，当前 `codex-plugin-dsh` 声明 `<0.3.0`，而本仓库使用的 seam 版本是 `0.3.0-rc.2`；发布前需要确认或更新该兼容范围。

这些 `.tgz` 是发布用插件包；把插件安装进具体 DSH profile 属于单独的安装步骤。

### 3.1 CLI 扩展构建

先检查 `bash scripts/build-dsh-bundle.sh --help` 是否列出 `--codex-cli`。基础构建没有此选项，可直接进入第 4 节。启用扩展后，组装脚本要求提供 `codex.exe`，可按以下任一方式准备。

**使用已有产物**　在第 5 节组装时指定已验证的可执行文件路径。

```bash
bash scripts/build-dsh-bundle.sh --codex-cli /path/to/codex.exe
```

**从源码构建**　准备与整合包仓库同级的 `codex-cli/` 检出目录。构建脚本检查锁定提交（可用 detached HEAD），并要求 `codex-rs/` 中已有 `xmake build-codex` 任务。锁定版本来自 `dsh/context-window-model-list` 分支，扩展 App Server 的 `model/list`，返回模型目录提供的 `contextWindow`。只在上游源码中新建同名分支不会添加这些改动。

```bash
export CODEX_CLI_SOURCE_ROOT="$PWD/../codex-cli"
bash scripts/xmake-dsh.sh codex-cli
./build/codex-cli/codex.exe --version
```

脚本复制 `codex-rs/target/x86_64-pc-windows-gnu/release/codex.exe` 到 `build/codex-cli/`。如果通过 `CODEX_CLI_TARGET_DIR` 更改输出位置，组装时请用 `--codex-cli` 指定实际文件。组装脚本将它复制到包内 `codex/codex.exe`。发布前还需验证插件实际调用的是这个文件。

## 4. 构建 MSYS2 runtime

所有命令都必须从原生 **MSYS2 UCRT64 Bash** 运行，不要在 DSH 的受限沙箱终端里执行。

### 4.1 检查工具链

```bash
bash scripts/xmake-msys2-runtime.sh --check
```

脚本会检查 xmake、pacman、makepkg、make、git、patch、GCC 以及 PKGBUILD 依赖。

### 4.2 开发构建：滚动跟随上游

```bash
bash scripts/xmake-msys2-runtime.sh
```

- 默认拉取 `MSYS2-packages` 默认分支的最新提交；
- 从 recipe 读取 `msys2-runtime.commit` 和 `pkgver`；
- 校验并应用 DSH 私有对象命名空间补丁；
- 实际解析到的 commit、版本和补丁哈希写入 `build/msys2/manifest.json`；
- **不会**修改仓库的 `msys2-runtime.lock.json`。

### 4.3 指定 revision 或更新 lock

```bash
# 用指定的 MSYS2-packages commit、tag 或 branch 做开发构建
bash scripts/xmake-msys2-runtime.sh --pin <ref>

# 把当前滚动解析到的版本写入 msys2-runtime.lock.json
bash scripts/xmake-msys2-runtime.sh --update-lock

# 指定 revision 构建成功后，写入 lock
bash scripts/xmake-msys2-runtime.sh --pin <ref> --update-lock
```

`--pin` 只能指定 `MSYS2-packages` 的 revision；runtime commit 和 `pkgver` 仍从该 revision 的 `msys2-runtime` recipe 读取。`--pin` 与 `--release` 互斥。

注意：脚本目前不支持只写包版本号（例如 `--version 3.6.12`）自动反查 commit。请使用对应的 `MSYS2-packages` commit/tag/branch，或者使用已有 lock 中的 commit。

### 4.4 发布构建：必须锁定

```bash
bash scripts/xmake-msys2-runtime.sh --release
```

发布模式要求：

- 仓库根目录存在 `msys2-runtime.lock.json`；
- 拉取到 lock 锁定的 `MSYS2-packages` commit；
- recipe 中的 runtime commit、`pkgver` 与 lock 一致；
- 当前补丁 SHA-256 与 lock 一致。

发布成功后会生成 GPL 对应源码归档：

```text
build/sources/msys2-runtime-sources-<runtimeVersion>-<shortCommit>.tar.gz
build/sources/msys2-runtime-sources-<runtimeVersion>-<shortCommit>.tar.gz.sha256
```

归档包含：

- 未修改的 `MSYS2-packages/msys2-runtime` recipe；
- 注入补丁后的 `runtime-package/msys2-runtime`；
- `source-cache/` 中的 Cygwin/MSYS2 runtime 源码；
- DSH 补丁及构建脚本；
- `SOURCE-OFFER.md` 和版本清单。

除非通过提交 lock 明确升级，否则发布构建不会随上游变化而改变版本。

### 4.5 其他选项与部署

```bash
# 诊断补丁：保留 dsh_diag 日志
bash scripts/xmake-msys2-runtime.sh --variant dev

# 指定构建目录
bash scripts/xmake-msys2-runtime.sh --build-root /tmp/dsh-runtime-build

# 构建后部署到隔离 MSYS2 root
bash scripts/xmake-msys2-runtime.sh \
  --runtime-root C:/path/to/msys2-root \
  --install

# 只部署，先 dry-run
bash scripts/deploy-msys2-runtime.sh \
  --build-root build/msys2 \
  --root C:/path/to/msys2-root \
  --dry-run
```

部署脚本不会写入正在运行的 MSYS2 root，只会写入指定的隔离 root；部署前会备份现有文件并校验 SHA-256。

代理可以通过标准环境变量设置，也可以通过 wrapper 参数设置：

```text
--proxy <url>
--http-proxy <url>
--https-proxy <url>
--all-proxy <url>
--no-proxy <list>
```

## 5. 构建完整隔离根与整合包

`msys2-runtime` 任务只生成 patched runtime 包；要生成整合包，需要额外组装一个完整的隔离 MSYS2 root，再把它、DSH 应用、插件和启动器放入最终目录。

```bash
# 先确认 runtime 包已经构建（见上一节）
bash scripts/xmake-msys2-runtime.sh --release

# 检查、然后构建完整 MSYS2 root
bash scripts/build-msys2-root.sh --check
bash scripts/build-msys2-root.sh

# 组装最终整合包
bash scripts/build-dsh-bundle.sh
```

完整 root 构建需要原生 MSYS2 UCRT64 Bash。默认使用固定版本 `msys2-x86_64-20261120.exe`；缺失时会下载到 `build/cache/` 并校验 SHA-256。安装基础 MSYS2 后，脚本会额外安装 `scripts/msys2-root-packages.txt` 中的包（当前为 `git`、Go、Node.js、Python），然后把 patched `msys2-runtime` 部署进去，并输出到：

```text
build/msys2-root/
```

最终整合包目录：

```text
build/bundle/dsh-windows-bundle/
├── app/win-unpacked/       # DSH 应用
├── msys2/                  # 完整隔离 MSYS2 root
├── codex/codex.exe         # 仅 CLI 扩展
├── plugins/                # 插件 .tgz
├── data/dsh-home/          # 已安装插件的初始 DSH profile
└── launch.cmd
```

`build-dsh-bundle.sh` 默认需要先完成：

- CLI 扩展需要准备 `codex.exe`（见第 3.1 节）；
- DSH unpacked 构建；
- 插件打包；
- `msys2-runtime` 构建；
- 完整 MSYS2 root 构建。

如果已有目标目录，需要加 `--force` 才会替换。

组装时会创建 DSH 初始 profile，并通过 DSH 打包的 CLI 把 `plugins/*.tgz` 安装进去。该步骤需要 DSH unpacked 构建产物，并且安装插件依赖时需要包管理器可用；如果只想跳过 profile 生成，可以给 `build-dsh-bundle.sh` 传入 `--skip-profile`。

整合包同时会写入 `LICENSES/` 和 `THIRD_PARTY_NOTICES.md`。DSH 的许可证和第三方声明从 DSH 源码树读取，默认使用 `DSH_SOURCE_ROOT` 或 `vendor/deepseek-harness`，也可以通过 `--dsh-source <path>` 指定。

## 6. 一次完整构建流程

```bash
cd /path/to/dsh-windows-bundle

# 初始化插件 submodule（首次克隆后）
git submodule update --init --recursive

# DSH：检查前提、安装依赖并生成 unpacked 目录
bash scripts/xmake-dsh.sh dsh-portable --check
bash scripts/xmake-dsh.sh dsh-portable --install

# 插件包：生成 build/plugins/*.tgz
bash scripts/xmake-dsh.sh dsh-plugins --check
bash scripts/xmake-dsh.sh dsh-plugins --install

# CLI 扩展默认从源码构建。复用已有产物时先设置 CODEX_EXE 为文件路径。
bundle_args=()
if bash scripts/build-dsh-bundle.sh --help 2>&1 | grep -q -- '--codex-cli'; then
  if [[ -n "${CODEX_EXE:-}" ]]; then
    bundle_args=(--codex-cli "$CODEX_EXE")
  else
    bash scripts/xmake-dsh.sh codex-cli
  fi
fi

# MSYS2 runtime：发布构建（需要锁文件）
bash scripts/xmake-msys2-runtime.sh --check
bash scripts/xmake-msys2-runtime.sh --release

# 完整隔离 MSYS2 root 和最终整合包
bash scripts/build-msys2-root.sh
bash scripts/build-dsh-bundle.sh "${bundle_args[@]}"

# 压缩整合包并生成最终发布附件
bash scripts/package-dsh-release.sh
```

最终启动入口：

```text
build/bundle/dsh-windows-bundle/launch.cmd
```

## 7. 启动器

仓库根目录的 [launch.cmd](launch.cmd) 是整合包启动器。它不会使用官方 DSH 的默认 `~/.dsh` profile，而是把 DSH 与 Electron 的用户数据保存在 bundle 内：

```text
<bundle>/data/dsh-home/             # DSH_HOME：初始 profile、会话、设置、附件
<bundle>/data/electron-user-data/   # Electron/Chromium userData
```

启动器设置的变量：

```text
DSH_BUNDLE_ROOT=<bundle>
DSH_HOME=<bundle>/data/dsh-home
DSH_MSYS2_RUNTIME_ROOT=<bundle>/msys2   # 仅当该目录存在时
```

它还会通过 `--user-data-dir` 指定 Electron userData，并启动：

```text
<bundle>/app/win-unpacked/DeepSeek Harness.exe
```

在开发仓库中，如果没有 `app/win-unpacked`，启动器会回退到构建产物：

```text
<bundle>/build/dsh/win-unpacked/DeepSeek Harness.exe
```

用法：

```bat
launch.cmd
launch.cmd --print-config
```

`--print-config` 只打印解析出的 bundle 路径、DSH_HOME、Electron userData、MSYS2 root 和应用路径，不启动应用。

`build-dsh-bundle.sh` 会生成如下最终发布布局：

```text
dsh-windows-bundle/
├── app/
│   └── win-unpacked/
│       └── DeepSeek Harness.exe
├── codex/codex.exe         # 仅 CLI 扩展
├── msys2/
│   └── usr/bin/bash.exe
├── plugins/
├── data/
│   └── dsh-home/profiles/desktop/   # 已安装插件的初始 profile
├── launch.cmd
└── 其他声明文件
```

最终整合包会随包携带 `data/dsh-home/profiles/desktop` 初始 profile；其中的插件依赖使用相对 `plugins/` 的路径，插件配置通过 `!!js` 在加载时读取启动器提供的 `DSH_MSYS2_RUNTIME_ROOT`，因此 bundle 移动位置后仍然可用。首次启动会在 `data/` 下创建 Electron userData 和后续会话数据。`data/` 已被 git 忽略，且用户会话、凭证等运行期数据不应回传到构建仓库。默认启动不会继承官方 profile。

## 8. 发布版目录与构建产物

### 8.1 发布版预期目录

`build-dsh-bundle.sh` 的构建输出目录是：

```text
build/bundle/dsh-windows-bundle/
```

发布压缩包（例如 `DSH-雨霁-vX.Y.Z-win-x64.zip`）解压后的预期目录结构如下；压缩包文件名可以使用中文，但包内顶层目录和运行路径必须保持 ASCII：

```text
dsh-windows-bundle/
├── app/
│   └── win-unpacked/
│       ├── DeepSeek Harness.exe
│       └── ...
├── codex/codex.exe         # 仅 CLI 扩展
├── msys2/
│   ├── usr/bin/bash.exe
│   ├── usr/bin/msys-2.0.dll       # patched runtime
│   ├── ucrt64/
│   ├── etc/
│   └── ...
├── plugins/
│   ├── dsh-bash-ucrt64-0.2.0.tgz
│   └── codex-plugin-dsh-0.1.0.tgz
├── LICENSES/
│   ├── DSH/LICENSE
│   ├── DSH/THIRD_PARTY_NOTICES.md
│   ├── dsh-bash-ucrt64/LICENSE
│   ├── codex-plugin-dsh/LICENSE
│   └── MSYS2-runtime/
│       ├── GPL-3.0-or-later.txt
│       └── SOURCE-OFFER.md
├── THIRD_PARTY_NOTICES.md
├── launch.cmd
└── data/
    ├── dsh-home/                  # 初始 DSH_HOME，含已安装插件的 desktop profile
    │   └── profiles/desktop/
    └── electron-user-data/        # 首次启动时创建
```

启动入口：

```text
dsh-windows-bundle\launch.cmd
```

启动器为发布目录设置的默认路径：

```text
DSH_BUNDLE_ROOT=<bundle>
DSH_HOME=<bundle>\data\dsh-home
DSH_MSYS2_RUNTIME_ROOT=<bundle>\msys2
Electron userData=<bundle>\data\electron-user-data
```

发布附件预期包括：

```text
DSH-雨霁-vX.Y.Z-win-x64.zip
msys2-runtime-sources-<version>-<shortcommit>.tar.gz
msys2-runtime-sources-<version>-<shortcommit>.tar.gz.sha256
```

`build-dsh-bundle.sh` 默认会生成已安装插件的 DSH desktop profile，并写入许可证和第三方声明；`build-dsh-bundle.sh` 生成目录后，再运行 `scripts/package-dsh-release.sh` 即可生成 ZIP、源码附件和校验文件。

### 8.2 构建中间产物

```text
build/
  dsh/
    win-unpacked/
      DeepSeek Harness.exe
  plugins/
    dsh-bash-ucrt64-0.2.0.tgz
    codex-plugin-dsh-0.1.0.tgz
  msys2/
    MSYS2-packages/
    runtime-package/msys2-runtime/
    source-cache/
    manifest.json
  msys2-root/
    usr/bin/bash.exe
    usr/bin/msys-2.0.dll       # patched
  bundle/dsh-windows-bundle/
    app/win-unpacked/
    codex/codex.exe          # 仅 CLI 扩展
    msys2/
    plugins/
    LICENSES/
    THIRD_PARTY_NOTICES.md
    data/dsh-home/
    launch.cmd
  sources/
    msys2-runtime-sources-<version>-<shortcommit>.tar.gz
    msys2-runtime-sources-<version>-<shortcommit>.tar.gz.sha256
  release/
    DSH-雨霁-v<version>-win-x64.zip
    DSH-雨霁-v<version>-win-x64.zip.sha256
    msys2-runtime-sources-<version>-<shortcommit>.tar.gz
    msys2-runtime-sources-<version>-<shortcommit>.tar.gz.sha256
    SHA256SUMS.txt
```

`msys2-runtime.lock.json` 提交到 git，记录：

- `msys2PackagesCommit`
- `msys2RuntimeCommit`
- `runtimeVersion`
- clean/dev 补丁的 SHA-256

`build/msys2/manifest.json` 是每次构建的实际结果记录，不提交到 git。

## 9. 打包发布附件

```bash
# 默认输出 build/release/
bash scripts/package-dsh-release.sh

# 指定版本或输出目录
bash scripts/package-dsh-release.sh --version 0.3.0-rc.2 --output build/release
```

发布脚本要求：

- 整合包目录已由 `build-dsh-bundle.sh` 生成；
- 已执行 `bash scripts/xmake-msys2-runtime.sh --release`，存在 `build/sources/msys2-runtime-sources-<version>-<shortcommit>.tar.gz` 及 `.sha256`；
- 整合包内含 seeded profile、patched runtime、插件、`LICENSES/` 和 `THIRD_PARTY_NOTICES.md`。

默认版本从 DSH 应用的 `desktopVersion` 读取，也可以用 `--version` 或 `DSH_BUNDLE_VERSION` 覆盖。脚本使用 Windows 自带的 `tar.exe` 生成 ZIP（找不到时回退到 MSYS2 `zip`）。

输出示例：

```text
build/release/
  DSH-雨霁-v0.3.0-rc.2-win-x64.zip
  DSH-雨霁-v0.3.0-rc.2-win-x64.zip.sha256
  msys2-runtime-sources-3.6.12-50c44b7c.tar.gz
  msys2-runtime-sources-3.6.12-50c44b7c.tar.gz.sha256
  SHA256SUMS.txt
```

许可证和第三方声明已经包含在 ZIP 内：

- `LICENSES/DSH/LICENSE` 和 `LICENSES/DSH/THIRD_PARTY_NOTICES.md`
- `LICENSES/dsh-bash-ucrt64/LICENSE`
- `LICENSES/codex-plugin-dsh/LICENSE`
- `LICENSES/MSYS2-runtime/GPL-3.0-or-later.txt` 和 `SOURCE-OFFER.md`
- `THIRD_PARTY_NOTICES.md`

MSYS2 对应源码压缩包作为单独 release 附件发布，不放进运行 ZIP。

## 10. 常见问题

**补丁应用失败**

上游 `MSYS2-packages`/runtime 发生变化时，补丁上下文可能不再匹配。开发滚动构建会直接失败；需要更新补丁并重新构建，确认后再运行 `--update-lock`。发布构建不会跳过补丁校验。

**发布构建提示补丁哈希不匹配**

说明 lock 记录的补丁和当前工作树不同。确认补丁是有意修改后，先运行 `--update-lock` 更新 lock，再提交 lock。

**`dsh-portable --check` 缺少 `g++` / `dotnet` / `app-cast`**

在 MSYS2 UCRT64 环境中安装对应工具链，或设置 `DSH_MINGW_PREFIX` / `DSH_PREBUILT_ROOT`。可以使用 `dsh-portable --check` 查看具体缺项。

**发布包含 patched MSYS2 runtime 时的许可证要求**

DSH 本身是 MIT；MSYS2 runtime 及其 Cygwin 源码是 GPL-3.0-or-later。发布 patched `msys-2.0.dll` 时，需要同时提供与该二进制对应的源码；本仓库的 `--release` 会生成 `build/sources/` 归档，应随 Release 一起提供。DSH、插件和 Codex 等其他组件各自的许可证与声明也需要保留。
