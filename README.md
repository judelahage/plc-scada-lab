# PLC + SCADA Home Lab

Tank fill/drain automation using OpenPLC Runtime v4 and Ignition Maker Edition. Full software simulation — no physical hardware required.

## Stack

| Component | Role | Port |
|---|---|---|
| OpenPLC Runtime v4 | Soft PLC — executes the ST program, serves Modbus TCP | 8443 (REST API), 502 (Modbus) |
| OpenPLC Editor | IDE for writing and compiling IEC 61131-3 programs | — |
| Ignition Maker Ed. | SCADA — tags, Perspective HMI, OPC UA | 8088 |

> **Note:** OpenPLC Runtime v4 has no browser UI. All management (upload, start, stop) is done via REST API on port 8443. See the setup guide for the exact workflow.

## Project Files

```
plc/
  project.json                    OpenPLC Editor project config
  pous/programs/main.st           IEC 61131-3 Structured Text source
  build/                          Compiler output (generated)

docs/
  modbus-map.md                   Coil/register address reference
  setup-guide.md                  Full install and configuration walkthrough

ignition/
  (Perspective view export — coming soon)

CLAUDE.md                         Context for AI assistants continuing this project
```

## Quick Start

See [`docs/setup-guide.md`](docs/setup-guide.md) for full step-by-step instructions including download links.

**Summary:**
1. Install OpenPLC Editor → open `plc/project.json` → compile
2. Install OpenPLC Runtime v4 → apply two required source modifications → start
3. Upload compiled program via REST API (ZIP with `conf/modbus_slave.json`)
4. Install Ignition Maker Edition → add Modbus TCP device (`OpenPLC`, `127.0.0.1:502`)
5. Create 15 OPC tags in Ignition Designer
6. Build Perspective HMI view with control buttons and status indicators

## Process Overview

The tank simulates a fill/drain auto-cycle:
- **Fill**: inlet valve opens + pump runs until level reaches 90%
- **Drain**: outlet valve opens until level drops to 10%
- Cycle repeats automatically until Stop is pressed
- Manual fill/drain available when system is stopped and no active fault
- **Interlocks**: pump blocked if outlet open; fault latched on both-valves-open or dual sensor trip
- **Fault reset**: operator must acknowledge via Reset button

## Simulation Timing

- Scan cycle: 20ms
- Level tick: every 200ms (TON timer)
- Fill/drain rate: 1% per tick
- Fill phase (50% → 90%): ~8 seconds
- Drain phase (90% → 10%): ~16 seconds

## Modbus Map (summary)

| Ignition Address | Variable | Direction |
|---|---|---|
| C1–C9 | InletValve, OutletValve, Pump, SysRunning, SysFault, ModeFill, ModeDrain, LvlHighOut, LvlLowOut | Read |
| C10–C14 | CmdStart, CmdStop, CmdReset, CmdManFill, CmdManDrain | Write |
| HR1 | TankLevel (0–100) | Read |

Full details in [`docs/modbus-map.md`](docs/modbus-map.md).
