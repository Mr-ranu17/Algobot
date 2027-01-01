import sys
from pathlib import Path
sys.path.insert(0, str(Path(__file__).parent))
from run_p4_ema50_4exps import sync_and_compile, run_test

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
        "EnableSessionFilter": False,
        "InvertSessionFilter": False,
        "SessionStartHour": "10||0||0||23||N",
        "SessionEndHour": "14||0||0||23||N",
        "EnableMaxSpreadFilter": False,
        "EnableRejectionWickFilter": False,
        "LiquidityMode": "0||0||0||3||N",
        "LiquiditySwingLookback": "24||0||0||0||N",
        "LiquiditySweepFreshBars": "6||0||0||0||N",
        "LiquidityPoolMinRoomATR": "0.40||0||0||0||N",
        "EnableSLReverseExperiment": False,
        "EnableLiquidityRegimeSwitch": False,
        "LiqRegimeStartHour": "10||0||0||23||N",
        "LiqRegimeStartMin": "0||0||0||59||N",
        "LiqRegimeEndHour": "15||0||0||23||N",
        "LiqRegimeEndMin": "0||0||0||59||N",
        "EnablePureLiquiditySweepTrades": False,
        "LiquidityRegimeRR": "1.50||0||0||0||N",
    }

    exps = [
        # Part A: Normal (0.75 R:R) + London Window (EMA50 + Sweep Gate + Separate R:R) -> Back to Normal
        ("p4_hyb_ema_10_15_rr075", {**base, "LiquidityMode": "3||0||0||3||N", "EnableLiquidityRegimeSwitch": True, "LiqRegimeEndHour": "15||0||0||23||N", "LiqRegimeEndMin": "0||0||0||59||N", "LiquidityRegimeRR": "0.75||0||0||0||N"}),
        ("p4_hyb_ema_10_15_rr100", {**base, "LiquidityMode": "3||0||0||3||N", "EnableLiquidityRegimeSwitch": True, "LiqRegimeEndHour": "15||0||0||23||N", "LiqRegimeEndMin": "0||0||0||59||N", "LiquidityRegimeRR": "1.00||0||0||0||N"}),
        ("p4_hyb_ema_10_15_rr150", {**base, "LiquidityMode": "3||0||0||3||N", "EnableLiquidityRegimeSwitch": True, "LiqRegimeEndHour": "15||0||0||23||N", "LiqRegimeEndMin": "0||0||0||59||N", "LiquidityRegimeRR": "1.50||0||0||0||N"}),
        ("p4_hyb_ema_10_1630_rr100", {**base, "LiquidityMode": "3||0||0||3||N", "EnableLiquidityRegimeSwitch": True, "LiqRegimeEndHour": "16||0||0||23||N", "LiqRegimeEndMin": "30||0||0||59||N", "LiquidityRegimeRR": "1.00||0||0||0||N"}),
        ("p4_hyb_ema_10_1630_rr150", {**base, "LiquidityMode": "3||0||0||3||N", "EnableLiquidityRegimeSwitch": True, "LiqRegimeEndHour": "16||0||0||23||N", "LiqRegimeEndMin": "30||0||0||59||N", "LiquidityRegimeRR": "1.50||0||0||0||N"}),
        ("p4_hyb_ema_10_1300_rr150", {**base, "LiquidityMode": "3||0||0||3||N", "EnableLiquidityRegimeSwitch": True, "LiqRegimeEndHour": "13||0||0||23||N", "LiqRegimeEndMin": "0||0||0||59||N", "LiquidityRegimeRR": "1.50||0||0||0||N"}),

        # Part B: Normal (0.75 R:R) + London Window (Pure Stop-Sweep Reversal + Separate R:R) -> Back to Normal
        ("p4_hyb_pure_10_15_rr075", {**base, "EnableLiquidityRegimeSwitch": True, "EnablePureLiquiditySweepTrades": True, "LiqRegimeEndHour": "15||0||0||23||N", "LiqRegimeEndMin": "0||0||0||59||N", "LiquidityRegimeRR": "0.75||0||0||0||N"}),
        ("p4_hyb_pure_10_15_rr100", {**base, "EnableLiquidityRegimeSwitch": True, "EnablePureLiquiditySweepTrades": True, "LiqRegimeEndHour": "15||0||0||23||N", "LiqRegimeEndMin": "0||0||0||59||N", "LiquidityRegimeRR": "1.00||0||0||0||N"}),
        ("p4_hyb_pure_10_15_rr150", {**base, "EnableLiquidityRegimeSwitch": True, "EnablePureLiquiditySweepTrades": True, "LiqRegimeEndHour": "15||0||0||23||N", "LiqRegimeEndMin": "0||0||0||59||N", "LiquidityRegimeRR": "1.50||0||0||0||N"}),
        ("p4_hyb_pure_10_1630_rr100", {**base, "EnableLiquidityRegimeSwitch": True, "EnablePureLiquiditySweepTrades": True, "LiqRegimeEndHour": "16||0||0||23||N", "LiqRegimeEndMin": "30||0||0||59||N", "LiquidityRegimeRR": "1.00||0||0||0||N"}),
        ("p4_hyb_pure_10_1300_rr100", {**base, "EnableLiquidityRegimeSwitch": True, "EnablePureLiquiditySweepTrades": True, "LiqRegimeEndHour": "13||0||0||23||N", "LiqRegimeEndMin": "0||0||0||59||N", "LiquidityRegimeRR": "1.00||0||0||0||N"}),

        # Part C: Exp 1a Pure Exclude (10-14 EET) across R:R = 0.90, 1.00, 1.50 (compare vs 0.75)
        ("p4_exp1a_rr090", {**base, "ExperimentPreset": "0||0||0||12||N", "RiskRewardRatio": "0.90||0||0||0||N", "EnableSessionFilter": True, "InvertSessionFilter": True, "SessionStartHour": "10||0||0||23||N", "SessionEndHour": "14||0||0||23||N"}),
        ("p4_exp1a_rr100", {**base, "ExperimentPreset": "0||0||0||12||N", "RiskRewardRatio": "1.00||0||0||0||N", "EnableSessionFilter": True, "InvertSessionFilter": True, "SessionStartHour": "10||0||0||23||N", "SessionEndHour": "14||0||0||23||N"}),
        ("p4_exp1a_rr150", {**base, "ExperimentPreset": "0||0||0||12||N", "RiskRewardRatio": "1.50||0||0||0||N", "EnableSessionFilter": True, "InvertSessionFilter": True, "SessionStartHour": "10||0||0||23||N", "SessionEndHour": "14||0||0||23||N"}),
    ]

    summary = []
    for name, inp in exps:
        is_r = run_test(name + "_IS", "2025.12.18", "2026.08.31", inp)
        oos_r = run_test(name + "_OOS", "2026.09.01", "2026.12.18", inp)
        summary.append((name, is_r, oos_r))

    print("\n================ HYBRID REGIME & R:R SUITE (12M IS + OOS) ================")
    print("Exp 1a (RR 0.75) Ref     | IS: 313 60.38% Net=$1836.96 PF=1.46 DD=$403.02 | OOS: 150 63.33% Net=$1126.27 PF=1.73 DD=$307.22 | 12M=$2963.23")
    for name, is_r, oos_r in summary:
        tot = round(is_r["net"] + oos_r["net"], 2)
        print(
            f"{name:26s} | IS: {is_r['grps']:3d} {is_r['wr']:5.2f}% Net=${is_r['net']:7.2f} PF={is_r['pf']:4.2f} DD=${is_r['maxdd']:6.2f}"
            f" | OOS: {oos_r['grps']:3d} {oos_r['wr']:5.2f}% Net=${oos_r['net']:7.2f} PF={oos_r['pf']:4.2f} DD=${oos_r['maxdd']:6.2f}"
            f" | 12M=${tot:7.2f}"
        )
