(* ============================================================
   Tank Fill/Drain Cycle — OpenPLC Structured Text
   IEC 61131-3 compliant

   PROCESS DESCRIPTION:
   Simulates a tank with inlet valve + pump (fill) and outlet
   valve (drain). Auto-cycles between fill and drain on level
   sensors. Manual override available when system is stopped.

   SIMULATION:
   No physical hardware required. Tank level is computed
   internally and written to a Modbus holding register.
   Fill/drain rates: ~18 seconds per phase at 200ms tick rate.

   MODBUS TCP MAP (OpenPLC slave, Ignition master):
   Coil 0  (%QX0.0) InletValve   — Ignition READS
   Coil 1  (%QX0.1) OutletValve  — Ignition READS
   Coil 2  (%QX0.2) Pump         — Ignition READS
   Coil 3  (%QX0.3) SysRunning   — Ignition READS
   Coil 4  (%QX0.4) SysFault     — Ignition READS
   Coil 5  (%QX0.5) ModeFill     — Ignition READS
   Coil 6  (%QX0.6) ModeDrain    — Ignition READS
   Coil 7  (%QX0.7) LvlHighOut   — Ignition READS  (>= 90%)
   Coil 8  (%QX1.0) LvlLowOut    — Ignition READS  (<= 10%)
   Coil 9  (%QX1.1) CmdStart     — Ignition WRITES
   Coil 10 (%QX1.2) CmdStop      — Ignition WRITES
   Coil 11 (%QX1.3) CmdReset     — Ignition WRITES
   Coil 12 (%QX1.4) CmdManFill   — Ignition WRITES
   Coil 13 (%QX1.5) CmdManDrain  — Ignition WRITES
   HR   0  (%QW0)   TankLevel    — Ignition READS   (INT 0-100)
   ============================================================ *)

PROGRAM main
VAR
    InletValve   AT %QX0.0 : BOOL;
    OutletValve  AT %QX0.1 : BOOL;
    Pump         AT %QX0.2 : BOOL;
    SysRunning   AT %QX0.3 : BOOL;
    SysFault     AT %QX0.4 : BOOL;
    ModeFill     AT %QX0.5 : BOOL;
    ModeDrain    AT %QX0.6 : BOOL;
    LvlHighOut   AT %QX0.7 : BOOL;
    LvlLowOut    AT %QX1.0 : BOOL;
    CmdStart     AT %QX1.1 : BOOL;
    CmdStop      AT %QX1.2 : BOOL;
    CmdReset     AT %QX1.3 : BOOL;
    CmdManFill   AT %QX1.4 : BOOL;
    CmdManDrain  AT %QX1.5 : BOOL;
    TankLevel    AT %QW0   : INT;
    SimLevelX10  : INT := 500;
    LevelHigh    : BOOL;
    LevelLow     : BOOL;
    State        : INT := 0;
    StartTrig    : R_TRIG;
    StopTrig     : R_TRIG;
    ResetTrig    : R_TRIG;
    SimTick      : TON;
END_VAR


(* ============================================================
   EDGE DETECTION — must run every scan
   ============================================================ *)
StartTrig(CLK := CmdStart);
StopTrig(CLK  := CmdStop);
ResetTrig(CLK := CmdReset);


(* ============================================================
   SIMULATION TICK — 200ms periodic pulse
   IN = NOT Q creates a self-resetting free-running timer.
   SimTick.Q is TRUE for exactly one scan every 200ms.
   ============================================================ *)
