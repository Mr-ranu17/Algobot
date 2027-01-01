import csv
import shutil
import subprocess
from pathlib import Path

TERMINAL_EXE = r"C:\Program Files\MetaTrader 5\terminal64.exe"
ME_EXE = r"C:\Program Files\MetaTrader 5\MetaEditor64.exe"
MT5_DATA = Path(r"C:\Users\VICTUS\AppData\Roaming\MetaQuotes\Terminal\D0E8209F77C8CF37AD8BF550E51FF075")
MT5_P4 = MT5_DATA / "MQL5" / "Experts" / "Phase4"
AGENT_ROOT = Path(r"C:\Users\VICTUS\AppData\Roaming\MetaQuotes\Tester\D0E8209F77C8CF37AD8BF550E51FF075\Agent-127.0.0.1-3000")
AGENT_FILES = AGENT_ROOT / "MQL5" / "Files" / "XAUUSD_Phase4"
AGENT_LOGS = AGENT_ROOT / "logs"

P4_ROOT = Path(r"d:\algobot\Phase4")
CFG_DIR = P4_ROOT / "Config"
BT_DIR = P4_ROOT / "Backtests"
LOGS_DIR = P4_ROOT / "Logs"


def sync_and_compile_all():
    for sub in ("Include", "Experts", "Research"):
        shutil.copytree(P4_ROOT / sub, MT5_P4 / sub, dirs_exist_ok=True)
    targets = [
        r"Experts\XAUUSD_EMA50_Phase4EA.mq5",
        r"Experts\XAUUSD_VWAP9EMA_EA.mq5",
        r"Experts\XAUUSD_QuickScalpingEA.mq5",
        r"Research\TestPhase4Core.mq5",
        r"Research\TestPhase4_4Integration.mq5",
        r"Research\TestPhase4_7CrossEA.mq5",
    ]
    for rel in targets:
        src = MT5_P4 / rel
        log = LOGS_DIR / f"compile_final_{Path(rel).stem}.log"
        subprocess.run([ME_EXE, f"/compile:{src}", f"/log:{log}"], check=False)
        raw = log.read_bytes()
        txt = raw.decode("utf-16-le", errors="ignore") if b"\x00" in raw[:400] else raw.decode("utf-8", errors="ignore")
        res_line = [ln.strip() for ln in txt.splitlines() if "Result:" in ln]
        print(f"[Compile] {Path(rel).name:32s} -> {res_line[-1] if res_line else 'NO RESULT'}")
        if "Result: 0 errors, 0 warnings" not in txt:
            raise SystemExit(f"Compilation failed or had warnings on {rel}")


def run_unit_test(rid: str, ex5_rel: str):
    if AGENT_FILES.exists():
        shutil.rmtree(AGENT_FILES, ignore_errors=True)
    ini_path = CFG_DIR / f"{rid}.ini"
    ini_path.write_text("\n".join([
        "[Tester]",
        f"Expert={ex5_rel}",
        "Symbol=XAUUSD",
        "Period=M5",
        "Optimization=0",
        "Model=4",
        "FromDate=2026.12.16",
        "ToDate=2026.12.17",
        "ForwardMode=0",
        "Deposit=3000",
        "Currency=USD",
        "Leverage=500",
        "Visual=0",
        "ShutdownTerminal=1",
        "ReplaceReport=1",
        f"Report={rid}",
    ]) + "\n", encoding="utf-8")
    subprocess.run([TERMINAL_EXE, f"/config:{ini_path}"], check=False)
    logs = sorted(AGENT_LOGS.glob("*.log"), key=lambda p: p.stat().st_mtime, reverse=True)
    raw = logs[0].read_bytes()
    txt = raw.decode("utf-16-le", errors="ignore") if b"\x00" in raw[:400] else raw.decode("utf-8", errors="ignore")
    chunk = txt.split("testing of Experts\\")[-1]
    sums = [ln.strip() for ln in chunk.splitlines() if "Summary:" in ln or "[FAIL]" in ln]
    print(f"[Unit] {rid:26s} -> {' | '.join(sums)}")


