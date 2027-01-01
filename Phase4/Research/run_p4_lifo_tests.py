import csv
import shutil
import subprocess
from collections import Counter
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


def sync_and_compile():
    for sub in ("Include", "Experts"):
        shutil.copytree(P4_ROOT / sub, MT5_P4 / sub, dirs_exist_ok=True)
    src = MT5_P4 / "Experts" / "XAUUSD_QuickScalpingEA.mq5"
    log = LOGS_DIR / "compile_XAUUSD_QuickScalpingEA.log"
    subprocess.run([ME_EXE, f"/compile:{src}", f"/log:{log}"], check=False)
    raw = log.read_bytes()
    txt = raw.decode("utf-16-le", errors="ignore") if b"\x00" in raw[:400] else raw.decode("utf-8", errors="ignore")
    for ln in txt.splitlines()[-6:]:
        if ln.strip():
            print("[Compile]", ln.strip())
    if "Result: 0 errors" not in txt:
        raise SystemExit("Compilation failed!")


def run_test(rid: str, inputs: dict):
    if AGENT_FILES.exists():
        shutil.rmtree(AGENT_FILES, ignore_errors=True)
    lines = [
        "[Tester]",
        r"Expert=Phase4\Experts\XAUUSD_QuickScalpingEA.ex5",
        "Symbol=XAUUSD",
        "Period=M1",
        "Optimization=0",
        "Model=4",
        "FromDate=2026.09.01",
        "ToDate=2026.12.18",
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

    print(f"\n>>> Running {rid} ...", flush=True)
    subprocess.run([TERMINAL_EXE, f"/config:{ini_path}"], check=False)

    dest = BT_DIR / rid
    dest.mkdir(parents=True, exist_ok=True)
    if AGENT_FILES.exists():
        for f in AGENT_FILES.rglob("*.csv"):
            shutil.copy2(f, dest / f.name)
    if AGENT_LOGS.exists():
        logs = sorted(AGENT_LOGS.glob("*.log"), key=lambda p: p.stat().st_mtime, reverse=True)
        if logs:
            shutil.copy2(logs[0], dest / "agent.log")

    opp = list(csv.DictReader((dest / "opportunities.csv").open(encoding="utf-8", errors="ignore"))) if (dest / "opportunities.csv").exists() else []
    fin = [r for r in opp if r["ResultClass"] in ("WIN", "LOSS", "BREAKEVEN")]
    rej = sum(1 for r in opp if r["ResultClass"] == "REJECTED")
    wins = sum(1 for r in fin if r["ResultClass"] == "WIN")
    losses = sum(1 for r in fin if r["ResultClass"] == "LOSS")
    pls = [float(r["ActualGroupNetPL"]) for r in fin if r.get("ActualGroupNetPL")]
    gp = sum(x for x in pls if x > 0); gl = sum(-x for x in pls if x < 0); net = sum(pls)
    pf = round(gp / gl, 2) if gl > 0 else 0.0
    wr = round(wins / len(fin) * 100, 2) if fin else 0.0

    trades = list(csv.DictReader((dest / "trades.csv").open(encoding="utf-8", errors="ignore"))) if (dest / "trades.csv").exists() else []
    cr = Counter(t["CloseReason"] for t in trades)
    maxdd = 0.0
    raw = (dest / "agent.log").read_bytes()
    txt = raw.decode("utf-16-le", errors="ignore") if b"\x00" in raw[:400] else raw.decode("utf-8", errors="ignore")
    last_chunk = txt.split("testing of Experts\\")[-1]
    for ln in last_chunk.splitlines():
        if "Max Floating DD (Money):" in ln:
            maxdd = float(ln.split(":")[-1].strip())

    print(f"  Opps Acc={len(fin)} Rej={rej} ({wins}W/{losses}L, WR={wr}%) | Trades={len(trades)} {dict(cr)}")
    print(f"  Net=${net:.2f} | PF={pf} | MaxDD=${maxdd:.2f}", flush=True)


if __name__ == "__main__":
    sync_and_compile()
    common = {
        "AllowRealAccountExecution": False,
        "ScalpStyle": "1||0||0||1||N",
        "TradesPerBatch": "5||0||0||0||N",
        "MaxActiveBaskets": "1||0||0||0||N",
        "UseFixedLotPerTrade": True,
        "FixedLotPerTrade": "0.01||0||0||0||N",
        "TotalBasketRiskBudgetMoney": "40.0||0||0||0||N",
        "BasketNetProfitTargetMoney": "5.0||0||0||0||N",
        "MaxBasketLossMoney": "35.0||0||0||0||N",
        "ProtectiveSL_ATRMult": "2.5||0||0||0||N",
        "MinProtectiveSLPrice": "1.5||0||0||0||N",
        "MaxBasketHoldMinutes": "20||0||0||0||N",
        "CooldownMinutesAfterBasket": "0||0||0||0||N",
        "MaxBatchesPerDay": "0||0||0||0||N",
        "StaggerSecondsBetweenTrades": "20||0||0||0||N",
        "MinStepPointsBetweenLayers": "0.0||0||0||0||N",
        "StrictContiguousLIFO": True,
        "EnableMaxDailyLoss": True,
        "MaxDailyLossMoney": "100.0||0||0||0||N",
        "MaximumConsecutiveLosses": "1000||0||0||0||N",
        "CommissionPerLotRoundTrip": "7.0||0||0||0||N",
    }

    run_test("p4_lifo_t25_oos", {**common, "ExecutionMode": "0||0||0||1||N", "LIFOTriggerPoints": "25.0||0||0||0||N", "MinLIFOTriggerNetMoney": "0.05||0||0||0||N", "MinUnwindLegNetMoney": "0.02||0||0||0||N"})
    run_test("p4_lifo_t45_oos", {**common, "ExecutionMode": "0||0||0||1||N", "LIFOTriggerPoints": "45.0||0||0||0||N", "MinLIFOTriggerNetMoney": "0.20||0||0||0||N", "MinUnwindLegNetMoney": "0.05||0||0||0||N"})
    run_test("p4_lifo_t70_oos", {**common, "ExecutionMode": "0||0||0||1||N", "LIFOTriggerPoints": "70.0||0||0||0||N", "MinLIFOTriggerNetMoney": "0.40||0||0||0||N", "MinUnwindLegNetMoney": "0.10||0||0||0||N"})
    run_test("p4_lifo_t45_broker_oos", {**common, "ExecutionMode": "1||0||0||1||N", "LIFOTriggerPoints": "45.0||0||0||0||N", "MinLIFOTriggerNetMoney": "0.20||0||0||0||N", "MinUnwindLegNetMoney": "0.05||0||0||0||N"})
