# Modbus TCP Address Map
## OpenPLC Slave / Ignition Master

OpenPLC listens on: `127.0.0.1:502`, Unit ID: `1`

---

## Coils — FC01 Read / FC05 Write Single / FC15 Write Multiple

| Coil Addr | OpenPLC Var  | PLC Variable | Direction        | Description              |
|-----------|-------------|--------------|------------------|--------------------------|
| 0         | %QX0.0      | InletValve   | Ignition READS   | Inlet valve open/closed  |
| 1         | %QX0.1      | OutletValve  | Ignition READS   | Outlet valve open/closed |
| 2         | %QX0.2      | Pump         | Ignition READS   | Pump running             |
| 3         | %QX0.3      | SysRunning   | Ignition READS   | Auto cycle active        |
| 4         | %QX0.4      | SysFault     | Ignition READS   | Fault latched            |
| 5         | %QX0.5      | ModeFill     | Ignition READS   | Currently in fill mode   |
| 6         | %QX0.6      | ModeDrain    | Ignition READS   | Currently in drain mode  |
| 7         | %QX0.7      | LvlHighOut   | Ignition READS   | Level >= 90% sensor      |
| 8         | %QX1.0      | LvlLowOut    | Ignition READS   | Level <= 10% sensor      |
| 9         | %QX1.1      | CmdStart     | Ignition WRITES  | Rising edge starts cycle |
| 10        | %QX1.2      | CmdStop      | Ignition WRITES  | Rising edge stops cycle  |
| 11        | %QX1.3      | CmdReset     | Ignition WRITES  | Rising edge clears fault |
| 12        | %QX1.4      | CmdManFill   | Ignition WRITES  | Hold TRUE = manual fill  |
| 13        | %QX1.5      | CmdManDrain  | Ignition WRITES  | Hold TRUE = manual drain |

---

## Holding Registers — FC03 Read / FC06 Write Single

| HR Addr | OpenPLC Var | PLC Variable | Direction      | Description              |
|---------|-------------|--------------|----------------|--------------------------|
| 0       | %QW0        | TankLevel    | Ignition READS | Tank level INT 0-100 (%) |

---

## Ignition Tag OPC-UA Paths

Format: `[device_name]Cx` for coils (1-indexed), `[device_name]HRx` for holding regs.

| Tag Name     | Ignition Address | Data Type | Access |
|--------------|-----------------|-----------|--------|
| InletValve   | [OpenPLC]C1     | Boolean   | Read   |
| OutletValve  | [OpenPLC]C2     | Boolean   | Read   |
| Pump         | [OpenPLC]C3     | Boolean   | Read   |
| SysRunning   | [OpenPLC]C4     | Boolean   | Read   |
| SysFault     | [OpenPLC]C5     | Boolean   | Read   |
| ModeFill     | [OpenPLC]C6     | Boolean   | Read   |
| ModeDrain    | [OpenPLC]C7     | Boolean   | Read   |
| LvlHigh      | [OpenPLC]C8     | Boolean   | Read   |
| LvlLow       | [OpenPLC]C9     | Boolean   | Read   |
| CmdStart     | [OpenPLC]C10    | Boolean   | Write  |
| CmdStop      | [OpenPLC]C11    | Boolean   | Write  |
| CmdReset     | [OpenPLC]C12    | Boolean   | Write  |
| CmdManFill   | [OpenPLC]C13    | Boolean   | Write  |
| CmdManDrain  | [OpenPLC]C14    | Boolean   | Write  |
| TankLevel    | [OpenPLC]HR1    | Int2      | Read   |

---

## Notes

- Ignition Modbus driver uses 1-based addressing: C1 = coil address 0, HR1 = register address 0.
- All command coils use rising-edge logic in the PLC. Ignition buttons should write TRUE then FALSE (momentary), except CmdManFill and CmdManDrain which are held TRUE while pressed.
- Unit ID 1 is OpenPLC's default. Verify in OpenPLC Runtime web UI under Settings > Modbus.
