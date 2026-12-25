#!/usr/bin/env python3
"""Build a DSDT that lets Windows boot on the Android Yoga Book (YB1-X90F/L), with a working touchscreen.

usage: make_dsdt.py x90.dsl x91.dsl out.dsl

x90.dsl: your own tablet's DSDT, disassembled with "iasl -d"
x91.dsl: DSDT of the Windows model, devices/YB1-X91L/acpi/DSDT.dsl from github.com/jekhor/yogabook-linux
"""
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


def main(x90_path, x91_path, out_path):
    x90 = open(x90_path).read()
    s = open(x91_path).read()

    # 1. the X91 table, working on the X90's own global NVS area
    a, b = gnvs(x90)
    c, d = gnvs(s)
    s = s[:c] + x90[a:b] + EXTRA + s[d:]

    # 2. direct access to the two PMIC regulators of the touchscreen (Vprog4D 3.0V, Vprog5A 1.8V)
    i = s.index('        Device (I2C7)')
    i = s.index('            OperationRegion (GPUS, GenericSerialBus', i)
    s = s[:i] + PMIC_REGION + s[i:]

    # 3. touchscreen: do not wait for the PMIC driver, switch the power on directly
    i = s.index('Name (_HID, "HDP0001")')
    j = s.index('Method (_CRS', i)
    dev = re.sub(r'Name \(_DEP, Package \(0x05\).*?\}\)', lambda m: DEP, s[i:j], count=1, flags=re.S)
    dev = dev[:dev.index('Method (_PS0')] + PS0
    dev = dev.replace('^^^^TOFF.TNOF ()', 'Sleep (One)')
    s = s[:i] + dev + s[j:]

    s = re.sub(r', , *\n', ', \n', s)
    s, n = re.subn(r'(DefinitionBlock \("", "DSDT", 2, "LENOVO", "CS-02   ", 0x0000000)1\)', r'\g<1>3)', s)
    if n != 1:
        sys.exit('unexpected X91 DSDT header')
    open(out_path, 'w').write(s)


if __name__ == '__main__':
    if len(sys.argv) != 4:
        sys.exit(__doc__)
    main(*sys.argv[1:])
