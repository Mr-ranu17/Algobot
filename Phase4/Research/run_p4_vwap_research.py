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
    src = MT5_P4 / "Experts" / "XAUUSD_VWAP9EMA_EA.mq5"
    log = LOGS_DIR / "compile_XAUUSD_VWAP9EMA_EA.log"
    subprocess.run([ME_EXE, f"/compile:{src}", f"/log:{log}"], check=False)
    raw = log.read_bytes()
    txt = raw.decode("utf-16-le", errors="ignore") if b"\x00" in raw[:400] else raw.decode("utf-8", errors="ignore")
    for ln in txt.splitlines()[-8:]:
        if ln.strip():
            print("[Compile]", ln.strip())
    if "Result: 0 errors" not in txt:
        raise SystemExit("Compilation failed!")


def run_test(rid: str, period: str, from_date: str, to_date: str, inputs: dict):
    if AGENT_FILES.exists():
        shutil.rmtree(AGENT_FILES, ignore_errors=True)
    lines = [
        "[Tester]",
        r"Expert=Phase4\Experts\XAUUSD_VWAP9EMA_EA.ex5",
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
    gross = round(sum(float(t["GrossPL"]) for t in trades), 2)
    cr = Counter(t["CloseReason"] for t in trades)
    maxdd = 0.0
    if (dest / "agent.log").exists():
        raw = (dest / "agent.log").read_bytes()
        txt = raw.decode("utf-16-le", errors="ignore") if b"\x00" in raw[:400] else raw.decode("utf-8", errors="ignore")
        last_chunk = txt.split("testing of Experts\\")[-1]
        for ln in last_chunk.splitlines():
            if "Max Floating DD (Money):" in ln:
                maxdd = float(ln.split(":")[-1].strip())

    exp = round(net / len(fin), 3) if fin else 0.0
    print(f"  Grps={len(fin)} Rej={rej} ({wins}W/{losses}L, WR={wr}%) | AvgW=+${avgw} AvgL=${avgl} | {dict(cr)}", flush=True)
    print(f"  Gross=${gross:.2f} | Net=${net:.2f} | Exp=${exp}/grp | PF={pf} | MaxDD=${maxdd:.2f}", flush=True)
    return {"rid": rid, "grps": len(fin), "wins": wins, "losses": losses, "wr": wr, "gross": gross, "net": net, "exp": exp, "pf": pf, "maxdd": maxdd, "period": period, "inputs": inputs}


if __name__ == "__main__":
    sync_and_compile()

    SESS_OFF = {
        "EnableSessionFilter": False,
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
    SESS_BOTH = {**SESS_OFF, "EnableSessionFilter": True}
    SESS_OVL = {**SESS_BOTH, "EnableLondonSession": False, "EnableOverlapSession": True}

    base = {
        "ExecutionMode": "0||0||0||1||N",
        "AllowRealAccountExecution": False,
        "ExperimentID": "VWAP9-RES-V1",
        "EnableTrading": True,
        "Timeframe": "5||0||0||49153||N",
        "EMAPeriod": "9||0||0||0||N",
        "VWAPResetHour": "0||0||0||23||N",
        "VWAPMinWarmupBars": "3||0||0||0||N",
        "ATRPeriod": "14||0||0||0||N",
        "PullbackMode": "0||0||0||2||N",
        "PullbackRetracePct": "25.0||0||0||0||N",
        "PullbackExpiryBars": "3||0||0||0||N",
        "EnableTrendFilter": False,
        "TrendTimeframe": "16385||0||0||49153||N",
        "TrendEMAPeriod": "50||0||0||0||N",
        "EnableCandleBodyFilter": False,
        "MinBodyToRangeRatio": "0.40||0||0||0||N",
        "EnableATRRangeFilter": False,
        "MinATRPrice": "1.50||0||0||0||N",
        "MaxATRPrice": "20.0||0||0||0||N",
        "EnableVWAPExtensionCap": False,
        "MaxCloseToVWAP_ATR": "1.50||0||0||0||N",
        "MaxAllowedSpreadPoints": "35.0||0||0||0||N",
        "CooldownMinutesAfterSignal": "0||0||0||0||N",
        **SESS_OFF,
        "LotSize": "0.01||0||0||0||N",
        "PositionsPerSignal": "1||0||0||0||N",
        "StopLossModel": "0||0||0||2||N",
        "SLATRMultiplier": "1.50||0||0||0||N",
        "SLCandleBufferPercent": "10.0||0||0||0||N",
        "FixedSLPriceDistance": "2.00||0||0||0||N",
        "RiskRewardRatio": "2.00||0||0||0||N",
        "MaxOpenGroups": "1||0||0||0||N",
        "AllowSimultaneousOpposite": False,
        "EnableMaxGroupRisk": False,
        "EnablePortfolioOpenRiskCap": False,
        "EnableSharedCrossEARiskCap": False,
        "EnableMaxDailyLoss": False,
        "EnableMaxAccountDrawdown": False,
        "MaximumConsecutiveLosses": "1000||0||0||0||N",
        "CommissionPerLotRoundTrip": "7.0||0||0||0||N",
    }

    exps = [
        # 0. Exact baseline verification
        ("p4_vwap_00_base_24x7", "M5", base),
        # 1. Session filter only (London + Overlap EET+2)
        ("p4_vwap_01_sess_both", "M5", {**base, **SESS_BOTH}),
        # 2. Overlap only (15-19 EET)
        ("p4_vwap_02_sess_ovl", "M5", {**base, **SESS_OVL}),
        # 3. Anchor VWAP at London Open (10:00 EET) + Both Sessions
        ("p4_vwap_03_reset10_sess", "M5", {**base, **SESS_BOTH, "VWAPResetHour": "10||0||0||23||N"}),
        # 4. Pullback 25% of risk (24/7)
        ("p4_vwap_04_pb25_24x7", "M5", {**base, "PullbackMode": "1||0||0||2||N"}),
        # 5. Pullback 25% + Both Sessions
        ("p4_vwap_05_pb25_sess", "M5", {**base, **SESS_BOTH, "PullbackMode": "1||0||0||2||N"}),
        # 6. H1 EMA50 Trend Filter (24/7)
        ("p4_vwap_06_h1trend_24x7", "M5", {**base, "EnableTrendFilter": True, "TrendTimeframe": "16385||0||0||49153||N"}),
        # 7. H1 EMA50 Trend Filter + Both Sessions
        ("p4_vwap_07_h1trend_sess", "M5", {**base, **SESS_BOTH, "EnableTrendFilter": True, "TrendTimeframe": "16385||0||0||49153||N"}),
        # 8. M15 EMA50 Trend Filter + Both Sessions
        ("p4_vwap_08_m15trend_sess", "M5", {**base, **SESS_BOTH, "EnableTrendFilter": True, "TrendTimeframe": "15||0||0||49153||N"}),
        # 9. R:R = 1.00 inside Both Sessions
        ("p4_vwap_09_rr10_sess", "M5", {**base, **SESS_BOTH, "RiskRewardRatio": "1.00||0||0||0||N"}),
        # 10. R:R = 1.50 inside Both Sessions
        ("p4_vwap_10_rr15_sess", "M5", {**base, **SESS_BOTH, "RiskRewardRatio": "1.50||0||0||0||N"}),
        # 11. CandleRange SL (5% buf) + PB25 + R:R = 1.50 inside Both Sessions
        ("p4_vwap_11_cr_pb25_rr15", "M5", {
            **base, **SESS_BOTH,
            "StopLossModel": "1||0||0||2||N", "SLCandleBufferPercent": "5.0||0||0||0||N",
            "PullbackMode": "1||0||0||2||N", "RiskRewardRatio": "1.50||0||0||0||N",
        }),
        # 12. M15 Baseline 24/7
        ("p4_vwap_12_m15_24x7", "M15", {**base, "Timeframe": "15||0||0||49153||N"}),
        # 13. M15 + Both Sessions + PB25
        ("p4_vwap_13_m15_pb25_sess", "M15", {**base, **SESS_BOTH, "Timeframe": "15||0||0||49153||N", "PullbackMode": "1||0||0||2||N"}),
        # 14. Combined PB25 + H1 EMA50 Trend + Both Sessions
        ("p4_vwap_14_pb25_h1_sess", "M5", {
            **base, **SESS_BOTH,
            "PullbackMode": "1||0||0||2||N",
            "EnableTrendFilter": True, "TrendTimeframe": "16385||0||0||49153||N",
        }),
        # 15. VWAP Extension Cap (<=1.0 ATR) + H1 Trend + Both Sessions
        ("p4_vwap_15_ext10_h1_sess", "M5", {
            **base, **SESS_BOTH,
            "EnableVWAPExtensionCap": True, "MaxCloseToVWAP_ATR": "1.00||0||0||0||N",
            "EnableTrendFilter": True, "TrendTimeframe": "16385||0||0||49153||N",
        }),
    ]

    results = []
    for rid, tf, inp in exps:
        results.append(run_test(rid, tf, "2026.09.01", "2026.12.18", inp))

    # Automatically validate every profitable OOS config on full 8.5-month In-Sample!
    for r in list(results):
        if r["net"] > 0.0 and r["pf"] >= 1.05:
            results.append(run_test(r["rid"] + "_IS", r["period"], "2025.12.18", "2026.08.31", r["inputs"]))

    print("\n================ VWAP + 9 EMA RESEARCH SUMMARY ================")
    for r in results:
        print(f"{r['rid']:28s} | Grps={r['grps']:4d} | WR={r['wr']:5.2f}% | Gross=${r['gross']:8.2f} | Net=${r['net']:8.2f} | PF={r['pf']:4.2f} | MaxDD=${r['maxdd']:6.2f}")