SimTick(IN := NOT SimTick.Q, PT := T#200ms);


(* ============================================================
   TANK PHYSICS SIMULATION
   Runs on each 200ms tick.
   Fill:  +1% per tick  (0% to 90% in ~18 s)
   Drain: -1% per tick  (90% to 10% in ~16 s)
   ============================================================ *)
IF SimTick.Q THEN
    IF InletValve AND Pump AND (NOT OutletValve) THEN
        (* Filling — cap at full *)
        IF SimLevelX10 < 1000 THEN
            SimLevelX10 := SimLevelX10 + 10;
        END_IF;
    ELSIF OutletValve AND (NOT InletValve) AND (NOT Pump) THEN
        (* Draining — floor at empty *)
        IF SimLevelX10 > 0 THEN
            SimLevelX10 := SimLevelX10 - 10;
        END_IF;
    END_IF;
END_IF;

(* Publish level to Modbus register (integer percent) *)
TankLevel := SimLevelX10 / 10;

(* Derive level sensor states from simulation *)
LevelHigh  := (SimLevelX10 >= 900);    (* high-level switch trips at 90% *)
LevelLow   := (SimLevelX10 <= 100);    (* low-level switch trips at 10%  *)

(* Publish sensor states to Modbus coils *)
LvlHighOut := LevelHigh;
LvlLowOut  := LevelLow;


(* ============================================================
   FAULT DETECTION
   Both sensors active simultaneously = sensor failure / overflow.
   Fault latches until manually reset.
   ============================================================ *)
IF LevelHigh AND LevelLow THEN
    SysFault := TRUE;
END_IF;

(* Reset only allowed when sensor state is unambiguous *)
IF ResetTrig.Q AND NOT (LevelHigh AND LevelLow) THEN
    SysFault := FALSE;
END_IF;


(* ============================================================
   STATE MACHINE
   Runs every scan (every 20ms). Only one branch executes per scan
   based on the current value of State. Like a switch/case statement.
   ============================================================ *)

(* ---- FAULT: checked first, highest priority ---- *)
(* If anything went wrong, this overrides all other states.   *)
(* Shuts everything off immediately regardless of State value. *)
IF SysFault THEN
    InletValve  := FALSE;   (* close inlet — stop water coming in  *)
    OutletValve := FALSE;   (* close outlet — stop water going out *)
    Pump        := FALSE;   (* turn off pump motor                 *)
    SysRunning  := FALSE;   (* tell Ignition the system is no longer running *)
    ModeFill    := FALSE;   (* clear the FILL status indicator on the dashboard *)
    ModeDrain   := FALSE;   (* clear the DRAIN status indicator on the dashboard *)
    State       := 0;       (* go back to Idle so we start fresh once fault is cleared *)

(* ---- STATE 0: IDLE ---- *)
(* System is stopped. Nothing moves. PLC waits for operator to press Start. *)
ELSIF State = 0 THEN
    InletValve  := FALSE;   (* everything off while idle *)
    OutletValve := FALSE;
    Pump        := FALSE;
    ModeFill    := FALSE;   (* neither mode indicator is lit *)
    ModeDrain   := FALSE;

    IF StartTrig.Q THEN     (* operator pressed Start in Ignition *)
        SysRunning := TRUE; (* tell Ignition the system is now running *)
        (* Pick the first mode based on current level.          *)
        (* No point filling if the tank is already 90%+ full.  *)
        IF NOT LevelHigh THEN
            State := 1;     (* tank below 90% — start by filling *)
        ELSE
            State := 2;     (* tank already at 90%+ — start by draining *)
        END_IF;
    END_IF;

    IF StopTrig.Q THEN      (* operator pressed Stop while already idle — clear the running flag *)
        SysRunning := FALSE;
    END_IF;

(* ---- STATE 1: FILLING ---- *)
(* PLC is actively filling the tank.                                         *)
(* Inlet valve + pump push water in. Outlet stays closed so nothing drains.  *)
ELSIF State = 1 THEN
    ModeFill    := TRUE;    (* light up the FILL indicator on the dashboard *)
    ModeDrain   := FALSE;
    InletValve  := TRUE;    (* open inlet valve — allow water in *)
    Pump        := TRUE;    (* run pump — push water into tank   *)
    OutletValve := FALSE;   (* keep outlet closed — nothing drains while filling *)

    IF StopTrig.Q THEN      (* operator pressed Stop — abort fill, go back to Idle *)
        SysRunning := FALSE;
        State      := 0;
    ELSIF LevelHigh THEN    (* tank hit 90% — high sensor tripped, time to drain *)
        State := 2;
    END_IF;

(* ---- STATE 2: DRAINING ---- *)
(* PLC is actively draining the tank.                                        *)
(* Outlet valve open lets water flow out. Inlet + pump stay off.             *)
ELSIF State = 2 THEN
    ModeFill    := FALSE;
    ModeDrain   := TRUE;    (* light up the DRAIN indicator on the dashboard *)
    InletValve  := FALSE;   (* close inlet — no new water while draining *)
    Pump        := FALSE;   (* pump off — nothing to push *)
    OutletValve := TRUE;    (* open outlet valve — let water flow out by gravity *)

    IF StopTrig.Q THEN      (* operator pressed Stop — abort drain, go back to Idle *)
        SysRunning := FALSE;
        State      := 0;
    ELSIF LevelLow THEN     (* tank hit 10% — low sensor tripped, time to fill again *)
        State := 1;
    END_IF;

END_IF;


(* ============================================================
   MANUAL OVERRIDES
   Available only when system is stopped and no active fault.
   Held commands keep actuators energized (momentary not needed).
   ============================================================ *)
IF NOT SysRunning AND NOT SysFault THEN
    IF CmdManFill THEN
        InletValve  := TRUE;
        Pump        := TRUE;
        OutletValve := FALSE;
    ELSIF CmdManDrain THEN
        InletValve  := FALSE;
        Pump        := FALSE;
        OutletValve := TRUE;
    ELSE
        (* No manual command — ensure actuators are off in idle *)
        InletValve  := FALSE;
        OutletValve := FALSE;
        Pump        := FALSE;
    END_IF;
END_IF;


(* ============================================================
   SAFETY INTERLOCKS (final overrides — run last every scan)
   These catch any logic path that would create an unsafe state.
   ============================================================ *)

(* INTERLOCK 1: Pump cannot run with outlet valve open *)
IF OutletValve AND Pump THEN
    Pump := FALSE;
END_IF;

(* INTERLOCK 2: Both valves cannot be open simultaneously *)
IF InletValve AND OutletValve THEN
    InletValve  := FALSE;
    OutletValve := FALSE;
    SysFault    := TRUE;    (* latch fault — this state is physically impossible *)
END_IF;

END_PROGRAM