def run_vwap_preset_check(rid: str, from_d: str, to_d: str, inputs: dict):
    if AGENT_FILES.exists():
        shutil.rmtree(AGENT_FILES, ignore_errors=True)
    lines = [
        "[Tester]",
        r"Expert=Phase4\Experts\XAUUSD_VWAP9EMA_EA.ex5",
        "Symbol=XAUUSD",
        "Period=M5",
        "Optimization=0",
        "Model=4",
        f"FromDate={from_d}",
        f"ToDate={to_d}",
        "ForwardMode=0",
        "Deposit=3000",
        "Currency=USD",
        "Leverage=500",
        "Visual=0",
        "ShutdownTerminal=1",
        "ReplaceReport=1",
        f"Report={rid}",
        "[TesterInputs]",
    ]
    for k, v in inputs.items():
        if isinstance(v, bool):
            lines.append(f"{k}=" + ("true||false||0||true||N" if v else "false||false||0||true||N"))
        else:
            lines.append(f"{k}={v}")
    ini_path = CFG_DIR / f"{rid}.ini"
    ini_path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    subprocess.run([TERMINAL_EXE, f"/config:{ini_path}"], check=False)
    dest = BT_DIR / rid
    dest.mkdir(parents=True, exist_ok=True)
    if AGENT_FILES.exists():
        for f in AGENT_FILES.rglob("*.csv"):
            shutil.copy2(f, dest / f.name)
    opp = [r for r in csv.DictReader((dest / "opportunities.csv").open(encoding="utf-8", errors="ignore")) if r["ResultClass"] in ("WIN", "LOSS", "BREAKEVEN")]
    w = sum(1 for r in opp if r["ResultClass"] == "WIN")
    pls = [float(r["ActualGroupNetPL"]) for r in opp]
    gp = sum(x for x in pls if x > 0); gl = sum(-x for x in pls if x < 0)
    pf = round(gp / gl, 2) if gl > 0 else 0.0
    print(f"[VWAP] {rid:30s} | Grps={len(opp):3d} ({w}W/{len(opp)-w}L, WR={round(100*w/len(opp),2) if opp else 0}%) | Net=${sum(pls):.2f} | PF={pf}", flush=True)


if __name__ == "__main__":
    sync_and_compile_all()
    run_unit_test("verify_p4_core", r"Phase4\Research\TestPhase4Core.ex5")
    run_unit_test("verify_p4_4_int", r"Phase4\Research\TestPhase4_4Integration.ex5")
    run_unit_test("verify_p4_7_crossea", r"Phase4\Research\TestPhase4_7CrossEA.ex5")

    common = {
        "AllowRealAccountExecution": False,
        "StrategyPreset": "1||0||0||4||N",
        "LotSize": "0.01||0||0||0||N",
        "MaxOpenGroups": "1||0||0||0||N",
        "AllowSimultaneousOpposite": False,
        "EnableMaxDailyLoss": False,
        "MaximumConsecutiveLosses": "1000||0||0||0||N",
        "CommissionPerLotRoundTrip": "7.0||0||0||0||N",
    }
    # Verify Preset 1 exact reproduction (PositionsPerSignal=1) & 3-trade group sizing (PositionsPerSignal=3)
    run_vwap_preset_check("verify_vwap_p1_oos_pos1_pap", "2026.09.01", "2026.12.18", {**common, "ExecutionMode": "0||0||0||1||N", "PositionsPerSignal": "1||0||0||0||N"})
    run_vwap_preset_check("verify_vwap_p1_oos_pos3_pap", "2026.09.01", "2026.12.18", {**common, "ExecutionMode": "0||0||0||1||N", "PositionsPerSignal": "3||0||0||0||N"})
    run_vwap_preset_check("verify_vwap_p1_oos_pos3_brk", "2026.09.01", "2026.12.18", {**common, "ExecutionMode": "1||0||0||1||N", "PositionsPerSignal": "3||0||0||0||N"})
    run_vwap_preset_check("verify_vwap_p1_is_pos3_pap", "2025.12.18", "2026.08.31", {**common, "ExecutionMode": "0||0||0||1||N", "PositionsPerSignal": "3||0||0||0||N"})
