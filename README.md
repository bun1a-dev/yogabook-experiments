# Yoga Book experiments

Debian 13 and Windows 11 on the **Android** version of the Lenovo Yoga Book (**YB1-X90L / YB1-X90F**, 2016, Atom x5-Z8550), installed without a USB hub, keyboard or OTG adapter.

Tested on one YB1-X90L with BIOS `CHTTYETI.X64.0514.R1B.1701240934` and an unlocked bootloader. Expect rough edges and keep backups.

## Status

| | Debian 13 (stock kernel) | Windows 11 26H2 (tiny11) |
|---|---|---|
| Boots, installed on internal storage | yes | **yes** |
| Touchscreen | yes | yes, inbox driver |
| Graphics | yes | yes, Intel driver |
| Wi-Fi | yes | yes |
| Bluetooth | detected, not tested | yes, finds devices |
| Battery level, charging | yes | yes |
| Automatic rotation | yes | yes |
| Speakers | yes | yes |
| Backlight control | yes, also automatic | yes, with a small program |
| Suspend and resume | yes | yes, only tried briefly |
| Microphone | detected, not tested | yes, only tried briefly |
| Pen | detected, not tested | not tested |
| microSD slot | no, the BIOS disables it (ACPI status 0) | not tested |
| LTE, cameras | no | not tested |
| Halo keyboard | not tested (mine is cracked) | not tested (mine is cracked) |

## Debian: drivers

Debian's kernel already knows the YB1-X90, but it is built without several drivers the tablet needs. On an installed Debian 13:

```
git clone https://github.com/bun1a-dev/yogabook-experiments
sudo yogabook-experiments/debian/install.sh
```

Then reboot. Both packages are built with DKMS, so they survive kernel updates.

* `yogabook-x90`: `hideep` (touchscreen), `bq27xxx_battery_i2c` (battery level), `bq25890_charger` (charger), `lp855x_bl` (backlight). Unmodified sources from Linux 6.12.
* `yogabook-x90-audio`: RT5677 codec and `cht-yogabook` machine driver, plus `yb1_x90_audio`, a small module describing the audio hardware that is missing from the DSDT. No other part of the kernel has to be replaced.

The two DKMS packages run on my tablet. `install.sh` itself, which installs both in one go, has not been run on a fresh system yet.

## Booting without USB

Things learned the hard way:

* **Entering the BIOS from fastboot**, no root or TWRP needed: `boot/bios-from-fastboot.sh`. The bootloader can write EFI variables with `flash oemvars`.
* **Disable `UEFI Secure Boot`** in Device Manager > System Setup > Android **and** Device Manager > System Setup > Boot. Bootloader code 03 only means "unlocked", code 04 means "Secure Boot is off".
* **The first start of a new system can end in a reset.** The BIOS seems to notice that the OS type changed, loads other defaults and reboots. Check Secure Boot again and retry.
* **The BIOS does not see the microSD slot**, so I used internal storage. `android_bootloader2` is an empty 100 MB partition placed before the Android one on the disk. I put a FAT filesystem with GRUB on it.
* **The BIOS does not pick up GRUB by itself.** Add a boot entry for `/EFI/BOOT/bootx64.efi` on that partition in the BIOS (Boot Maintenance Manager) and delete the other entries.
* **The file has to be called `bootx64.efi`.** Booting the same GRUB as `grubx64.efi` ends in a boot loop, checked five times. I do not know why, the two files are identical.
* `acpi=noirq`, often suggested for this tablet, **breaks storage** here: no interrupts, no eMMC.
* Partitions can be written with `fastboot flash userdata` and `fastboot flash bootloader2`, large images as sparse files (`img2simg`, `-S 200M`).

`debian/image` has the script I used to build the root filesystem in a virtual machine (run inside a Debian live system, `/dev/vdb` is the target and `/mnt/f/dkms` the `yogabook-x90` sources) and the GRUB menu.

**Back up first.** `factory`, `config` and `persistent` hold data of your unit that cannot be downloaded anywhere.

**If the tablet does not reach fastboot any more**, hold Vol+, Vol- and Power to get into DnX mode. `fastboot flash osloader loader.efi` (from the stock firmware) followed by `fastboot boot boot.img` (I used the backup of my own boot partition) starts the bootloader from RAM and ends in normal fastboot, where the broken partition can be flashed again.

## Windows

With the original DSDT, or one with only the touchscreen entry corrected, Windows did not get past the boot logo. What works is the DSDT of the Windows model (YB1-X91) running on the X90's own NVS area, the method found by [Poz1](https://xdaforums.com/t/how-to-install-windows-on-android-version-yb1-x90l-f.3791641/) for Windows 10.

### The ACPI table

You need two of them, both made by `make_dsdt.py`:

