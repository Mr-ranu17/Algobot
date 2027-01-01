import csv
import datetime as dt
import json
import math
import re
import statistics
from collections import Counter, defaultdict
from pathlib import Path

P3_ROOT = Path(r"d:\algobot\Phase3")
BT_DIR = P3_ROOT / "Backtests"
OUT_DIR = P3_ROOT / "Reports"


def parse_dt(s: str):
    s = (s or "").strip()
    if not s:
        return None
    return dt.datetime.strptime(s, "%Y.%m.%d %H:%M:%S")


def load_csv(path: Path):
    with path.open("r", encoding="utf-8-sig", newline="") as f:
        return list(csv.DictReader(f))


def wilson_ci(wins: int, n: int, z: float = 1.95996398454):
    if n <= 0:
        return (0.0, 0.0)
    p = wins / n
    denom = 1.0 + (z * z) / n
    center = (p + (z * z) / (2.0 * n)) / denom
    half = (z * math.sqrt((p * (1.0 - p) + (z * z) / (4.0 * n)) / n)) / denom
    return (max(0.0, (center - half) * 100.0), min(100.0, (center + half) * 100.0))


def compute_subset_stats(groups):
    if not groups:
        return {"n": 0, "wins": 0, "losses": 0, "be": 0, "wr": 0.0, "pf": 0.0, "net": 0.0, "exp_dollar": 0.0, "exp_r": 0.0}
    wins = [g for g in groups if g["ResultClass"] == "WIN"]
    losses = [g for g in groups if g["ResultClass"] == "LOSS"]
    be = [g for g in groups if g["ResultClass"] == "BREAKEVEN"]
    gp = sum(float(g["ActualGroupNetPL"]) for g in wins)
    gl = abs(sum(float(g["ActualGroupNetPL"]) for g in losses))
    net = sum(float(g["ActualGroupNetPL"]) for g in groups)
    r_vals = []
    for g in groups:
        rk = float(g["PlannedGroupRisk"])
        if rk > 0:
            r_vals.append(float(g["ActualGroupNetPL"]) / rk)
    return {
        "n": len(groups),
        "wins": len(wins),
        "losses": len(losses),
        "be": len(be),
        "wr": len(wins) / len(groups) * 100.0,
        "pf": (gp / gl) if gl > 0 else (99.99 if gp > 0 else 0.0),
        "net": net,
        "exp_dollar": net / len(groups),
        "exp_r": statistics.mean(r_vals) if r_vals else 0.0,
    }


