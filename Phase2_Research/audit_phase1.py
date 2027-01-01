import csv
import datetime as dt
import math
import statistics
from collections import Counter, defaultdict
from pathlib import Path

BASE = Path(r"d:\algobot\Phase2_Research\baseline_snapshot\tester")
OPP_CSV = BASE / "opportunities.csv"
TRADES_CSV = BASE / "trades.csv"
EVENTS_CSV = BASE / "events.csv"


def parse_dt(s: str) -> dt.datetime | None:
    s = (s or "").strip()
    if not s:
        return None
    return dt.datetime.strptime(s, "%Y.%m.%d %H:%M:%S")


def load_csv(path: Path):
    with path.open("r", encoding="utf-8-sig", newline="") as f:
        return list(csv.DictReader(f))


opps = load_csv(OPP_CSV)
trades = load_csv(TRADES_CSV)
events = load_csv(EVENTS_CSV)

print("=== TASK 2: INDEPENDENT AUDIT OF PHASE 1 (5% BUFFER, 1 MONTH) ===")
print(f"Total opportunity rows: {len(opps)}")
res_counts = Counter(r["ResultClass"] for r in opps)
print(f"ResultClass breakdown: {dict(res_counts)}")
rej_reasons = Counter(r["RejectionReason"] for r in opps if r["ResultClass"] == "REJECTED")
print(f"Rejection reasons: {dict(rej_reasons)}")

accepted = [r for r in opps if r["ResultClass"] in ("WIN", "LOSS", "BREAKEVEN")]
accepted.sort(key=lambda r: int(r["OpportunityID"]))
wins = [r for r in accepted if r["ResultClass"] == "WIN"]
losses = [r for r in accepted if r["ResultClass"] == "LOSS"]

print(f"Accepted groups: {len(accepted)} | Wins: {len(wins)} | Losses: {len(losses)}")
win_rate = len(wins) / len(accepted) * 100.0
print(f"Win rate: {win_rate:.4f}%")

win_pls = [float(r["ActualGroupNetPL"]) for r in wins]
loss_pls = [float(r["ActualGroupNetPL"]) for r in losses]
all_pls = [float(r["ActualGroupNetPL"]) for r in accepted]

gross_profit = sum(win_pls)
gross_loss = abs(sum(loss_pls))
net_profit = sum(all_pls)
profit_factor = gross_profit / gross_loss if gross_loss > 0 else float("inf")

print(f"Gross profit: ${gross_profit:.2f} | Gross loss: -${gross_loss:.2f} | Net profit: ${net_profit:.2f}")
print(f"Profit Factor: {profit_factor:.4f}")
print(f"Average Win: ${statistics.mean(win_pls):.2f} (median ${statistics.median(win_pls):.2f})")
print(f"Average Loss: ${statistics.mean(loss_pls):.2f} (median ${statistics.median(loss_pls):.2f})")
print(f"Largest Win: ${max(win_pls):.2f} (Opp #{max(wins, key=lambda r: float(r['ActualGroupNetPL']))['OpportunityID']})")
print(f"Largest Loss: ${min(loss_pls):.2f} (Opp #{min(losses, key=lambda r: float(r['ActualGroupNetPL']))['OpportunityID']})")

# Expected value & Risk-to-Reward check
avg_planned_risk = statistics.mean(float(r["PlannedGroupRisk"]) for r in accepted)
avg_win_risk = statistics.mean(float(r["PlannedGroupRisk"]) for r in wins)
avg_loss_risk = statistics.mean(float(r["PlannedGroupRisk"]) for r in losses)
print(f"Avg Planned Risk: All=${avg_planned_risk:.2f} | Wins=${avg_win_risk:.2f} | Losses=${avg_loss_risk:.2f}")

# Reconciliation against trades.csv
trades_by_group = defaultdict(list)
for t in trades:
    trades_by_group[int(t["GroupID"])].append(t)

