import csv
import datetime as dt
import statistics
from collections import Counter, defaultdict
from pathlib import Path

BASE_DIR = Path(r"d:\algobot\Phase2_Research\baseline_snapshot\tester")
OVL_DIR = Path(r"d:\algobot\Phase2_Research\overlap_comparison")


def parse_dt(s: str) -> dt.datetime:
    return dt.datetime.strptime(s.strip(), "%Y.%m.%d %H:%M:%S")


def load_csv(path: Path):
    with path.open("r", encoding="utf-8-sig", newline="") as f:
        return list(csv.DictReader(f))


base_opps = load_csv(BASE_DIR / "opportunities.csv")
ovl_opps = load_csv(OVL_DIR / "opportunities.csv")
ovl_trades = load_csv(OVL_DIR / "trades.csv")

print("=== EXTREME TRADES IN BASELINE (NON-OVERLAPPING) ===")
base_acc = [r for r in base_opps if r["ResultClass"] in ("WIN", "LOSS")]
for gid in ("49", "245"):
    for r in base_acc:
        if r["OpportunityID"] == gid:
            print(f"Opp #{gid}: {r['Direction']} {r['ResultClass']} EntryTime={r['EntryTime']} CloseTime={r['GroupCloseTime']} "
                  f"Entry={r['EntryPrices'].split(';')[0]} SL={r['StopLoss']} TP={r['TakeProfits'].split(';')[0]} "
                  f"Range={float(r['CrossoverHigh'])-float(r['CrossoverLow']):.2f} Risk=${r['PlannedGroupRisk']} NetPL=${r['ActualGroupNetPL']}")

# Find top 5 longest holding times in baseline
print("\nTop 5 longest holding times in baseline:")
longs = sorted(base_acc, key=lambda r: (parse_dt(r["GroupCloseTime"]) - parse_dt(r["EntryTime"])).total_seconds(), reverse=True)[:5]
for r in longs:
    hrs = (parse_dt(r["GroupCloseTime"]) - parse_dt(r["EntryTime"])).total_seconds() / 3600.0
    print(f"  Opp #{r['OpportunityID']} ({r['Direction']} {r['ResultClass']}): {hrs:.1f} hrs | {r['EntryTime']} -> {r['GroupCloseTime']} | Risk=${r['PlannedGroupRisk']} | NetPL=${r['ActualGroupNetPL']}")

print("\n=== OVERLAPPING CONFIGURATION FULL AUDIT ===")
ovl_acc = sorted([r for r in ovl_opps if r["ResultClass"] in ("WIN", "LOSS", "BREAKEVEN")], key=lambda r: int(r["OpportunityID"]))
wins = [r for r in ovl_acc if r["ResultClass"] == "WIN"]
losses = [r for r in ovl_acc if r["ResultClass"] == "LOSS"]
win_pls = [float(r["ActualGroupNetPL"]) for r in wins]
loss_pls = [float(r["ActualGroupNetPL"]) for r in losses]
gp = sum(win_pls)
gl = abs(sum(loss_pls))
net = gp - gl
pf = gp / gl

print(f"Accepted: {len(ovl_acc)} | Wins: {len(wins)} ({len(wins)/len(ovl_acc)*100:.2f}%) | Losses: {len(losses)}")
print(f"Gross Profit: ${gp:.2f} | Gross Loss: -${gl:.2f} | Net Profit: ${net:.2f} | Profit Factor: {pf:.4f}")
print(f"Avg Win: ${statistics.mean(win_pls):.2f} | Avg Loss: ${statistics.mean(loss_pls):.2f}")
print(f"Largest Win: ${max(win_pls):.2f} | Largest Loss: ${min(loss_pls):.2f}")

# Closed-group Max DD and Max consecutive losses (in close order vs ID order)
eq = 0.0
peak = 0.0
closed_dd = 0.0
for g in sorted(ovl_acc, key=lambda r: parse_dt(r["GroupCloseTime"])):
    eq += float(g["ActualGroupNetPL"])
    peak = max(peak, eq)
    closed_dd = max(closed_dd, peak - eq)

cur_s = 0
max_s = 0
for g in sorted(ovl_acc, key=lambda r: parse_dt(r["GroupCloseTime"])):
    if g["ResultClass"] == "LOSS":
        cur_s += 1
        max_s = max(max_s, cur_s)
    else:
        cur_s = 0
print(f"Closed-group-only Max DD: ${closed_dd:.2f} (vs EA floating-inclusive Max DD: $1077.93)")
print(f"Max consecutive losing groups (close order): {max_s}")

# Sweep-line to measure exact simultaneous open groups, simultaneous trades, simultaneous lots, simultaneous planned risk
events_sweep = []
for g in ovl_acc:
    t0 = parse_dt(g["EntryTime"])
    t1 = parse_dt(g["GroupCloseTime"])
    risk = float(g["PlannedGroupRisk"])
    d = g["Direction"]
    events_sweep.append((t0, 1, risk, d, int(g["OpportunityID"])))
    events_sweep.append((t1, -1, -risk, d, int(g["OpportunityID"])))

