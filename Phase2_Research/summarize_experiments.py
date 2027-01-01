import csv
import re
from pathlib import Path

EXP_ROOT = Path(r"d:\algobot\Phase2_Research\experiments")

order = [
    "exp0_baseline_is",
    "exp1_range_5_35",
    "exp2a_atr_min4_2",
    "exp2b_body_0_50",
    "exp3_ema_slope10",
    "exp4_m15_ema50",
    "exp5_h1_ema50",
    "exp6a_buf_3pct",
    "exp6b_buf_10pct",
    "exp7a_pb_retrace25",
    "is_exp7c_pb40",
    "exp7b_pb_breakout",
    "exp8_scaled_be",
    "is_combo_atr_body_pb25",
    "oos_exp0_baseline",
    "oos_exp2a_atr4_2",
    "oos_exp2b_body0_50",
    "oos_exp7a_pb25",
    "oos_combo_atr_body_pb25",
    "m0_1m_baseline",
    "m0_1m_pb25",
    "m0_1m_combo_atr_body_pb25",
]

print(f"{'Experiment':26s} | {'Acc':>4s} | {'W/L':>9s} | {'WR%':>6s} | {'PF':>5s} | {'NetPL$':>9s} | {'Exp$':>6s} | {'MaxDD$':>8s} | {'Net/DD':>6s} | {'MaxStrk':>7s}")
print("-" * 108)

for name in order:
    d = EXP_ROOT / name
    csv_p = d / "opportunities.csv"
    log_p = d / "tester.log"
    if not csv_p.exists() or not log_p.exists():
        continue

    with csv_p.open("r", encoding="utf-8-sig", newline="") as f:
        rows = list(csv.DictReader(f))
    acc = [r for r in rows if r["ResultClass"] in ("WIN", "LOSS", "BREAKEVEN")]
    wins = [r for r in acc if r["ResultClass"] == "WIN"]
    losses = [r for r in acc if r["ResultClass"] == "LOSS"]
    gw = sum(float(r["ActualGroupNetPL"]) for r in wins)
    gl = abs(sum(float(r["ActualGroupNetPL"]) for r in losses))
    pf = gw / gl if gl > 0 else 0.0
    net = sum(float(r["ActualGroupNetPL"]) for r in acc)
    wr = len(wins) / len(acc) * 100.0 if acc else 0.0
    exp_g = net / len(acc) if acc else 0.0

    cur = mx = 0
    for r in sorted(acc, key=lambda x: int(x["OpportunityID"])):
        if r["ResultClass"] == "LOSS":
            cur += 1
            mx = max(mx, cur)
        elif r["ResultClass"] == "WIN":
            cur = 0

    raw_bytes = log_p.read_bytes()
    log_txt = raw_bytes.decode("utf-16-le", errors="ignore") if b"\x00" in raw_bytes[-200:] else raw_bytes.decode("utf-8", errors="ignore")
    matches_dd = re.findall(r"Max Drawdown \(Money\):\s+([0-9.]+)", log_txt)
    matches_net = re.findall(r"Total Net P/L \(Trades\):\s+(-?[0-9.]+)", log_txt)
    dd = float(matches_dd[-1]) if matches_dd else 0.0
    net_trades = float(matches_net[-1]) if matches_net else net
    ret_dd = net_trades / dd if dd > 0 else 0.0

    print(f"{name:26s} | {len(acc):4d} | {len(wins):3d}/{len(losses):4d} | {wr:5.2f}% | {pf:5.3f} | {net_trades:9.2f} | {net_trades/len(acc) if acc else 0:6.2f} | {dd:8.2f} | {ret_dd:6.2f} | {mx:7d}")