print(f"\nIndividual trades count: {len(trades)}")
trade_net_sum = sum(float(t["NetPL"]) for t in trades)
trade_gross_sum = sum(float(t["GrossPL"]) for t in trades)
print(f"Trades CSV Gross Sum: ${trade_gross_sum:.2f} | Net Sum: ${trade_net_sum:.2f} | Diff vs Groups: ${trade_net_sum - net_profit:.6f}")

mismatch_groups = 0
for g in accepted:
    gid = int(g["OpportunityID"])
    tlist = trades_by_group[gid]
    if len(tlist) != 3:
        mismatch_groups += 1
    t_sum = sum(float(t["NetPL"]) for t in tlist)
    if abs(t_sum - float(g["ActualGroupNetPL"])) > 1e-6:
        mismatch_groups += 1
print(f"Group-to-trade reconciliation mismatches: {mismatch_groups}")

# Closed-trade-only Max Drawdown vs equity-curve DD
eq = 0.0
peak = 0.0
closed_dd = 0.0
for g in sorted(accepted, key=lambda r: parse_dt(r["GroupCloseTime"])):
    eq += float(g["ActualGroupNetPL"])
    if eq > peak:
        peak = eq
    dd = peak - eq
    if dd > closed_dd:
        closed_dd = dd
print(f"Closed-group-only Max Drawdown: ${closed_dd:.2f} (vs EA floating-inclusive Max DD: $682.17)")

# Consecutive losing groups
cur_streak = 0
max_streak = 0
streak_dist = Counter()
for g in accepted:
    if g["ResultClass"] == "LOSS":
        cur_streak += 1
        max_streak = max(max_streak, cur_streak)
    elif g["ResultClass"] == "WIN":
        if cur_streak > 0:
            streak_dist[cur_streak] += 1
        cur_streak = 0
if cur_streak > 0:
    streak_dist[cur_streak] += 1
print(f"Max consecutive losing groups: {max_streak} | Loss-streak length distribution: {dict(sorted(streak_dist.items()))}")

# Holding times
hold_all = []
hold_win = []
hold_loss = []
for g in accepted:
    t0 = parse_dt(g["EntryTime"])
    t1 = parse_dt(g["GroupCloseTime"])
    mins = (t1 - t0).total_seconds() / 60.0
    hold_all.append(mins)
    if g["ResultClass"] == "WIN":
        hold_win.append(mins)
    else:
        hold_loss.append(mins)

print(f"Avg holding time (all): {statistics.mean(hold_all):.2f} min (median {statistics.median(hold_all):.2f} min, max {max(hold_all):.2f} min)")
print(f"Avg holding time (WIN): {statistics.mean(hold_win):.2f} min (median {statistics.median(hold_win):.2f} min)")
print(f"Avg holding time (LOSS): {statistics.mean(hold_loss):.2f} min (median {statistics.median(hold_loss):.2f} min)")

# Daily and weekly P/L
daily = defaultdict(lambda: {"wins": 0, "losses": 0, "pl": 0.0})
weekly = defaultdict(lambda: {"wins": 0, "losses": 0, "pl": 0.0})
for g in accepted:
    t_close = parse_dt(g["GroupCloseTime"])
    dkey = t_close.strftime("%Y-%m-%d")
    iso = t_close.isocalendar()
    wkey = f"{iso.year}-W{iso.week:02d}"
    pl = float(g["ActualGroupNetPL"])
    daily[dkey]["pl"] += pl
    weekly[wkey]["pl"] += pl
    if g["ResultClass"] == "WIN":
        daily[dkey]["wins"] += 1
        weekly[wkey]["wins"] += 1
    else:
        daily[dkey]["losses"] += 1
        weekly[wkey]["losses"] += 1

print("\n--- Weekly P/L ---")
for wk in sorted(weekly):
    w = weekly[wk]
    print(f"{wk}: Wins={w['wins']:2d}, Losses={w['losses']:2d}, NetPL=${w['pl']:7.2f}")

