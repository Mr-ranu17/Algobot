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
    for sub in ("Include", "Experts", "Research"):
        shutil.copytree(P4_ROOT / sub, MT5_P4 / sub, dirs_exist_ok=True)
    for rel in (r"Experts\XAUUSD_EMA50_Phase4EA.mq5", r"Research\TestPhase4_4Integration.mq5"):
        src = MT5_P4 / rel
        log = LOGS_DIR / f"compile_4exp_{Path(rel).stem}.log"
        subprocess.run([ME_EXE, f"/compile:{src}", f"/log:{log}"], check=False)
        raw = log.read_bytes()
        txt = raw.decode("utf-16-le", errors="ignore") if b"\x00" in raw[:400] else raw.decode("utf-8", errors="ignore")
        res = [ln.strip() for ln in txt.splitlines() if "Result:" in ln]
        print(f"[Compile] {Path(rel).name}: {res[-1] if res else 'ERR'}")
        if "Result: 0 errors, 0 warnings" not in txt:
            raise SystemExit(f"Compilation failed on {rel}")


def run_test(rid: str, from_date: str, to_date: str, inputs: dict):
    if AGENT_FILES.exists():
        shutil.rmtree(AGENT_FILES, ignore_errors=True)
    lines = [
        "[Tester]",
        r"Expert=Phase4\Experts\XAUUSD_EMA50_Phase4EA.ex5",
        "Symbol=XAUUSD",
        "Period=M5",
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

    print(f"\n>>> Running {rid} ({from_date}->{to_date}) ...", flush=True)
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

    maxdd = 0.0
    if (dest / "agent.log").exists():
        raw = (dest / "agent.log").read_bytes()
        txt = raw.decode("utf-16-le", errors="ignore") if b"\x00" in raw[:400] else raw.decode("utf-8", errors="ignore")
        last_chunk = txt.split("testing of Experts\\")[-1]
        for ln in last_chunk.splitlines():
            if "Max Floating DD (Money):" in ln or "Max Floating Drawdown (Money):" in ln:
                try:
                    maxdd = float(ln.split(":")[-1].strip().split()[0])
                except Exception:
                    pass

    print(f"  Grps={len(fin)} Rej={rej} ({wins}W/{losses}L, WR={wr}%) | Net=${net:.2f} | PF={pf} | MaxDD=${maxdd:.2f}", flush=True)
    return {"rid": rid, "grps": len(fin), "wr": wr, "net": round(net, 2), "pf": pf, "maxdd": round(maxdd, 2)}


if __name__ == "__main__":
    sync_and_compile()

    base = {
        "ExecutionMode": "0||0||0||1||N",
        "AllowRealAccountExecution": False,
        "MagicNumber": "410000||0||0||0||N",
        "ExperimentPreset": "1||0||0||12||N",
        "EnablePaperTrading": True,
        "EnableTrading": True,
        "Timeframe": "5||0||0||49153||N",
        "EMAPeriod": "50||0||0||0||N",
        "LotSizePerTrade": "0.01||0||0||0||N",
        "TradesPerOpportunity": "3||0||0||0||N",
        "StopLossMode": "1||0||0||1||N",
        "RiskRewardRatio": "0.75||0||0||0||N",
        "DynamicBufferPercent": "15.0||0||0||0||N",
        "EnableBodyRatioFilter": True,
        "MinBodyToRangeRatio": "0.50||0||0||0||N",
        "EnableNormRangeFilter": True,
        "MinRangeATRMultiple": "1.00||0||0||0||N",
        "MaxRangeATRMultiple": "0.0||0||0||0||N",
        "EnableAbsRangeFilter": False,
        "EnableATRFilter": False,
        "EnableRelativeATRFilter": False,
        "EnableATRPercentileFilter": True,
        "ATRPercentileWindow": "500||0||0||0||N",
        "MinATRPercentilePct": "35.0||0||0||0||N",
        "MaxATRPercentilePct": "100.0||0||0||0||N",
        "EnableMaxEMADistFilter": False,
        "EnableMaxSLRiskATRFilter": False,
        "EnableEMASlopeFilter": True,
        "EMASlopeLookbackBars": "10||0||0||0||N",
        "EnableM15EMAFilter": False,
        "EnableH1EMAFilter": False,
        "PullbackMode": "0||0||0||2||N",
        "ConcurrencyMode": "2||0||0||2||N",
        "MaxSimultaneousGroups": "3||0||0||0||N",
        "EnableMaximumGroupRisk": False,
        "EnablePortfolioOpenRiskCap": False,
        "EnableSharedCrossEARiskCap": False,
        "EnableMaxCandleRisk": False,
        "EnableMaxDailyLoss": False,
        "EnableMaxAccountDrawdown": False,
        "MaximumConsecutiveLosingGroups": "1000||0||0||0||N",
        "CommissionPerLotRoundTrip": "7.0||0||0||0||N",
        "SlippagePointsPerSide": "0.0||0||0||0||N",
        "SimulateOvernightSwap": True,
        "EntrySignalMode": "0||0||0||2||N",
        "PullbackTrendBars": "5||0||0||0||N",
        "PullbackTouchATRMult": "0.0||0||0||0||N",
        "PullbackRequireReject": True,
        "EnableSessionFilter": False,
        "InvertSessionFilter": False,
        "SessionStartHour": "10||0||0||23||N",
        "SessionEndHour": "14||0||0||23||N",
        "EnableMaxSpreadFilter": False,
        "EnableRejectionWickFilter": False,
        "MinRejectionWickRatio": "0.35||0||0||0||N",
        "LiquidityMode": "0||0||0||3||N",
        "LiquiditySwingLookback": "24||0||0||0||N",
        "LiquiditySweepFreshBars": "6||0||0||0||N",
        "LiquidityPoolMinRoomATR": "0.40||0||0||0||N",
        "EnableSLReverseExperiment": False,
        "SLReverseRR": "1.00||0||0||0||N",
        "SLReverseSLATRMult": "0.0||0||0||0||N",
    }

    exps = [
        # EXP 1: Session Exclusion of 10-14 / 10-13 EET (London chop)
        ("p4_exp1a_block_10_14", {**base, "EnableSessionFilter": True, "InvertSessionFilter": True, "SessionStartHour": "10||0||0||23||N", "SessionEndHour": "14||0||0||23||N"}),
        ("p4_exp1b_block_10_13", {**base, "EnableSessionFilter": True, "InvertSessionFilter": True, "SessionStartHour": "10||0||0||23||N", "SessionEndHour": "13||0||0||23||N"}),

        # EXP 2: Wick Pullback Bounce on EMA50 (Preset 0 Custom with Preset 1 filters/TP/SL)
        ("p4_exp2a_wick_body50", {**base, "ExperimentPreset": "0||0||0||12||N", "EntrySignalMode": "1||0||0||2||N"}),
        ("p4_exp2b_wick_rej35", {**base, "ExperimentPreset": "0||0||0||12||N", "EntrySignalMode": "1||0||0||2||N", "EnableBodyRatioFilter": False, "EnableRejectionWickFilter": True, "MinRejectionWickRatio": "0.35||0||0||0||N"}),
        ("p4_exp2c_both_cross_wick", {**base, "ExperimentPreset": "0||0||0||12||N", "EntrySignalMode": "2||0||0||2||N", "EnableBodyRatioFilter": True, "MinBodyToRangeRatio": "0.30||0||0||0||N"}),

        # EXP 3: Liquidity Sweep / Pool Filters on Preset 1
        ("p4_exp3a_liq_req_sweep", {**base, "LiquidityMode": "1||0||0||3||N"}),
        ("p4_exp3b_liq_block_pool", {**base, "LiquidityMode": "2||0||0||3||N"}),
        ("p4_exp3c_liq_sweep_lon", {**base, "LiquidityMode": "3||0||0||3||N", "SessionStartHour": "10||0||0||23||N", "SessionEndHour": "14||0||0||23||N"}),

        # EXP 4: Stop-and-Reverse (Fixed-Lot 1x Flip on SL) on Preset 1 (Paper Only)
        ("p4_exp4a_sar_sl_rr10", {**base, "EnableSLReverseExperiment": True, "SLReverseRR": "1.00||0||0||0||N"}),
        ("p4_exp4b_sar_sl_rr15", {**base, "EnableSLReverseExperiment": True, "SLReverseRR": "1.50||0||0||0||N"}),
    ]

    summary = []
    for name, inp in exps:
        is_r = run_test(name + "_IS", "2025.12.18", "2026.08.31", inp)
        oos_r = run_test(name + "_OOS", "2026.09.01", "2026.12.18", inp)
        summary.append((name, is_r, oos_r))

    print("\n================ EMA50 4-EXPERIMENT SUITE (12M IS + OOS REAL TICKS) ================")
    print("Baseline P1 Reference      | IS: 396 58.33% Net=$1571.13 PF=1.31 DD=$441.09 | OOS: 182 60.99% Net=$ 963.13 PF=1.51 DD=$323.61 | 12M=$2534.26")
    for name, is_r, oos_r in summary:
        tot = round(is_r["net"] + oos_r["net"], 2)
        print(
            f"{name:26s} | IS: {is_r['grps']:3d} {is_r['wr']:5.2f}% Net=${is_r['net']:7.2f} PF={is_r['pf']:4.2f} DD=${is_r['maxdd']:6.2f}"
            f" | OOS: {oos_r['grps']:3d} {oos_r['wr']:5.2f}% Net=${oos_r['net']:7.2f} PF={oos_r['pf']:4.2f} DD=${oos_r['maxdd']:6.2f}"
            f" | 12M=${tot:7.2f}"
        )
