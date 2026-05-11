# CLAUDE.md — TankControl PLC/SCADA Lab

## Project Status: Functionally Complete

The full stack is working end-to-end. When returning to this project, the goal is cosmetic improvement of the Ignition Perspective HMI view — the PLC logic, Modbus communication, and tag pipeline are all solid.

---

## What Is Running Where

| Component | Location | Port |
|---|---|---|
| OpenPLC Runtime v4 | `P:\OpenPLC Runtime\openplc-runtime\` | HTTPS 8443 (REST API), TCP 502 (Modbus) |
| OpenPLC Editor | Electron app (separate install) | — |
| Ignition Maker Edition | Installed as Windows service | HTTP 8088 |

**To start the OpenPLC Runtime:** run `Start OpenPLC Runtime` from the install directory (the bash script via MSYS2). It is NOT a web-UI app — it is REST API only.

---

## Key Modifications Made to OpenPLC Runtime Source

These changes are NOT in this repo — they live in the runtime install at `P:\OpenPLC Runtime\openplc-runtime\`.

### 1. `scripts/compile.sh`
Added `POUS.c` compilation step. Without this, linking fails with undefined references to `MAIN_init__` and `MAIN_body__`.

Added after the Res0.c compile line:
```bash
echo "[INFO] Compiling POUS.c..."
gcc $FLAGS -I "$LIB_PATH" -c "$SRC_PATH/POUS.c" -o "$BUILD_PATH/POUS.o"
```
Added `"$BUILD_PATH/POUS.o"` to the link command.

Also added `POUS.c` to `check_required_files()`.

### 2. `core/src/drivers/plugins/python/modbus_slave/simple_modbus.py` (line ~1114)
Ignition Maker Edition sends Modbus requests with Unit ID 0. The default pymodbus server context only responds to Unit ID 1. Changed:
```python
# Before:
server_context = ModbusServerContext(devices={1: device}, single=False)
# After:
server_context = ModbusServerContext(devices=device, single=True)
```
`single=True` makes the server respond to any unit ID.

---

## How to Upload the PLC Program to the Runtime

The Runtime has NO upload UI. Use the REST API workflow:

```powershell
# 1. Login
$token = (curl.exe -sk -X POST "https://localhost:8443/api/login" `
    -H "Content-Type: application/json" `
    -d "@login.json" | ConvertFrom-Json).access_token

# 2. Upload ZIP
curl.exe -sk -X POST "https://localhost:8443/api/upload-file" `
    -H "Authorization: Bearer $token" `
    -F "file=@plc_program.zip;type=application/zip"

# 3. Wait ~8 seconds, check status
curl.exe -sk "https://localhost:8443/api/compilation-status" -H "Authorization: Bearer $token"

# 4. Restart PLC
curl.exe -sk "https://localhost:8443/api/stop-plc" -H "Authorization: Bearer $token"
curl.exe -sk "https://localhost:8443/api/start-plc" -H "Authorization: Bearer $token"
```

The `login.json` file contains: `{"username":"openplc","password":"openplc"}`

### ZIP Structure for Upload
The ZIP must contain the compiled C sources from the OpenPLC Editor build output, plus a `conf/` folder to enable Modbus:
```
Config0.c          (renamed from Config0.inc)
Res0.c             (renamed from Res0.inc)
POUS.c             (renamed from POUS.inc)
POUS.h
POUS.inc
debug.c
glueVars.c
c_blocks_code.cpp
c_blocks.h
LOCATED_VARIABLES.h
Arduino_OpenPLC.h
Config0.h
openplc.h
debug.h
lib/               (full lib directory from build output)
conf/
  modbus_slave.json
```

`conf/modbus_slave.json` content (NO UTF-8 BOM — write with UTF8Encoding $false):
```json
{"network_configuration":{"host":"0.0.0.0","port":502}}
```

Build output is at: `z:\plc-scada-lab\plc\build\OpenPLC Simulator\src\`

---

## Ignition Setup

- Gateway: `http://localhost:8088`
- Modbus device: named `OpenPLC`, host `127.0.0.1`, port `502`
- No Unit ID field in Maker Edition UI (handled by the simple_modbus.py fix above)
- Tags are in the **default** tag provider (no folder, flat structure)
- Designer launched from the gateway home page

### Tag OPC Paths
All boolean tags use `[OpenPLC]C<n>` (1-based), TankLevel uses `[OpenPLC]HR1`.
See `docs/modbus-map.md` for the full table.

### Button Script Pattern (Perspective)
Use Python `time.sleep` NOT `system.util.sleep` — the latter doesn't reliably block in Perspective event threads:
```python
def runAction(self, event):
    import time
    system.tag.writeBlocking(["[default]CmdStart"], [True])
    time.sleep(0.5)
    system.tag.writeBlocking(["[default]CmdStart"], [False])
```
0.5s is 25x the 20ms PLC scan — plenty of margin for R_TRIG detection.

---

## What's Left To Do (Cosmetic)

The HMI view currently has:
- Progress bar (horizontal) bound to TankLevel
- Start / Stop / Reset / Manual Fill / Manual Drain buttons
- Status labels (Running/Stopped, Filling/Draining/Idle, Fault indicator)

**To make it nicer:**
- Rotate progress bar to vertical to look like a tank
- Add a tank outline (rectangle border around the bar)
- Color the level bar blue
- Add colored indicator lights (green/red) for valve and pump status
- Add a numeric label showing tank % next to the bar
- Label each button and indicator clearly
- Add a title banner at the top
- Group components into logical areas (controls zone, status zone, tank zone)

---

## PLC Program

Source: `plc/pous/programs/main.st`

Single `PROGRAM main` block. Key architecture:
- `SimLevelX10` (INT, 0-1000) is the internal simulation — NOT Modbus-mapped
- `TankLevel` (AT %QW0) = SimLevelX10 / 10 — this IS Modbus holding register 0
- `R_TRIG` function blocks on all CMD inputs — PLC only responds to rising edges
- `TON` timer at 200ms creates the simulation tick
- Safety interlocks run LAST every scan (after all state logic)

---

## Known Gotchas

1. **POUS.c must be compiled** — the OpenPLC Editor build produces `POUS.inc` which is C source. compile.sh didn't include it. The fix is permanent in the runtime install.
2. **Modbus Unit ID** — Ignition Maker Edition always sends Unit ID 0. Fixed in simple_modbus.py.
3. **UTF-8 BOM** — PowerShell 5.1 `Set-Content -Encoding utf8` writes BOM. Use `[System.IO.File]::WriteAllText` with `New-Object System.Text.UTF8Encoding $false` for JSON files that go into the ZIP.
4. **conf/modbus_slave.json filename** — must match the plugin name exactly (`modbus_slave`, not `modbus_slave_config`).
5. **OpenPLC Editor split view** — variable declarations go in the TOP section, program body in the BOTTOM section. Unicode characters in comments in the top section break the XML parser and produce "No variable defined" errors.