print("\n--- Daily P/L ---")
for dy in sorted(daily):
    d = daily[dy]
    print(f"{dy}: Wins={d['wins']:2d}, Losses={d['losses']:2d}, NetPL=${d['pl']:7.2f}")

# TASK 3: Losing vs Winning feature analysis from CSV
print("\n=== TASK 3: LOSING vs WINNING CROSSOVER FEATURES ===")
spread_by_group = {}
for t in trades:
    spread_by_group[int(t["GroupID"])] = float(t["EntrySpreadPoints"])

def extract_features(rows):
    feats = []
    for g in rows:
        gid = int(g["OpportunityID"])
        d = g["Direction"]
        ema_lat = float(g["EMA50_Latest"])
        ema_prev = float(g["EMA50_Previous"])
        slope = ema_lat - ema_prev
        aligned_slope = slope if d == "BUY" else -slope
        entry = float(g["EntryPrices"].split(";")[0])
        close_lat = float(g["LatestClose"])
        close_prev = float(g["PrevClose"])
        hi = float(g["CrossoverHigh"])
        lo = float(g["CrossoverLow"])
        rng = hi - lo
        buf = float(g["DynamicBuffer"])
        dist_entry_ema = (entry - ema_lat) if d == "BUY" else (ema_lat - entry)
        dist_close_ema = abs(close_lat - ema_lat)
        spread = spread_by_group[gid]
        t_open = parse_dt(g["EntryTime"])
        t_close = parse_dt(g["GroupCloseTime"])
        hold_min = (t_close - t_open).total_seconds() / 60.0
        hour = t_open.hour

        # Check subsequent opposite crossover signals during trade holding window
        opp_cross_during = 0
        first_opp_cross_min = None
        for r in opps:
            st = parse_dt(r["SignalCandleTime"])
            if st is None:
                continue
            # Bar 1 open time is SignalCandleTime; Bar 1 closes 5 min later
            st_close = st + dt.timedelta(minutes=5)
            if t_open <= st_close <= t_close and r["Direction"] != d:
                opp_cross_during += 1
                mins_to_flip = (st_close - t_open).total_seconds() / 60.0
                if first_opp_cross_min is None or mins_to_flip < first_opp_cross_min:
                    first_opp_cross_min = mins_to_flip

        feats.append({
            "id": gid,
            "dir": d,
            "slope": slope,
            "aligned_slope": aligned_slope,
            "abs_slope": abs(slope),
            "dist_entry_ema": dist_entry_ema,
            "dist_close_ema": dist_close_ema,
            "range": rng,
            "buffer": buf,
            "spread": spread,
            "hold_min": hold_min,
            "hour": hour,
            "opp_cross_during": opp_cross_during,
            "first_opp_cross_min": first_opp_cross_min,
            "pl": float(g["ActualGroupNetPL"]),
        })
    return feats

w_feats = extract_features(wins)
l_feats = extract_features(losses)

for key in ["aligned_slope", "abs_slope", "dist_entry_ema", "dist_close_ema", "range", "spread", "hold_min"]:
    wv = [x[key] for x in w_feats]
    lv = [x[key] for x in l_feats]
    print(f"{key:16s} | WIN mean={statistics.mean(wv):8.4f} med={statistics.median(wv):8.4f} | LOSS mean={statistics.mean(lv):8.4f} med={statistics.median(lv):8.4f}")

# Direction breakdown
for d in ["BUY", "SELL"]:
    wc = sum(1 for x in w_feats if x["dir"] == d)
    lc = sum(1 for x in l_feats if x["dir"] == d)
    tot = wc + lc
    pl_d = sum(x["pl"] for x in w_feats + l_feats if x["dir"] == d)
    print(f"Direction {d:4s}: Total={tot:3d}, Win={wc:2d} ({wc/tot*100:.1f}%), Loss={lc:2d}, NetPL=${pl_d:.2f}")

