# Setup Guide: OpenPLC + Ignition Home Lab

This guide documents the exact steps that work to get this project running end-to-end. The OpenPLC Runtime used here is **v4**, which has a REST API only — no browser UI. Follow every step in order.

---

## Software Downloads

| Software | Download | Notes |
|---|---|---|
| OpenPLC Editor | [github.com/autonomylogic/openplc-editor/releases](https://github.com/autonomylogic/openplc-editor/releases) | Windows installer (.exe) |
| OpenPLC Runtime v4 | [github.com/autonomylogic/openplc-runtime](https://github.com/autonomylogic/openplc-runtime) | Clone and build, or use pre-built installer |
| Ignition Maker Edition | [inductiveautomation.com/ignition/maker-edition](https://inductiveautomation.com/ignition/maker-edition) | Free, requires account |
| Ignition Designer Launcher | Downloaded from your Ignition gateway after install | Via gateway home page |

---

## Phase 1 — Install OpenPLC Editor

1. Download and run the OpenPLC Editor installer
2. Open the Editor — it creates a new project automatically on first launch

### 1.1 Open the TankControl project

1. File → Open Project
2. Navigate to `plc/` in this repo and open `project.json`
3. The project loads with one program: `main`

### 1.2 Compile the project

1. Click the **Compile** button (play icon in toolbar)
2. Wait for compilation to finish — output should show 0 errors
3. Build output is written to `plc/build/OpenPLC Simulator/src/`

> **Note on the Editor's split view:** The editor shows two panels when you double-click a program. The **top panel** is for variable declarations (VAR block). The **bottom panel** is for program logic. Only use plain ASCII characters in comments in the top panel — Unicode characters break the XML parser and cause "No variable defined" compilation errors.

---

## Phase 2 — Install and Configure OpenPLC Runtime v4

The Runtime is a separate service from the Editor. It is what actually **executes** the PLC program and serves Modbus TCP. It has **no browser UI** — everything is done via REST API.

### 2.1 Install

Clone or download the OpenPLC Runtime v4 repository and follow its install instructions. On Windows, it runs under MSYS2/bash. Default install creates a launch script.

### 2.2 Required source modifications

Before running the runtime, two files must be modified:

#### Modification 1: `scripts/compile.sh`

The build script does not compile `POUS.c` by default, causing linker errors. Add these changes:

In the `check_required_files()` function, add:
```bash
if [ ! -f "$SRC_PATH/POUS.c" ]; then
    missing_files+=("$SRC_PATH/POUS.c")
fi
```

After the `Res0.c` compile line, add:
```bash
echo "[INFO] Compiling POUS.c..."
gcc $FLAGS -I "$LIB_PATH" -c "$SRC_PATH/POUS.c" -o "$BUILD_PATH/POUS.o"
```

In the link command, add `"$BUILD_PATH/POUS.o"` to the list of object files.

#### Modification 2: `core/src/drivers/plugins/python/modbus_slave/simple_modbus.py`

Find the line (around line 1114):
```python
server_context = ModbusServerContext(devices={1: device}, single=False)
```

Change it to:
```python
server_context = ModbusServerContext(devices=device, single=True)
```

This makes the Modbus server respond to any unit ID. Ignition Maker Edition sends unit ID 0 by default and there is no UI to change it. Without this fix, all Modbus reads/writes return "requested device id does not exist: 0".

### 2.3 Start the runtime

Run the launch script (e.g., `Start OpenPLC Runtime.bat` or run `start_openplc.sh` via bash). The runtime starts and logs to the terminal. You should see:

```
[INFO] UNIX socket server setup at /run/runtime/plc_runtime.socket
[INFO] [PLUGIN]: Plugin driver system created
```

The runtime listens on **HTTPS port 8443** for API calls.

### 2.4 Create the admin user (first time only)

```powershell
curl.exe -sk -X POST "https://localhost:8443/api/create-user" `
    -H "Content-Type: application/json" `
    -d '{"username":"openplc","password":"openplc","name":"Admin"}'
```

---

## Phase 3 — Upload the PLC Program

The runtime has no upload UI. Use the REST API to deploy the compiled program.

### 3.1 Build the upload ZIP

Create a ZIP file containing these files from `plc/build/OpenPLC Simulator/src/`:

| File in ZIP | Source |
|---|---|
| `Config0.c` | `Config0.inc` (rename extension) |
| `Res0.c` | `Res0.inc` (rename extension) |
| `POUS.c` | `POUS.inc` (rename extension) |
| `POUS.h` | copy as-is |
| `POUS.inc` | copy as-is |
| `debug.c` | copy as-is |
| `glueVars.c` | copy as-is |
| `c_blocks_code.cpp` | copy as-is |
| `c_blocks.h` | copy as-is |
| `LOCATED_VARIABLES.h` | copy as-is |
| `Arduino_OpenPLC.h` | copy as-is |
| `Config0.h` | copy as-is |
| `openplc.h` | copy as-is |
| `debug.h` | copy as-is |
| `lib/` | entire lib directory |
| `conf/modbus_slave.json` | create this file (see below) |

**Create `conf/modbus_slave.json`** — must be UTF-8 without BOM:
```json
{"network_configuration":{"host":"0.0.0.0","port":502}}
```

In PowerShell, write it without BOM:
```powershell
$utf8NoBom = New-Object System.Text.UTF8Encoding $false
[System.IO.File]::WriteAllText("C:\temp\modbus_slave.json", '{"network_configuration":{"host":"0.0.0.0","port":502}}', $utf8NoBom)
```

### 3.2 Upload via REST API

Save your credentials to `login.json`:
```json
{"username":"openplc","password":"openplc"}
```

Then run these commands (PowerShell):
```powershell
# Login
$token = (curl.exe -sk -X POST "https://localhost:8443/api/login" `
    -H "Content-Type: application/json" `
    -d "@login.json" | ConvertFrom-Json).access_token

# Upload
curl.exe -sk -X POST "https://localhost:8443/api/upload-file" `
    -H "Authorization: Bearer $token" `
    -F "file=@C:\path\to\plc_program.zip;type=application/zip"
```

### 3.3 Monitor compilation

```powershell
Start-Sleep -Seconds 8
$status = curl.exe -sk "https://localhost:8443/api/compilation-status" `
    -H "Authorization: Bearer $token" | ConvertFrom-Json
Write-Host $status.status   # Should print SUCCESS
```

### 3.4 Start the PLC

```powershell
curl.exe -sk "https://localhost:8443/api/stop-plc" -H "Authorization: Bearer $token"
Start-Sleep -Seconds 2
curl.exe -sk "https://localhost:8443/api/start-plc" -H "Authorization: Bearer $token"
```

Verify it's running:
```powershell
curl.exe -sk "https://localhost:8443/api/status" -H "Authorization: Bearer $token"
# Returns: {"status":"STATUS:RUNNING"}
```

Also verify Modbus is up:
```powershell
Test-NetConnection -ComputerName 127.0.0.1 -Port 502
# TcpTestSucceeded should be True
```

---

## Phase 4 — Install Ignition Maker Edition

### 4.1 Download and install

1. Download Ignition Maker Edition from inductiveautomation.com
2. Run the installer — choose **Typical** install, keep port **8088**
3. Let it start automatically as a Windows service

### 4.2 First-time setup

1. Open `http://localhost:8088`
2. The setup wizard launches — choose **Maker Edition** activation
3. Create a free Inductive Automation account when prompted
4. Set an admin username and password
5. Complete the wizard — gateway restarts once

---

## Phase 5 — Configure Ignition

### 5.1 Add the Modbus TCP device

1. In the Ignition Gateway (`http://localhost:8088`) go to **Config** (top nav)
2. Under **Connections → Devices**, click **Create Device Connection**
3. Select **Modbus TCP** as the driver
4. Configure:
   - **Name:** `OpenPLC`
   - **Hostname:** `127.0.0.1`
   - **Port:** `502`
5. Click **Create**

Status should show **Connected** within a few seconds. If it shows Disconnected, verify the OpenPLC Runtime is running and port 502 is open.

### 5.2 Download and open the Designer

1. From the Ignition gateway home page (`http://localhost:8088`), click **Get Designer**
2. Run the downloaded launcher
3. Select your gateway (shows as `localhost:8088`) → click **Open Designer**
4. Log in with your Ignition admin credentials
5. Create a new project when prompted

### 5.3 Create tags

In the Designer, find the **Tag Browser** panel on the left side. Switch to **Design mode** (not Preview).

Right-click the Tags root → **New Tag → OPC Tag** for each row in this table:

| Tag Name | OPC Server | OPC Item Path | Data Type |
|---|---|---|---|
| InletValve | Ignition OPC UA Server | `[OpenPLC]C1` | Boolean |
| OutletValve | Ignition OPC UA Server | `[OpenPLC]C2` | Boolean |
| Pump | Ignition OPC UA Server | `[OpenPLC]C3` | Boolean |
| SysRunning | Ignition OPC UA Server | `[OpenPLC]C4` | Boolean |
| SysFault | Ignition OPC UA Server | `[OpenPLC]C5` | Boolean |
| ModeFill | Ignition OPC UA Server | `[OpenPLC]C6` | Boolean |
| ModeDrain | Ignition OPC UA Server | `[OpenPLC]C7` | Boolean |
| LvlHighOut | Ignition OPC UA Server | `[OpenPLC]C8` | Boolean |
| LvlLowOut | Ignition OPC UA Server | `[OpenPLC]C9` | Boolean |
| CmdStart | Ignition OPC UA Server | `[OpenPLC]C10` | Boolean |
| CmdStop | Ignition OPC UA Server | `[OpenPLC]C11` | Boolean |
| CmdReset | Ignition OPC UA Server | `[OpenPLC]C12` | Boolean |
| CmdManFill | Ignition OPC UA Server | `[OpenPLC]C13` | Boolean |
| CmdManDrain | Ignition OPC UA Server | `[OpenPLC]C14` | Boolean |
| TankLevel | Ignition OPC UA Server | `[OpenPLC]HR1` | Short |

> **Note:** The OPC browser will NOT show Modbus registers — Modbus is not self-describing. Type the item paths manually. Do not browse for them.

After creating tags, verify they show **Good** quality and `TankLevel` shows **50** (the starting level).

---

## Phase 6 — Build the Perspective HMI View

### 6.1 Create a view

In the Designer, right-click **Views** (in the left project browser panel) → **New View**. Name it `TankProcess`.

Make sure you are in **Design mode** (toggle at the top of the Designer). In Preview mode, drag-and-drop does not work.

### 6.2 Add the tank level bar

1. Find **Progress Bar** in the component palette (right side panel)
2. Drag it onto the canvas
3. Click the chain link (🔗) next to the `value` property → bind to tag `[default]TankLevel`
4. Set `max` to `100`

### 6.3 Add control buttons

Drag a **Button** component for each control. For each button:
1. Set the `text` property to the button label
2. Right-click the button → **Script Events** → `onActionPerformed`
3. Enter the script (use tab indentation, not spaces):

**Start:**
```python
def runAction(self, event):
	import time
	system.tag.writeBlocking(["[default]CmdStart"], [True])
	time.sleep(0.5)
	system.tag.writeBlocking(["[default]CmdStart"], [False])
```

**Stop:**
```python
def runAction(self, event):
	import time
	system.tag.writeBlocking(["[default]CmdStop"], [True])
	time.sleep(0.5)
	system.tag.writeBlocking(["[default]CmdStop"], [False])
```

**Reset:**
```python
def runAction(self, event):
	import time
	system.tag.writeBlocking(["[default]CmdReset"], [True])
	time.sleep(0.5)
	system.tag.writeBlocking(["[default]CmdReset"], [False])
```

**Manual Fill:**
```python
def runAction(self, event):
	import time
	system.tag.writeBlocking(["[default]CmdManFill"], [True])
	time.sleep(0.5)
	system.tag.writeBlocking(["[default]CmdManFill"], [False])
```

**Manual Drain:**
```python
def runAction(self, event):
	import time
	system.tag.writeBlocking(["[default]CmdManDrain"], [True])
	time.sleep(0.5)
	system.tag.writeBlocking(["[default]CmdManDrain"], [False])
```

> **Important:** Use `import time` + `time.sleep(0.5)` — not `system.util.sleep()`. The PLC scan cycle is 20ms; 500ms gives the PLC 25 scan cycles to detect the rising edge on the R_TRIG function block. The True→False pulse pattern is required because all command inputs use edge detection.

### 6.4 Add status indicators

Drag **Label** components for each status indicator. Bind the `text` property using an **Expression** binding (not Tag):

**System status:**
```
if({[default]SysRunning}, "RUNNING", "STOPPED")
```

**Fault status:**
```
if({[default]SysFault}, "FAULT", "OK")
```

**Mode:**
```
if({[default]ModeFill}, "FILLING", if({[default]ModeDrain}, "DRAINING", "IDLE"))
```

For color, bind `style.backgroundColor` with an Expression:
```
if({[default]SysRunning}, "#00CC00", "#888888")
if({[default]SysFault}, "#FF0000", "#00CC00")
```

### 6.5 Test the view

1. Save the project (Ctrl+S)
2. Switch to **Preview mode**
3. Press **Start** — TankLevel should climb from 50 toward 90, then automatically switch to draining, cycling continuously
4. Press **Stop** to halt the cycle

---

## Troubleshooting

**Compilation fails with `undefined reference to MAIN_init__`:**
`POUS.c` is not being compiled. Apply the `compile.sh` modification in Phase 2.2.

**Modbus shows "requested device id does not exist: 0":**
Apply the `simple_modbus.py` modification in Phase 2.2.

**Tags show Bad quality in Ignition:**
- Verify `TcpTestSucceeded: True` from `Test-NetConnection -ComputerName 127.0.0.1 -Port 502`
- Verify the OpenPLC Runtime terminal shows `[MODBUS_SLAVE] Server listening on 0.0.0.0:502`
- Verify OPC Item Path is typed manually (e.g., `[OpenPLC]HR1`), not browsed

**TankLevel shows 0 instead of 50:**
Verify `[OpenPLC]HR1` (not HR0) is the item path. HR1 = Modbus register address 0 (Ignition uses 1-based addressing).

**Button writes don't affect PLC:**
Use `time.sleep(0.5)` between writes. `system.util.sleep()` may not reliably block in Perspective event scripts. 0.5 seconds ensures the PLC completes at least one scan cycle between the True and False writes.

**Runtime won't start PLC after upload (START:ERROR):**
Re-upload the ZIP and check compilation status returns `SUCCESS` before calling start-plc.
