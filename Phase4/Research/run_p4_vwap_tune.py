import sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).parent))
from run_p4_vwap_research import run_test

if __name__ == "__main__":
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
        "ExperimentID": "VWAP9-RES-V2",
        "EnableTrading": True,
        "Timeframe": "5||0||0||49153||N",
        "EMAPeriod": "9||0||0||0||N",
        "VWAPResetHour": "10||0||0||23||N",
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
        "MinATRPrice": "5.00||0||0||0||N",
        "MaxATRPrice": "25.0||0||0||0||N",
        "EnableVWAPExtensionCap": False,
        "MaxCloseToVWAP_ATR": "1.50||0||0||0||N",
        "MaxAllowedSpreadPoints": "35.0||0||0||0||N",
        "CooldownMinutesAfterSignal": "0||0||0||0||N",
        **SESS_BOTH,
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

    cands = [
        ("p4_vwap2_r10_ovl", {**base, **SESS_OVL}),
        ("p4_vwap2_r15_ovl", {**base, **SESS_OVL, "VWAPResetHour": "15||0||0||23||N"}),
        ("p4_vwap2_r10_both_atr5", {**base, **SESS_BOTH, "EnableATRRangeFilter": True, "MinATRPrice": "5.00||0||0||0||N", "MaxATRPrice": "25.0||0||0||0||N"}),
        ("p4_vwap2_r10_ovl_atr5", {**base, **SESS_OVL, "EnableATRRangeFilter": True, "MinATRPrice": "5.00||0||0||0||N", "MaxATRPrice": "25.0||0||0||0||N"}),
        ("p4_vwap2_r10_both_pb25", {**base, **SESS_BOTH, "PullbackMode": "1||0||0||2||N"}),
        ("p4_vwap2_r10_ovl_pb25", {**base, **SESS_OVL, "PullbackMode": "1||0||0||2||N"}),
        ("p4_vwap2_r10_both_rr15", {**base, **SESS_BOTH, "RiskRewardRatio": "1.50||0||0||0||N"}),
    ]

    summary = []
    for name, inp in cands:
        is_r = run_test(name + "_IS", "M5", "2025.12.18", "2026.08.31", inp)
        oos_r = run_test(name + "_OOS", "M5", "2026.09.01", "2026.12.18", inp)
        summary.append((name, is_r, oos_r))

    print("\n================ VWAP+9EMA IS vs OOS (FULL 12M CHECK) ================")
    for name, is_r, oos_r in summary:
        tot_net = round(is_r["net"] + oos_r["net"], 2)
        tot_grps = is_r["grps"] + oos_r["grps"]
        print(
            f"{name:24s} | IS: {is_r['grps']:3d} {is_r['wr']:5.2f}% Net=${is_r['net']:7.2f} PF={is_r['pf']:4.2f}"
            f" | OOS: {oos_r['grps']:3d} {oos_r['wr']:5.2f}% Net=${oos_r['net']:7.2f} PF={oos_r['pf']:4.2f}"
            f" | 12M Tot: {tot_grps:3d} Net=${tot_net:7.2f}"
        )