# Positive vs negative aligned EMA slope breakdown
for label, cond in [("Aligned EMA slope > 0", lambda x: x["aligned_slope"] > 0),
                    ("Aligned EMA slope <= 0", lambda x: x["aligned_slope"] <= 0)]:
    wc = sum(1 for x in w_feats if cond(x))
    lc = sum(1 for x in l_feats if cond(x))
    tot = wc + lc
    pl_c = sum(x["pl"] for x in w_feats + l_feats if cond(x))
    print(f"{label:24s}: Total={tot:3d}, Win={wc:2d} ({wc/tot*100 if tot else 0:.1f}%), Loss={lc:2d}, NetPL=${pl_c:.2f}")

# Quick cross back over EMA 50 during holding time
l_flipped = [x for x in l_feats if x["opp_cross_during"] > 0]
w_flipped = [x for x in w_feats if x["opp_cross_during"] > 0]
l_flip_30 = [x for x in l_feats if x["first_opp_cross_min"] is not None and x["first_opp_cross_min"] <= 30.0]
print(f"Opposite crossover occurred while open: LOSS={len(l_flipped)}/{len(l_feats)} ({len(l_flipped)/len(l_feats)*100:.1f}%), WIN={len(w_flipped)}/{len(w_feats)} ({len(w_flipped)/len(w_feats)*100:.1f}%)")
print(f"Opposite crossover within <=30 min on LOSS trades: {len(l_flip_30)}/{len(l_feats)} ({len(l_flip_30)/len(l_feats)*100:.1f}%)")

# Candle range buckets
print("\n--- Crossover Candle Range Buckets ---")
for lo_b, hi_b, lbl in [(0, 2.0, "<$2.00"), (2.0, 4.0, "$2.00-$4.00"), (4.0, 6.0, "$4.00-$6.00"), (6.0, 999, ">=$6.00")]:
    wc = sum(1 for x in w_feats if lo_b <= x["range"] < hi_b)
    lc = sum(1 for x in l_feats if lo_b <= x["range"] < hi_b)
    tot = wc + lc
    pl_b = sum(x["pl"] for x in w_feats + l_feats if lo_b <= x["range"] < hi_b)
    print(f"Range {lbl:12s}: Total={tot:3d}, Win={wc:2d} ({wc/tot*100 if tot else 0:.1f}%), Loss={lc:2d}, NetPL=${pl_b:.2f}")

# Hour-of-day breakdown (server time)
print("\n--- Server Hour Breakdown ---")
for hr in range(24):
    wc = sum(1 for x in w_feats if x["hour"] == hr)
    lc = sum(1 for x in l_feats if x["hour"] == hr)
    tot = wc + lc
    if tot == 0:
        continue
    pl_h = sum(x["pl"] for x in w_feats + l_feats if x["hour"] == hr)
    print(f"Hour {hr:02d}: Total={tot:2d}, Win={wc:2d} ({wc/tot*100:5.1f}%), Loss={lc:2d}, NetPL=${pl_h:7.2f}")

# Task 4 pre-analysis: rejected signal direction vs active open group
print("\n=== TASK 4 (PRE-ANALYSIS): REJECTED OVERLAPPING SIGNALS ===")
same_dir = 0
opp_dir = 0
active_dir = None
active_close = None
for r in sorted(opps, key=lambda x: int(x["OpportunityID"])):
    if r["ResultClass"] in ("WIN", "LOSS", "BREAKEVEN"):
        active_dir = r["Direction"]
        active_close = parse_dt(r["GroupCloseTime"])
    elif r["ResultClass"] == "REJECTED":
        if r["Direction"] == active_dir:
            same_dir += 1
        else:
            opp_dir += 1
print(f"Blocked overlapping signals: Same direction as active={same_dir}, Opposite direction={opp_dir}")