# Process closes before opens at identical timestamp
events_sweep.sort(key=lambda x: (x[0], x[1]))
open_groups = 0
open_buy = 0
open_sell = 0
open_risk = 0.0
max_open_groups = 0
max_open_buy = 0
max_open_sell = 0
max_open_risk = 0.0
max_net_lots = 0.0

for t, delta, r_delta, d, gid in events_sweep:
    open_groups += delta
    open_risk += r_delta
    if d == "BUY":
        open_buy += delta
    else:
        open_sell += delta
    max_open_groups = max(max_open_groups, open_groups)
    max_open_buy = max(max_open_buy, open_buy)
    max_open_sell = max(max_open_sell, open_sell)
    max_open_risk = max(max_open_risk, open_risk)
    max_net_lots = max(max_net_lots, abs(open_buy - open_sell) * 0.03)

print(f"Max simultaneous open groups: {max_open_groups} (= {max_open_groups*3} trades, {max_open_groups*0.03:.2f} gross lots)")
print(f"Max simultaneous same-direction groups: BUY={max_open_buy}, SELL={max_open_sell}")
print(f"Max simultaneous net directional lots: {max_net_lots:.2f} lots")
print(f"Max simultaneous open planned SL risk: ${max_open_risk:.2f}")

# Compare Week 50 (2026-12-07 to 2026-12-13) which was blocked in baseline!
w50 = [g for g in ovl_acc if dt.datetime(2026, 12, 7) <= parse_dt(g["GroupCloseTime"]) < dt.datetime(2026, 12, 14)]
w50_wins = sum(1 for g in w50 if g["ResultClass"] == "WIN")
w50_losses = sum(1 for g in w50 if g["ResultClass"] == "LOSS")
w50_pl = sum(float(g["ActualGroupNetPL"]) for g in w50)
print(f"Week 50 (blocked in baseline by Opp #245): Total={len(w50)}, Wins={w50_wins}, Losses={w50_losses}, NetPL=${w50_pl:.2f}")

# Analyze repeated signals in same direction vs fresh direction switches (when an active group is already open)
active_set = []
first_entries = []
repeat_same = []
repeat_opp = []
for g in ovl_acc:
    t0 = parse_dt(g["EntryTime"])
    t1 = parse_dt(g["GroupCloseTime"])
    active_set = [a for a in active_set if a[1] > t0]
    if not active_set:
        first_entries.append(g)
    else:
        same_dir_open = any(a[0] == g["Direction"] for a in active_set)
        if same_dir_open:
            repeat_same.append(g)
        else:
            repeat_opp.append(g)
    active_set.append((g["Direction"], t1))

for name, grp in [("Standalone / no prior active", first_entries),
                  ("Overlap: same-direction already open", repeat_same),
                  ("Overlap: opposite-direction only open", repeat_opp)]:
    w = sum(1 for x in grp if x["ResultClass"] == "WIN")
    l = sum(1 for x in grp if x["ResultClass"] == "LOSS")
    pl = sum(float(x["ActualGroupNetPL"]) for x in grp)
    wr = w / len(grp) * 100.0 if grp else 0.0
    print(f"  {name:38s}: Total={len(grp):3d}, Win={w:3d} ({wr:5.2f}%), Loss={l:3d}, NetPL=${pl:7.2f}")

# Commission impact comparison
print("\n=== COMMISSION SENSITIVITY (BASELINE vs OVERLAPPING) ===")
for comm_per_lot in (0.0, 5.0, 7.0, 10.0):
    base_comm = len(base_acc) * 0.03 * comm_per_lot
    ovl_comm = len(ovl_acc) * 0.03 * comm_per_lot
    print(f"Commission ${comm_per_lot:4.1f}/lot RT -> Baseline Net=${96.63 - base_comm:7.2f} (comm=${base_comm:5.2f}) | "
          f"Overlapping Net=${net - ovl_comm:7.2f} (comm=${ovl_comm:6.2f})")

# Daily breakdown for overlapping
ovl_weekly = defaultdict(lambda: {"wins": 0, "losses": 0, "pl": 0.0})
for g in ovl_acc:
    iso = parse_dt(g["GroupCloseTime"]).isocalendar()
    wk = f"{iso.year}-W{iso.week:02d}"
    ovl_weekly[wk]["pl"] += float(g["ActualGroupNetPL"])
    if g["ResultClass"] == "WIN":
        ovl_weekly[wk]["wins"] += 1
    else:
        ovl_weekly[wk]["losses"] += 1
print("\n--- Overlapping Weekly P/L ---")
for wk in sorted(ovl_weekly):
    w = ovl_weekly[wk]
    print(f"{wk}: Wins={w['wins']:3d}, Losses={w['losses']:3d}, NetPL=${w['pl']:7.2f}")
