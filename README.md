# 机械革命 耀世 16Ultra（Intel Core Ultra 7 255HX + RTX 5060）Hackintosh EFI

适用于 **机械革命 耀世 16Ultra（Mechrevo Yaoshi 16Ultra，同方模具 / Intel Core Ultra 7 255HX + RTX 5060 Laptop GPU）** 的 OpenCore `1.0.9` 黑苹果 EFI，测试系统为 **macOS 26 Tahoe (`26.7.3`)**。

> ⚠️ **使用前必读（Important）**
>
> 1. **必须自行生成三码（SMBIOS）**：本仓库 `EFI/OC/config.plist` 已彻底脱敏并抹除个人三码（`SystemSerialNumber`、`MLB`、`SystemUUID`、`ROM`）。引导前请使用 [GenSMBIOS](https://github.com/corpnewt/GenSMBIOS) 或 OCAuxiliaryTools 为 **`MacBookPro16,2`** 重新生成并填入 `PlatformInfo -> Generic`。
> 2. **必须安装 1401 显卡驱动（RTX 5060 独显驱动不包含在 EFI 中）**：本 EFI 屏蔽了 255HX 核显并已配好全部 OpenCore 引导参数，但 RTX 5060 的核心显卡驱动安装在系统 `/Library/Extensions` 中。**进系统后（或通过 1401 App）必须安装 [NullMoth NVIDIA Driver for macOS（1401 驱动）](https://github.com/nullmoth/nvidia-macos-driver)**（客户端项目：[nullmoth/1401](https://github.com/nullmoth/1401)，已测版本 `3.4.1`），BIOS 显卡模式需设为**独显直连**。
> 3. **声卡杂音修复（必调）**：进入系统后请打开 **「音频 MIDI 设置」（Audio MIDI Setup）**，将「内建输出」格式改为 **`2 声道 24 位整数 48.0 kHz`**（使用默认格式会有杂音；若麦克风有杂音同理可调为 `48.0 kHz`）。

## 硬件配置 / Hardware Specifications

| 组件 / Component | 详情 / Details |
|---|---|
| **型号 / Laptop** | 机械革命 耀世 16Ultra（Mechrevo Yaoshi 16Ultra） |
| **CPU** | Intel Core Ultra 7 255HX (Arrow Lake, 20C: 8P+12E) |
| **核显 / iGPU** | Intel Arrow Lake Graphics (`8086:7d67`) — 已通过 `DeviceProperties` 屏蔽 |
| **独显 / dGPU** | NVIDIA GeForce RTX 5060 Laptop GPU (`10de:2d19`, 8 GB，独显直连，需安装 **1401 驱动**) |
| **内屏 / Display** | 3200 × 2000 HiDPI @ 240 Hz (Internal eDP) |
| **声卡 / Audio** | Realtek ALC274 (`0x10EC0274`, `alcid=39` + `SimpleHDA` + `AppleALC`，需在音频 MIDI 设置中设为 **2 声道 24 位整数 48.0 kHz**) |
| **无线与蓝牙 / Wi-Fi & BT** | Intel CNVi Wi-Fi (`ForbiddenItlwm` + `BTLEAdvFixup`) & Bluetooth (`IntelBluetoothFirmware` + `BlueToolFixup`) |
| **有线网卡 / Ethernet** | Realtek RTL812x (`RTL812xLucy`) |
| **触控板 / Trackpad** | I2C HID (`UNIW0001` / `PNP0C50`) — **GPIO 中断模式（GPIO Interrupt Mode，`gpioPin=200`, `gpioIRQ=8`）** |
| **硬盘 / Storage** | 双 NVMe SSD (`NVMeFix`，已开启 TRIM) |
| **机型 / SMBIOS** | `MacBookPro16,2` |

## 正常工作项与关键修复 / What Works & Key Fixes

- **RTX 5060 显卡加速（Metal 4）— 需配合 1401 驱动**：
  - 必须额外安装 **[1401 驱动（NullMoth NVIDIA Driver for macOS）](https://github.com/nullmoth/nvidia-macos-driver)** `3.4.1` 及以上版本（[1401 安装器](https://github.com/nullmoth/1401)）。
  - 本 EFI 已预置所需的 `csr-active-config` (`<430A0000>`)、`AMFIPass.kext` 与 `boot-args`（`nvfb=1 nvaccel=1 nvfbheads=4 -nvkmsnosmooth amfi_get_out_of_my_way=0x1 amfi=0x80 ipc_control_port_options=0 nvrmacpibl=1 nvfbhidpi=1 nvrms3fix=1`），实现 Metal 4 加速、`3200×2000 @ 240Hz` HiDPI、屏幕背光及 S3 睡眠唤醒。
- **I2C 触控板（GPIO 中断模式）**：
  - 通过 `VoodooI2C` + `VoodooI2CHID` + `VoodooGPIOPGPI-R2` + `LegionI2CArrowLake` + `SSDT-GPI0.aml` 驱动，工作在原生 **GPIO 中断模式（Interrupt Mode: GPIO，`gpioPin=200`，`gpioIRQ=8`）**，非轮询模式，完整支持多指手势且低延迟、低功耗。
- **S3 睡眠与唤醒（实测连续睡眠 5.5+ 小时零异常唤醒）**：
  - 通过 `DeviceProperties` 彻底屏蔽 Arrow Lake 核显（`PciRoot(0x0)/Pci(0x2,0x0)`），修复 `IONDRVFramebuffer` / `WindowServer` 睡眠超时卡死问题。
  - 新增 `SSDT-GPRW.aml` + `GPRW to XPRW` ACPI 补丁，屏蔽 GPE 秒醒（`0x6B`、`0x6D`、`0x0D`、`0x69`）。
  - 开启 OpenCore `Disable RTC wake scheduling`（`AppleRTC`）内核补丁，彻底阻止 macOS 后台 RTC 定时闹钟在睡眠期间自动唤醒亮屏。
- **电池信息与循环计数**：
  - `ECEnabler.kext` (`1.0.6`) + `SMCBatteryManager.kext` + 自定义 `SSDT-BIX.aml`（从 `\_SB.PC00.LPCB.EC0.CYCN` 正确读取电池循环次数 `CycleCount`）。
- **CPU 变频与型号识别**：
  - `CpuTopologyRebuild.kext` + `APIC-MECHREVO-255HX-20C.aml` + `LegionCpuPower.kext`（Arrow Lake 硬件 HWP 变频与功耗管理）。
  - `RestrictEvents.kext` 配合 `revpatch=sbvmm,cpuname`，关于本机正确显示 `Intel Core Ultra 7 255HX`。
- **OpenCanopy 引导主题**：
  - `Acidanthera\mfpud`，已针对本机内屏重制 `3200×2000`（`@2x`）/ `1600×1000`（`@1x`）无裁切 `Background.icns`。

## 注意事项 / Notes

- **切勿随意升级主板 BIOS**：本 EFI 的 `EFI/OC/ACPI` 中启用了静态 `DSDT.aml`，升级 BIOS 可能导致 ACPI 地址变更而无法引导。
- 推荐的电源管理配置（`pmset`）：
  ```bash
  sudo pmset -a hibernatemode 0 standby 0 powernap 0 tcpkeepalive 0 proximitywake 0
  ```
- 如需进一步降低待机功耗并兼顾音频响应，可通过 `LegionCpuPower` 将 HWP EPP 调整为均衡档（默认 `32`，建议 `80`）：
  ```bash
  sudo sysctl -w debug.legioncpu.epp=80
  ```

## 可选工具：修复外放起播卡顿 / 吞开头（`tools/AudioKeepAlive`）

Realtek ALC274 外放功放芯片自带硬件全零静音自动关断（Zero-Detect），静音片刻后再次播放微信语音/视频开头会感觉“顿一下”。本仓库内置了轻量级原生 Swift 保活工具 [`tools/AudioKeepAlive`](tools/AudioKeepAlive/)：

- **原理**：仅在默认输出为「内建扬声器」且屏幕点亮时，输出人耳及笔记本喇叭物理完全不可闻的 `-94 dBFS` 15 Hz 次声波信号，绕过功放自动关断。
- **零副作用**：熄屏/睡眠或切换到蓝牙耳机（如 AirPods）时**自动暂停释放**，不影响自动 S3 睡眠和蓝牙续航，不修改 EFI。
- **安装与卸载**：
  ```bash
  # 一键编译并配置开机自启（需 Xcode Command Line Tools）
  ./tools/AudioKeepAlive/install.sh

  # 一键卸载
  ./tools/AudioKeepAlive/uninstall.sh
  ```