def analyze_run(run_dir: Path, meta: dict):
    opp_path = run_dir / "opportunities.csv"
    trd_path = run_dir / "trades.csv"
    log_path = run_dir / "agent.log"
    if not opp_path.exists() or not trd_path.exists():
        return None

    opps = load_csv(opp_path)
    trades = load_csv(trd_path)

    closed = [r for r in opps if r["ResultClass"] in ("WIN", "LOSS", "BREAKEVEN")]
    rejected = [r for r in opps if r["ResultClass"] == "REJECTED"]
    closed.sort(key=lambda r: int(r["OpportunityID"]))

    wins = [r for r in closed if r["ResultClass"] == "WIN"]
    losses = [r for r in closed if r["ResultClass"] == "LOSS"]
    bes = [r for r in closed if r["ResultClass"] == "BREAKEVEN"]

    rej_counts = Counter(r["RejectionReason"] for r in rejected)

    win_pls = [float(r["ActualGroupNetPL"]) for r in wins]
    loss_pls = [float(r["ActualGroupNetPL"]) for r in losses]
    all_pls = [float(r["ActualGroupNetPL"]) for r in closed]

    gross_profit = sum(win_pls)
    gross_loss = abs(sum(loss_pls))
    net_profit = sum(all_pls)
    pf = (gross_profit / gross_loss) if gross_loss > 0 else (99.99 if gross_profit > 0 else 0.0)
    wr = (len(wins) / len(closed) * 100.0) if closed else 0.0
    ci_lo, ci_hi = wilson_ci(len(wins), len(closed))
    exp_group = (net_profit / len(closed)) if closed else 0.0

    # Individual trade stats
    tr_wins = sum(1 for t in trades if float(t["NetPL"]) > 1e-6)
    tr_wr = (tr_wins / len(trades) * 100.0) if trades else 0.0
    total_comm = sum(float(t["Commission"]) for t in trades)
    total_swap = sum(float(t["Swap"]) for t in trades)

    # Reconciliation check
    closed_ids = {int(r["OpportunityID"]) for r in closed}
    tr_sum_closed = sum(float(t["NetPL"]) for t in trades if int(t["GroupID"]) in closed_ids)
    reconcile_diff = net_profit - tr_sum_closed

    # R-multiple metrics
    r_all, r_win, r_loss = [], [], []
    for g in closed:
        rk = float(g["PlannedGroupRisk"])
        if rk > 0:
            rm = float(g["ActualGroupNetPL"]) / rk
            r_all.append(rm)
            if g["ResultClass"] == "WIN":
                r_win.append(rm)
            elif g["ResultClass"] == "LOSS":
                r_loss.append(abs(rm))
    exp_r = statistics.mean(r_all) if r_all else 0.0
    avg_win_r = statistics.mean(r_win) if r_win else 0.0
    avg_loss_r = statistics.mean(r_loss) if r_loss else 0.0
    realized_rr = (avg_win_r / avg_loss_r) if avg_loss_r > 0 else 0.0

    # Closed equity drawdown & max consecutive losses (chronological close order)
    closed_by_close = sorted(closed, key=lambda r: (parse_dt(r["GroupCloseTime"]), int(r["OpportunityID"])))
    eq = peak = closed_dd = 0.0
    cur_streak = max_streak = 0
    for g in closed_by_close:
        eq += float(g["ActualGroupNetPL"])
        peak = max(peak, eq)
        closed_dd = max(closed_dd, peak - eq)
        if g["ResultClass"] == "LOSS":
            cur_streak += 1
            max_streak = max(max_streak, cur_streak)
        elif g["ResultClass"] == "WIN":
            cur_streak = 0

    # Read EA log for tick-level floating DD & Tester stats
    float_dd = closed_dd
    total_signals_log = len(opps)
    if log_path.exists():
        raw = log_path.read_bytes()
        txt = raw.decode("utf-16-le", errors="ignore") if b"\x00" in raw[:400] else raw.decode("utf-8", errors="ignore")
        m_dd = re.findall(r"Max Floating Drawdown \(\$\):\s+([0-9.]+)", txt)
        if m_dd:
            float_dd = float(m_dd[-1])
        m_sig = re.findall(r"Opportunities Total/Acc/Rej:\s+(\d+)/(\d+)/(\d+)", txt)
        if m_sig:
            total_signals_log = int(m_sig[-1][0])

    # Holding times
    holds = []
    for g in closed:
        t0, t1 = parse_dt(g["EntryTime"]), parse_dt(g["GroupCloseTime"])
        if t0 and t1:
            holds.append((t1 - t0).total_seconds() / 60.0)
    avg_hold_min = statistics.mean(holds) if holds else 0.0

    # Weekly and Monthly performance
    weekly = defaultdict(float)
    weekly_cnt = defaultdict(int)
    monthly = defaultdict(float)
    for g in closed_by_close:
        tc = parse_dt(g["GroupCloseTime"])
        iso = tc.isocalendar()
        wkey = f"{iso.year}-W{iso.week:02d}"
        mkey = tc.strftime("%Y-%m")
        pl = float(g["ActualGroupNetPL"])
        weekly[wkey] += pl
        weekly_cnt[wkey] += 1
        monthly[mkey] += pl

    active_weeks = len(weekly)
    pos_weeks = sum(1 for v in weekly.values() if v > 0)
    weekly_pos_pct = (pos_weeks / active_weeks * 100.0) if active_weeks > 0 else 0.0
    max_week_pl = max(weekly.values()) if weekly else 0.0
    max_week_conc_pct = (max_week_pl / net_profit * 100.0) if net_profit > 0 else (100.0 if max_week_pl > 0 else 0.0)

    # Long / Short breakdown
    buys = [g for g in closed if g["Direction"] == "BUY"]
    sells = [g for g in closed if g["Direction"] == "SELL"]
    long_stats = compute_subset_stats(buys)
    short_stats = compute_subset_stats(sells)

    # Volatility regime (ATR14 tertiles) & Market regime (|EMASlope10|/ATR14)
    atr_vals = sorted(float(g["ATR14"]) for g in closed if float(g["ATR14"]) > 0)
    vol_regimes = {}
    mkt_regimes = {}
    if len(atr_vals) >= 9:
        q33 = atr_vals[len(atr_vals) // 3]
        q66 = atr_vals[(2 * len(atr_vals)) // 3]
        vol_regimes["LowATR"] = compute_subset_stats([g for g in closed if 0 < float(g["ATR14"]) < q33])
        vol_regimes["MedATR"] = compute_subset_stats([g for g in closed if q33 <= float(g["ATR14"]) < q66])
        vol_regimes["HighATR"] = compute_subset_stats([g for g in closed if float(g["ATR14"]) >= q66])

        slope_ratios = []
        for g in closed:
            atr = float(g["ATR14"])
            slp = abs(float(g["EMASlopeN"]))
            if atr > 0:
                slope_ratios.append(slp / atr)
        med_sr = statistics.median(slope_ratios) if slope_ratios else 0.0
        mkt_regimes["Ranging"] = compute_subset_stats(
            [g for g in closed if float(g["ATR14"]) > 0 and abs(float(g["EMASlopeN"])) / float(g["ATR14"]) < med_sr]
        )
        mkt_regimes["Trending"] = compute_subset_stats(
            [g for g in closed if float(g["ATR14"]) > 0 and abs(float(g["EMASlopeN"])) / float(g["ATR14"]) >= med_sr]
        )

    # Hypothesis A metric: Entry distance to EMA50 in ATR units & Pullback waits
    ema_exts = [float(g["EntryToEMA_ATR"]) for g in closed if float(g["EntryToEMA_ATR"]) > 0]
    pb_used_cnt = sum(1 for g in closed if g["PullbackUsed"] == "1")

    return {
        "run_name": run_dir.name,
        "experiment_id": meta["exp_id"],
        "split": meta["split"],
        "config_desc": meta["desc"],
        "date_range": meta["date_range"],
        "tick_model": "Every tick based on real ticks (Model=4)",
        "cost_model": meta["cost"],
        "total_signals": total_signals_log,
        "accepted_groups": len(closed),
        "rejected_groups": len(rejected),
        "top_reject_reasons": dict(rej_counts.most_common(4)),
        "winning_groups": len(wins),
        "losing_groups": len(losses),
        "breakeven_groups": len(bes),
        "group_win_rate": wr,
        "wr_ci_95_low": ci_lo,
        "wr_ci_95_high": ci_hi,
        "trade_count": len(trades),
        "trade_win_rate": tr_wr,
        "profit_factor": pf,
        "gross_profit": gross_profit,
        "gross_loss": -gross_loss,
        "net_profit": net_profit,
        "total_commission": total_comm,
        "total_swap": total_swap,
        "expectancy_group": exp_group,
        "expectancy_r": exp_r,
        "avg_win": statistics.mean(win_pls) if win_pls else 0.0,
        "avg_loss": statistics.mean(loss_pls) if loss_pls else 0.0,
        "realized_rr": realized_rr,
        "max_floating_dd": float_dd,
        "max_closed_dd": closed_dd,
        "max_consec_losses": max_streak,
        "avg_hold_min": avg_hold_min,
        "active_weeks": active_weeks,
        "weekly_pos_pct": weekly_pos_pct,
        "max_week_conc_pct": max_week_conc_pct,
        "weekly_map": dict(sorted(weekly.items())),
        "monthly_map": dict(sorted(monthly.items())),
        "long_stats": long_stats,
        "short_stats": short_stats,
        "vol_regimes": vol_regimes,
        "mkt_regimes": mkt_regimes,
        "mean_entry_ema_atr": statistics.mean(ema_exts) if ema_exts else 0.0,
        "pb_filled_cnt": pb_used_cnt,
        "reconcile_diff": reconcile_diff,
    }


RUN_META = {
    "is_p3_raw_baseline": ("P3-RAW", "IS", "M5 EMA50 immediate entry (no Body, no PB)", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "is_p3_nopb_body": ("P3-NOPB-BODY", "IS", "M5 EMA50 + Body>=0.50 (no Pullback)", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "is_p3_a": ("P3-A", "IS", "M5 EMA50 + Body>=0.50 + 25% PB (1 Grp)", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "is_p3_b1_normrange": ("P3-B1", "IS", "P3-A + NormRange [0.50..2.50]xATR", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "is_p3_b2_maxsl_atr": ("P3-B2", "IS", "P3-A + MaxSLRisk <= 2.50xATR", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "is_p3_c_slope10": ("P3-C", "IS", "P3-A + 10-bar EMA50 Slope Alignment", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "is_p3_d_m15align": ("P3-D", "IS", "P3-A + M15 EMA50 Alignment", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "is_p3_e_m15": ("P3-E", "IS", "M15 EMA50 + Body>=0.50 + 25% PB (1 Grp)", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "is_p3_g_dirhedge": ("P3-G", "IS", "P3-A + 1 Same-Dir + 1 Opp-Dir Allowed", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "is_p3_h_portcap": ("P3-H", "IS", "P3-A + Max 3 Groups / $75 Portfolio Risk Cap", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "is_p3_pb40": ("P3-PB40", "IS", "P3-A + 40% Pullback Retracement (3 bars)", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "is_p3_e_m15_nopb": ("P3-E-NOPB", "IS", "M15 EMA50 + Body>=0.50 (no Pullback)", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "is_p3_nopb_slope10": ("P3-NOPB-SLOPE", "IS", "M5 Body>=0.50 + Slope10 (no Pullback)", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "is_p3_nopb_m15align": ("P3-NOPB-M15", "IS", "M5 Body>=0.50 + M15 Align (no Pullback)", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "is_p3_a_cb3": ("P3-A-CB3", "IS-CB3", "P3-A with 3-Loss Circuit Breaker", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "oos_p3_raw_baseline": ("P3-RAW", "OOS", "M5 EMA50 immediate entry (no Body, no PB)", "2026.09.01-2026.12.18", "$7/lot + Swap"),
    "oos_p3_nopb_body": ("P3-NOPB-BODY", "OOS", "M5 EMA50 + Body>=0.50 (no Pullback)", "2026.09.01-2026.12.18", "$7/lot + Swap"),
    "oos_p3_a": ("P3-A", "OOS", "M5 EMA50 + Body>=0.50 + 25% PB (1 Grp)", "2026.09.01-2026.12.18", "$7/lot + Swap"),
    "oos_p3_b1_normrange": ("P3-B1", "OOS", "P3-A + NormRange [0.50..2.50]xATR", "2026.09.01-2026.12.18", "$7/lot + Swap"),
    "oos_p3_b2_maxsl_atr": ("P3-B2", "OOS", "P3-A + MaxSLRisk <= 2.50xATR", "2026.09.01-2026.12.18", "$7/lot + Swap"),
    "oos_p3_c_slope10": ("P3-C", "OOS", "P3-A + 10-bar EMA50 Slope Alignment", "2026.09.01-2026.12.18", "$7/lot + Swap"),
    "oos_p3_d_m15align": ("P3-D", "OOS", "P3-A + M15 EMA50 Alignment", "2026.09.01-2026.12.18", "$7/lot + Swap"),
    "oos_p3_e_m15": ("P3-E", "OOS", "M15 EMA50 + Body>=0.50 + 25% PB (1 Grp)", "2026.09.01-2026.12.18", "$7/lot + Swap"),
    "oos_p3_e_m15_nopb": ("P3-E-NOPB", "OOS", "M15 EMA50 + Body>=0.50 (no Pullback)", "2026.09.01-2026.12.18", "$7/lot + Swap"),
    "oos_p3_g_dirhedge": ("P3-G", "OOS", "P3-A + 1 Same-Dir + 1 Opp-Dir Allowed", "2026.09.01-2026.12.18", "$7/lot + Swap"),
    "oos_p3_h_portcap": ("P3-H", "OOS", "P3-A + Max 3 Groups / $75 Portfolio Risk Cap", "2026.09.01-2026.12.18", "$7/lot + Swap"),
    "oos_p3_pb40": ("P3-PB40", "OOS", "P3-A + 40% Pullback Retracement (3 bars)", "2026.09.01-2026.12.18", "$7/lot + Swap"),
    "oos_p3_a_stress": ("P3-A-STRESS", "OOS-STRESS", "P3-A Adverse Cost ($10/lot + 5pt/side slip)", "2026.09.01-2026.12.18", "$10/lot + 10pt RT + Swap"),
    "oos_p3_nopb_body_stress": ("P3-NOPB-STRESS", "OOS-STRESS", "P3-NOPB-BODY Adverse Cost ($10/lot + 5pt/side slip)", "2026.09.01-2026.12.18", "$10/lot + 10pt RT + Swap"),
    "oos_p3_e_m15_stress": ("P3-E-STRESS", "OOS-STRESS", "P3-E Adverse Cost ($10/lot + 5pt/side slip)", "2026.09.01-2026.12.18", "$10/lot + 10pt RT + Swap"),
    "oos_p3_a_cb3": ("P3-A-CB3", "OOS-CB3", "P3-A with 3-Loss Circuit Breaker", "2026.09.01-2026.12.18", "$7/lot + Swap"),
    "oos_p3_e_cb3": ("P3-E-CB3", "OOS-CB3", "P3-E with 3-Loss Circuit Breaker", "2026.09.01-2026.12.18", "$7/lot + Swap"),
    "is_m1_p3_raw": ("P3-RAW-M1", "IS-M1", "M1 EMA50 immediate entry (no Body, no PB)", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "is_m1_p3_nopb_body": ("P3-NOPB-M1", "IS-M1", "M1 EMA50 + Body>=0.50 (no Pullback)", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "is_m1_p3_a": ("P3-A-M1", "IS-M1", "M1 EMA50 + Body>=0.50 + 25% PB (1 Grp)", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "oos_m1_p3_raw": ("P3-RAW-M1", "OOS-M1", "M1 EMA50 immediate entry (no Body, no PB)", "2026.09.01-2026.12.18", "$7/lot + Swap"),
    "oos_m1_p3_nopb_body": ("P3-NOPB-M1", "OOS-M1", "M1 EMA50 + Body>=0.50 (no Pullback)", "2026.09.01-2026.12.18", "$7/lot + Swap"),
    "oos_m1_p3_a": ("P3-A-M1", "OOS-M1", "M1 EMA50 + Body>=0.50 + 25% PB (1 Grp)", "2026.09.01-2026.12.18", "$7/lot + Swap"),
    "is_m1_fixed1_imm": ("M1-FIX1-IMM", "IS-M1-FIX", "M1 Immediate + Fixed $1 SL / $3 TP (0.01L, $0 Comm)", "2025.12.18-2026.08.31", "$0 Comm"),
    "oos_m1_fixed1_imm": ("M1-FIX1-IMM", "OOS-M1-FIX", "M1 Immediate + Fixed $1 SL / $3 TP (0.01L, $0 Comm)", "2026.09.01-2026.12.18", "$0 Comm"),
    "is_m1_fixed1_pb25": ("M1-FIX1-PB25", "IS-M1-FIX", "M1 25% PB + Fixed $1 SL / $3 TP (0.01L, $0 Comm)", "2025.12.18-2026.08.31", "$0 Comm"),
    "oos_m1_fixed1_pb25": ("M1-FIX1-PB25", "OOS-M1-FIX", "M1 25% PB + Fixed $1 SL / $3 TP (0.01L, $0 Comm)", "2026.09.01-2026.12.18", "$0 Comm"),
    "oos_m1_fixed1_body_pb25": ("M1-FIX1-BPB25", "OOS-M1-FIX", "M1 Body>=0.50 + 25% PB + Fixed $1 SL / $3 TP (0.01L)", "2026.09.01-2026.12.18", "$0 Comm"),
    "oos_m1_fixed1_lot005": ("M1-FIX1-005L", "OOS-M1-FIX", "M1 Immediate + Fixed $1 SL / $3 TP (0.05L, $0 Comm)", "2026.09.01-2026.12.18", "$0 Comm"),
    "is_m1_fixed3_imm": ("M1-FIX3", "IS-M1-FIX", "M1 Immediate + Fixed $3 SL / $9 TP (0.01L, $0 Comm)", "2025.12.18-2026.08.31", "$0 Comm"),
    "is_m1_fixed5_imm": ("M1-FIX5", "IS-M1-FIX", "M1 Immediate + Fixed $5 SL / $15 TP (0.01L, $0 Comm)", "2025.12.18-2026.08.31", "$0 Comm"),
    "is_m1_fixed8_imm": ("M1-FIX8", "IS-M1-FIX", "M1 Immediate + Fixed $8 SL / $24 TP (0.01L, $0 Comm)", "2025.12.18-2026.08.31", "$0 Comm"),
    "is_m1_fixed10_imm": ("M1-FIX10", "IS-M1-FIX", "M1 Immediate + Fixed $10 SL / $30 TP (0.01L, $0 Comm)", "2025.12.18-2026.08.31", "$0 Comm"),
    "oos_m1_fixed3_imm": ("M1-FIX3", "OOS-M1-FIX", "M1 Immediate + Fixed $3 SL / $9 TP (0.01L, $0 Comm)", "2026.09.01-2026.12.18", "$0 Comm"),
    "oos_m1_fixed5_imm": ("M1-FIX5", "OOS-M1-FIX", "M1 Immediate + Fixed $5 SL / $15 TP (0.01L, $0 Comm)", "2026.09.01-2026.12.18", "$0 Comm"),
    "oos_m1_fixed8_imm": ("M1-FIX8", "OOS-M1-FIX", "M1 Immediate + Fixed $8 SL / $24 TP (0.01L, $0 Comm)", "2026.09.01-2026.12.18", "$0 Comm"),
    "oos_m1_fixed10_imm": ("M1-FIX10", "OOS-M1-FIX", "M1 Immediate + Fixed $10 SL / $30 TP (0.01L, $0 Comm)", "2026.09.01-2026.12.18", "$0 Comm"),
    "is_m5_fixed3_imm": ("M5-FIX3", "IS-M5-FIX", "M5 Immediate + Fixed $3 SL / $9 TP (0.01L, $0 Comm)", "2025.12.18-2026.08.31", "$0 Comm"),
    "is_m5_fixed5_imm": ("M5-FIX5", "IS-M5-FIX", "M5 Immediate + Fixed $5 SL / $15 TP (0.01L, $0 Comm)", "2025.12.18-2026.08.31", "$0 Comm"),
    "is_m5_fixed8_imm": ("M5-FIX8", "IS-M5-FIX", "M5 Immediate + Fixed $8 SL / $24 TP (0.01L, $0 Comm)", "2025.12.18-2026.08.31", "$0 Comm"),
    "is_m5_fixed10_imm": ("M5-FIX10", "IS-M5-FIX", "M5 Immediate + Fixed $10 SL / $30 TP (0.01L, $0 Comm)", "2025.12.18-2026.08.31", "$0 Comm"),
    "oos_m5_fixed3_imm": ("M5-FIX3", "OOS-M5-FIX", "M5 Immediate + Fixed $3 SL / $9 TP (0.01L, $0 Comm)", "2026.09.01-2026.12.18", "$0 Comm"),
    "oos_m5_fixed5_imm": ("M5-FIX5", "OOS-M5-FIX", "M5 Immediate + Fixed $5 SL / $15 TP (0.01L, $0 Comm)", "2026.09.01-2026.12.18", "$0 Comm"),
    "oos_m5_fixed8_imm": ("M5-FIX8", "OOS-M5-FIX", "M5 Immediate + Fixed $8 SL / $24 TP (0.01L, $0 Comm)", "2026.09.01-2026.12.18", "$0 Comm"),
    "oos_m5_fixed10_imm": ("M5-FIX10", "OOS-M5-FIX", "M5 Immediate + Fixed $10 SL / $30 TP (0.01L, $0 Comm)", "2026.09.01-2026.12.18", "$0 Comm"),
    "is_p3b_atrpct35": ("P3B-ATR35", "IS-P3B", "M5 Body>=0.50 NoPB + ATR% >= 35 (1:3)", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "is_p3b_atrpct50": ("P3B-ATR50", "IS-P3B", "M5 Body>=0.50 NoPB + ATR% >= 50 (1:3)", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "is_p3b_atrpct65": ("P3B-ATR65", "IS-P3B", "M5 Body>=0.50 NoPB + ATR% >= 65 (1:3)", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "is_p3b_m15_atrpct50": ("P3B-M15-ATR50", "IS-P3B", "M15 Body>=0.50 + 25% PB + ATR% >= 50 (1:3)", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "is_p3b_rr15": ("P3B-RR15", "IS-P3B", "M5 Body>=0.50 NoPB + 1:1.5 R:R", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "is_p3b_rr20": ("P3B-RR20", "IS-P3B", "M5 Body>=0.50 NoPB + 1:2.0 R:R", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "is_p3b_rr25": ("P3B-RR25", "IS-P3B", "M5 Body>=0.50 NoPB + 1:2.5 R:R", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "is_p3b_atr65_rr20": ("P3B-ATR65-RR20", "IS-P3B", "M5 Body>=0.50 NoPB + ATR% >= 65 + 1:2.0 R:R", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "oos_p3b_atrpct65": ("P3B-ATR65", "OOS-P3B", "M5 Body>=0.50 NoPB + ATR% >= 65 (1:3)", "2026.09.01-2026.12.18", "$7/lot + Swap"),
    "oos_p3b_rr15": ("P3B-RR15", "OOS-P3B", "M5 Body>=0.50 NoPB + 1:1.5 R:R", "2026.09.01-2026.12.18", "$7/lot + Swap"),
    "oos_p3b_rr20": ("P3B-RR20", "OOS-P3B", "M5 Body>=0.50 NoPB + 1:2.0 R:R", "2026.09.01-2026.12.18", "$7/lot + Swap"),
    "oos_p3b_rr25": ("P3B-RR25", "OOS-P3B", "M5 Body>=0.50 NoPB + 1:2.5 R:R", "2026.09.01-2026.12.18", "$7/lot + Swap"),
    "oos_p3b_atr65_rr20": ("P3B-ATR65-RR20", "OOS-P3B", "M5 Body>=0.50 NoPB + ATR% >= 65 + 1:2.0 R:R", "2026.09.01-2026.12.18", "$7/lot + Swap"),
    "is_s3_pb_raw": ("S3-PB-RAW", "IS-S3", "M5 Pure Pullback Bounce (5bar, Touch=0.0, Raw)", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "is_s3_pb_body": ("S3-PB-BODY", "IS-S3", "M5 Pure Pullback Bounce (5bar, Touch=0.0, Body>=0.50)", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "is_s3_pb_zone20": ("S3-PB-Z20", "IS-S3", "M5 Pure Pullback Bounce (5bar, Touch=0.20 ATR, Body>=0.50)", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "is_s3_pb_tb3_z15": ("S3-PB-TB3Z15", "IS-S3", "M5 Pure Pullback Bounce (3bar, Touch=0.15 ATR, Body>=0.50)", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "is_s3_pb_b1_normrange": ("S3-PB-B1", "IS-S3", "S3-PB-BODY + NormRange [0.50..2.50]xATR", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "is_s3_pb_b2_maxsl": ("S3-PB-B2", "IS-S3", "S3-PB-BODY + MaxSLRisk <= 2.50xATR", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "is_s3_pb_c_slope10": ("S3-PB-C", "IS-S3", "S3-PB-BODY + 10-bar EMA50 Slope", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "is_s3_pb_d_m15": ("S3-PB-D", "IS-S3", "S3-PB-BODY + M15 EMA50 Align", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "is_s3_pb_h1": ("S3-PB-H1", "IS-S3", "S3-PB-BODY + H1 EMA50 Align", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "is_s3_pb_atr65": ("S3-PB-ATR65", "IS-S3", "S3-PB-BODY + ATR% >= 65", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "is_s3_pb_h1_raw": ("S3-PB-H1RAW", "IS-S3", "M5 Pure Pullback (No Body Filter) + H1 EMA50 Align", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "is_s3_pb_atr65_raw": ("S3-PB-A65RAW", "IS-S3", "M5 Pure Pullback (No Body Filter) + ATR% >= 65", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "is_s3_pb_m15": ("S3-PB-M15", "IS-S3", "M15 Pure Pullback Bounce (5bar, Touch=0.0, Raw)", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "is_s3_pb_m1_dyn": ("S3-PB-M1", "IS-S3", "M1 Pure Pullback Bounce (5bar, Touch=0.0, Raw)", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "is_s3_pb_m1_fix1": ("S3-PB-M1FIX1", "IS-S3-FIX", "M1 Pure Pullback + Fixed $1 SL / $3 TP ($0 Comm)", "2025.12.18-2026.08.31", "$0 Comm"),
    "is_s3_pb_m5_fix8": ("S3-PB-M5FIX8", "IS-S3-FIX", "M5 Pure Pullback + Fixed $8 SL / $24 TP ($0 Comm)", "2025.12.18-2026.08.31", "$0 Comm"),
    "is_s3_pb_rr15": ("S3-PB-RR15", "IS-S3", "M5 Pure Pullback (Raw) + 1:1.5 R:R", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "is_s3_pb_rr20": ("S3-PB-RR20", "IS-S3", "M5 Pure Pullback (Raw) + 1:2.0 R:R", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "is_s3_pb_rr25": ("S3-PB-RR25", "IS-S3", "M5 Pure Pullback (Raw) + 1:2.5 R:R", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "is_s3_pb_g_hedge": ("S3-PB-G", "IS-S3", "M5 Pure Pullback (Raw) + Dir-Hedge Concurrency", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "is_s3_pb_h_portcap": ("S3-PB-H", "IS-S3", "M5 Pure Pullback (Raw) + Portfolio Cap $75", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "oos_s3_pb_raw": ("S3-PB-RAW", "OOS-S3", "M5 Pure Pullback Bounce (5bar, Touch=0.0, Raw)", "2026.09.01-2026.12.18", "$7/lot + Swap"),
    "oos_s3_pb_body": ("S3-PB-BODY", "OOS-S3", "M5 Pure Pullback Bounce (5bar, Touch=0.0, Body>=0.50)", "2026.09.01-2026.12.18", "$7/lot + Swap"),
    "oos_s3_pb_zone20": ("S3-PB-Z20", "OOS-S3", "M5 Pure Pullback Bounce (5bar, Touch=0.20 ATR, Body>=0.50)", "2026.09.01-2026.12.18", "$7/lot + Swap"),
    "oos_s3_pb_tb3_z15": ("S3-PB-TB3Z15", "OOS-S3", "M5 Pure Pullback Bounce (3bar, Touch=0.15 ATR, Body>=0.50)", "2026.09.01-2026.12.18", "$7/lot + Swap"),
    "oos_s3_pb_h1_raw": ("S3-PB-H1RAW", "OOS-S3", "M5 Pure Pullback (No Body Filter) + H1 EMA50 Align", "2026.09.01-2026.12.18", "$7/lot + Swap"),
    "oos_s3_pb_atr65_raw": ("S3-PB-A65RAW", "OOS-S3", "M5 Pure Pullback (No Body Filter) + ATR% >= 65", "2026.09.01-2026.12.18", "$7/lot + Swap"),
    "oos_s3_pb_atr65": ("S3-PB-ATR65", "OOS-S3", "S3-PB-BODY + ATR% >= 65", "2026.09.01-2026.12.18", "$7/lot + Swap"),
    "oos_s3_pb_m15": ("S3-PB-M15", "OOS-S3", "M15 Pure Pullback Bounce (5bar, Touch=0.0, Raw)", "2026.09.01-2026.12.18", "$7/lot + Swap"),
    "oos_s3_pb_rr15": ("S3-PB-RR15", "OOS-S3", "M5 Pure Pullback (Raw) + 1:1.5 R:R", "2026.09.01-2026.12.18", "$7/lot + Swap"),
    "oos_s3_pb_rr20": ("S3-PB-RR20", "OOS-S3", "M5 Pure Pullback (Raw) + 1:2.0 R:R", "2026.09.01-2026.12.18", "$7/lot + Swap"),
    "oos_s3_pb_rr25": ("S3-PB-RR25", "OOS-S3", "M5 Pure Pullback (Raw) + 1:2.5 R:R", "2026.09.01-2026.12.18", "$7/lot + Swap"),
    "oos_s3_pb_m1_fix1": ("S3-PB-M1FIX1", "OOS-S3-FIX", "M1 Pure Pullback + Fixed $1 SL / $3 TP ($0 Comm)", "2026.09.01-2026.12.18", "$0 Comm"),
    "oos_s3_pb_m5_fix8": ("S3-PB-M5FIX8", "OOS-S3-FIX", "M5 Pure Pullback + Fixed $8 SL / $24 TP ($0 Comm)", "2026.09.01-2026.12.18", "$0 Comm"),
    "is_xover_h1_body": ("XO-H1-BODY", "IS", "M5 Crossover + Body>=0.50 + H1 EMA50 Align", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "oos_xover_h1_body": ("XO-H1-BODY", "OOS", "M5 Crossover + Body>=0.50 + H1 EMA50 Align", "2026.09.01-2026.12.18", "$7/lot + Swap"),
    "is_s3_pb_atr50_raw": ("S3-PB-A50RAW", "IS-S3", "M5 Pure Pullback (Raw) + ATR% >= 50", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "is_s3_pb_25ret": ("S3-PB-25RET", "IS-S3", "M5 Pure Pullback Bounce (Raw) + 25% Retracement", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "is_s3_pb_m15_body": ("S3-PB-M15B", "IS-S3", "M15 Pure Pullback Bounce + Body>=0.50", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "is_s3_pb_m5_fix3": ("S3-PB-M5FIX3", "IS-S3-FIX", "M5 Pure Pullback + Fixed $3 SL / $9 TP ($0 Comm)", "2025.12.18-2026.08.31", "$0 Comm"),
    "oos_s3_pb_b1_normrange": ("S3-PB-B1", "OOS-S3", "S3-PB-BODY + NormRange [0.50..2.50]xATR", "2026.09.01-2026.12.18", "$7/lot + Swap"),
    "oos_s3_pb_b2_maxsl": ("S3-PB-B2", "OOS-S3", "S3-PB-BODY + MaxSLRisk <= 2.50xATR", "2026.09.01-2026.12.18", "$7/lot + Swap"),
    "oos_s3_pb_c_slope10": ("S3-PB-C", "OOS-S3", "S3-PB-BODY + 10-bar EMA50 Slope", "2026.09.01-2026.12.18", "$7/lot + Swap"),
    "oos_s3_pb_d_m15": ("S3-PB-D", "OOS-S3", "S3-PB-BODY + M15 EMA50 Align", "2026.09.01-2026.12.18", "$7/lot + Swap"),
    "oos_s3_pb_m15_body": ("S3-PB-M15B", "OOS-S3", "M15 Pure Pullback Bounce + Body>=0.50", "2026.09.01-2026.12.18", "$7/lot + Swap"),
    "oos_s3_pb_25ret": ("S3-PB-25RET", "OOS-S3", "M5 Pure Pullback Bounce (Raw) + 25% Retracement", "2026.09.01-2026.12.18", "$7/lot + Swap"),
    "oos_s3_pb_m1_dyn": ("S3-PB-M1", "OOS-S3", "M1 Pure Pullback Bounce (5bar, Touch=0.0, Raw)", "2026.09.01-2026.12.18", "$7/lot + Swap"),
    "oos_s3_pb_g_hedge": ("S3-PB-G", "OOS-S3", "M5 Pure Pullback (Raw) + Dir-Hedge Concurrency", "2026.09.01-2026.12.18", "$7/lot + Swap"),
    "oos_s3_pb_h_portcap": ("S3-PB-H", "OOS-S3", "M5 Pure Pullback (Raw) + Portfolio Cap $75", "2026.09.01-2026.12.18", "$7/lot + Swap"),
    "oos_s3_pb_m5_fix3": ("S3-PB-M5FIX3", "OOS-S3-FIX", "M5 Pure Pullback + Fixed $3 SL / $9 TP ($0 Comm)", "2026.09.01-2026.12.18", "$0 Comm"),
    "is_both_raw": ("BOTH-RAW", "IS-BOTH", "M5 Both (Xover + Pullback) Raw", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "is_both_body": ("BOTH-BODY", "IS-BOTH", "M5 Both (Xover + Pullback) + Body>=0.50", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "is_both_z20_raw": ("BOTH-Z20RAW", "IS-BOTH", "M5 Both (Touch=0.20 ATR, Raw)", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "is_both_b1_body": ("BOTH-B1", "IS-BOTH", "M5 Both + Body>=0.50 + NormRange [0.50..2.50]xATR", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "is_both_b2_body": ("BOTH-B2", "IS-BOTH", "M5 Both + Body>=0.50 + MaxSL <= 2.50xATR", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "is_both_c_slope10": ("BOTH-C", "IS-BOTH", "M5 Both + Body>=0.50 + 10-bar Slope", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "is_both_d_m15": ("BOTH-D", "IS-BOTH", "M5 Both + Body>=0.50 + M15 EMA50 Align", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "is_both_h1": ("BOTH-H1", "IS-BOTH", "M5 Both + Body>=0.50 + H1 EMA50 Align", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "is_both_atr65": ("BOTH-ATR65", "IS-BOTH", "M5 Both + Body>=0.50 + ATR% >= 65", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "is_both_m15": ("BOTH-M15", "IS-BOTH", "M15 Both (Xover + Pullback) Raw", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "is_both_m1_dyn": ("BOTH-M1", "IS-BOTH", "M1 Both (Xover + Pullback) Raw", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "is_both_m1_fix1": ("BOTH-M1FIX1", "IS-BOTH-FIX", "M1 Both + Fixed $1 SL / $3 TP ($0 Comm)", "2025.12.18-2026.08.31", "$0 Comm"),
    "is_both_m5_fix8": ("BOTH-M5FIX8", "IS-BOTH-FIX", "M5 Both + Fixed $8 SL / $24 TP ($0 Comm)", "2025.12.18-2026.08.31", "$0 Comm"),
    "is_both_rr15": ("BOTH-RR15", "IS-BOTH", "M5 Both + Body>=0.50 + 1:1.5 R:R", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "is_both_rr20": ("BOTH-RR20", "IS-BOTH", "M5 Both + Body>=0.50 + 1:2.0 R:R", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "is_both_g_hedge": ("BOTH-G", "IS-BOTH", "M5 Both + Body>=0.50 + Dir-Hedge", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "is_both_h_portcap": ("BOTH-H", "IS-BOTH", "M5 Both + Body>=0.50 + Portfolio Cap $75", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "oos_both_raw": ("BOTH-RAW", "OOS-BOTH", "M5 Both (Xover + Pullback) Raw", "2026.09.01-2026.12.18", "$7/lot + Swap"),
    "oos_both_body": ("BOTH-BODY", "OOS-BOTH", "M5 Both (Xover + Pullback) + Body>=0.50", "2026.09.01-2026.12.18", "$7/lot + Swap"),
    "oos_both_z20_raw": ("BOTH-Z20RAW", "OOS-BOTH", "M5 Both (Touch=0.20 ATR, Raw)", "2026.09.01-2026.12.18", "$7/lot + Swap"),
    "oos_both_b1_body": ("BOTH-B1", "OOS-BOTH", "M5 Both + Body>=0.50 + NormRange [0.50..2.50]xATR", "2026.09.01-2026.12.18", "$7/lot + Swap"),
    "oos_both_b2_body": ("BOTH-B2", "OOS-BOTH", "M5 Both + Body>=0.50 + MaxSL <= 2.50xATR", "2026.09.01-2026.12.18", "$7/lot + Swap"),
    "oos_both_c_slope10": ("BOTH-C", "OOS-BOTH", "M5 Both + Body>=0.50 + 10-bar Slope", "2026.09.01-2026.12.18", "$7/lot + Swap"),
    "oos_both_d_m15": ("BOTH-D", "OOS-BOTH", "M5 Both + Body>=0.50 + M15 EMA50 Align", "2026.09.01-2026.12.18", "$7/lot + Swap"),
    "oos_both_h1": ("BOTH-H1", "OOS-BOTH", "M5 Both + Body>=0.50 + H1 EMA50 Align", "2026.09.01-2026.12.18", "$7/lot + Swap"),
    "oos_both_atr65": ("BOTH-ATR65", "OOS-BOTH", "M5 Both + Body>=0.50 + ATR% >= 65", "2026.09.01-2026.12.18", "$7/lot + Swap"),
    "oos_both_m15": ("BOTH-M15", "OOS-BOTH", "M15 Both (Xover + Pullback) Raw", "2026.09.01-2026.12.18", "$7/lot + Swap"),
    "oos_both_m1_dyn": ("BOTH-M1", "OOS-BOTH", "M1 Both (Xover + Pullback) Raw", "2026.09.01-2026.12.18", "$7/lot + Swap"),
    "oos_both_m1_fix1": ("BOTH-M1FIX1", "OOS-BOTH-FIX", "M1 Both + Fixed $1 SL / $3 TP ($0 Comm)", "2026.09.01-2026.12.18", "$0 Comm"),
    "oos_both_m5_fix8": ("BOTH-M5FIX8", "OOS-BOTH-FIX", "M5 Both + Fixed $8 SL / $24 TP ($0 Comm)", "2026.09.01-2026.12.18", "$0 Comm"),
    "oos_both_rr15": ("BOTH-RR15", "OOS-BOTH", "M5 Both + Body>=0.50 + 1:1.5 R:R", "2026.09.01-2026.12.18", "$7/lot + Swap"),
    "oos_both_rr20": ("BOTH-RR20", "OOS-BOTH", "M5 Both + Body>=0.50 + 1:2.0 R:R", "2026.09.01-2026.12.18", "$7/lot + Swap"),
    "oos_both_g_hedge": ("BOTH-G", "OOS-BOTH", "M5 Both + Body>=0.50 + Dir-Hedge", "2026.09.01-2026.12.18", "$7/lot + Swap"),
    "oos_both_h_portcap": ("BOTH-H", "OOS-BOTH", "M5 Both + Body>=0.50 + Portfolio Cap $75", "2026.09.01-2026.12.18", "$7/lot + Swap"),
    "is_rr20_slp_atr50": ("RR20-SLP-A50", "IS-RR", "M5 Xover Body>=0.50 + Slope10 + ATR%>=50 (1:2.0)", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "oos_rr20_slp_atr50": ("RR20-SLP-A50", "OOS-RR", "M5 Xover Body>=0.50 + Slope10 + ATR%>=50 (1:2.0)", "2026.09.01-2026.12.18", "$7/lot + Swap"),
    "is_rr15_slp_atr50": ("RR15-SLP-A50", "IS-RR", "M5 Xover Body>=0.50 + Slope10 + ATR%>=50 (1:1.5)", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "oos_rr15_slp_atr50": ("RR15-SLP-A50", "OOS-RR", "M5 Xover Body>=0.50 + Slope10 + ATR%>=50 (1:1.5)", "2026.09.01-2026.12.18", "$7/lot + Swap"),
    "is_rr20_asia07": ("RR20-ASIA07", "IS-RR", "M5 Xover Body>=0.50 + Session 00-07 (1:2.0)", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "oos_rr20_asia07": ("RR20-ASIA07", "OOS-RR", "M5 Xover Body>=0.50 + Session 00-07 (1:2.0)", "2026.09.01-2026.12.18", "$7/lot + Swap"),
    "is_rr15_asia07": ("RR15-ASIA07", "IS-RR", "M5 Xover Body>=0.50 + Session 00-07 (1:1.5)", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "oos_rr15_asia07": ("RR15-ASIA07", "OOS-RR", "M5 Xover Body>=0.50 + Session 00-07 (1:1.5)", "2026.09.01-2026.12.18", "$7/lot + Swap"),
    "is_rr20_slp_only": ("RR20-SLP", "IS-RR", "M5 Xover Body>=0.50 + Slope10 (1:2.0)", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "oos_rr20_slp_only": ("RR20-SLP", "OOS-RR", "M5 Xover Body>=0.50 + Slope10 (1:2.0)", "2026.09.01-2026.12.18", "$7/lot + Swap"),
    "is_pb_rr20_ext08_a07": ("PB-RR20-E08A07", "IS-RR", "M5 Pullback Raw + Ext<=0.8 + Session 00-07 (1:2.0)", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "oos_pb_rr20_ext08_a07": ("PB-RR20-E08A07", "OOS-RR", "M5 Pullback Raw + Ext<=0.8 + Session 00-07 (1:2.0)", "2026.09.01-2026.12.18", "$7/lot + Swap"),
    "is_sclp_rr10_slp_a50": ("SCLP-RR10", "IS-SCLP", "M5 Xover Body>=0.50 + Slope10 + ATR%>=50 (1:1.0)", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "oos_sclp_rr10_slp_a50": ("SCLP-RR10", "OOS-SCLP", "M5 Xover Body>=0.50 + Slope10 + ATR%>=50 (1:1.0)", "2026.09.01-2026.12.18", "$7/lot + Swap"),
    "is_sclp_rr075_slp_a50": ("SCLP-RR075", "IS-SCLP", "M5 Xover Body>=0.50 + Slope10 + ATR%>=50 (1:0.75)", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "oos_sclp_rr075_slp_a50": ("SCLP-RR075", "OOS-SCLP", "M5 Xover Body>=0.50 + Slope10 + ATR%>=50 (1:0.75)", "2026.09.01-2026.12.18", "$7/lot + Swap"),
    "is_sclp_m5_f2x2": ("SCLP-M5-2X2", "IS-SCLP", "M5 Scalp Fixed $2 SL / $2 TP + Slope10 + ATR%>=50", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "oos_sclp_m5_f2x2": ("SCLP-M5-2X2", "OOS-SCLP", "M5 Scalp Fixed $2 SL / $2 TP + Slope10 + ATR%>=50", "2026.09.01-2026.12.18", "$7/lot + Swap"),
    "is_sclp_m5_f2x1": ("SCLP-M5-2X1", "IS-SCLP", "M5 Scalp Fixed $2 SL / $1 TP + Slope10 + ATR%>=50", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "oos_sclp_m5_f2x1": ("SCLP-M5-2X1", "OOS-SCLP", "M5 Scalp Fixed $2 SL / $1 TP + Slope10 + ATR%>=50", "2026.09.01-2026.12.18", "$7/lot + Swap"),
    "is_sclp_m1_f15x15": ("SCLP-M1-15X15", "IS-SCLP", "M1 Scalp Fixed $1.5 SL / $1.5 TP + Slope10 + ATR%>=50", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "oos_sclp_m1_f15x15": ("SCLP-M1-15X15", "OOS-SCLP", "M1 Scalp Fixed $1.5 SL / $1.5 TP + Slope10 + ATR%>=50", "2026.09.01-2026.12.18", "$7/lot + Swap"),
    "is_pb_sclp_rr10": ("PB-SCLP-RR10", "IS-SCLP", "M5 Pullback Raw + Ext<=0.8 + Slope10 + ATR%>=50 (1:1.0)", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "oos_pb_sclp_rr10": ("PB-SCLP-RR10", "OOS-SCLP", "M5 Pullback Raw + Ext<=0.8 + Slope10 + ATR%>=50 (1:1.0)", "2026.09.01-2026.12.18", "$7/lot + Swap"),
    "is_m5_fix13_slp_a50": ("M5-F13-SA50", "IS-FIX13", "M5 Xover Body>=0.50 + Slope10 + ATR%>=50 ($1 SL / $3 TP)", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "oos_m5_fix13_slp_a50": ("M5-F13-SA50", "OOS-FIX13", "M5 Xover Body>=0.50 + Slope10 + ATR%>=50 ($1 SL / $3 TP)", "2026.09.01-2026.12.18", "$7/lot + Swap"),
    "is_m5_fix13_slp_a50_0c": ("M5-F13-SA50-0C", "IS-FIX13", "M5 Xover Body>=0.50 + Slope10 + ATR%>=50 ($1/$3, $0 Comm)", "2025.12.18-2026.08.31", "$0 Comm"),
    "oos_m5_fix13_slp_a50_0c": ("M5-F13-SA50-0C", "OOS-FIX13", "M5 Xover Body>=0.50 + Slope10 + ATR%>=50 ($1/$3, $0 Comm)", "2026.09.01-2026.12.18", "$0 Comm"),
    "oos_m5_fix13_lot005": ("M5-F13-005L", "OOS-FIX13", "M5 Xover ($1/$3 price -> $5/$15 at 0.05 lot, $7/lot)", "2026.09.01-2026.12.18", "$7/lot + Swap"),
    "is_m1_fix13_slp_a50": ("M1-F13-SA50", "IS-FIX13", "M1 Xover Body>=0.50 + Slope10 + ATR%>=50 ($1 SL / $3 TP)", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "oos_m1_fix13_slp_a50": ("M1-F13-SA50", "OOS-FIX13", "M1 Xover Body>=0.50 + Slope10 + ATR%>=50 ($1 SL / $3 TP)", "2026.09.01-2026.12.18", "$7/lot + Swap"),
    "is_m5_pb_fix13_slp": ("M5-PB-F13-SLP", "IS-FIX13", "M5 Pullback Raw + Slope10 + ATR%>=50 ($1 SL / $3 TP)", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "oos_m5_pb_fix13_slp": ("M5-PB-F13-SLP", "OOS-FIX13", "M5 Pullback Raw + Slope10 + ATR%>=50 ($1 SL / $3 TP)", "2026.09.01-2026.12.18", "$7/lot + Swap"),
    "is_sclp_b55": ("SCLP-B55", "IS-SCLP", "SCLP-RR075 + Body>=0.55", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "oos_sclp_b55": ("SCLP-B55", "OOS-SCLP", "SCLP-RR075 + Body>=0.55", "2026.09.01-2026.12.18", "$7/lot + Swap"),
    "is_sclp_r090": ("SCLP-R090", "IS-SCLP", "SCLP-RR075 + Range>=0.90xATR", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "oos_sclp_r090": ("SCLP-R090", "OOS-SCLP", "SCLP-RR075 + Range>=0.90xATR", "2026.09.01-2026.12.18", "$7/lot + Swap"),
    "is_sclp_r100": ("SCLP-R100", "IS-SCLP", "SCLP-RR075 + Range>=1.00xATR", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "oos_sclp_r100": ("SCLP-R100", "OOS-SCLP", "SCLP-RR075 + Range>=1.00xATR", "2026.09.01-2026.12.18", "$7/lot + Swap"),
    "is_sclp_base_sp25": ("SCLP-SP25", "IS-SP25", "SCLP-RR075 @ 25pt Spread (+3pt/side slip + $7/lot)", "2025.12.18-2026.08.31", "$7/lot + 25pt Spread"),
    "oos_sclp_base_sp25": ("SCLP-SP25", "OOS-SP25", "SCLP-RR075 @ 25pt Spread (+3pt/side slip + $7/lot)", "2026.09.01-2026.12.18", "$7/lot + 25pt Spread"),
    "is_sclp_r100_sp25": ("SCLP-R100-SP25", "IS-SP25", "SCLP-R100 @ 25pt Spread (+3pt/side slip + $7/lot)", "2025.12.18-2026.08.31", "$7/lot + 25pt Spread"),
    "oos_sclp_r100_sp25": ("SCLP-R100-SP25", "OOS-SP25", "SCLP-R100 @ 25pt Spread (+3pt/side slip + $7/lot)", "2026.09.01-2026.12.18", "$7/lot + 25pt Spread"),
    "is_sclp_r100_cb5": ("SCLP-R100-CB5", "IS-CB5", "SCLP-R100 w/ MaxConsecLoss=5", "2025.12.18-2026.08.31", "$7/lot + Swap"),
    "oos_sclp_r100_cb5": ("SCLP-R100-CB5", "OOS-CB5", "SCLP-R100 w/ MaxConsecLoss=5", "2026.09.01-2026.12.18", "$7/lot + Swap"),
}


if __name__ == "__main__":
    results = []
    for rname, (eid, split, desc, dr, cost) in RUN_META.items():
        rdir = BT_DIR / rname
        if not rdir.exists():
            continue
        res = analyze_run(rdir, {"exp_id": eid, "split": split, "desc": desc, "date_range": dr, "cost": cost})
        if res:
            results.append(res)

    OUT_DIR.mkdir(parents=True, exist_ok=True)
    (OUT_DIR / "phase3_metrics.json").write_text(json.dumps(results, indent=2), encoding="utf-8")

    csv_cols = [
        "run_name", "experiment_id", "split", "date_range", "total_signals", "accepted_groups", "rejected_groups",
        "winning_groups", "losing_groups", "breakeven_groups", "group_win_rate", "wr_ci_95_low", "wr_ci_95_high",
        "trade_win_rate", "profit_factor", "gross_profit", "gross_loss", "net_profit", "total_commission", "total_swap",
        "expectancy_group", "expectancy_r", "avg_win", "avg_loss", "realized_rr", "max_floating_dd", "max_closed_dd",
        "max_consec_losses", "avg_hold_min", "active_weeks", "weekly_pos_pct", "max_week_conc_pct", "reconcile_diff"
    ]
    with (OUT_DIR / "phase3_metrics.csv").open("w", newline="", encoding="utf-8") as f:
        w = csv.DictWriter(f, fieldnames=csv_cols)
        w.writeheader()
        for r in results:
            w.writerow({k: r[k] for k in csv_cols})

    print(f"Analyzed {len(results)} Phase 3 runs:")
    print(f"{'Run':22s} | {'Acc':>4s} | {'W/L':>9s} | {'WR%':>6s} | {'PF':>5s} | {'Net$':>8s} | {'ExpR':>6s} | {'FltDD$':>7s} | {'Wk+%':>5s}")
    print("-" * 92)
    for r in results:
        print(f"{r['run_name']:22s} | {r['accepted_groups']:4d} | {r['winning_groups']:4d}/{r['losing_groups']:4d} | {r['group_win_rate']:5.2f}% | {r['profit_factor']:5.3f} | {r['net_profit']:8.2f} | {r['expectancy_r']:6.3f} | {r['max_floating_dd']:7.2f} | {r['weekly_pos_pct']:5.1f}")
