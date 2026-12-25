#!/usr/bin/env python3
"""Build a DSDT for Windows on the Android Yoga Book (YB1-X90F/L).

usage: make_dsdt.py [--setup] x90.dsl x91.dsl out.dsl

--setup: for Windows PE and Windows setup, where Lenovo's PMIC driver is not installed yet. The touchscreen
         works without it, but the PMIC driver cannot start ("device busy"), so there is no graphics driver.
default: for the installed system with the PMIC driver: touchscreen, graphics, battery level
         and access to the backlight controller.

x90.dsl: your own tablet's DSDT, disassembled with "iasl -d"
x91.dsl: DSDT of the Windows model, devices/YB1-X91L/acpi/DSDT.dsl from github.com/jekhor/yogabook-linux
"""
import os
import re
import sys

PMIC_REGION = '''            OperationRegion (YVRG, GenericSerialBus, Zero, 0x0100)
            Field (YVRG, BufferAcc, NoLock, Preserve)
            {
                Connection (
                    I2cSerialBusV2 (0x006E, ControllerInitiated, 0x000F4240,
                        AddressingMode7Bit, "\\\\_SB.PCI0.I2C7",
                        0x00, ResourceConsumer, , Exclusive,
                        )
                ), 
                Offset (0x9F), 
                AccessAs (BufferAcc, AttribByte), 
                Y4D,   8, 
                Offset (0xA0), 
                AccessAs (BufferAcc, AttribByte), 
                Y5A,   8
            }

'''

DEP = '''Name (_DEP, Package (0x04)  // _DEP: Dependencies
                {
                    I2C6, 
                    GPO3, 
                    GPO0, 
                    I2C7
                })
                Name (YBUF, Buffer (0x03){})
                CreateByteField (YBUF, 0x02, YDAT)'''

PS0 = '''Method (_PS0, 0, Serialized)  // _PS0: Power State 0
                {
                    If ((^^^^GPO0.AVBL == One))
                    {
                        ^^^^GPO0.TCD5 = Zero
                    }

                    Sleep (0x0A)
                    If ((^^^I2C7.AVBL == One))
                    {
                        YDAT = 0x02
                        ^^^I2C7.Y4D = YBUF
                        YDAT = 0x02
                        ^^^I2C7.Y5A = YBUF
                    }

                    Sleep (0x1E)
                    If ((^^^^GPO0.AVBL == One))
                    {
                        ^^^^GPO0.TCD5 = One
                    }

                    Sleep (0x96)
                }

                '''

# touchscreen power through the PMIC driver, as on the X91, plus the 1.8V regulator
PS0_PMIC = '''                    If ((^^^I2C7.PMI5.AVBL == One))
                    {
                        ^^^I2C7.PMI5.VP4D = One
                        ^^^I2C7.PMI5.VP5A = One
                        If ((^^^I2C7.PMI5.AVBG == One))
                        {
                            ^^^I2C7.PMI5.GP4D = One
                            ^^^I2C7.PMI5.GP5A = One
                        }
                    }

'''

# GNVS fields used by the X91 table which the X90 does not have
EXTRA = '''

    /* fields missing from the X90 GNVS */
    Name (HPTE, One)
    Name (SKUT, Zero)
    Name (PVTT, Zero)'''


def block_end(text, start):
    depth = 0
    for i in range(text.index('{', start), len(text)):
        if text[i] == '{':
            depth += 1
        elif text[i] == '}':
            depth -= 1
            if depth == 0:
                return i + 1
    raise ValueError('unbalanced braces')


def gnvs(text):
    start = text.index('OperationRegion (GNVS')
    return start, block_end(text, text.index('Field (GNVS', start))


def touch_setup(s):
    """Touchscreen without the PMIC driver: switch its regulators (Vprog4D 3.0V, Vprog5A 1.8V) directly."""
    i = s.index('        Device (I2C7)')
    i = s.index('            OperationRegion (GPUS, GenericSerialBus', i)
    s = s[:i] + PMIC_REGION + s[i:]

    i = s.index('Name (_HID, "HDP0001")')
    j = s.index('Method (_CRS', i)
    dev = re.sub(r'Name \(_DEP, Package \(0x05\).*?\}\)', lambda m: DEP, s[i:j], count=1, flags=re.S)
    dev = dev[:dev.index('Method (_PS0')] + PS0
    return s[:i] + dev + s[j:]


def touch_pmic(s):
    """Touchscreen through the PMIC driver, so that nothing else uses the PMIC's I2C address."""
    i = s.index('Name (_HID, "HDP0001")')
    j = s.index('Method (_CRS', i)
    dev = s[i:j]
    a = dev.index('                    If ((^^^I2C7.PMI5.AVBL == One))')
    b = dev.index('                    Sleep (0x1E)', a)
    dev = dev[:a] + PS0_PMIC + dev[b:]
    return s[:i] + dev.replace('Sleep (0x78)', 'Sleep (0x96)') + s[j:]


def main(x90_path, x91_path, out_path, setup):
    x90 = open(x90_path).read()
    s = open(x91_path).read()

    # 1. the X91 table, working on the X90's own global NVS area
    a, b = gnvs(x90)
    c, d = gnvs(s)
    s = s[:c] + x90[a:b] + EXTRA + s[d:]

    # 2. touchscreen
    s = touch_setup(s) if setup else touch_pmic(s)
    i = s.index('Name (_HID, "HDP0001")')
    j = s.index('Method (_CRS', i)
    s = s[:i] + s[i:j].replace('^^^^TOFF.TNOF ()', 'Sleep (One)') + s[j:]

    # 3. the fuel gauge of the X90 (the X91 has another one) and I2C4 access for the backlight program
    if not setup:
        i = s.rindex('}')
        s = s[:i] + open(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'extra.asl')).read() + s[i:]

    s = re.sub(r', , *\n', ', \n', s)
    s, n = re.subn(r'(DefinitionBlock \("", "DSDT", 2, "LENOVO", "CS-02   ", 0x0000000)1\)',
                   r'\g<1>%d)' % (3 if setup else 7), s)
    if n != 1:
        sys.exit('unexpected X91 DSDT header')
    open(out_path, 'w').write(s)


if __name__ == '__main__':
    args = sys.argv[1:]
    setup = '--setup' in args
    args = [x for x in args if x != '--setup']
    if len(args) != 3:
        sys.exit(__doc__)
    main(*args, setup)
