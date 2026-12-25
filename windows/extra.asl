    /* YB1-X90: fuel gauge BQ27542 on I2C1, address 0x55, exposed as a standard control method battery */
    Scope (\_SB.PCI0.I2C1)
    {
        OperationRegion (YFGR, GenericSerialBus, Zero, 0x0100)
        Field (YFGR, BufferAcc, NoLock, Preserve)
        {
            Connection (
                I2cSerialBusV2 (0x0055, ControllerInitiated, 0x00061A80,
                    AddressingMode7Bit, "\\_SB.PCI0.I2C1",
                    0x00, ResourceConsumer, , Exclusive,
                    )
            ),
            Offset (0x06),
            AccessAs (BufferAcc, AttribWord),
            YTMP,   8,
            Offset (0x08),
            AccessAs (BufferAcc, AttribWord),
            YVOL,   8,
            Offset (0x10),
            AccessAs (BufferAcc, AttribWord),
            YREM,   8,
            Offset (0x12),
            AccessAs (BufferAcc, AttribWord),
            YFCC,   8,
            Offset (0x14),
            AccessAs (BufferAcc, AttribWord),
            YCUR,   8
        }

        Device (YBAT)
        {
            Name (_HID, EisaId ("PNP0C0A") /* Control Method Battery */)  // _HID: Hardware ID
            Name (_UID, 0x09)  // _UID: Unique ID
            Name (_DEP, Package (0x01)  // _DEP: Dependencies
            {
                I2C1
            })
            Name (_PCL, Package (0x01)  // _PCL: Power Consumer List
            {
                \_SB
            })
            Name (WBUF, Buffer (0x04){})
            CreateByteField (WBUF, Zero, WSTS)
            CreateWordField (WBUF, 0x02, WVAL)
            Name (LTMP, 0x0BA6)
            Name (LVOL, 0x0ED8)
            Name (LREM, 0x07D0)
            Name (LFCC, 0x1EAF)
            Name (LCUR, Zero)
            Name (PBIF, Package (0x0D)
            {
                One,            // unit: mAh / mA
                0x21E8,         // design capacity 8680 mAh
                0x1EAF,         // last full charge capacity
                One,            // rechargeable
                0x0ED8,         // design voltage 3800 mV
                0x01B2,         // warning
                0x0104,         // low
                One,
                One,
                "BQ27542",
                "1",
                "LION",
                "Lenovo"
            })
            Name (PBST, Package (0x04)
            {
                Zero,
                Zero,
                0x07D0,
                0x0ED8
            })
            Method (UPDT, 0, Serialized)
            {
                If ((^^AVBL != One))
                {
                    Return (Zero)
                }

                WBUF = ^^YVOL
                If ((WSTS == Zero))
                {
                    If (((WVAL > 0x09C4) && (WVAL < 0x1388)))
                    {
                        LVOL = WVAL
                    }
                }

                WBUF = ^^YFCC
                If ((WSTS == Zero))
                {
                    If (((WVAL > 0x03E8) && (WVAL < 0x2EE0)))
                    {
                        LFCC = WVAL
                    }
                }

                WBUF = ^^YREM
                If ((WSTS == Zero))
                {
                    If ((WVAL <= LFCC))
                    {
                        LREM = WVAL
                    }
                }

                WBUF = ^^YCUR
                If ((WSTS == Zero))
                {
                    LCUR = WVAL
                }

                WBUF = ^^YTMP
                If ((WSTS == Zero))
                {
                    If (((WVAL > 0x09C4) && (WVAL < 0x0DAC)))
                    {
                        LTMP = WVAL
                    }
                }

                Return (One)
            }

            Method (_STA, 0, NotSerialized)  // _STA: Status
            {
                Return (0x1F)
            }

            Method (_BIF, 0, Serialized)  // _BIF: Battery Information
            {
                UPDT ()
                PBIF [0x02] = LFCC
                Return (PBIF)
            }

            Method (_BST, 0, Serialized)  // _BST: Battery Status
            {
                UPDT ()
                Local0 = LCUR
                If ((Local0 >= 0x8000))
                {
                    PBST [Zero] = One
                    PBST [One] = (0x00010000 - Local0)
                }
                ElseIf ((Local0 > 0x0A))
                {
                    PBST [Zero] = 0x02
                    PBST [One] = Local0
                }
                Else
                {
                    PBST [Zero] = Zero
                    PBST [One] = Zero
                }

                PBST [0x02] = LREM
                PBST [0x03] = LVOL
                Return (PBST)
            }
        }
    }

    /* user mode access to I2C4 for the LP8557 backlight controller (address 0x2C) */
    Scope (\_SB)
    {
        Device (RHPX)
        {
            Name (_HID, "MSFT8000")  // _HID: Hardware ID
            Name (_CID, "MSFT8000")  // _CID: Compatible ID
            Name (_UID, One)  // _UID: Unique ID
            Name (_DEP, Package (0x01)  // _DEP: Dependencies
            {
                \_SB.PCI0.I2C4
            })
            Name (_CRS, ResourceTemplate ()  // _CRS: Current Resource Settings
            {
                I2cSerialBusV2 (0xFFFF, ControllerInitiated, 0x00061A80,
                    AddressingMode7Bit, "\\_SB.PCI0.I2C4",
                    0x00, ResourceConsumer, , Exclusive,
                    )
            })
            Name (_DSD, Package (0x02)  // _DSD: Device-Specific Data
            {
                ToUUID ("daffd814-6eba-4d8c-8a91-bc9bbf4aa301") /* Device Properties for _DSD */, 
                Package (0x01)
                {
                    Package (0x02)
                    {
                        "bus-I2C-I2C4", 
                        Package (0x01)
                        {
                            Zero
                        }
                    }
                }
            })
        }
    }

    /* the gauge has no usable interrupt: poll it every 30 s through a thermal zone */
    Scope (\_TZ)
    {
        ThermalZone (YBTZ)
        {
            Name (_TZP, 0x012C)  // _TZP: Thermal Zone Polling
            Method (_CRT, 0, NotSerialized)  // _CRT: Critical Temperature
            {
                Return (0x0E8A)
            }

            Method (_TMP, 0, Serialized)  // _TMP: Temperature
            {
                Notify (\_SB.PCI0.I2C1.YBAT, 0x80) // Status Change
                Return (\_SB.PCI0.I2C1.YBAT.LTMP)
            }
        }
    }
