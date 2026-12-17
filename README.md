# Mechrevo (Intel Core Ultra 7 255HX + RTX 5060 Laptop GPU) Hackintosh EFI

OpenCore `1.0.9` EFI configuration for **Mechrevo (Tongfang)** laptop running **macOS 26 Tahoe (`26.7.3`)**.

> ⚠️ **Important — Generate Your Own SMBIOS Before Booting**
>
> All personal SMBIOS identifiers (`SystemSerialNumber`, `MLB`, `SystemUUID`, `ROM`) in `EFI/OC/config.plist` have been scrubbed for privacy. Before booting, generate fresh values for `MacBookPro16,2` using [GenSMBIOS](https://github.com/corpnewt/GenSMBIOS) (or OCAuxiliaryTools) and fill them in under `PlatformInfo -> Generic`.

## Hardware Specifications

| Component | Details |
|---|---|
| **CPU** | Intel Core Ultra 7 255HX (Arrow Lake, 20C: 8P+12E) |
| **iGPU** | Intel Arrow Lake Graphics (`8086:7d67`) — Disabled via `DeviceProperties` |
| **dGPU** | NVIDIA GeForce RTX 5060 Laptop GPU (`10de:2d19`, 8 GB, MUX dGPU-direct) |
| **Display** | 3200 × 2000 HiDPI @ 240 Hz (Internal eDP) |
| **Audio** | Realtek ALC274 (`0x10EC0274`, `alcid=39` + `SimpleHDA` + `AppleALC`) |
| **Wi-Fi / BT** | Intel CNVi Wi-Fi (`ForbiddenItlwm` + `BTLEAdvFixup`) & Bluetooth (`IntelBluetoothFirmware` + `BlueToolFixup`) |
| **Ethernet** | Realtek RTL812x (`RTL812xLucy`) |
| **Trackpad** | I2C HID (`VoodooI2C` + `VoodooI2CHID` + `LegionI2CArrowLake`) |
| **Storage** | Dual NVMe SSDs (`NVMeFix`, TRIM enabled) |
| **SMBIOS** | `MacBookPro16,2` |

## What Works & Key Fixes Included

- **RTX 5060 Graphics Acceleration (Metal 4)**: Configured for [NullMoth NVIDIA Driver for macOS (1401)](https://github.com/nullmoth/nvidia-macos-driver) `3.4.1` (`nvfb=1 nvaccel=1 nvfbheads=4 nvfbhidpi=1 nvrmacpibl=1 nvrms3fix=1`). Note: the NVRM kernel extensions live in `/Library/Extensions` via the 1401 installer, not inside `EFI/OC/Kexts`.
- **S3 Sleep & Wake**:
  - Disabled Arrow Lake iGPU (`PciRoot(0x0)/Pci(0x2,0x0)`) to prevent `IONDRVFramebuffer` / `WindowServer` sleep timeouts.
  - Added `SSDT-GPRW.aml` + `GPRW to XPRW` ACPI rename to block instant GPE wakes (`0x6B`, `0x6D`, `0x0D`, `0x69`).
  - Enabled OpenCore `Disable RTC wake scheduling` (`AppleRTC`) kernel patch to prevent background RTC alarms from waking the laptop during sleep.
- **Battery & Cycle Count**:
  - `ECEnabler.kext` (1.0.6) + `SMCBatteryManager.kext` + custom `SSDT-BIX.aml` (populates `CycleCount` from `\_SB.PC00.LPCB.EC0.CYCN`).
- **CPU Power & Identification**:
  - `CpuTopologyRebuild.kext` + `APIC-MECHREVO-255HX-20C.aml` + `LegionCpuPower.kext` (Arrow Lake HWP management).
  - `RestrictEvents.kext` with `revpatch=sbvmm,cpuname` (`Intel Core Ultra 7 255HX` displays properly in About This Mac).
- **OpenCanopy Theme**:
  - `Acidanthera\mfpud` with custom `3200×2000` (`@2x`) / `1600×1000` (`@1x`) `Background.icns`.

## Notes

- **Do not blindly update BIOS** while using a static `DSDT.aml` in `EFI/OC/ACPI`.
- Recommended `pmset` power settings:
  ```bash
  sudo pmset -a hibernatemode 0 standby 0 powernap 0 tcpkeepalive 0 proximitywake 0
  ```
