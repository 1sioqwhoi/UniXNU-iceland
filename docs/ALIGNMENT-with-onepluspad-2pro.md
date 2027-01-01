# 与 onepluspad-2pro-macos 的对齐差距分析

<p align="center">
  <a href="#简体中文"><b>简体中文</b></a> &nbsp;|&nbsp; <a href="#english"><b>English</b></a>
</p>

---

## 简体中文

本文对照同厂商、更成熟的社区项目 [yzddmr6/onepluspad-2pro-macos](https://github.com/yzddmr6/onepluspad-2pro-macos)（一加平板 2 Pro / OPPO Pad 4 Pro / OnePlus Pad 3，骁龙 8 至尊版 / **SM8750**），梳理本仓库 **UniXNU-iceland**（一加平板 3 Pro / `OPD2513`，第五代骁龙 8 至尊版 / **SM8850P**）目前缺少的能力，并区分哪些可以在没有平板的情况下推进、哪些必须实机验证。

对照仓库的原创代码采用 BSD-2-Clause-Patent。后续若借鉴其主机侧流程或文档结构，须保留来源说明与 SPDX 标识，并遵守各文件自身许可。本仓库继续执行**严格零二进制**规范，且**不提供** Apple ID、iCloud、Apple Music 等苹果在线账号或 DRM 相关补丁。

### 两个项目的定位差异

| 项目 | 硬件 | 交付形态 | 安装体验 |
| --- | --- | --- | --- |
| `onepluspad-2pro-macos` | SM8750，多机型自动识别 | 源码 + 不含 Apple 文件的预构建包 / `installer.img` | 电脑只执行一次 `fastboot boot installer.img`，其余在平板触控界面完成；支持升级、OTA、三系统切换 |
| `UniXNU-iceland` | SM8850P，仅 `OPD2513` / `OP6547L1` | **纯源码**设备仓库，依赖同级 `UniXNU`、`UniXNU-sm8850-common`、`UniXNU-sheng`、`NativeMetal`、`uefi-iceland` | 开发者自行准备 IPSW、提取本机固件、划分 `unixnu` 分区，再用 `./unixnu` 构建；README 有简要步骤，缺少独立安装/FAQ/AI 引导文档 |

二者不能互换镜像、设备树、寄存器或分区布局。2 Pro 的 `boot_a` 策略、SM8750 驱动和 TurnipMetal **不得**直接套用到 iceland。

### 2 Pro 已具备、iceland 仍缺的能力

| 能力 | 2 Pro | iceland 现状 | 推进方式 |
| --- | --- | --- | --- |
| 平板端安装器 `installer.img`、机型自动识别 | 有，多机型共用一个安装器 | 无；安装依赖开发者主机与 `fastboot boot` | 实机 + 启动链，且预构建镜像违反本仓库零二进制规范；只能先做源码安装器，实机验证前不得宣称可用 |
| 主机侧安装 / 升级 / 备份脚本，预览后再执行 | `tools/install`、`--dry-run`、破坏性操作需显式确认 | README 要求先备份 `boot_*`，但没有带 `--dry-run` / `--self-test` 的主机脚本 | **可离线完成**：先做只读检查、机型拒绝、禁止 `erase boot_a`、禁止切到 slot A |
| 机型与分区安全检查 | 安装器核对型号、槽位、解锁状态；明确禁止 `fastboot erase boot_a` | `AGENTS.md` 写明活跃槽为 `_b`、禁止擅自切到 `a` 槽，但没有可运行的守卫脚本 | **可离线完成** |
| 防回滚 / 系统更新警告 | 文档明确：装好后不要接收 Android 系统更新，不要升 ColorOS 17 | README 未形成同等警告 | **可离线完成**（文档 + 主机检查提示） |
| 在平板上升级、OTA、失败回退 | 有桌面更新与启动失败回退 | 无；内核更新仍要求先 `fastboot boot` 验证 | 实机 |
| `boot-switch` 在 Android / Ubuntu / macOS 间切换 | 有统一启动菜单与系统内切换 | 仅有 `PadSwitchAndroid` 源码，从 macOS 切回 Android Slot B；Android 侧依赖 KernelSU 模块说明 | 实机；Ubuntu 布局尚未成为本仓库目标 |
| 菜单栏状态应用 | [ErhaiStatus](https://github.com/yzddmr6/ErhaiStatus) | `PadMonitor` / `PadFpsHud` 源码 | 应用源码可写，体验需实机 |
| AI 引导安装契约 | `docs/AGENT-INSTALL.md` | 无 | **可离线完成** |
| 独立安装文档与 FAQ | `docs/INSTALL.md`、`docs/FAQ.md`、`docs/BUILD.md` | 步骤写在 README 中，中英文篇幅不完全对称 | **可离线完成** |
| 完整更新记录 | `CHANGELOG.md` + `CHANGELOG.en.md` | 仅有较短的 `CHANGELOG.zh-CN.md` | **可离线完成** |
| 贡献指南、安全说明、Issue/PR 模板 | 有 | 无 | **可离线完成** |
| 主机测试与 PR 检查 | `tests/` + `tools/pr-check` + CI | 有 `porting-record` 可复用工作流，以及 pogo 主机测试；缺少把 series 数量、零二进制、主机脚本自检串起来的检查 | **可离线完成** |
| GPU 用户态 | TurnipMetal（Metal 4 等） | 纯 `NativeMetal` / `AGXAccelerator` | 驱动与实机；不要把 TurnipMetal 二进制引入本仓库 |
| 触控笔、自动旋转、相机、AirDrop 等 | 多项已支持或部分支持 | 触控/键盘/DP/相机框架程度不同；相机与视频在 `porting.toml` 仍为 `implemented` | 实机 |
| Apple 账户与在线服务 | 2 Pro 文档写明可登录 Apple 账户 | **本仓库明确不提供**相关补丁或绕过 | 保持排除，不对齐此项 |

### 本仓库内部、对照后更明显的缺口

这些不是 2 Pro 独有功能，但会阻碍后续对齐，且都能在无平板环境下核对：

1. `porting.toml` 的 packaging 记录仍写 **9** 个 XNU 补丁，而 `patches/xnu-12377/series` 与 README 均为 **18** 个。
2. `package/touch/build_touch.py` 在未设置 `ICELAND_MACOS_SDK` 时回退到 `~/droidvm-build/macos/toolchains/sdks/MacOSX26.1.sdk`，与近期清理硬编码路径的方向不一致。
3. README / `board.toml` 写 `unixnu` 分区为 `sda20`，`porting.toml` 与 `IcelandSourceStorage.cpp` 注释仍写 `sda16`；证据日志只确认 GPT 名 `unixnu` 与 LBA `45801216..124444415`。分区号应以动态 GPT 名为准，文档需统一说明。
4. 英文 README 缺少中文侧已有的子系统状态表、目录表和 `v2026.12.30` 更新摘要。
5. 本 fork 目前未登记 GitHub Actions 工作流（上游仓库有 `porting-record`）；在启用 Actions 之前，主机检查只能在本地运行。

### 哪些必须实机，哪些可以先做

**必须实机（或至少要有 OPD2513）才能确认正确性：**

- 任何内核驱动、设备树、XNU 补丁、启动链、UEFI、分区写入
- 平板端安装器、OTA、启动菜单、`boot-switch`
- GPU / 显示 / 触控 / 电源 / 无线的行为与性能
- 预构建 `installer.img`（且与本仓库零二进制规范冲突，除非改为纯源码现场构建）

**无平板即可验证：**

- 文档：差距分析、安装指南、FAQ、AI 助手契约、更新记录
- 主机脚本：`--self-test`、`--dry-run`、机型白名单、拒绝错误型号、拒绝 `erase boot_a`、拒绝切换到 slot A
- 移植记录与补丁 series 一致性检查
- 构建脚本路径可移植性
- 零二进制扫描（确认 Git 中无 `.img` / `.bin` / Mach-O 等）
- 现有 pogo 主机测试、PadAudio 路径自检

### 建议路线图（按优先级）

1. **文档基线**：本文；随后补 `docs/INSTALL.md`、`docs/FAQ.md`、`docs/AGENT-INSTALL.md`（中英），并在 README 加链接。
2. **主机安全工具**：只读 preflight，默认 dry-run；错误机型、未解锁、fastbootd、切到 slot A、`erase`/`flash boot_*` 一律拒绝；自检不连接平板。
3. **记录与构建一致性**：修正 `porting.toml` 的 18 补丁计数；去掉 `build_touch.py` 的家目录 SDK 回退；增加 series / 零二进制主机检查。
4. **CI**：在 fork 启用 Actions 后，用本地可跑的 host-check 工作流覆盖上述脚本；继续保留上游 `porting-record` 工作流。
5. **配套体验（源码，实机前标未测试）**：状态栏应用、更完整的系统切换说明。标题需标明 `[UNTESTED ON DEVICE]`。
6. **安装器 / OTA / 多系统菜单**：仅在主机安全工具与文档稳定、且有实机窗口后单独立项；禁止引入 2 Pro 的预构建镜像或 SM8750 专用逻辑。
7. **明确不做**：Apple ID / iCloud / DRM / 在线服务绕过；把 2 Pro 的地址、分区或驱动复制到 SM8850P。

### 参考与许可

- 对照项目：https://github.com/yzddmr6/onepluspad-2pro-macos （原创代码 BSD-2-Clause-Patent；其余文件以各自 SPDX 为准）
- 本仓库：BSD-2-Clause-Patent，见 [`LICENSE`](../LICENSE)
- 硬件真值仍以本机实采为准，见 [`AGENTS.md`](../AGENTS.md)

---

## English

This note compares the more mature sibling project [yzddmr6/onepluspad-2pro-macos](https://github.com/yzddmr6/onepluspad-2pro-macos) (OnePlus Pad 2 Pro / OPPO Pad 4 Pro / OnePlus Pad 3, Snapdragon 8 Elite / **SM8750**) with this repository, **UniXNU-iceland** (OnePlus Pad 3 Pro / `OPD2513`, Snapdragon 8 Elite Gen 5 / **SM8850P**). It lists capabilities iceland still lacks, and separates work that can be verified without the tablet from work that needs real hardware.

Original code in the comparison project is BSD-2-Clause-Patent. Later host-side tooling or documentation structure may follow that project only with attribution, SPDX headers, and each file’s own license. This repository remains **source-only** and still **does not provide** Apple ID, iCloud, Apple Music, or other Apple online-service / DRM patches.

### Different jobs

| Project | Hardware | What it ships | Install experience |
| --- | --- | --- | --- |
| `onepluspad-2pro-macos` | SM8750, automatic model detection | Source plus prebuilt packages / `installer.img` that contain no Apple files | The PC runs `fastboot boot installer.img` once; layout, account, and download happen on the tablet. Upgrade, OTA, and triple-boot switching exist |
| `UniXNU-iceland` | SM8850P, `OPD2513` / `OP6547L1` only | **Source-only** device tree that depends on sibling `UniXNU`, `UniXNU-sm8850-common`, `UniXNU-sheng`, `NativeMetal`, and `uefi-iceland` | The developer supplies the IPSW, extracts device firmware, creates the `unixnu` partition, and builds with `./unixnu`. The README has a short guide; there is no separate INSTALL / FAQ / AI-agent contract |

Images, device trees, registers, and partition maps are **not** interchangeable. Do not copy the 2 Pro `boot_a` policy, SM8750 drivers, or TurnipMetal into iceland.

### What 2 Pro has that iceland still lacks

| Capability | 2 Pro | Iceland today | How to proceed |
| --- | --- | --- | --- |
| On-tablet `installer.img` and model detection | Yes, one installer for several models | No; install is a developer-host `fastboot boot` flow | Needs the boot chain and a device. A prebuilt image would also break this repo’s zero-binary rule |
| Host install / upgrade / backup scripts with preview-then-execute | `tools/install`, dry-run, explicit flags for destructive steps | README asks for `boot_*` backups, but there is no host script with `--dry-run` / `--self-test` | **Off-device first**: read-only checks, model refusal, refuse `erase boot_a`, refuse switching to slot A |
| Model and partition safety checks | Installer checks model, slot, unlock state; documents never `fastboot erase boot_a` | `AGENTS.md` records active slot `_b` and forbids switching to slot `a`, but no runnable guard exists | **Off-device** |
| Anti-rollback / OS-update warnings | Docs say not to take Android updates after install, and not to move to ColorOS 17 | README has no equivalent warning block | **Off-device** (docs + host-check warnings) |
| On-tablet upgrade, OTA, failed-boot fallback | Desktop update and previous-boot fallback | None; kernel updates still require a `fastboot boot` trial | Device |
| `boot-switch` among Android / Ubuntu / macOS | Unified boot menu and in-OS switch | `PadSwitchAndroid` source returns from macOS to Android Slot B; Android-side switching is a KernelSU note | Device; Ubuntu is not an iceland target yet |
| Menu-bar status app | [ErhaiStatus](https://github.com/yzddmr6/ErhaiStatus) | `PadMonitor` / `PadFpsHud` source | Source can be written; UX needs a device |
| AI-guided install contract | `docs/AGENT-INSTALL.md` | Missing | **Off-device** |
| Standalone install docs and FAQ | `docs/INSTALL.md`, `docs/FAQ.md`, `docs/BUILD.md` | Steps live in the README; Chinese and English sections are not fully symmetric | **Off-device** |
| Full changelog | `CHANGELOG.md` + `CHANGELOG.en.md` | Short `CHANGELOG.zh-CN.md` only | **Off-device** |
| Contributing, security, issue/PR templates | Present | Missing | **Off-device** |
| Host tests and PR checks | `tests/` + `tools/pr-check` + CI | Reusable `porting-record` workflow and pogo host tests; no single check for series count, zero binaries, and host-script self-tests | **Off-device** |
| GPU userspace | TurnipMetal | Pure `NativeMetal` / `AGXAccelerator` | Drivers and device; do not add TurnipMetal binaries here |
| Stylus, auto-rotate, camera, AirDrop, etc. | Several items supported or partial | Touch / keyboard / DP / camera framework at different stages; camera and video remain `implemented` in `porting.toml` | Device |
| Apple account and online services | 2 Pro documents Apple-account login | **This repository explicitly excludes** those patches | Keep excluded; do not align this item |

### Internal iceland gaps that the comparison makes obvious

These are checkable without a tablet:

1. `porting.toml` packaging text still says **9** XNU patches; `patches/xnu-12377/series` and the README say **18**.
2. `package/touch/build_touch.py` falls back to `~/droidvm-build/macos/toolchains/sdks/MacOSX26.1.sdk` when `ICELAND_MACOS_SDK` is unset.
3. README / `board.toml` name the `unixnu` partition `sda20`; `porting.toml` and a comment in `IcelandSourceStorage.cpp` still say `sda16`. The boot log confirms GPT name `unixnu` and LBA `45801216..124444415`. Lookup is by GPT name; docs should say that consistently.
4. The English README lacks the Chinese subsystem table, directory table, and `v2026.12.30` summary.
5. This fork currently lists no GitHub Actions workflows (upstream has `porting-record`). Until Actions is enabled, host checks run locally only.

### Device-blocked vs off-device

**Needs an OPD2513 (or equivalent hardware) before claiming correctness:**

- Kernel drivers, device tree, XNU patches, boot chain, UEFI, partition writes
- On-tablet installer, OTA, boot menu, `boot-switch`
- GPU / display / touch / power / radio behaviour
- A prebuilt `installer.img` (also conflicts with the zero-binary rule unless it is built from source on the host)

**Verifiable without the tablet:**

- Docs: this analysis, install guide, FAQ, AI-agent contract, changelog
- Host scripts: `--self-test`, `--dry-run`, model allow-list, refuse the wrong model, refuse `erase boot_a`, refuse switching to slot A
- Porting-record vs patch-series consistency
- Build-script path portability
- Zero-binary scan of Git
- Existing pogo host tests and the PadAudio path self-test

### Prioritized roadmap

1. **Documentation baseline**: this file; then `docs/INSTALL.md`, `docs/FAQ.md`, and `docs/AGENT-INSTALL.md` (bilingual), linked from the README.
2. **Host safety tool**: read-only preflight, dry-run by default; refuse the wrong model, locked bootloader, fastbootd, switching to slot A, and `erase`/`flash boot_*`. Self-test must not need a tablet.
3. **Record and build consistency**: fix the 18-patch count in `porting.toml`; drop the home-directory SDK fallback in `build_touch.py`; add series / zero-binary host checks.
4. **CI**: after Actions is enabled on the fork, a host-check workflow should run those scripts; keep the upstream `porting-record` workflow.
5. **Companion UX (source only, mark untested)**: status app and clearer OS-switch notes. Titles must start with `[UNTESTED ON DEVICE]`.
6. **Installer / OTA / multi-boot menu**: separate work after host safety tools and docs exist, and only with a device window. Do not import 2 Pro prebuilts or SM8750-specific logic.
7. **Out of scope**: Apple ID / iCloud / DRM / online-service bypasses; copying 2 Pro addresses, partitions, or drivers onto SM8850P.

### References and license

- Comparison project: https://github.com/yzddmr6/onepluspad-2pro-macos (original code BSD-2-Clause-Patent; other files keep their own SPDX)
- This repository: BSD-2-Clause-Patent, see [`LICENSE`](../LICENSE)
- Hardware ground truth remains the live device capture described in [`AGENTS.md`](../AGENTS.md)
