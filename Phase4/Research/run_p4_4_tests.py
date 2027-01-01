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


def sync_and_compile(rel_mq5: str, log_name: str):
    for sub in ("Include", "Experts", "Research"):
        src = P4_ROOT / sub
        dst = MT5_P4 / sub
        if src.exists():
            shutil.copytree(src, dst, dirs_exist_ok=True)
    src_file = MT5_P4 / rel_mq5
    log_file = LOGS_DIR / log_name
    subprocess.run([ME_EXE, f"/compile:{src_file}", f"/log:{log_file}"], check=False)
    raw = log_file.read_bytes()
    txt = raw.decode("utf-16-le", errors="ignore") if b"\x00" in raw[:400] else raw.decode("utf-8", errors="ignore")
    for ln in txt.splitlines()[-6:]:
        if ln.strip():
            print("  [Compile]", ln.strip())


def write_ini(name: str, expert_rel: str, period: str, from_date: str, to_date: str, inputs: dict, model: int = 4) -> Path:
    CFG_DIR.mkdir(parents=True, exist_ok=True)
    ini_path = CFG_DIR / f"{name}.ini"
    lines = [
        "[Tester]",
        f"Expert={expert_rel}",
        "Symbol=XAUUSD",
        f"Period={period}",
        "Optimization=0",
        f"Model={model}",
        f"FromDate={from_date}",
        f"ToDate={to_date}",
        "ForwardMode=0",
        "Deposit=3000",
        "Currency=USD",
        "ProfitInPips=0",
        "Leverage=500",
        "ExecutionMode=0",
        "OptimizationCriterion=0",
        "Visual=0",
        "ShutdownTerminal=1",
        "ReplaceReport=1",
        f"Report={name}",
        "[TesterInputs]",
    ]
    for k, v in inputs.items():
        if isinstance(v, bool):
            sval = "true||false||0||true||N" if v else "false||false||0||true||N"
        else:
            sval = str(v)
        lines.append(f"{k}={sval}")
    ini_path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    return ini_path


def run_tester(name: str, expert_rel: str, period: str, from_date: str, to_date: str, inputs: dict):
    if AGENT_FILES.exists():
        shutil.rmtree(AGENT_FILES, ignore_errors=True)
    ini_path = write_ini(name, expert_rel, period, from_date, to_date, inputs)
    print(f"\n>>> Running {name} ({period} {from_date}->{to_date}) ...", flush=True)
    subprocess.run([TERMINAL_EXE, f"/config:{ini_path}"], check=False)

    dest = BT_DIR / name
    dest.mkdir(parents=True, exist_ok=True)
    if AGENT_FILES.exists():
        for f in AGENT_FILES.rglob("*.csv"):
            shutil.copy2(f, dest / f.name)
    if AGENT_LOGS.exists():
        logs = sorted(AGENT_LOGS.glob("*.log"), key=lambda p: p.stat().st_mtime, reverse=True)
        if logs:
            shutil.copy2(logs[0], dest / "agent.log")

    agent_log = dest / "agent.log"
    if agent_log.exists():
        raw = agent_log.read_bytes()
        txt = raw.decode("utf-16-le", errors="ignore") if b"\x00" in raw[:400] else raw.decode("utf-8", errors="ignore")
        for ln in txt.splitlines():
            if any(tok in ln for tok in (
                "[PASS]", "[FAIL]", "Summary:", "Opportunities Total", "Groups Win/Loss",
                "Trades Closed/Open", "Total Gross", "Total Commission", "Total Swap",
                "Total Net P/L", "Expectancy", "Reconciliation", "Max Floating",
                "Final Consecutive", "final balance", "OnTester result", "Deal ", "deal "
            )):
                print(" ", ln.strip())


if __name__ == "__main__":
    sync_and_compile(r"Research\TestPhase4_4Integration.mq5", "compile_TestPhase4_4.log")
    run_tester("p4_4_integration", r"Phase4\Research\TestPhase4_4Integration.ex5",
               "M5", "2026.12.16", "2026.12.17", {})

    # 1. Paper Mode Parity vs Phase 3 Preset 1 OOS
    run_tester("p4_4_ema50_paper_oos", r"Phase4\Experts\XAUUSD_EMA50_Phase4EA.ex5",
               "M5", "2026.09.01", "2026.12.18", {
                   "ExecutionMode": "0||0||0||1||N",
                   "AllowRealAccountExecution": False,
                   "ExperimentPreset": "1||0||0||12||N",
                   "MaximumConsecutiveLosingGroups": "1000||0||0||0||N",
               })

    # 2. Demo Broker Orders Mode Preset 1 OOS
    run_tester("p4_4_ema50_broker_oos", r"Phase4\Experts\XAUUSD_EMA50_Phase4EA.ex5",
               "M5", "2026.09.01", "2026.12.18", {
                   "ExecutionMode": "1||0||0||1||N",
                   "AllowRealAccountExecution": False,
                   "ExperimentPreset": "1||0||0||12||N",
                   "MaximumConsecutiveLosingGroups": "1000||0||0||0||N",
               })

    # 3. Demo Broker Mode Production Circuit Breaker (=3)
    run_tester("p4_4_ema50_broker_prod_cb3", r"Phase4\Experts\XAUUSD_EMA50_Phase4EA.ex5",
               "M5", "2026.09.01", "2026.12.18", {
                   "ExecutionMode": "1||0||0||1||N",
                   "AllowRealAccountExecution": False,
                   "ExperimentPreset": "1||0||0||12||N",
                   "MaximumConsecutiveLosingGroups": "3||0||0||0||N",
               })

    # 4. Broker Mode Margin Rejection Guard
    run_tester("p4_4_ema50_margin_reject", r"Phase4\Experts\XAUUSD_EMA50_Phase4EA.ex5",
               "M5", "2026.12.01", "2026.12.18", {
                   "ExecutionMode": "1||0||0||1||N",
                   "AllowRealAccountExecution": False,
                   "MinFreeMarginReserveMoney": "999999.0||0||0||0||N",
                   "ExperimentPreset": "1||0||0||12||N",
                   "MaximumConsecutiveLosingGroups": "1000||0||0||0||N",
               })

    # 5. Broker Mode Daily Loss Halt Guard
    run_tester("p4_4_ema50_daily_loss_halt", r"Phase4\Experts\XAUUSD_EMA50_Phase4EA.ex5",
               "M5", "2026.12.01", "2026.12.18", {
                   "ExecutionMode": "1||0||0||1||N",
                   "AllowRealAccountExecution": False,
                   "ExperimentPreset": "1||0||0||12||N",
                   "EnableMaxDailyLoss": True,
                   "MaxDailyLossMoney": "5.0||0||0||0||N",
                   "MaximumConsecutiveLosingGroups": "1000||0||0||0||N",
               })
