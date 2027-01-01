import sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).parent))
from run_p4_vwap_research import run_test

if __name__ == "__main__":
    SESS_OVL = {
        "EnableSessionFilter": True,
        "EnableLondonSession": False,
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
    base = {
        "ExecutionMode": "0||0||0||1||N",
        "AllowRealAccountExecution": False,
        "ExperimentID": "VWAP9-FINAL",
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
        "EnableATRRangeFilter": True,
        "MinATRPrice": "5.00||0||0||0||N",
        "MaxATRPrice": "25.0||0||0||0||N",
        "EnableVWAPExtensionCap": False,
        "MaxCloseToVWAP_ATR": "1.50||0||0||0||N",
        "MaxAllowedSpreadPoints": "35.0||0||0||0||N",
        "CooldownMinutesAfterSignal": "0||0||0||0||N",
        **SESS_OVL,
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
        # 1. Exact Broker Mode check on winner (r10_ovl_atr5)
        ("p4_vwap3_r10_ovl_atr5_BRK", {**base, "ExecutionMode": "1||0||0||1||N"}),
        # 2. ATR >= 4.00 (plateau check)
        ("p4_vwap3_r10_ovl_atr4", {**base, "MinATRPrice": "4.00||0||0||0||N"}),
        # 3. R:R = 1.50 (higher win rate check)
        ("p4_vwap3_r10_ovl_atr5_rr15", {**base, "RiskRewardRatio": "1.50||0||0||0||N"}),
        # 4. Gentle 15% Pullback on winner
        ("p4_vwap3_r10_ovl_atr5_pb15", {**base, "PullbackMode": "1||0||0||2||N", "PullbackRetracePct": "15.0||0||0||0||N"}),
        # 5. ATR >= 5.00 with Extended Overlap (15:00-21:59 EET, capturing Hr 19-21 too)
        ("p4_vwap3_r10_extovl_atr5", {**base, "OverlapEndHour": "22||0||0||23||N"}),
    ]

    summary = []
    for name, inp in cands:
        is_r = run_test(name + "_IS", "M5", "2025.12.18", "2026.08.31", inp)
        oos_r = run_test(name + "_OOS", "M5", "2026.09.01", "2026.12.18", inp)
        summary.append((name, is_r, oos_r))

    print("\n================ VWAP+9EMA FINAL CANDIDATE CHECK ================")
    for name, is_r, oos_r in summary:
        tot_net = round(is_r["net"] + oos_r["net"], 2)
        tot_grps = is_r["grps"] + oos_r["grps"]
        print(
            f"{name:28s} | IS: {is_r['grps']:3d} {is_r['wr']:5.2f}% Net=${is_r['net']:7.2f} PF={is_r['pf']:4.2f}"
            f" | OOS: {oos_r['grps']:3d} {oos_r['wr']:5.2f}% Net=${oos_r['net']:7.2f} PF={oos_r['pf']:4.2f}"
            f" | 12M Tot: {tot_grps:3d} Net=${tot_net:7.2f}"
        )
