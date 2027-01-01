import csv
import json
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
REPORTS_DIR = P4_ROOT / "Reports"

IS_FROM, IS_TO = "2025.12.18", "2026.08.31"
OOS_FROM, OOS_TO = "2026.09.01", "2026.12.18"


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
    for ln in txt.splitlines()[-5:]:
        if ln.strip():
            print("  [Compile]", ln.strip())


def write_ini(name: str, expert_rel: str, period: str, from_date: str, to_date: str, inputs: dict) -> Path:
    CFG_DIR.mkdir(parents=True, exist_ok=True)
    ini_path = CFG_DIR / f"{name}.ini"
    lines = [
        "[Tester]",
        f"Expert={expert_rel}",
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


def run_and_parse(run_id: str, ea_name: str, period: str, split: str, from_d: str, to_d: str,
                  expert_rel: str, inputs: dict) -> dict:
    if AGENT_FILES.exists():
        shutil.rmtree(AGENT_FILES, ignore_errors=True)
    ini_path = write_ini(run_id, expert_rel, period, from_d, to_d, inputs)
    print(f"\n>>> Running {run_id} ({ea_name} {period} {from_d}->{to_d}) ...", flush=True)
    subprocess.run([TERMINAL_EXE, f"/config:{ini_path}"], check=False)

    dest = BT_DIR / run_id
    dest.mkdir(parents=True, exist_ok=True)
    if AGENT_FILES.exists():
        for f in AGENT_FILES.rglob("*.csv"):
            shutil.copy2(f, dest / f.name)
    if AGENT_LOGS.exists():
        logs = sorted(AGENT_LOGS.glob("*.log"), key=lambda p: p.stat().st_mtime, reverse=True)
        if logs:
            shutil.copy2(logs[0], dest / "agent.log")

    row = {
        "RunID": run_id,
        "EA": ea_name,
        "Timeframe": period,
        "Split": split,
        "FromDate": from_d,
        "ToDate": to_d,
        "TotalSignals": 0,
        "Accepted": 0,
        "Rejected": 0,
        "Wins": 0,
        "Losses": 0,
        "BE": 0,
        "WinRatePct": 0.0,
        "GrossProfit": 0.0,
        "GrossLoss": 0.0,
        "NetPL": 0.0,
        "ProfitFactor": 0.0,
        "ExpectancyPerGroup": 0.0,
        "TradesClosed": 0,
        "MaxDD": 0.0,
        "FinalBalance": 3000.0,
    }

    opp_csv = dest / "opportunities.csv"
    if opp_csv.exists():
        with opp_csv.open("r", encoding="utf-8", errors="ignore") as fh:
            reader = list(csv.DictReader(fh))
        rej = sum(1 for r in reader if r.get("ResultClass") == "REJECTED")
        fin = [r for r in reader if r.get("ResultClass") in ("WIN", "LOSS", "BREAKEVEN")]
        wins = sum(1 for r in fin if r["ResultClass"] == "WIN")
        losses = sum(1 for r in fin if r["ResultClass"] == "LOSS")
        be = sum(1 for r in fin if r["ResultClass"] == "BREAKEVEN")
        pls = [float(r["ActualGroupNetPL"]) for r in fin if r.get("ActualGroupNetPL")]
        gp = sum(x for x in pls if x > 0)
        gl = sum(-x for x in pls if x < 0)
        net = sum(pls)
        acc = len(fin)
        row["Accepted"] = acc
        row["Rejected"] = rej
        row["TotalSignals"] = acc + rej
        row["Wins"] = wins
        row["Losses"] = losses
        row["BE"] = be
        row["WinRatePct"] = round((wins / acc * 100.0), 2) if acc > 0 else 0.0
        row["GrossProfit"] = round(gp, 2)
        row["GrossLoss"] = round(gl, 2)
        row["NetPL"] = round(net, 2)
        row["ProfitFactor"] = round((gp / gl), 2) if gl > 0 else 0.0
        row["ExpectancyPerGroup"] = round((net / acc), 2) if acc > 0 else 0.0

    trades_csv = dest / "trades.csv"
    if trades_csv.exists():
        with trades_csv.open("r", encoding="utf-8", errors="ignore") as fh:
            row["TradesClosed"] = sum(1 for _ in csv.DictReader(fh))

    agent_log = dest / "agent.log"
    if agent_log.exists():
        raw = agent_log.read_bytes()
        txt = raw.decode("utf-16-le", errors="ignore") if b"\x00" in raw[:400] else raw.decode("utf-8", errors="ignore")
        for ln in txt.splitlines():
            if "Max Floating Drawdown (Money):" in ln or "Max Floating DD (Money):" in ln:
                try:
                    row["MaxDD"] = float(ln.strip().split(":")[-1].strip().split()[0])
                except Exception:
                    pass
            if "final balance" in ln:
                try:
                    parts = ln.strip().split("final balance")[-1].strip().split()
                    row["FinalBalance"] = float(parts[0])
                except Exception:
                    pass

    print(
        f"  -> Acc={row['Accepted']} ({row['Wins']}W/{row['Losses']}L, WR={row['WinRatePct']}%) "
        f"| Net=${row['NetPL']} | PF={row['ProfitFactor']} | Exp=${row['ExpectancyPerGroup']} | MaxDD=${row['MaxDD']}",
        flush=True,
    )
    return row


def main():
    sync_and_compile(r"Research\TestPhase4_7CrossEA.mq5", "compile_TestPhase4_7CrossEA.log")

    # 1. Run Cross-EA integration test
    run_and_parse("p4_7_crossea", "CrossEA_Test", "M5", "UNIT", "2026.12.16", "2026.12.17",
                  r"Phase4\Research\TestPhase4_7CrossEA.ex5", {})
    c_log = BT_DIR / "p4_7_crossea" / "agent.log"
    if c_log.exists():
        raw = c_log.read_bytes()
        txt = raw.decode("utf-16-le", errors="ignore") if b"\x00" in raw[:400] else raw.decode("utf-8", errors="ignore")
        for ln in txt.splitlines():
            if "[PASS]" in ln or "[FAIL]" in ln or "Summary:" in ln:
                print(" ", ln.strip())

    # Common base resets so cached MT5 Tester inputs never leak across EAs
    ema50_base = {
        "AllowRealAccountExecution": False,
        "MinFreeMarginReserveMoney": "50.0||0||0||0||N",
        "EnableMaxDailyLoss": False,
        "MaximumConsecutiveLosingGroups": "1000||0||0||0||N",
    }
    scalp_base = {
        "AllowRealAccountExecution": False,
        "MinFreeMarginReserveMoney": "50.0||0||0||0||N",
        "TotalBasketRiskBudgetMoney": "30.0||0||0||0||N",
        "BasketNetProfitTargetMoney": "6.0||0||0||0||N",
        "MaxBasketLossMoney": "35.0||0||0||0||N",
        "MaxBatchesPerDay": "12||0||0||0||N",
        "EnableMaxDailyLoss": False,
        "MaximumConsecutiveLosses": "1000||0||0||0||N",
        "CommissionPerLotRoundTrip": "7.0||0||0||0||N",
    }
    vwap_base = {
        "AllowRealAccountExecution": False,
        "MinFreeMarginReserveMoney": "50.0||0||0||0||N",
        "MaxOpenGroups": "1||0||0||0||N",
        "PositionsPerSignal": "1||0||0||0||N",
        "StopLossModel": "0||0||0||2||N",
        "SLATRMultiplier": "1.5||0||0||0||N",
        "RiskRewardRatio": "2.0||0||0||0||N",
        "EnableMaxDailyLoss": False,
        "MaximumConsecutiveLosses": "1000||0||0||0||N",
        "CommissionPerLotRoundTrip": "7.0||0||0||0||N",
    }

    runs = [
        # EMA50: IS Paper, IS Broker, plus Preset 2 & Preset 12 spot checks
        ("p4_7_ema50_p1_is_paper", "EMA50_P1_Paper", "M5", "IS", IS_FROM, IS_TO,
         r"Phase4\Experts\XAUUSD_EMA50_Phase4EA.ex5",
         {**ema50_base, "ExecutionMode": "0||0||0||1||N", "ExperimentPreset": "1||0||0||12||N"}),

        ("p4_7_ema50_p1_is_broker", "EMA50_P1_Broker", "M5", "IS", IS_FROM, IS_TO,
         r"Phase4\Experts\XAUUSD_EMA50_Phase4EA.ex5",
         {**ema50_base, "ExecutionMode": "1||0||0||1||N", "ExperimentPreset": "1||0||0||12||N"}),

        ("p4_7_ema50_p2_oos_broker", "EMA50_P2_Broker", "M5", "OOS", OOS_FROM, OOS_TO,
         r"Phase4\Experts\XAUUSD_EMA50_Phase4EA.ex5",
         {**ema50_base, "ExecutionMode": "1||0||0||1||N", "ExperimentPreset": "2||0||0||12||N"}),

        ("p4_7_ema50_p12_oos_broker", "EMA50_P12_M15_Broker", "M15", "OOS", OOS_FROM, OOS_TO,
         r"Phase4\Experts\XAUUSD_EMA50_Phase4EA.ex5",
         {**ema50_base, "ExecutionMode": "1||0||0||1||N", "ExperimentPreset": "12||0||0||12||N"}),

        # QuickScalping: IS Paper, OOS Paper, OOS Broker (3-leg), OOS Paper (5-leg budget comparison)
        ("p4_7_scalp_b3_is_paper", "QuickScalp_B3_Paper", "M1", "IS", IS_FROM, IS_TO,
         r"Phase4\Experts\XAUUSD_QuickScalpingEA.ex5",
         {**scalp_base, "ExecutionMode": "0||0||0||1||N", "TradesPerBatch": "3||0||0||0||N"}),

        ("p4_7_scalp_b3_oos_paper", "QuickScalp_B3_Paper", "M1", "OOS", OOS_FROM, OOS_TO,
         r"Phase4\Experts\XAUUSD_QuickScalpingEA.ex5",
         {**scalp_base, "ExecutionMode": "0||0||0||1||N", "TradesPerBatch": "3||0||0||0||N"}),

        ("p4_7_scalp_b3_oos_broker", "QuickScalp_B3_Broker", "M1", "OOS", OOS_FROM, OOS_TO,
         r"Phase4\Experts\XAUUSD_QuickScalpingEA.ex5",
         {**scalp_base, "ExecutionMode": "1||0||0||1||N", "TradesPerBatch": "3||0||0||0||N"}),

        ("p4_7_scalp_b5_oos_paper", "QuickScalp_B5_Paper", "M1", "OOS", OOS_FROM, OOS_TO,
         r"Phase4\Experts\XAUUSD_QuickScalpingEA.ex5",
         {**scalp_base, "ExecutionMode": "0||0||0||1||N", "TradesPerBatch": "5||0||0||0||N"}),

        # VWAP + 9 EMA: IS Paper, OOS Paper, OOS Broker, OOS Paper + Independent Body Filter
        ("p4_7_vwap_is_paper", "VWAP9EMA_Base_Paper", "M5", "IS", IS_FROM, IS_TO,
         r"Phase4\Experts\XAUUSD_VWAP9EMA_EA.ex5",
         {**vwap_base, "ExecutionMode": "0||0||0||1||N", "EnableCandleBodyFilter": False}),

        ("p4_7_vwap_oos_paper", "VWAP9EMA_Base_Paper", "M5", "OOS", OOS_FROM, OOS_TO,
         r"Phase4\Experts\XAUUSD_VWAP9EMA_EA.ex5",
         {**vwap_base, "ExecutionMode": "0||0||0||1||N", "EnableCandleBodyFilter": False}),

        ("p4_7_vwap_oos_broker", "VWAP9EMA_Base_Broker", "M5", "OOS", OOS_FROM, OOS_TO,
         r"Phase4\Experts\XAUUSD_VWAP9EMA_EA.ex5",
         {**vwap_base, "ExecutionMode": "1||0||0||1||N", "EnableCandleBodyFilter": False}),

        ("p4_7_vwap_body_oos_paper", "VWAP9EMA_Body40_Paper", "M5", "OOS", OOS_FROM, OOS_TO,
         r"Phase4\Experts\XAUUSD_VWAP9EMA_EA.ex5",
         {**vwap_base, "ExecutionMode": "0||0||0||1||N", "EnableCandleBodyFilter": True, "MinBodyToRangeRatio": "0.40||0||0||0||N"}),
    ]

    results = []
    for args in runs:
        results.append(run_and_parse(*args))

    REPORTS_DIR.mkdir(parents=True, exist_ok=True)
    out_json = REPORTS_DIR / "phase4_7_metrics.json"
    out_csv = REPORTS_DIR / "phase4_7_metrics.csv"
    out_json.write_text(json.dumps(results, indent=2), encoding="utf-8")
    if results:
        with out_csv.open("w", newline="", encoding="utf-8") as fh:
            w = csv.DictWriter(fh, fieldnames=list(results[0].keys()))
            w.writeheader()
            w.writerows(results)
    print("\nSaved Phase 4.7 metrics to:", out_csv)


if __name__ == "__main__":
    main()
