import csv
import shutil
import subprocess
from collections import Counter
from pathlib import Path

TERMINAL_EXE = r"C:\Program Files\MetaTrader 5\terminal64.exe"
AGENT_ROOT = Path(r"C:\Users\VICTUS\AppData\Roaming\MetaQuotes\Tester\D0E8209F77C8CF37AD8BF550E51FF075\Agent-127.0.0.1-3000")
AGENT_FILES = AGENT_ROOT / "MQL5" / "Files" / "XAUUSD_Phase4"
AGENT_LOGS = AGENT_ROOT / "logs"

P4_ROOT = Path(r"d:\algobot\Phase4")
CFG_DIR = P4_ROOT / "Config"
BT_DIR = P4_ROOT / "Backtests"


def run_test(rid: str, from_d: str, to_d: str, inputs: dict):
    if AGENT_FILES.exists():
        shutil.rmtree(AGENT_FILES, ignore_errors=True)
    lines = [
        "[Tester]",
        r"Expert=Phase4\Experts\XAUUSD_QuickScalpingEA.ex5",
        "Symbol=XAUUSD",
        "Period=M1",
        "Optimization=0",
        "Model=4",
        f"FromDate={from_d}",
        f"ToDate={to_d}",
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

    print(f"\n>>> Running {rid} ({from_d}->{to_d}) ...", flush=True)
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
    avgw = round(gp / wins, 2) if wins else 0.0
    avgl = round(-gl / losses, 2) if losses else 0.0

    trades = list(csv.DictReader((dest / "trades.csv").open(encoding="utf-8", errors="ignore"))) if (dest / "trades.csv").exists() else []
    cr = Counter(t["CloseReason"] for t in trades)
    maxdd = 0.0
    raw = (dest / "agent.log").read_bytes()
    txt = raw.decode("utf-16-le", errors="ignore") if b"\x00" in raw[:400] else raw.decode("utf-8", errors="ignore")
    last_chunk = txt.split("testing of Experts\\")[-1]
    for ln in last_chunk.splitlines():
        if "Max Floating DD (Money):" in ln:
            maxdd = float(ln.split(":")[-1].strip())

    print(f"  Acc={len(fin)} Rej={rej} ({wins}W/{losses}L, WR={wr}%) | AvgW=+${avgw} AvgL=${avgl} | {dict(cr)}")
    print(f"  Net=${net:.2f} | PF={pf} | MaxDD=${maxdd:.2f}", flush=True)
    return net


if __name__ == "__main__":
    base = {
        "ExecutionMode": "0||0||0||1||N",
        "AllowRealAccountExecution": False,
        "TradesPerBatch": "3||0||0||0||N",
        "MaxActiveBaskets": "1||0||0||0||N",
        "UseFixedLotPerTrade": True,
        "FixedLotPerTrade": "0.01||0||0||0||N",
        "TotalBasketRiskBudgetMoney": "25.0||0||0||0||N",
        "ProtectiveSL_ATRMult": "0.0||0||0||0||N",
        "CatastrophicSafetyTPMult": "0.0||0||0||0||N",
        "MaxBasketHoldMinutes": "60||0||0||0||N",
        "CooldownMinutesAfterBasket": "5||0||0||0||N",
        "MaxBatchesPerDay": "0||0||0||0||N",
        "EnableMaxDailyLoss": True,
        "MaxDailyLossMoney": "100.0||0||0||0||N",
        "MaximumConsecutiveLosses": "1000||0||0||0||N",
        "CommissionPerLotRoundTrip": "7.0||0||0||0||N",
        "MinM1ATRPrice": "0.40||0||0||0||N",
        "MinM1BodyRatio": "0.40||0||0||0||N",
        "MaxAllowedSpreadPoints": "35.0||0||0||0||N",
    }

    # 1. 250 pts (1:1 -> +$8.00 / -$8.00 with $2.50 SL + comm margin across 3x0.01) Simultaneous Basket OOS
    run_test("p4_scalp_250_1to1_oos", "2026.09.01", "2026.12.18", {
        **base,
        "ScalpStyle": "0||0||0||1||N",
        "MinProtectiveSLPrice": "2.50||0||0||0||N",
        "BasketNetProfitTargetMoney": "8.00||0||0||0||N",
        "MaxBasketLossMoney": "8.00||0||0||0||N",
    })

    # 2. 350 pts (1:1 -> +$11.00 / -$11.00 across 3x0.01) Simultaneous Basket OOS
    run_test("p4_scalp_350_1to1_oos", "2026.09.01", "2026.12.18", {
        **base,
        "ScalpStyle": "0||0||0||1||N",
        "MinProtectiveSLPrice": "3.50||0||0||0||N",
        "BasketNetProfitTargetMoney": "11.00||0||0||0||N",
        "MaxBasketLossMoney": "11.00||0||0||0||N",
    })

    # 3. 300 pts (1:1 -> $3/trade, $9.50 basket) Staggered LIFO (30s) OOS
    run_test("p4_scalp_300_lifo_oos", "2026.09.01", "2026.12.18", {
        **base,
        "ScalpStyle": "1||0||0||1||N",
        "StaggerSecondsBetweenTrades": "30||0||0||0||N",
        "LIFOTriggerPoints": "300.0||0||0||0||N",
        "MinLIFOTriggerNetMoney": "2.90||0||0||0||N",
        "MinUnwindLegNetMoney": "1.00||0||0||0||N",
        "MinProtectiveSLPrice": "3.00||0||0||0||N",
        "BasketNetProfitTargetMoney": "9.50||0||0||0||N",
        "MaxBasketLossMoney": "9.50||0||0||0||N",
    })

    # 4. 300 pts (1:1) Simultaneous Basket + Quality Filter (ATR>=0.80, Body>=0.55) OOS
    run_test("p4_scalp_300_filt_oos", "2026.09.01", "2026.12.18", {
        **base,
        "ScalpStyle": "0||0||0||1||N",
        "MinProtectiveSLPrice": "3.00||0||0||0||N",
        "BasketNetProfitTargetMoney": "9.50||0||0||0||N",
        "MaxBasketLossMoney": "9.50||0||0||0||N",
        "MinM1ATRPrice": "0.80||0||0||0||N",
        "MinM1BodyRatio": "0.55||0||0||0||N",
    })
