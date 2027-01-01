import sys
import shutil
import subprocess
from pathlib import Path

TERMINAL_EXE = r"C:\Program Files\MetaTrader 5\terminal64.exe"
DATA_DIR = Path(r"C:\Users\VICTUS\AppData\Roaming\MetaQuotes\Terminal\D0E8209F77C8CF37AD8BF550E51FF075")
AGENT_ROOT = Path(r"C:\Users\VICTUS\AppData\Roaming\MetaQuotes\Tester\D0E8209F77C8CF37AD8BF550E51FF075\Agent-127.0.0.1-3000")
AGENT_FILES = AGENT_ROOT / "MQL5" / "Files" / "XAUUSD_EMA50_Phase3"
AGENT_LOGS = AGENT_ROOT / "logs"

P3_ROOT = Path(r"d:\algobot\Phase3")
CFG_DIR = P3_ROOT / "Config"
BT_DIR = P3_ROOT / "Backtests"

IS_FROM = "2025.12.18"
IS_TO = "2026.08.31"
OOS_FROM = "2026.09.01"
OOS_TO = "2026.12.18"


def write_ini(name: str, period: str, from_date: str, to_date: str, inputs: dict, model: int = 4) -> Path:
    ini_path = CFG_DIR / f"{name}.ini"
    lines = [
        "[Tester]",
        r"Expert=Phase3\Experts\XAUUSD_EMA50_Phase3EA.ex5",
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
        elif isinstance(v, str) and "||" not in v:
            sval = f"{v}"
        else:
            sval = str(v)
        lines.append(f"{k}={sval}")
    ini_path.write_text("\n".join(lines) + "\n", encoding="utf-8")
    return ini_path


def run_test(name: str, period: str, from_date: str, to_date: str, inputs: dict, model: int = 4):
    if AGENT_FILES.exists():
        shutil.rmtree(AGENT_FILES, ignore_errors=True)
    ini_path = write_ini(name, period, from_date, to_date, inputs, model=model)
    print(f"\n>>> Starting {name} ({period}, {from_date}->{to_date}, Model={model}) ...", flush=True)
    subprocess.run([TERMINAL_EXE, f'/config:{ini_path}'], check=False)

    dest = BT_DIR / name
    dest.mkdir(parents=True, exist_ok=True)
    scope_name = f"XAUUSD_PERIOD_{period}"
    src_scope = AGENT_FILES / scope_name
    if src_scope.exists():
        for f in src_scope.glob("*"):
            shutil.copy2(f, dest / f.name)

    if AGENT_LOGS.exists():
        logs = sorted(AGENT_LOGS.glob("*.log"), key=lambda p: p.stat().st_mtime, reverse=True)
        if logs:
            shutil.copy2(logs[0], dest / "agent.log")

    # Print brief OnTester summary if present
    agent_log = dest / "agent.log"
    if agent_log.exists():
        raw = agent_log.read_bytes()
        txt = raw.decode("utf-16-le", errors="ignore") if b"\x00" in raw[:400] else raw.decode("utf-8", errors="ignore")
        for ln in txt.splitlines():
            if any(tok in ln for tok in ("Opportunities Total", "Groups Win/Loss", "Total Net P/L (Trades)", "Max Floating Drawdown", "OnTester result", "Test passed")):
                print("  " + ln.strip(), flush=True)


BASE_P3A = {
    "ExperimentPreset": "0||0||0||2||N",
    "ExperimentID": "P3-A",
    "EnablePaperTrading": True,
    "EnableTrading": True,
    "Timeframe": "5||0||0||49153||N",
    "EMAPeriod": "50||0||0||0||N",
    "LotSizePerTrade": "0.01||0||0||0||N",
    "TradesPerOpportunity": "3||0||0||0||N",
    "StopLossMode": "1||0||0||1||N",
    "FixedSLPriceDistance": "1.00||0||0||0||N",
    "RiskRewardRatio": "3.0||0||0||0||N",
    "DynamicBufferPercent": "5.0||0||0||0||N",
    "EnableBodyRatioFilter": True,
    "MinBodyToRangeRatio": "0.50||0||0||0||N",
    "EnableNormRangeFilter": False,
    "MinRangeATRMultiple": "0.50||0||0||0||N",
    "MaxRangeATRMultiple": "2.50||0||0||0||N",
    "EnableAbsRangeFilter": False,
    "MinAbsRangePrice": "0.0||0||0||0||N",
    "MaxAbsRangePrice": "0.0||0||0||0||N",
    "ATRPeriod": "14||0||0||0||N",
    "EnableATRFilter": False,
    "MinATRPrice": "0.0||0||0||0||N",
    "MaxATRPrice": "0.0||0||0||0||N",
    "EnableRelativeATRFilter": False,
    "ATRBaselineBars": "100||0||0||0||N",
    "MinRelativeATRRatio": "0.0||0||0||0||N",
    "MaxRelativeATRRatio": "0.0||0||0||0||N",
    "EnableATRPercentileFilter": False,
    "ATRPercentileWindow": "500||0||0||0||N",
    "MinATRPercentilePct": "50.0||0||0||0||N",
    "MaxATRPercentilePct": "100.0||0||0||0||N",
    "EnableMaxEMADistFilter": False,
    "MaxEMADistATRMultiple": "1.50||0||0||0||N",
    "EnableMaxSLRiskATRFilter": False,
    "MaxSLRiskATRMultiple": "2.50||0||0||0||N",
    "EnableEMASlopeFilter": False,
    "EMASlopeLookbackBars": "10||0||0||0||N",
    "MinAlignedSlopePrice": "0.0||0||0||0||N",
    "EnableM15EMAFilter": False,
    "EnableH1EMAFilter": False,
    "PullbackMode": "1||0||0||2||N",
    "PullbackRetracePct": "25.0||0||0||0||N",
    "PullbackExpiryBars": "3||0||0||0||N",
    "ConcurrencyMode": "0||0||0||2||N",
    "MaxSimultaneousGroups": "1||0||0||0||N",
    "MaxSameDirGroups": "1||0||0||0||N",
    "MaxOppositeDirGroups": "1||0||0||0||N",
    "EnableMaximumGroupRisk": False,
    "MaximumGroupRiskMoney": "50.0||0||0||0||N",
    "EnablePortfolioOpenRiskCap": False,
    "MaxPortfolioOpenRiskMoney": "100.0||0||0||0||N",
    "EnableMaxCandleRisk": False,
    "MaxCandleRiskMoney": "75.0||0||0||0||N",
    "EnableMaxDailyLoss": False,
    "MaxDailyLossMoney": "150.0||0||0||0||N",
    "EnableMaxAccountDrawdown": False,
    "MaxAccountDrawdownMoney": "500.0||0||0||0||N",
    "MaximumConsecutiveLosingGroups": "1000||0||0||0||N",
    "ResetConsecutiveLossStop": False,
    "CommissionPerLotRoundTrip": "7.0||0||0||0||N",
    "SlippagePointsPerSide": "0.0||0||0||0||N",
    "SimulateOvernightSwap": True,
    "EntrySignalMode": "0||0||0||1||N",
    "PullbackTrendBars": "5||0||0||0||N",
    "PullbackTouchATRMult": "0.0||0||0||0||N",
    "PullbackRequireReject": True,
    "EnableSessionFilter": False,
    "SessionStartHour": "0||0||0||0||N",
    "SessionEndHour": "7||0||0||0||N",
    "EnableMaxSpreadFilter": False,
    "MaxAllowedSpreadPoints": "50.0||0||0||0||N",
}


def cfg_override(**kwargs):
    d = dict(BASE_P3A)
    d.update(kwargs)
    return d


def pb_only(**kwargs):
    base = dict(EntrySignalMode="1||0||0||1||N", PullbackMode="0||0||0||2||N")
    base.update(kwargs)
    return cfg_override(**base)


def both_only(**kwargs):
    base = dict(EntrySignalMode="2||0||0||1||N", PullbackMode="0||0||0||2||N")
    base.update(kwargs)
    return cfg_override(**base)


EXPERIMENTS = {
    "batch1": [
        ("is_p3_raw_baseline", "M5", IS_FROM, IS_TO, cfg_override(ExperimentID="P3-RAW", EnableBodyRatioFilter=False, PullbackMode="0||0||0||2||N")),
        ("is_p3_nopb_body", "M5", IS_FROM, IS_TO, cfg_override(ExperimentID="P3-NOPB-BODY", PullbackMode="0||0||0||2||N")),
        ("is_p3_b1_normrange", "M5", IS_FROM, IS_TO, cfg_override(ExperimentID="P3-B1", EnableNormRangeFilter=True, MinRangeATRMultiple="0.50||0||0||0||N", MaxRangeATRMultiple="2.50||0||0||0||N")),
        ("is_p3_b2_maxsl_atr", "M5", IS_FROM, IS_TO, cfg_override(ExperimentID="P3-B2", EnableMaxSLRiskATRFilter=True, MaxSLRiskATRMultiple="2.50||0||0||0||N")),
        ("is_p3_c_slope10", "M5", IS_FROM, IS_TO, cfg_override(ExperimentID="P3-C", EnableEMASlopeFilter=True, EMASlopeLookbackBars="10||0||0||0||N")),
    ],
    "batch2": [
        ("is_p3_d_m15align", "M5", IS_FROM, IS_TO, cfg_override(ExperimentID="P3-D", EnableM15EMAFilter=True)),
        ("is_p3_e_m15", "M15", IS_FROM, IS_TO, cfg_override(ExperimentID="P3-E", Timeframe="15||0||0||49153||N")),
        ("is_p3_g_dirhedge", "M5", IS_FROM, IS_TO, cfg_override(ExperimentID="P3-G", ConcurrencyMode="1||0||0||2||N", MaxSimultaneousGroups="2||0||0||0||N", MaxSameDirGroups="1||0||0||0||N", MaxOppositeDirGroups="1||0||0||0||N")),
        ("is_p3_h_portcap", "M5", IS_FROM, IS_TO, cfg_override(ExperimentID="P3-H", ConcurrencyMode="2||0||0||2||N", MaxSimultaneousGroups="3||0||0||0||N", EnablePortfolioOpenRiskCap=True, MaxPortfolioOpenRiskMoney="75.0||0||0||0||N")),
        ("is_p3_pb40", "M5", IS_FROM, IS_TO, cfg_override(ExperimentID="P3-PB40", PullbackRetracePct="40.0||0||0||0||N")),
    ],
    "is_extra": [
        ("is_p3_e_m15_nopb", "M15", IS_FROM, IS_TO, cfg_override(ExperimentID="P3-E-NOPB", Timeframe="15||0||0||49153||N", PullbackMode="0||0||0||2||N")),
        ("is_p3_nopb_slope10", "M5", IS_FROM, IS_TO, cfg_override(ExperimentID="P3-NOPB-SLOPE", EnableEMASlopeFilter=True, EMASlopeLookbackBars="10||0||0||0||N", PullbackMode="0||0||0||2||N")),
        ("is_p3_nopb_m15align", "M5", IS_FROM, IS_TO, cfg_override(ExperimentID="P3-NOPB-M15", EnableM15EMAFilter=True, PullbackMode="0||0||0||2||N")),
    ],
    "oos": [
        ("oos_p3_raw_baseline", "M5", OOS_FROM, OOS_TO, cfg_override(ExperimentID="P3-RAW", EnableBodyRatioFilter=False, PullbackMode="0||0||0||2||N")),
        ("oos_p3_nopb_body", "M5", OOS_FROM, OOS_TO, cfg_override(ExperimentID="P3-NOPB-BODY", PullbackMode="0||0||0||2||N")),
        ("oos_p3_a", "M5", OOS_FROM, OOS_TO, cfg_override(ExperimentID="P3-A")),
        ("oos_p3_b1_normrange", "M5", OOS_FROM, OOS_TO, cfg_override(ExperimentID="P3-B1", EnableNormRangeFilter=True, MinRangeATRMultiple="0.50||0||0||0||N", MaxRangeATRMultiple="2.50||0||0||0||N")),
        ("oos_p3_b2_maxsl_atr", "M5", OOS_FROM, OOS_TO, cfg_override(ExperimentID="P3-B2", EnableMaxSLRiskATRFilter=True, MaxSLRiskATRMultiple="2.50||0||0||0||N")),
        ("oos_p3_c_slope10", "M5", OOS_FROM, OOS_TO, cfg_override(ExperimentID="P3-C", EnableEMASlopeFilter=True, EMASlopeLookbackBars="10||0||0||0||N")),
        ("oos_p3_d_m15align", "M5", OOS_FROM, OOS_TO, cfg_override(ExperimentID="P3-D", EnableM15EMAFilter=True)),
        ("oos_p3_e_m15", "M15", OOS_FROM, OOS_TO, cfg_override(ExperimentID="P3-E", Timeframe="15||0||0||49153||N")),
        ("oos_p3_e_m15_nopb", "M15", OOS_FROM, OOS_TO, cfg_override(ExperimentID="P3-E-NOPB", Timeframe="15||0||0||49153||N", PullbackMode="0||0||0||2||N")),
        ("oos_p3_g_dirhedge", "M5", OOS_FROM, OOS_TO, cfg_override(ExperimentID="P3-G", ConcurrencyMode="1||0||0||2||N", MaxSimultaneousGroups="2||0||0||0||N", MaxSameDirGroups="1||0||0||0||N", MaxOppositeDirGroups="1||0||0||0||N")),
        ("oos_p3_h_portcap", "M5", OOS_FROM, OOS_TO, cfg_override(ExperimentID="P3-H", ConcurrencyMode="2||0||0||2||N", MaxSimultaneousGroups="3||0||0||0||N", EnablePortfolioOpenRiskCap=True, MaxPortfolioOpenRiskMoney="75.0||0||0||0||N")),
        ("oos_p3_pb40", "M5", OOS_FROM, OOS_TO, cfg_override(ExperimentID="P3-PB40", PullbackRetracePct="40.0||0||0||0||N")),
    ],
    "stress_and_cb": [
        ("oos_p3_a_stress", "M5", OOS_FROM, OOS_TO, cfg_override(ExperimentID="P3-A-STRESS", CommissionPerLotRoundTrip="10.0||0||0||0||N", SlippagePointsPerSide="5.0||0||0||0||N")),
        ("oos_p3_nopb_body_stress", "M5", OOS_FROM, OOS_TO, cfg_override(ExperimentID="P3-NOPB-STRESS", PullbackMode="0||0||0||2||N", CommissionPerLotRoundTrip="10.0||0||0||0||N", SlippagePointsPerSide="5.0||0||0||0||N")),
        ("oos_p3_e_m15_stress", "M15", OOS_FROM, OOS_TO, cfg_override(ExperimentID="P3-E-STRESS", Timeframe="15||0||0||49153||N", CommissionPerLotRoundTrip="10.0||0||0||0||N", SlippagePointsPerSide="5.0||0||0||0||N")),
        ("is_p3_a_cb3", "M5", IS_FROM, IS_TO, cfg_override(ExperimentID="P3-A-CB3", MaximumConsecutiveLosingGroups="3||0||0||0||N")),
        ("oos_p3_a_cb3", "M5", OOS_FROM, OOS_TO, cfg_override(ExperimentID="P3-A-CB3", MaximumConsecutiveLosingGroups="3||0||0||0||N")),
        ("oos_p3_e_cb3", "M15", OOS_FROM, OOS_TO, cfg_override(ExperimentID="P3-E-CB3", Timeframe="15||0||0||49153||N", MaximumConsecutiveLosingGroups="3||0||0||0||N")),
    ],
    "m1_is": [
        ("is_m1_p3_raw", "M1", IS_FROM, IS_TO, cfg_override(ExperimentID="P3-RAW-M1", Timeframe="1||0||0||49153||N", EnableBodyRatioFilter=False, PullbackMode="0||0||0||2||N")),
        ("is_m1_p3_nopb_body", "M1", IS_FROM, IS_TO, cfg_override(ExperimentID="P3-NOPB-M1", Timeframe="1||0||0||49153||N", PullbackMode="0||0||0||2||N")),
        ("is_m1_p3_a", "M1", IS_FROM, IS_TO, cfg_override(ExperimentID="P3-A-M1", Timeframe="1||0||0||49153||N")),
    ],
    "m1_rem": [
        ("is_m1_p3_nopb_body", "M1", IS_FROM, IS_TO, cfg_override(ExperimentID="P3-NOPB-M1", Timeframe="1||0||0||49153||N", PullbackMode="0||0||0||2||N")),
        ("oos_m1_p3_raw", "M1", OOS_FROM, OOS_TO, cfg_override(ExperimentID="P3-RAW-M1", Timeframe="1||0||0||49153||N", EnableBodyRatioFilter=False, PullbackMode="0||0||0||2||N")),
        ("oos_m1_p3_nopb_body", "M1", OOS_FROM, OOS_TO, cfg_override(ExperimentID="P3-NOPB-M1", Timeframe="1||0||0||49153||N", PullbackMode="0||0||0||2||N")),
        ("oos_m1_p3_a", "M1", OOS_FROM, OOS_TO, cfg_override(ExperimentID="P3-A-M1", Timeframe="1||0||0||49153||N")),
    ],
    "m1_oos": [
        ("oos_m1_p3_raw", "M1", OOS_FROM, OOS_TO, cfg_override(ExperimentID="P3-RAW-M1", Timeframe="1||0||0||49153||N", EnableBodyRatioFilter=False, PullbackMode="0||0||0||2||N")),
        ("oos_m1_p3_nopb_body", "M1", OOS_FROM, OOS_TO, cfg_override(ExperimentID="P3-NOPB-M1", Timeframe="1||0||0||49153||N", PullbackMode="0||0||0||2||N")),
        ("oos_m1_p3_a", "M1", OOS_FROM, OOS_TO, cfg_override(ExperimentID="P3-A-M1", Timeframe="1||0||0||49153||N")),
    ],
    "m1_fixed1": [
        ("is_m1_fixed1_imm", "M1", IS_FROM, IS_TO, cfg_override(ExperimentID="M1-FIX1-IMM", Timeframe="1||0||0||49153||N", StopLossMode="0||0||0||1||N", FixedSLPriceDistance="1.00||0||0||0||N", EnableBodyRatioFilter=False, PullbackMode="0||0||0||2||N", CommissionPerLotRoundTrip="0.0||0||0||0||N", SimulateOvernightSwap=False)),
        ("oos_m1_fixed1_imm", "M1", OOS_FROM, OOS_TO, cfg_override(ExperimentID="M1-FIX1-IMM", Timeframe="1||0||0||49153||N", StopLossMode="0||0||0||1||N", FixedSLPriceDistance="1.00||0||0||0||N", EnableBodyRatioFilter=False, PullbackMode="0||0||0||2||N", CommissionPerLotRoundTrip="0.0||0||0||0||N", SimulateOvernightSwap=False)),
        ("is_m1_fixed1_pb25", "M1", IS_FROM, IS_TO, cfg_override(ExperimentID="M1-FIX1-PB25", Timeframe="1||0||0||49153||N", StopLossMode="0||0||0||1||N", FixedSLPriceDistance="1.00||0||0||0||N", EnableBodyRatioFilter=False, PullbackMode="1||0||0||2||N", CommissionPerLotRoundTrip="0.0||0||0||0||N", SimulateOvernightSwap=False)),
        ("oos_m1_fixed1_pb25", "M1", OOS_FROM, OOS_TO, cfg_override(ExperimentID="M1-FIX1-PB25", Timeframe="1||0||0||49153||N", StopLossMode="0||0||0||1||N", FixedSLPriceDistance="1.00||0||0||0||N", EnableBodyRatioFilter=False, PullbackMode="1||0||0||2||N", CommissionPerLotRoundTrip="0.0||0||0||0||N", SimulateOvernightSwap=False)),
        ("oos_m1_fixed1_body_pb25", "M1", OOS_FROM, OOS_TO, cfg_override(ExperimentID="M1-FIX1-BPB25", Timeframe="1||0||0||49153||N", StopLossMode="0||0||0||1||N", FixedSLPriceDistance="1.00||0||0||0||N", EnableBodyRatioFilter=True, PullbackMode="1||0||0||2||N", CommissionPerLotRoundTrip="0.0||0||0||0||N", SimulateOvernightSwap=False)),
        ("oos_m1_fixed1_lot005", "M1", OOS_FROM, OOS_TO, cfg_override(ExperimentID="M1-FIX1-005L", Timeframe="1||0||0||49153||N", LotSizePerTrade="0.05||0||0||0||N", StopLossMode="0||0||0||1||N", FixedSLPriceDistance="1.00||0||0||0||N", EnableBodyRatioFilter=False, PullbackMode="0||0||0||2||N", CommissionPerLotRoundTrip="0.0||0||0||0||N", SimulateOvernightSwap=False)),
    ],
    "fixed_sweep_m1": [
        ("is_m1_fixed3_imm", "M1", IS_FROM, IS_TO, cfg_override(ExperimentID="M1-FIX3", Timeframe="1||0||0||49153||N", StopLossMode="0||0||0||1||N", FixedSLPriceDistance="3.00||0||0||0||N", EnableBodyRatioFilter=False, PullbackMode="0||0||0||2||N", CommissionPerLotRoundTrip="0.0||0||0||0||N", SimulateOvernightSwap=False)),
        ("is_m1_fixed5_imm", "M1", IS_FROM, IS_TO, cfg_override(ExperimentID="M1-FIX5", Timeframe="1||0||0||49153||N", StopLossMode="0||0||0||1||N", FixedSLPriceDistance="5.00||0||0||0||N", EnableBodyRatioFilter=False, PullbackMode="0||0||0||2||N", CommissionPerLotRoundTrip="0.0||0||0||0||N", SimulateOvernightSwap=False)),
        ("is_m1_fixed8_imm", "M1", IS_FROM, IS_TO, cfg_override(ExperimentID="M1-FIX8", Timeframe="1||0||0||49153||N", StopLossMode="0||0||0||1||N", FixedSLPriceDistance="8.00||0||0||0||N", EnableBodyRatioFilter=False, PullbackMode="0||0||0||2||N", CommissionPerLotRoundTrip="0.0||0||0||0||N", SimulateOvernightSwap=False)),
        ("is_m1_fixed10_imm", "M1", IS_FROM, IS_TO, cfg_override(ExperimentID="M1-FIX10", Timeframe="1||0||0||49153||N", StopLossMode="0||0||0||1||N", FixedSLPriceDistance="10.00||0||0||0||N", EnableBodyRatioFilter=False, PullbackMode="0||0||0||2||N", CommissionPerLotRoundTrip="0.0||0||0||0||N", SimulateOvernightSwap=False)),
        ("oos_m1_fixed3_imm", "M1", OOS_FROM, OOS_TO, cfg_override(ExperimentID="M1-FIX3", Timeframe="1||0||0||49153||N", StopLossMode="0||0||0||1||N", FixedSLPriceDistance="3.00||0||0||0||N", EnableBodyRatioFilter=False, PullbackMode="0||0||0||2||N", CommissionPerLotRoundTrip="0.0||0||0||0||N", SimulateOvernightSwap=False)),
        ("oos_m1_fixed5_imm", "M1", OOS_FROM, OOS_TO, cfg_override(ExperimentID="M1-FIX5", Timeframe="1||0||0||49153||N", StopLossMode="0||0||0||1||N", FixedSLPriceDistance="5.00||0||0||0||N", EnableBodyRatioFilter=False, PullbackMode="0||0||0||2||N", CommissionPerLotRoundTrip="0.0||0||0||0||N", SimulateOvernightSwap=False)),
        ("oos_m1_fixed8_imm", "M1", OOS_FROM, OOS_TO, cfg_override(ExperimentID="M1-FIX8", Timeframe="1||0||0||49153||N", StopLossMode="0||0||0||1||N", FixedSLPriceDistance="8.00||0||0||0||N", EnableBodyRatioFilter=False, PullbackMode="0||0||0||2||N", CommissionPerLotRoundTrip="0.0||0||0||0||N", SimulateOvernightSwap=False)),
        ("oos_m1_fixed10_imm", "M1", OOS_FROM, OOS_TO, cfg_override(ExperimentID="M1-FIX10", Timeframe="1||0||0||49153||N", StopLossMode="0||0||0||1||N", FixedSLPriceDistance="10.00||0||0||0||N", EnableBodyRatioFilter=False, PullbackMode="0||0||0||2||N", CommissionPerLotRoundTrip="0.0||0||0||0||N", SimulateOvernightSwap=False)),
    ],
    "fixed_sweep_m5": [
        ("is_m5_fixed3_imm", "M5", IS_FROM, IS_TO, cfg_override(ExperimentID="M5-FIX3", Timeframe="5||0||0||49153||N", StopLossMode="0||0||0||1||N", FixedSLPriceDistance="3.00||0||0||0||N", EnableBodyRatioFilter=False, PullbackMode="0||0||0||2||N", CommissionPerLotRoundTrip="0.0||0||0||0||N", SimulateOvernightSwap=False)),
        ("is_m5_fixed5_imm", "M5", IS_FROM, IS_TO, cfg_override(ExperimentID="M5-FIX5", Timeframe="5||0||0||49153||N", StopLossMode="0||0||0||1||N", FixedSLPriceDistance="5.00||0||0||0||N", EnableBodyRatioFilter=False, PullbackMode="0||0||0||2||N", CommissionPerLotRoundTrip="0.0||0||0||0||N", SimulateOvernightSwap=False)),
        ("is_m5_fixed8_imm", "M5", IS_FROM, IS_TO, cfg_override(ExperimentID="M5-FIX8", Timeframe="5||0||0||49153||N", StopLossMode="0||0||0||1||N", FixedSLPriceDistance="8.00||0||0||0||N", EnableBodyRatioFilter=False, PullbackMode="0||0||0||2||N", CommissionPerLotRoundTrip="0.0||0||0||0||N", SimulateOvernightSwap=False)),
        ("is_m5_fixed10_imm", "M5", IS_FROM, IS_TO, cfg_override(ExperimentID="M5-FIX10", Timeframe="5||0||0||49153||N", StopLossMode="0||0||0||1||N", FixedSLPriceDistance="10.00||0||0||0||N", EnableBodyRatioFilter=False, PullbackMode="0||0||0||2||N", CommissionPerLotRoundTrip="0.0||0||0||0||N", SimulateOvernightSwap=False)),
        ("oos_m5_fixed3_imm", "M5", OOS_FROM, OOS_TO, cfg_override(ExperimentID="M5-FIX3", Timeframe="5||0||0||49153||N", StopLossMode="0||0||0||1||N", FixedSLPriceDistance="3.00||0||0||0||N", EnableBodyRatioFilter=False, PullbackMode="0||0||0||2||N", CommissionPerLotRoundTrip="0.0||0||0||0||N", SimulateOvernightSwap=False)),
        ("oos_m5_fixed5_imm", "M5", OOS_FROM, OOS_TO, cfg_override(ExperimentID="M5-FIX5", Timeframe="5||0||0||49153||N", StopLossMode="0||0||0||1||N", FixedSLPriceDistance="5.00||0||0||0||N", EnableBodyRatioFilter=False, PullbackMode="0||0||0||2||N", CommissionPerLotRoundTrip="0.0||0||0||0||N", SimulateOvernightSwap=False)),
        ("oos_m5_fixed8_imm", "M5", OOS_FROM, OOS_TO, cfg_override(ExperimentID="M5-FIX8", Timeframe="5||0||0||49153||N", StopLossMode="0||0||0||1||N", FixedSLPriceDistance="8.00||0||0||0||N", EnableBodyRatioFilter=False, PullbackMode="0||0||0||2||N", CommissionPerLotRoundTrip="0.0||0||0||0||N", SimulateOvernightSwap=False)),
        ("oos_m5_fixed10_imm", "M5", OOS_FROM, OOS_TO, cfg_override(ExperimentID="M5-FIX10", Timeframe="5||0||0||49153||N", StopLossMode="0||0||0||1||N", FixedSLPriceDistance="10.00||0||0||0||N", EnableBodyRatioFilter=False, PullbackMode="0||0||0||2||N", CommissionPerLotRoundTrip="0.0||0||0||0||N", SimulateOvernightSwap=False)),
    ],
    "step1_atrpct_is": [
        ("is_p3b_atrpct35", "M5", IS_FROM, IS_TO, cfg_override(ExperimentID="P3B-ATR35", PullbackMode="0||0||0||2||N", EnableATRPercentileFilter=True, ATRPercentileWindow="500||0||0||0||N", MinATRPercentilePct="35.0||0||0||0||N")),
        ("is_p3b_atrpct50", "M5", IS_FROM, IS_TO, cfg_override(ExperimentID="P3B-ATR50", PullbackMode="0||0||0||2||N", EnableATRPercentileFilter=True, ATRPercentileWindow="500||0||0||0||N", MinATRPercentilePct="50.0||0||0||0||N")),
        ("is_p3b_atrpct65", "M5", IS_FROM, IS_TO, cfg_override(ExperimentID="P3B-ATR65", PullbackMode="0||0||0||2||N", EnableATRPercentileFilter=True, ATRPercentileWindow="500||0||0||0||N", MinATRPercentilePct="65.0||0||0||0||N")),
        ("is_p3b_m15_atrpct50", "M15", IS_FROM, IS_TO, cfg_override(ExperimentID="P3B-M15-ATR50", Timeframe="15||0||0||49153||N", EnableATRPercentileFilter=True, ATRPercentileWindow="500||0||0||0||N", MinATRPercentilePct="50.0||0||0||0||N")),
    ],
    "step2_rr_and_oos": [
        ("is_p3b_rr15", "M5", IS_FROM, IS_TO, cfg_override(ExperimentID="P3B-RR15", PullbackMode="0||0||0||2||N", RiskRewardRatio="1.5||0||0||0||N")),
        ("is_p3b_rr20", "M5", IS_FROM, IS_TO, cfg_override(ExperimentID="P3B-RR20", PullbackMode="0||0||0||2||N", RiskRewardRatio="2.0||0||0||0||N")),
        ("is_p3b_rr25", "M5", IS_FROM, IS_TO, cfg_override(ExperimentID="P3B-RR25", PullbackMode="0||0||0||2||N", RiskRewardRatio="2.5||0||0||0||N")),
        ("is_p3b_atr65_rr20", "M5", IS_FROM, IS_TO, cfg_override(ExperimentID="P3B-ATR65-RR20", PullbackMode="0||0||0||2||N", RiskRewardRatio="2.0||0||0||0||N", EnableATRPercentileFilter=True, ATRPercentileWindow="500||0||0||0||N", MinATRPercentilePct="65.0||0||0||0||N")),
        ("oos_p3b_atrpct65", "M5", OOS_FROM, OOS_TO, cfg_override(ExperimentID="P3B-ATR65", PullbackMode="0||0||0||2||N", EnableATRPercentileFilter=True, ATRPercentileWindow="500||0||0||0||N", MinATRPercentilePct="65.0||0||0||0||N")),
        ("oos_p3b_rr15", "M5", OOS_FROM, OOS_TO, cfg_override(ExperimentID="P3B-RR15", PullbackMode="0||0||0||2||N", RiskRewardRatio="1.5||0||0||0||N")),
        ("oos_p3b_rr20", "M5", OOS_FROM, OOS_TO, cfg_override(ExperimentID="P3B-RR20", PullbackMode="0||0||0||2||N", RiskRewardRatio="2.0||0||0||0||N")),
        ("oos_p3b_rr25", "M5", OOS_FROM, OOS_TO, cfg_override(ExperimentID="P3B-RR25", PullbackMode="0||0||0||2||N", RiskRewardRatio="2.5||0||0||0||N")),
        ("oos_p3b_atr65_rr20", "M5", OOS_FROM, OOS_TO, cfg_override(ExperimentID="P3B-ATR65-RR20", PullbackMode="0||0||0||2||N", RiskRewardRatio="2.0||0||0||0||N", EnableATRPercentileFilter=True, ATRPercentileWindow="500||0||0||0||N", MinATRPercentilePct="65.0||0||0||0||N")),
    ],
    "step2_rr_clean": [
        ("is_p3b_rr15", "M5", IS_FROM, IS_TO, cfg_override(ExperimentID="P3B-RR15", PullbackMode="0||0||0||2||N", RiskRewardRatio="1.5||0||0||0||N")),
        ("is_p3b_rr20", "M5", IS_FROM, IS_TO, cfg_override(ExperimentID="P3B-RR20", PullbackMode="0||0||0||2||N", RiskRewardRatio="2.0||0||0||0||N")),
        ("is_p3b_rr25", "M5", IS_FROM, IS_TO, cfg_override(ExperimentID="P3B-RR25", PullbackMode="0||0||0||2||N", RiskRewardRatio="2.5||0||0||0||N")),
        ("oos_p3b_rr15", "M5", OOS_FROM, OOS_TO, cfg_override(ExperimentID="P3B-RR15", PullbackMode="0||0||0||2||N", RiskRewardRatio="1.5||0||0||0||N")),
        ("oos_p3b_rr20", "M5", OOS_FROM, OOS_TO, cfg_override(ExperimentID="P3B-RR20", PullbackMode="0||0||0||2||N", RiskRewardRatio="2.0||0||0||0||N")),
        ("oos_p3b_rr25", "M5", OOS_FROM, OOS_TO, cfg_override(ExperimentID="P3B-RR25", PullbackMode="0||0||0||2||N", RiskRewardRatio="2.5||0||0||0||N")),
    ],
    "step3_is_core": [
        ("is_s3_pb_raw", "M5", IS_FROM, IS_TO, pb_only(ExperimentID="S3-PB-RAW", EnableBodyRatioFilter=False)),
        ("is_s3_pb_body", "M5", IS_FROM, IS_TO, pb_only(ExperimentID="S3-PB-BODY")),
        ("is_s3_pb_zone20", "M5", IS_FROM, IS_TO, pb_only(ExperimentID="S3-PB-Z20", PullbackTouchATRMult="0.20||0||0||0||N")),
        ("is_s3_pb_tb3_z15", "M5", IS_FROM, IS_TO, pb_only(ExperimentID="S3-PB-TB3Z15", PullbackTrendBars="3||0||0||0||N", PullbackTouchATRMult="0.15||0||0||0||N")),
        ("is_s3_pb_b1_normrange", "M5", IS_FROM, IS_TO, pb_only(ExperimentID="S3-PB-B1", EnableNormRangeFilter=True, MinRangeATRMultiple="0.50||0||0||0||N", MaxRangeATRMultiple="2.50||0||0||0||N")),
        ("is_s3_pb_b2_maxsl", "M5", IS_FROM, IS_TO, pb_only(ExperimentID="S3-PB-B2", EnableMaxSLRiskATRFilter=True, MaxSLRiskATRMultiple="2.50||0||0||0||N")),
        ("is_s3_pb_c_slope10", "M5", IS_FROM, IS_TO, pb_only(ExperimentID="S3-PB-C", EnableEMASlopeFilter=True, EMASlopeLookbackBars="10||0||0||0||N")),
        ("is_s3_pb_d_m15", "M5", IS_FROM, IS_TO, pb_only(ExperimentID="S3-PB-D", EnableM15EMAFilter=True)),
        ("is_s3_pb_h1", "M5", IS_FROM, IS_TO, pb_only(ExperimentID="S3-PB-H1", EnableH1EMAFilter=True)),
        ("is_s3_pb_atr65", "M5", IS_FROM, IS_TO, pb_only(ExperimentID="S3-PB-ATR65", EnableATRPercentileFilter=True, ATRPercentileWindow="500||0||0||0||N", MinATRPercentilePct="65.0||0||0||0||N")),
    ],
    "step3_is_ext": [
        ("is_s3_pb_h1_raw", "M5", IS_FROM, IS_TO, pb_only(ExperimentID="S3-PB-H1RAW", EnableBodyRatioFilter=False, EnableH1EMAFilter=True)),
        ("is_s3_pb_atr65_raw", "M5", IS_FROM, IS_TO, pb_only(ExperimentID="S3-PB-A65RAW", EnableBodyRatioFilter=False, EnableATRPercentileFilter=True, ATRPercentileWindow="500||0||0||0||N", MinATRPercentilePct="65.0||0||0||0||N")),
        ("is_s3_pb_m15", "M15", IS_FROM, IS_TO, pb_only(ExperimentID="S3-PB-M15", Timeframe="15||0||0||49153||N", EnableBodyRatioFilter=False)),
        ("is_s3_pb_m1_dyn", "M1", IS_FROM, IS_TO, pb_only(ExperimentID="S3-PB-M1", Timeframe="1||0||0||49153||N", EnableBodyRatioFilter=False)),
        ("is_s3_pb_m1_fix1", "M1", IS_FROM, IS_TO, pb_only(ExperimentID="S3-PB-M1FIX1", Timeframe="1||0||0||49153||N", StopLossMode="0||0||0||1||N", FixedSLPriceDistance="1.00||0||0||0||N", EnableBodyRatioFilter=False, CommissionPerLotRoundTrip="0.0||0||0||0||N", SimulateOvernightSwap=False)),
        ("is_s3_pb_m5_fix8", "M5", IS_FROM, IS_TO, pb_only(ExperimentID="S3-PB-M5FIX8", Timeframe="5||0||0||49153||N", StopLossMode="0||0||0||1||N", FixedSLPriceDistance="8.00||0||0||0||N", EnableBodyRatioFilter=False, CommissionPerLotRoundTrip="0.0||0||0||0||N", SimulateOvernightSwap=False)),
        ("is_s3_pb_rr15", "M5", IS_FROM, IS_TO, pb_only(ExperimentID="S3-PB-RR15", EnableBodyRatioFilter=False, RiskRewardRatio="1.5||0||0||0||N")),
        ("is_s3_pb_rr20", "M5", IS_FROM, IS_TO, pb_only(ExperimentID="S3-PB-RR20", EnableBodyRatioFilter=False, RiskRewardRatio="2.0||0||0||0||N")),
        ("is_s3_pb_rr25", "M5", IS_FROM, IS_TO, pb_only(ExperimentID="S3-PB-RR25", EnableBodyRatioFilter=False, RiskRewardRatio="2.5||0||0||0||N")),
        ("is_s3_pb_g_hedge", "M5", IS_FROM, IS_TO, pb_only(ExperimentID="S3-PB-G", EnableBodyRatioFilter=False, ConcurrencyMode="1||0||0||2||N", MaxSimultaneousGroups="2||0||0||0||N", MaxSameDirGroups="1||0||0||0||N", MaxOppositeDirGroups="1||0||0||0||N")),
        ("is_s3_pb_h_portcap", "M5", IS_FROM, IS_TO, pb_only(ExperimentID="S3-PB-H", EnableBodyRatioFilter=False, ConcurrencyMode="2||0||0||2||N", MaxSimultaneousGroups="3||0||0||0||N", EnablePortfolioOpenRiskCap=True, MaxPortfolioOpenRiskMoney="75.0||0||0||0||N")),
    ],
    "step3_oos": [
        ("oos_s3_pb_raw", "M5", OOS_FROM, OOS_TO, pb_only(ExperimentID="S3-PB-RAW", EnableBodyRatioFilter=False)),
        ("oos_s3_pb_body", "M5", OOS_FROM, OOS_TO, pb_only(ExperimentID="S3-PB-BODY")),
        ("oos_s3_pb_zone20", "M5", OOS_FROM, OOS_TO, pb_only(ExperimentID="S3-PB-Z20", PullbackTouchATRMult="0.20||0||0||0||N")),
        ("oos_s3_pb_tb3_z15", "M5", OOS_FROM, OOS_TO, pb_only(ExperimentID="S3-PB-TB3Z15", PullbackTrendBars="3||0||0||0||N", PullbackTouchATRMult="0.15||0||0||0||N")),
        ("oos_s3_pb_h1_raw", "M5", OOS_FROM, OOS_TO, pb_only(ExperimentID="S3-PB-H1RAW", EnableBodyRatioFilter=False, EnableH1EMAFilter=True)),
        ("oos_s3_pb_atr65_raw", "M5", OOS_FROM, OOS_TO, pb_only(ExperimentID="S3-PB-A65RAW", EnableBodyRatioFilter=False, EnableATRPercentileFilter=True, ATRPercentileWindow="500||0||0||0||N", MinATRPercentilePct="65.0||0||0||0||N")),
        ("oos_s3_pb_atr65", "M5", OOS_FROM, OOS_TO, pb_only(ExperimentID="S3-PB-ATR65", EnableATRPercentileFilter=True, ATRPercentileWindow="500||0||0||0||N", MinATRPercentilePct="65.0||0||0||0||N")),
        ("oos_s3_pb_m15", "M15", OOS_FROM, OOS_TO, pb_only(ExperimentID="S3-PB-M15", Timeframe="15||0||0||49153||N", EnableBodyRatioFilter=False)),
        ("oos_s3_pb_rr15", "M5", OOS_FROM, OOS_TO, pb_only(ExperimentID="S3-PB-RR15", EnableBodyRatioFilter=False, RiskRewardRatio="1.5||0||0||0||N")),
        ("oos_s3_pb_rr20", "M5", OOS_FROM, OOS_TO, pb_only(ExperimentID="S3-PB-RR20", EnableBodyRatioFilter=False, RiskRewardRatio="2.0||0||0||0||N")),
        ("oos_s3_pb_rr25", "M5", OOS_FROM, OOS_TO, pb_only(ExperimentID="S3-PB-RR25", EnableBodyRatioFilter=False, RiskRewardRatio="2.5||0||0||0||N")),
        ("oos_s3_pb_m1_fix1", "M1", OOS_FROM, OOS_TO, pb_only(ExperimentID="S3-PB-M1FIX1", Timeframe="1||0||0||49153||N", StopLossMode="0||0||0||1||N", FixedSLPriceDistance="1.00||0||0||0||N", EnableBodyRatioFilter=False, CommissionPerLotRoundTrip="0.0||0||0||0||N", SimulateOvernightSwap=False)),
        ("oos_s3_pb_m5_fix8", "M5", OOS_FROM, OOS_TO, pb_only(ExperimentID="S3-PB-M5FIX8", Timeframe="5||0||0||49153||N", StopLossMode="0||0||0||1||N", FixedSLPriceDistance="8.00||0||0||0||N", EnableBodyRatioFilter=False, CommissionPerLotRoundTrip="0.0||0||0||0||N", SimulateOvernightSwap=False)),
    ],
    "step3_extra_pb_and_xover": [
        ("is_xover_h1_body", "M5", IS_FROM, IS_TO, cfg_override(ExperimentID="XO-H1-BODY", PullbackMode="0||0||0||2||N", EnableH1EMAFilter=True)),
        ("oos_xover_h1_body", "M5", OOS_FROM, OOS_TO, cfg_override(ExperimentID="XO-H1-BODY", PullbackMode="0||0||0||2||N", EnableH1EMAFilter=True)),
        ("is_s3_pb_atr50_raw", "M5", IS_FROM, IS_TO, pb_only(ExperimentID="S3-PB-A50RAW", EnableBodyRatioFilter=False, EnableATRPercentileFilter=True, ATRPercentileWindow="500||0||0||0||N", MinATRPercentilePct="50.0||0||0||0||N")),
        ("is_s3_pb_25ret", "M5", IS_FROM, IS_TO, pb_only(ExperimentID="S3-PB-25RET", PullbackMode="1||0||0||2||N", EnableBodyRatioFilter=False)),
        ("is_s3_pb_m15_body", "M15", IS_FROM, IS_TO, pb_only(ExperimentID="S3-PB-M15B", Timeframe="15||0||0||49153||N", EnableBodyRatioFilter=True)),
        ("is_s3_pb_m5_fix3", "M5", IS_FROM, IS_TO, pb_only(ExperimentID="S3-PB-M5FIX3", Timeframe="5||0||0||49153||N", StopLossMode="0||0||0||1||N", FixedSLPriceDistance="3.00||0||0||0||N", EnableBodyRatioFilter=False, CommissionPerLotRoundTrip="0.0||0||0||0||N", SimulateOvernightSwap=False)),
        ("oos_s3_pb_b1_normrange", "M5", OOS_FROM, OOS_TO, pb_only(ExperimentID="S3-PB-B1", EnableNormRangeFilter=True, MinRangeATRMultiple="0.50||0||0||0||N", MaxRangeATRMultiple="2.50||0||0||0||N")),
        ("oos_s3_pb_b2_maxsl", "M5", OOS_FROM, OOS_TO, pb_only(ExperimentID="S3-PB-B2", EnableMaxSLRiskATRFilter=True, MaxSLRiskATRMultiple="2.50||0||0||0||N")),
        ("oos_s3_pb_c_slope10", "M5", OOS_FROM, OOS_TO, pb_only(ExperimentID="S3-PB-C", EnableEMASlopeFilter=True, EMASlopeLookbackBars="10||0||0||0||N")),
        ("oos_s3_pb_d_m15", "M5", OOS_FROM, OOS_TO, pb_only(ExperimentID="S3-PB-D", EnableM15EMAFilter=True)),
        ("oos_s3_pb_m15_body", "M15", OOS_FROM, OOS_TO, pb_only(ExperimentID="S3-PB-M15B", Timeframe="15||0||0||49153||N", EnableBodyRatioFilter=True)),
        ("oos_s3_pb_25ret", "M5", OOS_FROM, OOS_TO, pb_only(ExperimentID="S3-PB-25RET", PullbackMode="1||0||0||2||N", EnableBodyRatioFilter=False)),
        ("oos_s3_pb_m1_dyn", "M1", OOS_FROM, OOS_TO, pb_only(ExperimentID="S3-PB-M1", Timeframe="1||0||0||49153||N", EnableBodyRatioFilter=False)),
        ("oos_s3_pb_g_hedge", "M5", OOS_FROM, OOS_TO, pb_only(ExperimentID="S3-PB-G", EnableBodyRatioFilter=False, ConcurrencyMode="1||0||0||2||N", MaxSimultaneousGroups="2||0||0||0||N", MaxSameDirGroups="1||0||0||0||N", MaxOppositeDirGroups="1||0||0||0||N")),
        ("oos_s3_pb_h_portcap", "M5", OOS_FROM, OOS_TO, pb_only(ExperimentID="S3-PB-H", EnableBodyRatioFilter=False, ConcurrencyMode="2||0||0||2||N", MaxSimultaneousGroups="3||0||0||0||N", EnablePortfolioOpenRiskCap=True, MaxPortfolioOpenRiskMoney="75.0||0||0||0||N")),
        ("oos_s3_pb_m5_fix3", "M5", OOS_FROM, OOS_TO, pb_only(ExperimentID="S3-PB-M5FIX3", Timeframe="5||0||0||49153||N", StopLossMode="0||0||0||1||N", FixedSLPriceDistance="3.00||0||0||0||N", EnableBodyRatioFilter=False, CommissionPerLotRoundTrip="0.0||0||0||0||N", SimulateOvernightSwap=False)),
    ],
    "step3_both_is": [
        ("is_both_raw", "M5", IS_FROM, IS_TO, both_only(ExperimentID="BOTH-RAW", EnableBodyRatioFilter=False)),
        ("is_both_body", "M5", IS_FROM, IS_TO, both_only(ExperimentID="BOTH-BODY")),
        ("is_both_z20_raw", "M5", IS_FROM, IS_TO, both_only(ExperimentID="BOTH-Z20RAW", EnableBodyRatioFilter=False, PullbackTouchATRMult="0.20||0||0||0||N")),
        ("is_both_b1_body", "M5", IS_FROM, IS_TO, both_only(ExperimentID="BOTH-B1", EnableNormRangeFilter=True, MinRangeATRMultiple="0.50||0||0||0||N", MaxRangeATRMultiple="2.50||0||0||0||N")),
        ("is_both_b2_body", "M5", IS_FROM, IS_TO, both_only(ExperimentID="BOTH-B2", EnableMaxSLRiskATRFilter=True, MaxSLRiskATRMultiple="2.50||0||0||0||N")),
        ("is_both_c_slope10", "M5", IS_FROM, IS_TO, both_only(ExperimentID="BOTH-C", EnableEMASlopeFilter=True, EMASlopeLookbackBars="10||0||0||0||N")),
        ("is_both_d_m15", "M5", IS_FROM, IS_TO, both_only(ExperimentID="BOTH-D", EnableM15EMAFilter=True)),
        ("is_both_h1", "M5", IS_FROM, IS_TO, both_only(ExperimentID="BOTH-H1", EnableH1EMAFilter=True)),
        ("is_both_atr65", "M5", IS_FROM, IS_TO, both_only(ExperimentID="BOTH-ATR65", EnableATRPercentileFilter=True, ATRPercentileWindow="500||0||0||0||N", MinATRPercentilePct="65.0||0||0||0||N")),
        ("is_both_m15", "M15", IS_FROM, IS_TO, both_only(ExperimentID="BOTH-M15", Timeframe="15||0||0||49153||N", EnableBodyRatioFilter=False)),
        ("is_both_m1_dyn", "M1", IS_FROM, IS_TO, both_only(ExperimentID="BOTH-M1", Timeframe="1||0||0||49153||N", EnableBodyRatioFilter=False)),
        ("is_both_m1_fix1", "M1", IS_FROM, IS_TO, both_only(ExperimentID="BOTH-M1FIX1", Timeframe="1||0||0||49153||N", StopLossMode="0||0||0||1||N", FixedSLPriceDistance="1.00||0||0||0||N", EnableBodyRatioFilter=False, CommissionPerLotRoundTrip="0.0||0||0||0||N", SimulateOvernightSwap=False)),
        ("is_both_m5_fix8", "M5", IS_FROM, IS_TO, both_only(ExperimentID="BOTH-M5FIX8", Timeframe="5||0||0||49153||N", StopLossMode="0||0||0||1||N", FixedSLPriceDistance="8.00||0||0||0||N", EnableBodyRatioFilter=False, CommissionPerLotRoundTrip="0.0||0||0||0||N", SimulateOvernightSwap=False)),
        ("is_both_rr15", "M5", IS_FROM, IS_TO, both_only(ExperimentID="BOTH-RR15", RiskRewardRatio="1.5||0||0||0||N")),
        ("is_both_rr20", "M5", IS_FROM, IS_TO, both_only(ExperimentID="BOTH-RR20", RiskRewardRatio="2.0||0||0||0||N")),
        ("is_both_g_hedge", "M5", IS_FROM, IS_TO, both_only(ExperimentID="BOTH-G", ConcurrencyMode="1||0||0||2||N", MaxSimultaneousGroups="2||0||0||0||N", MaxSameDirGroups="1||0||0||0||N", MaxOppositeDirGroups="1||0||0||0||N")),
        ("is_both_h_portcap", "M5", IS_FROM, IS_TO, both_only(ExperimentID="BOTH-H", ConcurrencyMode="2||0||0||2||N", MaxSimultaneousGroups="3||0||0||0||N", EnablePortfolioOpenRiskCap=True, MaxPortfolioOpenRiskMoney="75.0||0||0||0||N")),
    ],
    "step3_both_oos": [
        ("oos_both_raw", "M5", OOS_FROM, OOS_TO, both_only(ExperimentID="BOTH-RAW", EnableBodyRatioFilter=False)),
        ("oos_both_body", "M5", OOS_FROM, OOS_TO, both_only(ExperimentID="BOTH-BODY")),
        ("oos_both_z20_raw", "M5", OOS_FROM, OOS_TO, both_only(ExperimentID="BOTH-Z20RAW", EnableBodyRatioFilter=False, PullbackTouchATRMult="0.20||0||0||0||N")),
        ("oos_both_b1_body", "M5", OOS_FROM, OOS_TO, both_only(ExperimentID="BOTH-B1", EnableNormRangeFilter=True, MinRangeATRMultiple="0.50||0||0||0||N", MaxRangeATRMultiple="2.50||0||0||0||N")),
        ("oos_both_b2_body", "M5", OOS_FROM, OOS_TO, both_only(ExperimentID="BOTH-B2", EnableMaxSLRiskATRFilter=True, MaxSLRiskATRMultiple="2.50||0||0||0||N")),
        ("oos_both_c_slope10", "M5", OOS_FROM, OOS_TO, both_only(ExperimentID="BOTH-C", EnableEMASlopeFilter=True, EMASlopeLookbackBars="10||0||0||0||N")),
        ("oos_both_d_m15", "M5", OOS_FROM, OOS_TO, both_only(ExperimentID="BOTH-D", EnableM15EMAFilter=True)),
        ("oos_both_h1", "M5", OOS_FROM, OOS_TO, both_only(ExperimentID="BOTH-H1", EnableH1EMAFilter=True)),
        ("oos_both_atr65", "M5", OOS_FROM, OOS_TO, both_only(ExperimentID="BOTH-ATR65", EnableATRPercentileFilter=True, ATRPercentileWindow="500||0||0||0||N", MinATRPercentilePct="65.0||0||0||0||N")),
        ("oos_both_m15", "M15", OOS_FROM, OOS_TO, both_only(ExperimentID="BOTH-M15", Timeframe="15||0||0||49153||N", EnableBodyRatioFilter=False)),
        ("oos_both_m1_dyn", "M1", OOS_FROM, OOS_TO, both_only(ExperimentID="BOTH-M1", Timeframe="1||0||0||49153||N", EnableBodyRatioFilter=False)),
        ("oos_both_m1_fix1", "M1", OOS_FROM, OOS_TO, both_only(ExperimentID="BOTH-M1FIX1", Timeframe="1||0||0||49153||N", StopLossMode="0||0||0||1||N", FixedSLPriceDistance="1.00||0||0||0||N", EnableBodyRatioFilter=False, CommissionPerLotRoundTrip="0.0||0||0||0||N", SimulateOvernightSwap=False)),
        ("oos_both_m5_fix8", "M5", OOS_FROM, OOS_TO, both_only(ExperimentID="BOTH-M5FIX8", Timeframe="5||0||0||49153||N", StopLossMode="0||0||0||1||N", FixedSLPriceDistance="8.00||0||0||0||N", EnableBodyRatioFilter=False, CommissionPerLotRoundTrip="0.0||0||0||0||N", SimulateOvernightSwap=False)),
        ("oos_both_rr15", "M5", OOS_FROM, OOS_TO, both_only(ExperimentID="BOTH-RR15", RiskRewardRatio="1.5||0||0||0||N")),
        ("oos_both_rr20", "M5", OOS_FROM, OOS_TO, both_only(ExperimentID="BOTH-RR20", RiskRewardRatio="2.0||0||0||0||N")),
        ("oos_both_g_hedge", "M5", OOS_FROM, OOS_TO, both_only(ExperimentID="BOTH-G", ConcurrencyMode="1||0||0||2||N", MaxSimultaneousGroups="2||0||0||0||N", MaxSameDirGroups="1||0||0||0||N", MaxOppositeDirGroups="1||0||0||0||N")),
        ("oos_both_h_portcap", "M5", OOS_FROM, OOS_TO, both_only(ExperimentID="BOTH-H", ConcurrencyMode="2||0||0||2||N", MaxSimultaneousGroups="3||0||0||0||N", EnablePortfolioOpenRiskCap=True, MaxPortfolioOpenRiskMoney="75.0||0||0||0||N")),
    ],
    "rr_opt_tests": [
        ("is_rr20_slp_atr50", "M5", IS_FROM, IS_TO, cfg_override(ExperimentID="RR20-SLP-A50", PullbackMode="0||0||0||2||N", RiskRewardRatio="2.0||0||0||0||N", EnableEMASlopeFilter=True, EMASlopeLookbackBars="10||0||0||0||N", EnableATRPercentileFilter=True, ATRPercentileWindow="500||0||0||0||N", MinATRPercentilePct="50.0||0||0||0||N")),
        ("oos_rr20_slp_atr50", "M5", OOS_FROM, OOS_TO, cfg_override(ExperimentID="RR20-SLP-A50", PullbackMode="0||0||0||2||N", RiskRewardRatio="2.0||0||0||0||N", EnableEMASlopeFilter=True, EMASlopeLookbackBars="10||0||0||0||N", EnableATRPercentileFilter=True, ATRPercentileWindow="500||0||0||0||N", MinATRPercentilePct="50.0||0||0||0||N")),
        ("is_rr15_slp_atr50", "M5", IS_FROM, IS_TO, cfg_override(ExperimentID="RR15-SLP-A50", PullbackMode="0||0||0||2||N", RiskRewardRatio="1.5||0||0||0||N", EnableEMASlopeFilter=True, EMASlopeLookbackBars="10||0||0||0||N", EnableATRPercentileFilter=True, ATRPercentileWindow="500||0||0||0||N", MinATRPercentilePct="50.0||0||0||0||N")),
        ("oos_rr15_slp_atr50", "M5", OOS_FROM, OOS_TO, cfg_override(ExperimentID="RR15-SLP-A50", PullbackMode="0||0||0||2||N", RiskRewardRatio="1.5||0||0||0||N", EnableEMASlopeFilter=True, EMASlopeLookbackBars="10||0||0||0||N", EnableATRPercentileFilter=True, ATRPercentileWindow="500||0||0||0||N", MinATRPercentilePct="50.0||0||0||0||N")),
        ("is_rr20_asia07", "M5", IS_FROM, IS_TO, cfg_override(ExperimentID="RR20-ASIA07", PullbackMode="0||0||0||2||N", RiskRewardRatio="2.0||0||0||0||N", EnableSessionFilter=True, SessionStartHour="0||0||0||0||N", SessionEndHour="7||0||0||0||N")),
        ("oos_rr20_asia07", "M5", OOS_FROM, OOS_TO, cfg_override(ExperimentID="RR20-ASIA07", PullbackMode="0||0||0||2||N", RiskRewardRatio="2.0||0||0||0||N", EnableSessionFilter=True, SessionStartHour="0||0||0||0||N", SessionEndHour="7||0||0||0||N")),
        ("is_rr15_asia07", "M5", IS_FROM, IS_TO, cfg_override(ExperimentID="RR15-ASIA07", PullbackMode="0||0||0||2||N", RiskRewardRatio="1.5||0||0||0||N", EnableSessionFilter=True, SessionStartHour="0||0||0||0||N", SessionEndHour="7||0||0||0||N")),
        ("oos_rr15_asia07", "M5", OOS_FROM, OOS_TO, cfg_override(ExperimentID="RR15-ASIA07", PullbackMode="0||0||0||2||N", RiskRewardRatio="1.5||0||0||0||N", EnableSessionFilter=True, SessionStartHour="0||0||0||0||N", SessionEndHour="7||0||0||0||N")),
        ("is_rr20_slp_only", "M5", IS_FROM, IS_TO, cfg_override(ExperimentID="RR20-SLP", PullbackMode="0||0||0||2||N", RiskRewardRatio="2.0||0||0||0||N", EnableEMASlopeFilter=True, EMASlopeLookbackBars="10||0||0||0||N")),
        ("oos_rr20_slp_only", "M5", OOS_FROM, OOS_TO, cfg_override(ExperimentID="RR20-SLP", PullbackMode="0||0||0||2||N", RiskRewardRatio="2.0||0||0||0||N", EnableEMASlopeFilter=True, EMASlopeLookbackBars="10||0||0||0||N")),
        ("is_pb_rr20_ext08_a07", "M5", IS_FROM, IS_TO, pb_only(ExperimentID="PB-RR20-E08A07", EnableBodyRatioFilter=False, RiskRewardRatio="2.0||0||0||0||N", EnableMaxEMADistFilter=True, MaxEMADistATRMultiple="0.80||0||0||0||N", EnableSessionFilter=True, SessionStartHour="0||0||0||0||N", SessionEndHour="7||0||0||0||N")),
        ("oos_pb_rr20_ext08_a07", "M5", OOS_FROM, OOS_TO, pb_only(ExperimentID="PB-RR20-E08A07", EnableBodyRatioFilter=False, RiskRewardRatio="2.0||0||0||0||N", EnableMaxEMADistFilter=True, MaxEMADistATRMultiple="0.80||0||0||0||N", EnableSessionFilter=True, SessionStartHour="0||0||0||0||N", SessionEndHour="7||0||0||0||N")),
    ],
    "scalp_is": [
        ("is_sclp_rr10_slp_a50", "M5", IS_FROM, IS_TO, cfg_override(ExperimentID="SCLP-RR10", PullbackMode="0||0||0||2||N", RiskRewardRatio="1.0||0||0||0||N", EnableEMASlopeFilter=True, EMASlopeLookbackBars="10||0||0||0||N", EnableATRPercentileFilter=True, ATRPercentileWindow="500||0||0||0||N", MinATRPercentilePct="50.0||0||0||0||N")),
        ("is_sclp_rr075_slp_a50", "M5", IS_FROM, IS_TO, cfg_override(ExperimentID="SCLP-RR075", PullbackMode="0||0||0||2||N", RiskRewardRatio="0.75||0||0||0||N", EnableEMASlopeFilter=True, EMASlopeLookbackBars="10||0||0||0||N", EnableATRPercentileFilter=True, ATRPercentileWindow="500||0||0||0||N", MinATRPercentilePct="50.0||0||0||0||N")),
        ("is_sclp_m5_f2x2", "M5", IS_FROM, IS_TO, cfg_override(ExperimentID="SCLP-M5-2X2", PullbackMode="0||0||0||2||N", StopLossMode="0||0||0||1||N", FixedSLPriceDistance="2.00||0||0||0||N", RiskRewardRatio="1.0||0||0||0||N", EnableEMASlopeFilter=True, EMASlopeLookbackBars="10||0||0||0||N", EnableATRPercentileFilter=True, ATRPercentileWindow="500||0||0||0||N", MinATRPercentilePct="50.0||0||0||0||N")),
        ("is_sclp_m5_f2x1", "M5", IS_FROM, IS_TO, cfg_override(ExperimentID="SCLP-M5-2X1", PullbackMode="0||0||0||2||N", StopLossMode="0||0||0||1||N", FixedSLPriceDistance="2.00||0||0||0||N", RiskRewardRatio="0.50||0||0||0||N", EnableEMASlopeFilter=True, EMASlopeLookbackBars="10||0||0||0||N", EnableATRPercentileFilter=True, ATRPercentileWindow="500||0||0||0||N", MinATRPercentilePct="50.0||0||0||0||N")),
        ("is_sclp_m1_f15x15", "M1", IS_FROM, IS_TO, cfg_override(ExperimentID="SCLP-M1-15X15", Timeframe="1||0||0||49153||N", PullbackMode="0||0||0||2||N", StopLossMode="0||0||0||1||N", FixedSLPriceDistance="1.50||0||0||0||N", RiskRewardRatio="1.0||0||0||0||N", EnableEMASlopeFilter=True, EMASlopeLookbackBars="10||0||0||0||N", EnableATRPercentileFilter=True, ATRPercentileWindow="500||0||0||0||N", MinATRPercentilePct="50.0||0||0||0||N")),
        ("is_pb_sclp_rr10", "M5", IS_FROM, IS_TO, pb_only(ExperimentID="PB-SCLP-RR10", EnableBodyRatioFilter=False, RiskRewardRatio="1.0||0||0||0||N", EnableMaxEMADistFilter=True, MaxEMADistATRMultiple="0.80||0||0||0||N", EnableEMASlopeFilter=True, EMASlopeLookbackBars="10||0||0||0||N", EnableATRPercentileFilter=True, ATRPercentileWindow="500||0||0||0||N", MinATRPercentilePct="50.0||0||0||0||N")),
        ("is_m5_fix13_slp_a50", "M5", IS_FROM, IS_TO, cfg_override(ExperimentID="M5-F13-SA50", PullbackMode="0||0||0||2||N", StopLossMode="0||0||0||1||N", FixedSLPriceDistance="1.00||0||0||0||N", RiskRewardRatio="3.0||0||0||0||N", EnableEMASlopeFilter=True, EMASlopeLookbackBars="10||0||0||0||N", EnableATRPercentileFilter=True, ATRPercentileWindow="500||0||0||0||N", MinATRPercentilePct="50.0||0||0||0||N")),
        ("is_m5_fix13_slp_a50_0c", "M5", IS_FROM, IS_TO, cfg_override(ExperimentID="M5-F13-SA50-0C", PullbackMode="0||0||0||2||N", StopLossMode="0||0||0||1||N", FixedSLPriceDistance="1.00||0||0||0||N", RiskRewardRatio="3.0||0||0||0||N", EnableEMASlopeFilter=True, EMASlopeLookbackBars="10||0||0||0||N", EnableATRPercentileFilter=True, ATRPercentileWindow="500||0||0||0||N", MinATRPercentilePct="50.0||0||0||0||N", CommissionPerLotRoundTrip="0.0||0||0||0||N", SimulateOvernightSwap=False)),
        ("is_m1_fix13_slp_a50", "M1", IS_FROM, IS_TO, cfg_override(ExperimentID="M1-F13-SA50", Timeframe="1||0||0||49153||N", PullbackMode="0||0||0||2||N", StopLossMode="0||0||0||1||N", FixedSLPriceDistance="1.00||0||0||0||N", RiskRewardRatio="3.0||0||0||0||N", EnableEMASlopeFilter=True, EMASlopeLookbackBars="10||0||0||0||N", EnableATRPercentileFilter=True, ATRPercentileWindow="500||0||0||0||N", MinATRPercentilePct="50.0||0||0||0||N")),
        ("is_m5_pb_fix13_slp", "M5", IS_FROM, IS_TO, pb_only(ExperimentID="M5-PB-F13-SLP", EnableBodyRatioFilter=False, StopLossMode="0||0||0||1||N", FixedSLPriceDistance="1.00||0||0||0||N", RiskRewardRatio="3.0||0||0||0||N", EnableEMASlopeFilter=True, EMASlopeLookbackBars="10||0||0||0||N", EnableATRPercentileFilter=True, ATRPercentileWindow="500||0||0||0||N", MinATRPercentilePct="50.0||0||0||0||N")),
    ],
    "scalp_oos": [
        ("oos_sclp_rr10_slp_a50", "M5", OOS_FROM, OOS_TO, cfg_override(ExperimentID="SCLP-RR10", PullbackMode="0||0||0||2||N", RiskRewardRatio="1.0||0||0||0||N", EnableEMASlopeFilter=True, EMASlopeLookbackBars="10||0||0||0||N", EnableATRPercentileFilter=True, ATRPercentileWindow="500||0||0||0||N", MinATRPercentilePct="50.0||0||0||0||N")),
        ("oos_sclp_rr075_slp_a50", "M5", OOS_FROM, OOS_TO, cfg_override(ExperimentID="SCLP-RR075", PullbackMode="0||0||0||2||N", RiskRewardRatio="0.75||0||0||0||N", EnableEMASlopeFilter=True, EMASlopeLookbackBars="10||0||0||0||N", EnableATRPercentileFilter=True, ATRPercentileWindow="500||0||0||0||N", MinATRPercentilePct="50.0||0||0||0||N")),
        ("oos_sclp_m5_f2x2", "M5", OOS_FROM, OOS_TO, cfg_override(ExperimentID="SCLP-M5-2X2", PullbackMode="0||0||0||2||N", StopLossMode="0||0||0||1||N", FixedSLPriceDistance="2.00||0||0||0||N", RiskRewardRatio="1.0||0||0||0||N", EnableEMASlopeFilter=True, EMASlopeLookbackBars="10||0||0||0||N", EnableATRPercentileFilter=True, ATRPercentileWindow="500||0||0||0||N", MinATRPercentilePct="50.0||0||0||0||N")),
        ("oos_sclp_m5_f2x1", "M5", OOS_FROM, OOS_TO, cfg_override(ExperimentID="SCLP-M5-2X1", PullbackMode="0||0||0||2||N", StopLossMode="0||0||0||1||N", FixedSLPriceDistance="2.00||0||0||0||N", RiskRewardRatio="0.50||0||0||0||N", EnableEMASlopeFilter=True, EMASlopeLookbackBars="10||0||0||0||N", EnableATRPercentileFilter=True, ATRPercentileWindow="500||0||0||0||N", MinATRPercentilePct="50.0||0||0||0||N")),
        ("oos_sclp_m1_f15x15", "M1", OOS_FROM, OOS_TO, cfg_override(ExperimentID="SCLP-M1-15X15", Timeframe="1||0||0||49153||N", PullbackMode="0||0||0||2||N", StopLossMode="0||0||0||1||N", FixedSLPriceDistance="1.50||0||0||0||N", RiskRewardRatio="1.0||0||0||0||N", EnableEMASlopeFilter=True, EMASlopeLookbackBars="10||0||0||0||N", EnableATRPercentileFilter=True, ATRPercentileWindow="500||0||0||0||N", MinATRPercentilePct="50.0||0||0||0||N")),
        ("oos_pb_sclp_rr10", "M5", OOS_FROM, OOS_TO, pb_only(ExperimentID="PB-SCLP-RR10", EnableBodyRatioFilter=False, RiskRewardRatio="1.0||0||0||0||N", EnableMaxEMADistFilter=True, MaxEMADistATRMultiple="0.80||0||0||0||N", EnableEMASlopeFilter=True, EMASlopeLookbackBars="10||0||0||0||N", EnableATRPercentileFilter=True, ATRPercentileWindow="500||0||0||0||N", MinATRPercentilePct="50.0||0||0||0||N")),
        ("oos_m5_fix13_slp_a50", "M5", OOS_FROM, OOS_TO, cfg_override(ExperimentID="M5-F13-SA50", PullbackMode="0||0||0||2||N", StopLossMode="0||0||0||1||N", FixedSLPriceDistance="1.00||0||0||0||N", RiskRewardRatio="3.0||0||0||0||N", EnableEMASlopeFilter=True, EMASlopeLookbackBars="10||0||0||0||N", EnableATRPercentileFilter=True, ATRPercentileWindow="500||0||0||0||N", MinATRPercentilePct="50.0||0||0||0||N")),
        ("oos_m5_fix13_slp_a50_0c", "M5", OOS_FROM, OOS_TO, cfg_override(ExperimentID="M5-F13-SA50-0C", PullbackMode="0||0||0||2||N", StopLossMode="0||0||0||1||N", FixedSLPriceDistance="1.00||0||0||0||N", RiskRewardRatio="3.0||0||0||0||N", EnableEMASlopeFilter=True, EMASlopeLookbackBars="10||0||0||0||N", EnableATRPercentileFilter=True, ATRPercentileWindow="500||0||0||0||N", MinATRPercentilePct="50.0||0||0||0||N", CommissionPerLotRoundTrip="0.0||0||0||0||N", SimulateOvernightSwap=False)),
        ("oos_m5_fix13_lot005", "M5", OOS_FROM, OOS_TO, cfg_override(ExperimentID="M5-F13-005L", LotSizePerTrade="0.05||0||0||0||N", PullbackMode="0||0||0||2||N", StopLossMode="0||0||0||1||N", FixedSLPriceDistance="1.00||0||0||0||N", RiskRewardRatio="3.0||0||0||0||N", EnableEMASlopeFilter=True, EMASlopeLookbackBars="10||0||0||0||N", EnableATRPercentileFilter=True, ATRPercentileWindow="500||0||0||0||N", MinATRPercentilePct="50.0||0||0||0||N")),
        ("oos_m1_fix13_slp_a50", "M1", OOS_FROM, OOS_TO, cfg_override(ExperimentID="M1-F13-SA50", Timeframe="1||0||0||49153||N", PullbackMode="0||0||0||2||N", StopLossMode="0||0||0||1||N", FixedSLPriceDistance="1.00||0||0||0||N", RiskRewardRatio="3.0||0||0||0||N", EnableEMASlopeFilter=True, EMASlopeLookbackBars="10||0||0||0||N", EnableATRPercentileFilter=True, ATRPercentileWindow="500||0||0||0||N", MinATRPercentilePct="50.0||0||0||0||N")),
        ("oos_m5_pb_fix13_slp", "M5", OOS_FROM, OOS_TO, pb_only(ExperimentID="M5-PB-F13-SLP", EnableBodyRatioFilter=False, StopLossMode="0||0||0||1||N", FixedSLPriceDistance="1.00||0||0||0||N", RiskRewardRatio="3.0||0||0||0||N", EnableEMASlopeFilter=True, EMASlopeLookbackBars="10||0||0||0||N", EnableATRPercentileFilter=True, ATRPercentileWindow="500||0||0||0||N", MinATRPercentilePct="50.0||0||0||0||N")),
    ],
    "sclp_improve": [
        ("is_sclp_b55", "M5", IS_FROM, IS_TO, cfg_override(ExperimentID="SCLP-B55", PullbackMode="0||0||0||2||N", RiskRewardRatio="0.75||0||0||0||N", MinBodyToRangeRatio="0.55||0||0||0||N", EnableEMASlopeFilter=True, EMASlopeLookbackBars="10||0||0||0||N", EnableATRPercentileFilter=True, ATRPercentileWindow="500||0||0||0||N", MinATRPercentilePct="50.0||0||0||0||N")),
        ("oos_sclp_b55", "M5", OOS_FROM, OOS_TO, cfg_override(ExperimentID="SCLP-B55", PullbackMode="0||0||0||2||N", RiskRewardRatio="0.75||0||0||0||N", MinBodyToRangeRatio="0.55||0||0||0||N", EnableEMASlopeFilter=True, EMASlopeLookbackBars="10||0||0||0||N", EnableATRPercentileFilter=True, ATRPercentileWindow="500||0||0||0||N", MinATRPercentilePct="50.0||0||0||0||N")),
        ("is_sclp_r090", "M5", IS_FROM, IS_TO, cfg_override(ExperimentID="SCLP-R090", PullbackMode="0||0||0||2||N", RiskRewardRatio="0.75||0||0||0||N", EnableNormRangeFilter=True, MinRangeATRMultiple="0.90||0||0||0||N", MaxRangeATRMultiple="0.0||0||0||0||N", EnableEMASlopeFilter=True, EMASlopeLookbackBars="10||0||0||0||N", EnableATRPercentileFilter=True, ATRPercentileWindow="500||0||0||0||N", MinATRPercentilePct="50.0||0||0||0||N")),
        ("oos_sclp_r090", "M5", OOS_FROM, OOS_TO, cfg_override(ExperimentID="SCLP-R090", PullbackMode="0||0||0||2||N", RiskRewardRatio="0.75||0||0||0||N", EnableNormRangeFilter=True, MinRangeATRMultiple="0.90||0||0||0||N", MaxRangeATRMultiple="0.0||0||0||0||N", EnableEMASlopeFilter=True, EMASlopeLookbackBars="10||0||0||0||N", EnableATRPercentileFilter=True, ATRPercentileWindow="500||0||0||0||N", MinATRPercentilePct="50.0||0||0||0||N")),
        ("is_sclp_r100", "M5", IS_FROM, IS_TO, cfg_override(ExperimentID="SCLP-R100", PullbackMode="0||0||0||2||N", RiskRewardRatio="0.75||0||0||0||N", EnableNormRangeFilter=True, MinRangeATRMultiple="1.00||0||0||0||N", MaxRangeATRMultiple="0.0||0||0||0||N", EnableEMASlopeFilter=True, EMASlopeLookbackBars="10||0||0||0||N", EnableATRPercentileFilter=True, ATRPercentileWindow="500||0||0||0||N", MinATRPercentilePct="50.0||0||0||0||N")),
        ("oos_sclp_r100", "M5", OOS_FROM, OOS_TO, cfg_override(ExperimentID="SCLP-R100", PullbackMode="0||0||0||2||N", RiskRewardRatio="0.75||0||0||0||N", EnableNormRangeFilter=True, MinRangeATRMultiple="1.00||0||0||0||N", MaxRangeATRMultiple="0.0||0||0||0||N", EnableEMASlopeFilter=True, EMASlopeLookbackBars="10||0||0||0||N", EnableATRPercentileFilter=True, ATRPercentileWindow="500||0||0||0||N", MinATRPercentilePct="50.0||0||0||0||N")),
        ("is_sclp_base_sp25", "M5", IS_FROM, IS_TO, cfg_override(ExperimentID="SCLP-SP25", PullbackMode="0||0||0||2||N", RiskRewardRatio="0.75||0||0||0||N", EnableEMASlopeFilter=True, EMASlopeLookbackBars="10||0||0||0||N", EnableATRPercentileFilter=True, ATRPercentileWindow="500||0||0||0||N", MinATRPercentilePct="50.0||0||0||0||N", SlippagePointsPerSide="3.0||0||0||0||N")),
        ("oos_sclp_base_sp25", "M5", OOS_FROM, OOS_TO, cfg_override(ExperimentID="SCLP-SP25", PullbackMode="0||0||0||2||N", RiskRewardRatio="0.75||0||0||0||N", EnableEMASlopeFilter=True, EMASlopeLookbackBars="10||0||0||0||N", EnableATRPercentileFilter=True, ATRPercentileWindow="500||0||0||0||N", MinATRPercentilePct="50.0||0||0||0||N", SlippagePointsPerSide="3.0||0||0||0||N")),
        ("is_sclp_r100_sp25", "M5", IS_FROM, IS_TO, cfg_override(ExperimentID="SCLP-R100-SP25", PullbackMode="0||0||0||2||N", RiskRewardRatio="0.75||0||0||0||N", EnableNormRangeFilter=True, MinRangeATRMultiple="1.00||0||0||0||N", MaxRangeATRMultiple="0.0||0||0||0||N", EnableEMASlopeFilter=True, EMASlopeLookbackBars="10||0||0||0||N", EnableATRPercentileFilter=True, ATRPercentileWindow="500||0||0||0||N", MinATRPercentilePct="50.0||0||0||0||N", SlippagePointsPerSide="3.0||0||0||0||N")),
        ("oos_sclp_r100_sp25", "M5", OOS_FROM, OOS_TO, cfg_override(ExperimentID="SCLP-R100-SP25", PullbackMode="0||0||0||2||N", RiskRewardRatio="0.75||0||0||0||N", EnableNormRangeFilter=True, MinRangeATRMultiple="1.00||0||0||0||N", MaxRangeATRMultiple="0.0||0||0||0||N", EnableEMASlopeFilter=True, EMASlopeLookbackBars="10||0||0||0||N", EnableATRPercentileFilter=True, ATRPercentileWindow="500||0||0||0||N", MinATRPercentilePct="50.0||0||0||0||N", SlippagePointsPerSide="3.0||0||0||0||N")),
        ("is_sclp_r100_cb5", "M5", IS_FROM, IS_TO, cfg_override(ExperimentID="SCLP-R100-CB5", PullbackMode="0||0||0||2||N", RiskRewardRatio="0.75||0||0||0||N", EnableNormRangeFilter=True, MinRangeATRMultiple="1.00||0||0||0||N", MaxRangeATRMultiple="0.0||0||0||0||N", EnableEMASlopeFilter=True, EMASlopeLookbackBars="10||0||0||0||N", EnableATRPercentileFilter=True, ATRPercentileWindow="500||0||0||0||N", MinATRPercentilePct="50.0||0||0||0||N", MaximumConsecutiveLosingGroups="5||0||0||0||N")),
        ("oos_sclp_r100_cb5", "M5", OOS_FROM, OOS_TO, cfg_override(ExperimentID="SCLP-R100-CB5", PullbackMode="0||0||0||2||N", RiskRewardRatio="0.75||0||0||0||N", EnableNormRangeFilter=True, MinRangeATRMultiple="1.00||0||0||0||N", MaxRangeATRMultiple="0.0||0||0||0||N", EnableEMASlopeFilter=True, EMASlopeLookbackBars="10||0||0||0||N", EnableATRPercentileFilter=True, ATRPercentileWindow="500||0||0||0||N", MinATRPercentilePct="50.0||0||0||0||N", MaximumConsecutiveLosingGroups="5||0||0||0||N")),
    ],
}


if __name__ == "__main__":
    batch = sys.argv[1] if len(sys.argv) > 1 else "batch1"
    for item in EXPERIMENTS[batch]:
        run_test(*item, model=4)
