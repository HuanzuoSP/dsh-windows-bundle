# DSH 雨霁

**DSH 雨霁 · Windows 整合包**  
仓库名：`dsh-windows-bundle`

> 社区非官方整合包，基于 DeepSeek Harness（DSH）构建；与 DeepSeek 官方无关联。

本仓库用于承载 DSH 在 Windows 上的整合发行内容：DSH seam 桌面运行时、多个插件，以及配套的 MSYS2 runtime 补丁、构建脚本和启动工具。

## 构建目标

| 目标 | 命令入口 | 产物 |
| --- | --- | --- |
| DSH unpacked 便携目录（默认） | `dsh-portable` | `build/dsh/win-unpacked/` |
| 插件包 | `dsh-plugins` | `build/plugins/<name>-<version>.tgz` |
| DSH seam Desktop 上游构建（可选） | `dsh-desktop` | 上游 JS/Electron 构建结果；可选用 `--package` 构建 unsigned 安装器 |
| MSYS2 patched runtime | `msys2-runtime` | 构建树 `build/msys2/`；发布模式下额外生成 `build/sources/` |
| MSYS2 完整隔离根 | `build-msys2-root.sh` | `build/msys2-root/` |
| 最终整合包目录 | `build-dsh-bundle.sh` | `build/bundle/dsh-windows-bundle/` |
| 发布 ZIP 与附件 | `package-dsh-release.sh` | `build/release/` |
| MSYS2 runtime 部署 | `deploy-msys2-runtime.sh` | 写入隔离 MSYS2 root 的 `msys-2.0.dll` / `strace.exe` |

源码和产物的边界：

```text
vendor/deepseek-harness/       # DSH seam 源码 submodule（也可用 DSH_SOURCE_ROOT 覆盖）
plugins/                       # 插件源码 submodule（dsh-bash-ucrt64、codex-plugin-dsh）
scripts/                       # 本仓库构建、部署、补丁脚本
build/                         # 所有最终构建产物，已被 git 忽略
  dsh/win-unpacked/            # DSH 可运行目录
  plugins/                     # 插件 .tgz 包
  msys2/                       # MSYS2 runtime 构建树与 manifest
  msys2-root/                  # 完整隔离 MSYS2 root
  bundle/dsh-windows-bundle/   # 最终整合包目录
  sources/                     # 发布用对应源码归档
tmp/                           # 临时文件和 xmake 缓存
```

DSH 源码默认查找 `vendor/deepseek-harness`，当前仓库可以直接 clone 或通过 `DSH_SOURCE_ROOT` 指向已有 checkout。MSYS2 源码不放进 `vendor`；构建时由脚本按版本拉取到 `build/msys2/`。

## 环境要求

- Windows x64
- MSYS2 UCRT64 Bash
- `xmake`（可通过 `XMAKE_BIN` 指定）
- Git for Windows
- Node.js `^24.22.3` 或 `>=26.13.1`
- 可用的 pnpm CLI（脚本会查找 MSYS2 全局 pnpm，也支持 `PNPM_CLI` 或 DSH 源码树内的 pnpm）
- 构建 DSH unpacked 还需要：
  - MSYS2 UCRT64/MINGW64 的 `g++` 和 `dlltool`
  - .NET SDK（用于 `cua-windows` 和 CUA animator）
  - DSH 源码树中的 `.env.windows`
  - 已安装的官方 DSH Desktop（提供 `app-cast` helper）；也可以用 `DSH_PREBUILT_ROOT` 指向其 `resources/app.asar.unpacked`
- 构建 MSYS2 runtime 还需要脚本 `--check` 检查的 PKGBUILD 依赖

不需要 MSVC 和 NSIS 即可构建 DSH unpacked 目录。

## 1. 准备 DSH seam 源码

DSH seam 源码以 Git submodule 的形式固定在 `vendor/deepseek-harness`，指向 `dsh-provider-seam` 分支的固定提交。首次克隆或更新后运行：

```bash
git submodule update --init --recursive
```

如果直接运行 `scripts/xmake-dsh.sh` 且源码尚未初始化，脚本会自动从 GitHub 初始化 `vendor/deepseek-harness` 以及缺失的插件 submodule。也可以使用已有工作树覆盖：

```bash
export DSH_SOURCE_ROOT=/path/to/deepseek-harness-seam
```

后续使用 `DSH_SOURCE_ROOT` 时，不需要修改仓库内的源码路径。

## 2. 构建 DSH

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

该任务通过 `electron-builder --dir` 生成目录，不生成 NSIS 安装器，也不编译依赖 MSVC 的安装器 UI helper。`--check` 会检查 `g++`、`dlltool`、`dotnet`、`.env.windows` 和 `app-cast` helper；缺项时需要补齐依赖，或设置 `DSH_MINGW_PREFIX` / `DSH_PREBUILT_ROOT`。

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

更新 submodule 指针后需要重新测试并提交整合包仓库的对应改动。

插件运行时的额外要求：

- `dsh-bash-ucrt64` 的 confined 会话需要 seam 构建中的 provider extension point，以及打过补丁的 MSYS2 runtime。
- `codex-plugin-dsh` 使用宿主机上的 Codex CLI；安装和启用前先确认本机 `codex app-server` 可用。
- 各插件的 `package.json` 对 DSH 版本有自己的 `engines.dsh` 约束，当前 `codex-plugin-dsh` 声明 `<0.3.0`，而本仓库使用的 seam 版本是 `0.3.0-rc.2`；发布前需要确认或更新该兼容范围。

这些 `.tgz` 是发布用插件包；把插件安装进具体 DSH profile 属于单独的安装步骤。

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
├── plugins/                # 插件 .tgz
├── data/dsh-home/          # 已安装插件的初始 DSH profile
└── launch.cmd
```

`build-dsh-bundle.sh` 默认需要先完成：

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

# MSYS2 runtime：发布构建（需要锁文件）
bash scripts/xmake-msys2-runtime.sh --check
bash scripts/xmake-msys2-runtime.sh --release

# 完整隔离 MSYS2 root 和最终整合包
bash scripts/build-msys2-root.sh
bash scripts/build-dsh-bundle.sh

# 压缩整合包并生成最终发布附件
bash scripts/package-dsh-release.sh
```

最终启动入口：

```text
build/bundle/dsh-windows-bundle/launch.cmd
```

## 7. 启动器

仓库根目录的 [launch.cmd](launch.cmd) 是整合包启动器。它不会使用官方 DSH 的默认 `~/.dsh` profile，而是把运行数据隔离在 bundle 内：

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

## 当前状态

已建立 DSH seam、插件包与 MSYS2 runtime 的 xmake 构建入口，并支持 MSYS2 runtime 的开发滚动、revision 固定、lock 更新、发布锁定、对应源码归档，以及完整隔离 MSYS2 root、初始 DSH profile 和最终整合包目录的组装；整合包内容正在逐步整理中。
