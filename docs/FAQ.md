# 常见问题

<p align="center">
  <a href="#简体中文"><b>简体中文</b></a> &nbsp;|&nbsp; <a href="#english"><b>English</b></a>
</p>

---

## 简体中文

### 支持哪些机型？

仅一加平板 3 Pro（`OPD2513` / `OP6547L1`，SM8850P，本基线 16 GB）。一加平板 2 Pro / OPPO Pad 4 Pro / OnePlus Pad 3（SM8750）不受支持。

### 会清空数据吗？

解锁 Bootloader 通常会清空用户数据。划分 `unixnu` 分区、写入系统卷也会破坏所选区域上的现有数据。先备份。本仓库目前没有 2 Pro 那种平板端安装器，也不会自动备份你的文件。

### 为什么没有 installer.img？

本仓库执行严格零二进制规范：Git 中只保留源码、设备树、补丁、脚本与纯文本日志。安装环境若要做成镜像，必须在本地从源码构建，且需实机验证后才能当作日常安装路径。

### 能用 Apple ID、iCloud 或 App Store 吗？

本仓库**暂不提供**也不包含相关补丁、绕过脚本或配置。请勿要求助手添加此类改动。

### 为什么强调 slot `_b`？

本基线原厂 Android 活跃槽为 `_b`，`slot-a` 标记为 `unbootable: yes`。切到 `a` 槽或覆盖原厂启动分区可能导致无法回到 Android。

### 分区是 sda16 还是 sda20？

以 GPT 分区名 `unixnu` 和 LBA `45801216..124444415` 为准。Linux 下的 `sdaN` 编号会随分区表变化。驱动通过 `iceland-dynamic-unixnu-gpt.patch` 按名称查找。

### 装坏了怎么救？

1. 同时按住电源键与音量键，尝试进入 bootloader fastboot。
2. 若仍能 `fastboot boot`，用已知良好的镜像试启动，或刷回事先备份的原厂 `boot_b` / `init_boot`（需你自己确认备份完整）。
3. 不要 `fastboot erase boot_a` 或 `boot_b`。
4. 若 fastboot 消失，停止自行刷写，保留现场并寻求有备份的恢复路径。

### 可以接收 Android 系统更新吗？

解锁或安装本项目后，不要接收 ColorOS / Android 更新。更新可能改写启动分区或关闭 fastboot。

### 主机没有平板时能检查什么？

```sh
python3 scripts/iceland-preflight.py --self-test   # 若该脚本已合入
python3 package/pogo/tests/test-power.py
python3 package/pogo/tests/test-wake.py
```

---

## English

### Which models are supported?

Only OnePlus Pad 3 Pro (`OPD2513` / `OP6547L1`, SM8850P, 16 GB on this baseline). OnePlus Pad 2 Pro / OPPO Pad 4 Pro / OnePlus Pad 3 (SM8750) are not supported.

### Will this wipe data?

Unlocking the bootloader usually wipes user data. Creating the `unixnu` partition and writing system volumes also destroys existing data in that range. Back up first. This repo does not yet have a 2 Pro-style on-tablet installer, and it does not back up your files automatically.

### Why is there no installer.img?

This repository is strictly source-only: Git holds source, device trees, patches, scripts, and plain-text logs. Any install image must be built locally from source and proven on hardware before it can be a daily install path.

### Can I use Apple ID, iCloud, or the App Store?

This repository does **not** provide or include related patches, bypass scripts, or configs. Do not ask an assistant to add them.

### Why does slot `_b` matter?

On this baseline, stock Android is active on `_b`, and `slot-a` is marked `unbootable: yes`. Switching to slot `a` or overwriting stock boot partitions can prevent a return to Android.

### Is the partition sda16 or sda20?

Use GPT name `unixnu` and LBA `45801216..124444415`. Linux `sdaN` numbers change when the partition table changes. Drivers find the partition by name via `iceland-dynamic-unixnu-gpt.patch`.

### How do I recover a bad install?

1. Hold power and volume to reach bootloader fastboot.
2. If `fastboot boot` still works, trial-boot a known-good image, or restore your own verified stock `boot_b` / `init_boot` backups.
3. Do not `fastboot erase boot_a` or `boot_b`.
4. If fastboot is gone, stop flashing and recover only from verified backups.

### Can I take Android system updates?

After unlocking or installing this project, do not take ColorOS / Android updates. An update can rewrite boot partitions or close fastboot.

### What can I check without a tablet?

```sh
python3 scripts/iceland-preflight.py --self-test   # if that script is present
python3 package/pogo/tests/test-power.py
python3 package/pogo/tests/test-wake.py
```
