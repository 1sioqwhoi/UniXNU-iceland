# AI 助手安装与试启动契约

<p align="center">
  <a href="#简体中文"><b>简体中文</b></a> &nbsp;|&nbsp; <a href="#english"><b>English</b></a>
</p>

---

## 简体中文

本页写给协助用户在一加平板 3 Pro（`OPD2513`）上构建、试启动或恢复 UniXNU 的 AI 助手。先读完本文，再执行任何会碰到平板的命令。文档结构参考了同厂商项目的“先确认、再预览、后执行”做法，但命令、槽位和机型规则以 **iceland** 为准。

把下面这行发给助手即可开始：

```text
请先完整阅读本仓库 docs/AGENT-INSTALL.md，逐项向我确认机型是否为 OPD2513、要构建还是只试启动、是否已备份 boot_a/boot_b/init_boot，确认后再协助。不要刷写启动分区，不要切换到 slot a，不要添加 Apple ID / iCloud 相关改动。
```

### 做法

- 先问清楚，再运行命令。未得到明确同意，不做破坏性操作。
- 每条 `fastboot` / `adb` 命令写上序列号；不要依赖会丢失的 shell 变量。
- 默认只做只读检查和 `fastboot boot` 试启动。
- 只用本文和 [INSTALL.md](INSTALL.md) 里的命令。不要用 `sgdisk`、`fastboot erase`、`fastboot flash` 自行改分区或写启动分区。
- 不要运行 `fastboot erase boot_a`、`fastboot erase boot_b`、`fastboot --set-active=a`。
- 不要使用一加平板 2 Pro 的 `installer.img` 或 SM8750 文档里的槽位规则。
- 不要添加 Apple ID、iCloud、Apple Music 或 DRM 绕过。
- 不要把 IPSW、固件、构建产物提交到 Git。

### 第 0 步：逐项确认

1. 机型是否为 `OPD2513` / `OP6547L1`？若用户拿出 2 Pro / Pad 3 全球版，立即停止。
2. 要做什么：只检查主机、构建内核、`fastboot boot` 试启动，还是恢复原厂备份？
3. 是否已备份 `boot_a`、`boot_b`、`init_boot`？
4. 当前是否已解锁？活跃槽是否为 `_b`？
5. 是否接受试启动失败可能需要用备份恢复？

### 第 1 步：主机预检

若仓库中已有预检脚本：

```sh
python3 scripts/iceland-preflight.py --self-test
python3 scripts/iceland-preflight.py --dry-run
```

有平板且用户同意只读检查时，再核对：

```sh
fastboot devices
fastboot -s SERIAL getvar product
fastboot -s SERIAL getvar current-slot
fastboot -s SERIAL getvar unlocked
fastboot -s SERIAL getvar is-userspace
```

| 看到 | 判断 |
| --- | --- |
| 产品不是 OPD2513 / OP6547L1 | 停止 |
| `unlocked: no` | 停止，请用户自行解锁 |
| `is-userspace: yes` | 先回到 bootloader fastboot |
| `current-slot` 不是 `b` | 停止，不要自行切槽 |

### 第 2 步：构建

按 [INSTALL.md](INSTALL.md) 的构建命令执行。缺同级仓库、IPSW 或本机固件时停止并说明缺什么，不要编造路径。

### 第 3 步：试启动

用户确认后：

```sh
fastboot -s SERIAL boot <out-dir>/boot.img
```

这是内存试启动。不要改成 `fastboot flash boot_*`。

### 第 4 步：恢复

只使用用户事先做好的原厂备份。没有备份就停止。恢复步骤必须再次得到用户确认。

---

## English

This page is for an AI assistant helping a user build, trial-boot, or recover UniXNU on OnePlus Pad 3 Pro (`OPD2513`). Read it fully before any command that can touch the tablet. The “confirm, preview, then execute” shape is inspired by the sibling vendor project; the commands, slot rules, and model checks are **iceland-specific**.

Send this line to start:

```text
Please read docs/AGENT-INSTALL.md in full, confirm with me that the model is OPD2513, whether we are building or only trial-booting, and whether boot_a/boot_b/init_boot are backed up. Do not flash boot partitions, do not switch to slot a, and do not add Apple ID / iCloud changes.
```

### Rules

- Ask first. Do nothing destructive without explicit consent.
- Put the device serial on every `fastboot` / `adb` command.
- Default to read-only checks and `fastboot boot` trial boots.
- Use only commands from this page and [INSTALL.md](INSTALL.md). Do not invent `sgdisk`, `fastboot erase`, or `fastboot flash` partition writes.
- Never run `fastboot erase boot_a`, `fastboot erase boot_b`, or `fastboot --set-active=a`.
- Never use the OnePlus Pad 2 Pro `installer.img` or SM8750 slot rules.
- Never add Apple ID, iCloud, Apple Music, or DRM bypasses.
- Never commit IPSWs, firmware, or build products.

### Step 0: confirm

1. Is the model `OPD2513` / `OP6547L1`? Stop if the user has a 2 Pro / global Pad 3.
2. What is the job: host check, kernel build, `fastboot boot` trial, or restore of stock backups?
3. Are `boot_a`, `boot_b`, and `init_boot` backed up?
4. Is the bootloader unlocked, and is the active slot `_b`?
5. Does the user accept that a failed trial boot may need those backups?

### Step 1: host preflight

If the preflight helper is present:

```sh
python3 scripts/iceland-preflight.py --self-test
python3 scripts/iceland-preflight.py --dry-run
```

If a tablet is attached and the user agrees to read-only checks:

```sh
fastboot devices
fastboot -s SERIAL getvar product
fastboot -s SERIAL getvar current-slot
fastboot -s SERIAL getvar unlocked
fastboot -s SERIAL getvar is-userspace
```

| Observation | Action |
| --- | --- |
| Product is not OPD2513 / OP6547L1 | Stop |
| `unlocked: no` | Stop; the user must unlock |
| `is-userspace: yes` | Return to bootloader fastboot first |
| `current-slot` is not `b` | Stop; do not switch slots |

### Step 2: build

Follow the build commands in [INSTALL.md](INSTALL.md). If sibling repos, the IPSW, or device firmware are missing, stop and say what is missing. Do not invent paths.

### Step 3: trial boot

After the user confirms:

```sh
fastboot -s SERIAL boot <out-dir>/boot.img
```

This is a RAM trial boot. Do not turn it into `fastboot flash boot_*`.

### Step 4: recover

Use only backups the user already made. If there is no backup, stop. Recovery needs a second explicit confirmation.
