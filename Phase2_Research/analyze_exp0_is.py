import csv
import statistics
from pathlib import Path

CSV_PATH = Path(r"d:\algobot\Phase2_Research\experiments\exp0_baseline_is\opportunities.csv")
with CSV_PATH.open("r", encoding="utf-8-sig", newline="") as f:
    rows = list(csv.DictReader(f))

acc = [r for r in rows if r["ResultClass"] in ("WIN", "LOSS", "BREAKEVEN")]
wins = [r for r in acc if r["ResultClass"] == "WIN"]
losses = [r for r in acc if r["ResultClass"] == "LOSS"]

gp = sum(float(r["ActualGroupNetPL"]) for r in wins)
gl = abs(sum(float(r["ActualGroupNetPL"]) for r in losses))
net = gp - gl
print(f"Accepted closed groups: {len(acc)} | Wins: {len(wins)} ({len(wins)/len(acc)*100:.2f}%) | Losses: {len(losses)}")
print(f"GrossWin=${gp:.2f} | GrossLoss=-${gl:.2f} | NetPL=${net:.2f} | PF={gp/gl:.4f}")

# Consecutive losses
cur = mx = 0
for r in sorted(acc, key=lambda x: int(x["OpportunityID"])):
    if r["ResultClass"] == "LOSS":
        cur += 1
        mx = max(mx, cur)
    else:
        cur = 0
print(f"Max consecutive losses: {mx}")

# Compare previously missing Task 3 features across 1,252 groups!
print("\n=== DIAGNOSTIC FEATURES (WIN vs LOSS, 8-MONTH IN-SAMPLE) ===")
def analyze_cond(label, pred):
    sub = [r for r in acc if pred(r)]
    if not sub:
        print(f"{label:42s}: N=0")
        return
    w = sum(1 for r in sub if r["ResultClass"] == "WIN")
    l = sum(1 for r in sub if r["ResultClass"] == "LOSS")
    pl = sum(float(r["ActualGroupNetPL"]) for r in sub)
    gw = sum(float(r["ActualGroupNetPL"]) for r in sub if r["ResultClass"] == "WIN")
    gl_s = abs(sum(float(r["ActualGroupNetPL"]) for r in sub if r["ResultClass"] == "LOSS"))
    pf_s = gw / gl_s if gl_s > 0 else 99.0
    print(f"{label:42s}: N={len(sub):4d} | WR={w/len(sub)*100:5.2f}% | PF={pf_s:5.3f} | Net=${pl:8.2f}")

# 1. Previous candle direction
analyze_cond("PrevCandleDir aligned (BULL->BUY/BEAR->SELL)",
             lambda r: (r["Direction"]=="BUY" and r["PrevCandleDir"]=="BULL") or (r["Direction"]=="SELL" and r["PrevCandleDir"]=="BEAR"))
analyze_cond("PrevCandleDir opposed",
             lambda r: not ((r["Direction"]=="BUY" and r["PrevCandleDir"]=="BULL") or (r["Direction"]=="SELL" and r["PrevCandleDir"]=="BEAR")))

# 2. BodyToRangeRatio
for thr in (0.3, 0.4, 0.5, 0.6):
    analyze_cond(f"BodyToRangeRatio >= {thr:.2f}", lambda r, t=thr: float(r["BodyToRangeRatio"]) >= t)

# 3. ATR14 quantiles / buckets
atrs = sorted(float(r["ATR14"]) for r in acc if float(r["ATR14"]) > 0)
print(f"ATR14 quantiles: p10={atrs[int(0.1*len(atrs))]:.2f}, p25={atrs[int(0.25*len(atrs))]:.2f}, p50={atrs[int(0.5*len(atrs))]:.2f}, p75={atrs[int(0.75*len(atrs))]:.2f}, p90={atrs[int(0.9*len(atrs))]:.2f}")
analyze_cond("ATR14 < p25", lambda r: float(r["ATR14"]) < atrs[int(0.25*len(atrs))])
analyze_cond("ATR14 >= p25", lambda r: float(r["ATR14"]) >= atrs[int(0.25*len(atrs))])
analyze_cond("ATR14 between p25 and p90", lambda r: atrs[int(0.25*len(atrs))] <= float(r["ATR14"]) <= atrs[int(0.90*len(atrs))])

# 4. Candle range & PlannedGroupRisk
rngs = sorted(float(r["CrossoverHigh"]) - float(r["CrossoverLow"]) for r in acc)
print(f"Candle range quantiles: p25={rngs[int(0.25*len(rngs))]:.2f}, p50={rngs[int(0.5*len(rngs))]:.2f}, p75={rngs[int(0.75*len(rngs))]:.2f}, p90={rngs[int(0.9*len(rngs))]:.2f}, max={rngs[-1]:.2f}")
analyze_cond("PlannedGroupRisk <= $50", lambda r: float(r["PlannedGroupRisk"]) <= 50.0)
analyze_cond("PlannedGroupRisk > $50", lambda r: float(r["PlannedGroupRisk"]) > 50.0)

# 5. Multi-bar EMA50 slope (10-bar)
analyze_cond("10-bar EMA50 slope aligned (>0)",
             lambda r: (r["Direction"]=="BUY" and float(r["EMASlopeN"]) > 0) or (r["Direction"]=="SELL" and float(r["EMASlopeN"]) < 0))
analyze_cond("10-bar EMA50 slope opposed (<=0)",
             lambda r: not ((r["Direction"]=="BUY" and float(r["EMASlopeN"]) > 0) or (r["Direction"]=="SELL" and float(r["EMASlopeN"]) < 0)))

# 6. M15 EMA50 alignment
analyze_cond("M15 EMA50 aligned",
             lambda r: float(r["M15_EMA50"]) > 0 and ((r["Direction"]=="BUY" and float(r["M15_Close"]) > float(r["M15_EMA50"])) or (r["Direction"]=="SELL" and float(r["M15_Close"]) < float(r["M15_EMA50"]))))
analyze_cond("M15 EMA50 opposed",
             lambda r: float(r["M15_EMA50"]) > 0 and not ((r["Direction"]=="BUY" and float(r["M15_Close"]) > float(r["M15_EMA50"])) or (r["Direction"]=="SELL" and float(r["M15_Close"]) < float(r["M15_EMA50"]))))

# 7. H1 EMA50 alignment
analyze_cond("H1 EMA50 aligned",
             lambda r: float(r["H1_EMA50"]) > 0 and ((r["Direction"]=="BUY" and float(r["H1_Close"]) > float(r["H1_EMA50"])) or (r["Direction"]=="SELL" and float(r["H1_Close"]) < float(r["H1_EMA50"]))))
analyze_cond("H1 EMA50 opposed",
             lambda r: float(r["H1_EMA50"]) > 0 and not ((r["Direction"]=="BUY" and float(r["H1_Close"]) > float(r["H1_EMA50"])) or (r["Direction"]=="SELL" and float(r["H1_Close"]) < float(r["H1_EMA50"]))))

# 8. Entry distance to EMA50 in ATR multiples
analyze_cond("Entry-EMA dist <= 1.0 ATR",
             lambda r: float(r["ATR14"]) > 0 and abs(float(r["EntryPrices"].split(";")[0]) - float(r["EMA50_Latest"])) <= 1.0 * float(r["ATR14"]))
analyze_cond("Entry-EMA dist > 1.0 ATR",
             lambda r: float(r["ATR14"]) > 0 and abs(float(r["EntryPrices"].split(";")[0]) - float(r["EMA50_Latest"])) > 1.0 * float(r["ATR14"]))
