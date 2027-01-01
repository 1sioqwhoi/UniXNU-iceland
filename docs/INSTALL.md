# 安装、构建与试启动

<p align="center">
  <a href="#简体中文"><b>简体中文</b></a> &nbsp;|&nbsp; <a href="#english"><b>English</b></a>
</p>

---

## 简体中文

本文把 README 中的安装步骤收成独立说明，面向一加平板 3 Pro（`OPD2513` / `OP6547L1`）。本仓库是**纯源码**设备仓库，**没有**平板端 `installer.img`，也**不提供** Apple ID / iCloud / DRM 相关补丁。

> 解锁 Bootloader、改分区和试启动都有丢失数据或无法开机的风险。先备份原厂 `boot_a`、`boot_b`、`init_boot`。活跃原厂 Android 槽位是 `_b`；未经明确许可与备份校验，禁止切换到 `a` 槽或覆盖原厂分区。

### 准备

- 设备：一加平板 3 Pro（`OPD2513`），已解锁 Bootloader。
- 主机：Linux 或 Windows + WSL2，安装 `adb`、`fastboot`、Python 3、Git 与 UniXNU 交叉编译工具链。
- 系统镜像：自行准备 **macOS 27.3（`26C5035r`）IPSW**。本仓库不分发 Apple 文件。
- 同级仓库：`UniXNU`、`UniXNU-iceland`、`UniXNU-sm8850-common`、`UniXNU-sheng`、`NativeMetal`（`iceland/a840-main`）、`uefi-iceland`（`iceland`）。
- 若仓库中已有 `scripts/iceland-preflight.py`，先运行只读预检：

```sh
python3 scripts/iceland-preflight.py --self-test
python3 scripts/iceland-preflight.py --dry-run
```

### 提取本机固件

按 [proprietary-files.txt](../proprietary-files.txt) 从**你自己的**平板提取固件，放到本地目录，切勿提交 Git。

- GPU：`ICELAND_GPU_FW_DIR`（默认 `<workspace>/inputs/gpu-fw`）
- 触控：`<workspace>/inputs/touch-fw/FW_NT36536_HUAXING.img`

### 分区与系统卷

1. 在 UFS 上准备名为 `unixnu` 的分区。本基线 LBA 为 `45801216..124444415`（4096 B 扇区，约 300 GiB）。驱动按 GPT **分区名**查找，不要写死 `sda` 编号。
2. 用 UniXNU 工具链写入 `macos-27.3-26C5035r`，生成只读系统卷与持久 APFS `Data` 卷。

### 构建

```sh
cd ../UniXNU
./unixnu defconfig iceland_macos_defconfig -D ../UniXNU-iceland
./unixnu fetch
./unixnu status --json
./unixnu tree
python3 scripts/porting-record.py check --device ../UniXNU-iceland
./unixnu build kernel --out <out-dir>
```

### 试启动

始终先非破坏性试启动，不要直接覆盖日常启动分区：

```sh
adb reboot bootloader
fastboot boot <out-dir>/boot.img
```

确认能进入桌面后，再考虑固化。从 macOS 切回 Android 使用 `PadSwitchAndroid`（Slot B）。

### 不要做的事

- 不要对 `boot_a` / `boot_b` / `init_boot` 执行 `fastboot erase` 或盲目 `flash`。
- 不要 `fastboot --set-active=a`。
- 不要把一加平板 2 Pro（SM8750）的 `installer.img`、驱动或分区表用到本机。
- 解锁或安装后不要接收 Android / ColorOS 系统更新，以免引导程序关闭 fastboot、失去恢复入口。
- 不要向本仓库提交固件、IPSW、kernelcache 或编译产物。

配套工具构建见 README 的 `tools/` 一节。AI 助手请先读 [AGENT-INSTALL.md](AGENT-INSTALL.md)。常见问题见 [FAQ.md](FAQ.md)。

---

## English

This page collects the README install steps for OnePlus Pad 3 Pro (`OPD2513` / `OP6547L1`). The repository is **source-only**. There is no on-tablet `installer.img`, and there are no Apple ID / iCloud / DRM patches.

> Unlocking the bootloader, changing partitions, and trial-booting can lose data or leave the tablet unbootable. Back up stock `boot_a`, `boot_b`, and `init_boot` first. Stock Android is active on slot `_b`. Do not switch to slot `a` or overwrite stock partitions without explicit approval and verified backups.

### Prerequisites

- Device: OnePlus Pad 3 Pro (`OPD2513`) with an unlocked bootloader.
- Host: Linux or Windows + WSL2 with `adb`, `fastboot`, Python 3, Git, and the UniXNU cross toolchain.
- OS image: a **macOS 27.3 (`26C5035r`) IPSW** that you obtain yourself. This repo does not distribute Apple files.
- Sibling checkouts: `UniXNU`, `UniXNU-iceland`, `UniXNU-sm8850-common`, `UniXNU-sheng`, `NativeMetal` (`iceland/a840-main`), `uefi-iceland` (`iceland`).
- If `scripts/iceland-preflight.py` is present, run the read-only preflight first:

```sh
python3 scripts/iceland-preflight.py --self-test
python3 scripts/iceland-preflight.py --dry-run
```

### Extract device firmware

Follow [proprietary-files.txt](../proprietary-files.txt) on **your** tablet. Keep blobs out of Git.

- GPU: `ICELAND_GPU_FW_DIR` (default `<workspace>/inputs/gpu-fw`)
- Touch: `<workspace>/inputs/touch-fw/FW_NT36536_HUAXING.img`

### Partition and volumes

1. Create a GPT partition named `unixnu`. This baseline uses LBA `45801216..124444415` (4096 B sectors, about 300 GiB). Drivers look up the **GPT name**; do not hard-code an `sda` index.
2. Write `macos-27.3-26C5035r` with the UniXNU tools, producing read-only system volumes and a persistent APFS `Data` volume.

### Build

```sh
cd ../UniXNU
./unixnu defconfig iceland_macos_defconfig -D ../UniXNU-iceland
./unixnu fetch
./unixnu status --json
./unixnu tree
python3 scripts/porting-record.py check --device ../UniXNU-iceland
./unixnu build kernel --out <out-dir>
```

### Trial boot

Always trial-boot first. Do not overwrite the daily boot partition until the image is known good:

```sh
adb reboot bootloader
fastboot boot <out-dir>/boot.img
```

After a desktop boot, `PadSwitchAndroid` returns to Android Slot B.

### Do not

- `fastboot erase` or blindly `flash` `boot_a` / `boot_b` / `init_boot`.
- `fastboot --set-active=a`.
- Use OnePlus Pad 2 Pro (SM8750) `installer.img`, drivers, or partition maps on this tablet.
- Take Android / ColorOS updates after unlocking or installing; a newer bootloader can close fastboot and remove the recovery path.
- Commit firmware, IPSWs, kernelcaches, or build products.

Companion app builds are in the README `tools/` section. AI assistants should read [AGENT-INSTALL.md](AGENT-INSTALL.md) first. See [FAQ.md](FAQ.md) for common questions.
