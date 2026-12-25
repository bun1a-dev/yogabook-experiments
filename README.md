# Yoga Book experiments

Debian 13 and Windows 11 on the **Android** version of the Lenovo Yoga Book (**YB1-X90L / YB1-X90F**, 2016, Atom x5-Z8550), installed without a USB hub, keyboard or OTG adapter.

Tested on one YB1-X90L with BIOS `CHTTYETI.X64.0514.R1B.1701240934` and an unlocked bootloader. Expect rough edges and keep backups.

## Status

| | Debian 13 (stock kernel) | Windows 11 26H2 |
|---|---|---|
| Boots | yes | Windows PE only so far, full install is in progress |
| Touchscreen | yes | **yes**, inbox driver |
| Internal storage | yes | yes |
| Wi-Fi | yes | needs the driver |
| Speakers | yes | not tested |
| Battery level, charging | yes | not yet |
| Backlight control | yes | not tested |
| Bluetooth, pen, sensors, microphone | detected, not tested | not tested |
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

## Windows

With the original DSDT, or one with only the touchscreen entry corrected, Windows did not get past the boot logo. What works is the DSDT of the Windows model (YB1-X91) running on the X90's own NVS area, the method found by [Poz1](https://xdaforums.com/t/how-to-install-windows-on-android-version-yb1-x90l-f.3791641/) for Windows 10.

The touchscreen then still stays hidden: its ACPI device depends on the PMIC, which depends on `INT33BD`, which has no inbox driver. `make_dsdt.py` removes that dependency and lets the touchscreen switch on its two regulators directly over I2C.

```
sudo cat /sys/firmware/acpi/tables/DSDT > x90.aml
iasl -d x90.aml
# x91.dsl: devices/YB1-X91L/acpi/DSDT.dsl from github.com/jekhor/yogabook-linux
windows/make_dsdt.py x90.dsl x91.dsl dsdt.dsl
iasl -oa -f -p DSDT dsdt.dsl
```

iasl reports one error (6058) that comes from Lenovo's own table, `-f` ignores it. **Use the DSDT of your own tablet**: it contains a memory address that can differ between units and BIOS settings.

GRUB loads the result with `acpi --exclude=DSDT`, see `windows/grub-entry.cfg`. `windows/diag.cmd` is the script I run in Windows PE to collect device status.

No Microsoft or Lenovo files are included here.

## Credits

* [jekhor/yogabook-linux](https://github.com/jekhor/yogabook-linux) by Yauhen Kharuzhy: audio driver, UCM profile, ACPI dumps and most of what is known about this tablet
* Hans de Goede and other kernel developers for the YB1-X90 support in mainline Linux
* Poz1 on XDA for the first Windows boot on the X90L
* [mykolakushch](https://github.com/mykolakushch/lenovo-yoga-book-yb1-x90l-debian) for the BIOS notes

## License

GPL-2.0, see `LICENSE`. The files in `debian/ucm2` are BSD-3-Clause, see `debian/ucm2/COPYRIGHT`.

Changes to the original sources: `rt5677.c` got an I2C device ID table and a reset at probe, `cht_yogabook.c` had the SPI (voice wake-up) registration removed.