```
sudo cat /sys/firmware/acpi/tables/DSDT > x90.aml
iasl -d x90.aml
# x91.dsl: devices/YB1-X91L/acpi/DSDT.dsl from github.com/jekhor/yogabook-linux
windows/make_dsdt.py --setup x90.dsl x91.dsl setup.dsl
windows/make_dsdt.py x90.dsl x91.dsl dsdt.dsl
iasl -oa -f -p SETUP setup.dsl
iasl -oa -f -p DSDT dsdt.dsl
```

iasl reports one error (6058) that comes from Lenovo's own table, `-f` ignores it. **Use the DSDT of your own tablet**: it contains a memory address that can differ between units and BIOS settings.

* **`SETUP.aml` for Windows PE and Windows setup.** The touchscreen and the graphics depend on the PMIC (`INT34D3`), which depends on `INT33BD`, and Windows has no inbox driver for either, so it hides them. This table removes the dependency of the touchscreen and switches its two regulators directly over I2C.
* **`DSDT.aml` for the installed system**, after Lenovo's `MBI` and `PMIC` drivers are in. With the setup table the PMIC driver fails with code 10 (`0x80000011`, device busy), because the touchscreen code already uses its I2C address. Windows then does not show the graphics device at all and draws everything on the CPU, which makes the tablet stutter. This table powers the touchscreen through the PMIC driver and also adds the battery: a BQ27542 fuel gauge that is not in the X91 table, exposed as a standard ACPI battery, and a device for the brightness program below (both in `extra.asl`).

GRUB loads the table with `acpi --exclude=DSDT`. `windows/grub-entry.cfg` is for Windows PE, `windows/grub-installed.cfg` for the installed system. The second one can also try a new table for one boot only.

### Installing

I prepared the disk image in a virtual machine and wrote it with fastboot. What it needed:

* **The disk GUID has to match.** The Windows boot configuration finds its partitions by disk and partition GUID, so the virtual disk needs the same GPT, with the same GUIDs, as the tablet.
* **The partition with the boot files has to have the EFI System type**, otherwise the boot manager looks for the BCD somewhere else.
* **Windows must always start through GRUB.** Without the replaced DSDT it stops with `0xA5 ACPI_BIOS_ERROR`. During setup Windows adds its own boot entry and skips GRUB, so the first reboot ends with that error. Fix: rename `/EFI/Microsoft/Boot/bootmgfw.efi` to `bootmgfw_org.efi` and put GRUB in its place under the original name. A Windows update may restore the original file.

### Drivers

All from Lenovo's packages for the YB1-X91 (Windows model), installed with `pnputil /add-driver file.inf /install`:

1. chipset package: `MBI`, `PMIC`, `SPI`, `UART`, `TXEI`. Then switch to `DSDT.aml` and reboot.
2. chipset package: `Graphics`
3. chipset package: `ISH` (sensors, needed for rotation)
4. Bluetooth package
5. audio package: `isstrtc_speech.inf` and `rtii2sac.inf`, both list this exact hardware

I did not install Lenovo's battery management driver, the battery works without it.

### Brightness

The Windows slider does nothing on its own: the Intel driver changes the level, but on this tablet the backlight has a separate controller, a TI LP8557 on I2C4 at address 0x2C. `DSDT.aml` therefore contains a Resource Hub proxy device (`MSFT8000`), which lets programs use that bus through a driver included in Windows. `backlight/YogaBacklight.cs` listens for brightness changes and writes them to the controller. It runs in the background and uses about 27 MB of memory.

Copy `windows/backlight` to the tablet and run as administrator:

```
powershell -ExecutionPolicy Bypass -File install.ps1
```

It is compiled on the tablet with the compiler that comes with Windows, nothing has to be downloaded. The program itself runs on my tablet, `install.ps1` is a cleaned-up version of the script I used and has not been run in this exact form. Note that the proxy device gives every program on the tablet access to I2C4, not just this one.

`windows/diag.cmd` is the script I run in Windows PE to collect device status. No Microsoft or Lenovo files are included here.

## Credits

* [jekhor/yogabook-linux](https://github.com/jekhor/yogabook-linux) by Yauhen Kharuzhy: audio driver, UCM profile, ACPI dumps and most of what is known about this tablet
* Hans de Goede and other kernel developers for the YB1-X90 support in mainline Linux
* Poz1 on XDA for the first Windows boot on the X90L
* [mykolakushch](https://github.com/mykolakushch/lenovo-yoga-book-yb1-x90l-debian) for the BIOS notes

## License

GPL-2.0, see `LICENSE`. The files in `debian/ucm2` are BSD-3-Clause, see `debian/ucm2/COPYRIGHT`.

Changes to the original sources: `rt5677.c` got an I2C device ID table and a reset at probe, `cht_yogabook.c` had the SPI (voice wake-up) registration removed.
