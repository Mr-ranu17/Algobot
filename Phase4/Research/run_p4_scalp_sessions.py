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


def run_test(rid: str, period: str, from_date: str, to_date: str, inputs: dict):
    if AGENT_FILES.exists():
        shutil.rmtree(AGENT_FILES, ignore_errors=True)
    lines = [
        "[Tester]",
        r"Expert=Phase4\Experts\XAUUSD_QuickScalpingEA.ex5",
        "Symbol=XAUUSD",
        f"Period={period}",
        "Optimization=0",
        "Model=4",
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

    print(f"\n>>> Running {rid} ({period} {from_date}->{to_date}) ...", flush=True)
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
    gp = sum(x for x in pls if x > 0)
    gl = sum(-x for x in pls if x < 0)
    net = sum(pls)
    pf = round(gp / gl, 2) if gl > 0 else 0.0
    wr = round(wins / len(fin) * 100, 2) if fin else 0.0
    avgw = round(gp / wins, 2) if wins else 0.0
    avgl = round(-gl / losses, 2) if losses else 0.0

    trades = list(csv.DictReader((dest / "trades.csv").open(encoding="utf-8", errors="ignore"))) if (dest / "trades.csv").exists() else []
    cr = Counter(t["CloseReason"] for t in trades)
    avg_spr = round(sum(float(t["EntrySpreadPoints"]) for t in trades) / len(trades), 1) if trades else 0.0
    maxdd = 0.0
    if (dest / "agent.log").exists():
        raw = (dest / "agent.log").read_bytes()
        txt = raw.decode("utf-16-le", errors="ignore") if b"\x00" in raw[:400] else raw.decode("utf-8", errors="ignore")
        last_chunk = txt.split("testing of Experts\\")[-1]
        for ln in last_chunk.splitlines():
            if "Max Floating DD (Money):" in ln:
                maxdd = float(ln.split(":")[-1].strip())

    exp = round(net / len(fin), 3) if fin else 0.0
    print(f"  Grps={len(fin)} (Trades={len(trades)}) Rej={rej} ({wins}W/{losses}L, WR={wr}%) | AvgSpr={avg_spr}pt | AvgW=+${avgw} AvgL=${avgl} | {dict(cr)}", flush=True)
    print(f"  Net=${net:.2f} | Exp=${exp}/grp | PF={pf} | MaxDD=${maxdd:.2f}", flush=True)
    return {"rid": rid, "grps": len(fin), "trades": len(trades), "rej": rej, "wr": wr, "avg_spr": avg_spr, "net": net, "exp": exp, "pf": pf, "maxdd": maxdd, "period": period, "inputs": inputs}


if __name__ == "__main__":
    import sys
    only = set(sys.argv[1:])
    sync_and_compile()

    # Session filter presets (MetaQuotes-Demo EET Server Time -> IST mapping):
    # Window 1 (London Open ~13:30-17:30 IST = 08:00-12:00 UTC) -> EET UTC+2: 10:00-14:00 (DST UTC+3: 11:00-15:00)
    # Window 2 (London/NY Overlap ~18:30-22:30 IST = 13:00-17:00 UTC) -> EET UTC+2: 15:00-19:00 (DST UTC+3: 16:00-20:00)
    SESS_BOTH_EET2 = {
        "EnableSessionFilter": True,
        "EnableLondonSession": True,
        "LondonStartHour": "10||0||0||23||N",
        "LondonStartMinute": "0||0||0||59||N",
        "LondonEndHour": "14||0||0||23||N",
        "LondonEndMinute": "0||0||0||59||N",
        "EnableOverlapSession": True,
        "OverlapStartHour": "15||0||0||23||N",
        "OverlapStartMinute": "0||0||0||59||N",
        "OverlapEndHour": "19||0||0||23||N",
        "OverlapEndMinute": "0||0||0||59||N",
    }
    SESS_LON_EET2 = {**SESS_BOTH_EET2, "EnableLondonSession": True, "EnableOverlapSession": False}
    SESS_OVL_EET2 = {**SESS_BOTH_EET2, "EnableLondonSession": False, "EnableOverlapSession": True}
    SESS_BOTH_EET3 = {
        "EnableSessionFilter": True,
        "EnableLondonSession": True,
        "LondonStartHour": "11||0||0||23||N",
        "LondonStartMinute": "0||0||0||59||N",
        "LondonEndHour": "15||0||0||23||N",
        "LondonEndMinute": "0||0||0||59||N",
        "EnableOverlapSession": True,
        "OverlapStartHour": "16||0||0||23||N",
        "OverlapStartMinute": "0||0||0||59||N",
        "OverlapEndHour": "20||0||0||23||N",
        "OverlapEndMinute": "0||0||0||59||N",
    }

    ind_base = {
        "ExecutionMode": "0||0||0||1||N",
        "AllowRealAccountExecution": False,
        "ScalpStyle": "2||0||0||2||N",
        "MinTradesPerBatch": "1||0||0||0||N",
        "TradesPerBatch": "1||0||0||0||N",
        "UseFixedLotPerTrade": True,
        "FixedLotPerTrade": "0.01||0||0||0||N",
        "TotalBasketRiskBudgetMoney": "25.0||0||0||0||N",
        "IndividualRiskRewardRatio": "3.0||0||0||0||N",
        "BasketNetProfitTargetMoney": "4.50||0||0||0||N",
        "MaxBasketLossMoney": "25.0||0||0||0||N",
        "ProtectiveSL_ATRMult": "0.0||0||0||0||N",
        "CatastrophicSafetyTPMult": "0.0||0||0||0||N",
        "MaxBasketHoldMinutes": "15||0||0||0||N",
        "CooldownMinutesAfterBasket": "0||0||0||0||N",
        "MaxBatchesPerDay": "0||0||0||0||N",
        "EnableMaxDailyLoss": True,
        "MaxDailyLossMoney": "100.0||0||0||0||N",
        "MaximumConsecutiveLosses": "1000||0||0||0||N",
        "CommissionPerLotRoundTrip": "7.0||0||0||0||N",
        "MinM1BodyRatio": "0.40||0||0||0||N",
        "MaxAllowedSpreadPoints": "35.0||0||0||0||N",
    }

    bsk_base = {
        **ind_base,
        "ScalpStyle": "0||0||0||1||N",
        "MinTradesPerBatch": "3||0||0||0||N",
        "TradesPerBatch": "3||0||0||0||N",
        "MaxActiveBaskets": "1||0||0||0||N",
        "BiasTimeframe": "15||0||0||49153||N",
        "EntryTimeframe": "5||0||0||49153||N",
        "MinM1ATRPrice": "1.00||0||0||0||N",
        "MinProtectiveSLPrice": "3.00||0||0||0||N",
        "MaxBasketHoldMinutes": "120||0||0||0||N",
        "CooldownMinutesAfterBasket": "5||0||0||0||N",
    }

    results = []
    # A. Individual 1:3 — Combined London + Overlap (EET UTC+2)
    results.append(run_test("p4_sess2_ind_m1_s150_c1", "M1", "2026.09.01", "2026.12.18", {
        **ind_base, **SESS_BOTH_EET2,
        "BiasTimeframe": "5||0||0||49153||N", "EntryTimeframe": "1||0||0||49153||N",
        "MaxActiveBaskets": "1||0||0||0||N", "MinM1ATRPrice": "0.40||0||0||0||N", "MinProtectiveSLPrice": "1.50||0||0||0||N",
    }))
    results.append(run_test("p4_sess2_ind_m1_s250_c1", "M1", "2026.09.01", "2026.12.18", {
        **ind_base, **SESS_BOTH_EET2,
        "BiasTimeframe": "5||0||0||49153||N", "EntryTimeframe": "1||0||0||49153||N",
        "MaxActiveBaskets": "1||0||0||0||N", "MinM1ATRPrice": "0.40||0||0||0||N", "MinProtectiveSLPrice": "2.50||0||0||0||N",
    }))
    results.append(run_test("p4_sess2_ind_m5_s150_c1", "M5", "2026.09.01", "2026.12.18", {
        **ind_base, **SESS_BOTH_EET2,
        "BiasTimeframe": "15||0||0||49153||N", "EntryTimeframe": "5||0||0||49153||N",
        "MaxActiveBaskets": "1||0||0||0||N", "MinM1ATRPrice": "1.00||0||0||0||N", "MinProtectiveSLPrice": "1.50||0||0||0||N",
    }))
    results.append(run_test("p4_sess2_ind_m5_s250_c3", "M5", "2026.09.01", "2026.12.18", {
        **ind_base, **SESS_BOTH_EET2,
        "BiasTimeframe": "15||0||0||49153||N", "EntryTimeframe": "5||0||0||49153||N",
        "MaxActiveBaskets": "3||0||0||0||N", "MinM1ATRPrice": "1.00||0||0||0||N", "MinProtectiveSLPrice": "2.50||0||0||0||N",
    }))

    # B. Separate Session Attribution (London Open Only vs Overlap Only)
    results.append(run_test("p4_sess2_lon_ind_m1_s150", "M1", "2026.09.01", "2026.12.18", {
        **ind_base, **SESS_LON_EET2,
        "BiasTimeframe": "5||0||0||49153||N", "EntryTimeframe": "1||0||0||49153||N",
        "MaxActiveBaskets": "1||0||0||0||N", "MinM1ATRPrice": "0.40||0||0||0||N", "MinProtectiveSLPrice": "1.50||0||0||0||N",
    }))
    results.append(run_test("p4_sess2_ovl_ind_m1_s150", "M1", "2026.09.01", "2026.12.18", {
        **ind_base, **SESS_OVL_EET2,
        "BiasTimeframe": "5||0||0||49153||N", "EntryTimeframe": "1||0||0||49153||N",
        "MaxActiveBaskets": "1||0||0||0||N", "MinM1ATRPrice": "0.40||0||0||0||N", "MinProtectiveSLPrice": "1.50||0||0||0||N",
    }))
    results.append(run_test("p4_sess2_lon_ind_m5_s250", "M5", "2026.09.01", "2026.12.18", {
        **ind_base, **SESS_LON_EET2,
        "BiasTimeframe": "15||0||0||49153||N", "EntryTimeframe": "5||0||0||49153||N",
        "MaxActiveBaskets": "3||0||0||0||N", "MinM1ATRPrice": "1.00||0||0||0||N", "MinProtectiveSLPrice": "2.50||0||0||0||N",
    }))
    results.append(run_test("p4_sess2_ovl_ind_m5_s250", "M5", "2026.09.01", "2026.12.18", {
        **ind_base, **SESS_OVL_EET2,
        "BiasTimeframe": "15||0||0||49153||N", "EntryTimeframe": "5||0||0||49153||N",
        "MaxActiveBaskets": "3||0||0||0||N", "MinM1ATRPrice": "1.00||0||0||0||N", "MinProtectiveSLPrice": "2.50||0||0||0||N",
    }))

    # C. EET+3 DST sensitivity check
    results.append(run_test("p4_sess2_dst3_ind_m5_s250", "M5", "2026.09.01", "2026.12.18", {
        **ind_base, **SESS_BOTH_EET3,
        "BiasTimeframe": "15||0||0||49153||N", "EntryTimeframe": "5||0||0||49153||N",
        "MaxActiveBaskets": "3||0||0||0||N", "MinM1ATRPrice": "1.00||0||0||0||N", "MinProtectiveSLPrice": "2.50||0||0||0||N",
    }))

    # D. M5 Basket 1:1, 1:1.5, H1+M5 1:1, and LIFO inside Combined Sessions
    results.append(run_test("p4_sess2_bsk_m5_1to1", "M5", "2026.09.01", "2026.12.18", {
        **bsk_base, **SESS_BOTH_EET2,
        "BasketNetProfitTargetMoney": "9.50||0||0||0||N",
        "MaxBasketLossMoney": "9.50||0||0||0||N",
    }))
    results.append(run_test("p4_sess2_bsk_m5_rr15", "M5", "2026.09.01", "2026.12.18", {
        **bsk_base, **SESS_BOTH_EET2,
        "BasketNetProfitTargetMoney": "13.50||0||0||0||N",
        "MaxBasketLossMoney": "9.50||0||0||0||N",
        "MaxBasketHoldMinutes": "180||0||0||0||N",
    }))
    results.append(run_test("p4_sess2_bsk_m5_h1_1to1", "M5", "2026.09.01", "2026.12.18", {
        **bsk_base, **SESS_BOTH_EET2,
        "BiasTimeframe": "16385||0||0||49153||N",
        "BasketNetProfitTargetMoney": "9.50||0||0||0||N",
        "MaxBasketLossMoney": "9.50||0||0||0||N",
    }))
    if not only or "p4_sess2_lifo_m5_300" in only:
        results.append(run_test("p4_sess2_lifo_m5_300", "M5", "2026.09.01", "2026.12.18", {
            **bsk_base, **SESS_BOTH_EET2,
            "ScalpStyle": "1||0||0||1||N",
            "MinTradesPerBatch": "3||0||0||0||N",
            "TradesPerBatch": "3||0||0||0||N",
            "MaxTradesPerBatch": "3||0||0||0||N",
            "StaggerSecondsBetweenTrades": "300||0||0||0||N",
            "MinStepPointsBetweenLayers": "0.0||0||0||0||N",
            "LIFOTriggerPoints": "300.0||0||0||0||N",
            "MinLIFOTriggerNetMoney": "2.90||0||0||0||N",
            "MinUnwindLegNetMoney": "1.00||0||0||0||N",
            "StrictContiguousLIFO": True,
            "BasketNetProfitTargetMoney": "9.50||0||0||0||N",
            "MaxBasketLossMoney": "9.50||0||0||0||N",
        }))
    results.append(run_test("p4_sess2_lifo_m1_t45", "M1", "2026.09.01", "2026.12.18", {
        **bsk_base, **SESS_BOTH_EET2,
        "BiasTimeframe": "5||0||0||49153||N",
        "EntryTimeframe": "1||0||0||49153||N",
        "MinM1ATRPrice": "0.40||0||0||0||N",
        "MinProtectiveSLPrice": "1.50||0||0||0||N",
        "ScalpStyle": "1||0||0||1||N",
        "MinTradesPerBatch": "3||0||0||0||N",
        "TradesPerBatch": "5||0||0||0||N",
        "MaxTradesPerBatch": "5||0||0||0||N",
        "StaggerSecondsBetweenTrades": "30||0||0||0||N",
        "MinStepPointsBetweenLayers": "0.0||0||0||0||N",
        "LIFOTriggerPoints": "45.0||0||0||0||N",
        "MinLIFOTriggerNetMoney": "0.35||0||0||0||N",
        "MinUnwindLegNetMoney": "0.10||0||0||0||N",
        "StrictContiguousLIFO": True,
        "BasketNetProfitTargetMoney": "3.00||0||0||0||N",
        "MaxBasketLossMoney": "15.00||0||0||0||N",
        "MaxBasketHoldMinutes": "15||0||0||0||N",
        "CooldownMinutesAfterBasket": "0||0||0||0||N",
    }))

    # If any OOS run turns positive, validate immediately on IS!
    for r in list(results):
        if r["net"] > 0:
            is_rid = r["rid"] + "_IS"
            results.append(run_test(is_rid, r["period"], "2025.12.18", "2026.08.31", r["inputs"]))

    print("\n================ SESSION SUMMARY ================")
    for r in results:
        print(f"{r['rid']:28s} | Grps={r['grps']:4d} | WR={r['wr']:5.2f}% | Net=${r['net']:8.2f} | Exp=${r['exp']:6.3f} | PF={r['pf']:4.2f} | MaxDD=${r['maxdd']:6.2f}")
