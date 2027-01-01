import csv
import json
from collections import Counter
from pathlib import Path

bt = Path(r"d:\algobot\Phase4\Backtests")
reports = Path(r"d:\algobot\Phase4\Reports")
metrics = json.loads((reports / "phase4_7_metrics.json").read_text(encoding="utf-8"))

for row in metrics:
    rid = row["RunID"]
    d = bt / rid
    alog = d / "agent.log"
    if alog.exists():
        raw = alog.read_bytes()
        txt = raw.decode("utf-16-le", errors="ignore") if b"\x00" in raw[:400] else raw.decode("utf-8", errors="ignore")
        chunks = txt.split("testing of Experts\\")
        last_chunk = chunks[-1] if len(chunks) > 1 else txt
        maxdd, bal = 0.0, 3000.0
        for ln in last_chunk.splitlines():
            if "Max Floating Drawdown (Money):" in ln or "Max Floating DD (Money):" in ln:
                maxdd = float(ln.strip().split(":")[-1].strip().split()[0])
            if "final balance" in ln:
                bal = float(ln.strip().split("final balance")[-1].strip().split()[0])
        row["MaxDD"] = round(maxdd, 2)
        row["FinalBalance"] = round(bal, 2)

    tcsv = d / "trades.csv"
    tnet = 0.0
    if tcsv.exists():
        with tcsv.open("r", encoding="utf-8", errors="ignore") as fh:
            tnet = sum(float(r["NetPL"]) for r in csv.DictReader(fh) if r.get("NetPL"))
    row["ReconcileDiff"] = round(row["NetPL"] - tnet, 4)

(reports / "phase4_7_metrics.json").write_text(json.dumps(metrics, indent=2), encoding="utf-8")
with (reports / "phase4_7_metrics.csv").open("w", newline="", encoding="utf-8") as fh:
    w = csv.DictWriter(fh, fieldnames=list(metrics[0].keys()))
    w.writeheader()
    w.writerows(metrics)

for r in metrics:
    print(
        f"{r['RunID']:28} | Acc={r['Accepted']:4} ({r['Wins']:4}W/{r['Losses']:3}L) "
        f"WR={r['WinRatePct']:6.2f}% | Net=${r['NetPL']:8.2f} | PF={r['ProfitFactor']:4.2f} "
        f"| Exp=${r['ExpectancyPerGroup']:6.2f} | DD=${r['MaxDD']:7.2f} | Bal=${r['FinalBalance']:7.2f} "
        f"| Diff={r['ReconcileDiff']}"
    )

b5 = bt / "p4_7_scalp_b5_oos_paper" / "opportunities.csv"
if b5.exists():
    with b5.open("r", encoding="utf-8", errors="ignore") as fh:
        c = Counter(r["RejectionReason"] for r in csv.DictReader(fh) if r.get("ResultClass") == "REJECTED")
    print("\n--- p4_7_scalp_b5_oos_paper Top Rejections ---")
    for k, v in c.most_common(5):
        print(f"  {v:5} | {k}")

# Source separation & paper-engine safety audit
p_paper = Path(r"d:\algobot\Phase4\Include\Execution\PaperExecutionEngine.mqh").read_text(encoding="utf-8")
bad_tokens = ["OrderSend", "CTrade", "PositionOpen", "PositionClose"]
found_in_paper = [tok for tok in bad_tokens if tok in p_paper]
print("\nPaperExecutionEngine forbidden live tokens:", found_in_paper)

ema_src = Path(r"d:\algobot\Phase4\Experts\XAUUSD_EMA50_Phase4EA.mq5").read_text(encoding="utf-8")
sclp_src = Path(r"d:\algobot\Phase4\Experts\XAUUSD_QuickScalpingEA.mq5").read_text(encoding="utf-8")
vwap_src = Path(r"d:\algobot\Phase4\Experts\XAUUSD_VWAP9EMA_EA.mq5").read_text(encoding="utf-8")
print("EMA50 imports QuickScalp/VWAP:", ("QuickScalping" in ema_src or "VWAP9EMA" in ema_src))
print("QuickScalp imports EMA50/VWAP:", ("EMA50" in sclp_src or "VWAP9EMA" in sclp_src))
print("VWAP imports EMA50/QuickScalp:", ("EMA50" in vwap_src or "QuickScalping" in vwap_src))
