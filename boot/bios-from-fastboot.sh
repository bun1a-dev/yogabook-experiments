#!/bin/bash
# Opens the UEFI setup of a YB1-X90 straight from fastboot (unlocked bootloader), no TWRP or root needed.
# The bootloader accepts EFI variables through "flash oemvars"; bios.txt sets OsIndications = 1.
cd "$(dirname "$0")" || exit 1
fastboot flash oemvars bios.txt && fastboot reboot
