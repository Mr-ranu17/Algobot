# QuickScalping Session-Filter Validation Report (OOS Real Ticks)

## 1. Test Scope & Timezone Mapping
- **EA**: [XAUUSD_QuickScalpingEA.mq5](file:///d:/algobot/Phase4/Experts/XAUUSD_QuickScalpingEA.mq5) (compiled cleanly: `0 errors, 0 warnings`)
- **Runner**: [run_p4_scalp_sessions.py](file:///d:/algobot/Phase4/Research/run_p4_scalp_sessions.py)
- **Window**: Out-of-Sample `2026.09.01 – 2026.12.18` | **Tick Model**: `Model=4` (Every tick based on real ticks)
- **Broker Feed**: `MetaQuotes-Demo` XAUUSD (`01:00–22:59` server day; verified `UTC+2` winter `EET` offset from Market Watch timestamps)
- **Simulated Costs**: `$7.00/lot` round-trip commission (`0.01` lot = `$0.07`/trade), real historical spread (`AvgSpr = 20.9–21.9` pts in session vs `~25+` pts overnight)
- **IST -> MT5 Server Time Mapping**:
  - **London Open (`~13:30–17:30 IST` = `08:00–12:00 UTC`)**: `10:00–14:00` EET (`UTC+2`) | DST check (`UTC+3`): `11:00–15:00`
  - **London / NY Overlap (`~18:30–22:30 IST` = `13:00–17:00 UTC`)**: `15:00–19:00` EET (`UTC+2`) | DST check (`UTC+3`): `16:00–20:00`

> Note: Because **none** of the 14 session-filtered OOS configurations achieved positive net profit (`Net > $0`, `PF >= 1.00`), automatic In-Sample (`2025.12.18–2026.08.31`) promotion was skipped per protocol.

---

## 2. Verified Session-Filtered Results (OOS `2026.09.01–2026.12.18`)

| Run ID | Mode & Session Window | TF | Opps / Trades | Win Rate | Avg Spr | Gross P/L ($0 Comm) | Comm | Net P/L | PF | Max Float DD |
|---|---|---|---:|---:|---:|---:|---:|---:|---:|---:|
| `p4_sess2_ind_m1_s150_c1` | Individual 1:3 (`$1.50/$4.50`, Both EET+2) | M1 | 2485 / 2485 | 21.77% | 21.3 pt | -$481.50 | $173.95 | **-$655.45** | 0.79 | $682.12 |
| `p4_sess2_ind_m1_s250_c1` | Individual 1:3 (`$2.50/$7.50`, Both EET+2) | M1 | 1703 / 1703 | 22.55% | 21.3 pt | -$417.50 | $119.21 | **-$536.76** | 0.84 | $575.97 |
| `p4_sess2_ind_m5_s150_c1` | Individual 1:3 (`$1.50/$4.50`, Both EET+2) | M5 | 786 / 786 | 21.63% | 20.9 pt | -$159.00 | $55.02 | **-$214.02** | 0.78 | $219.30 |
| `p4_sess2_ind_m5_s250_c3` | Individual 1:3 (`$2.50/$7.50`, `c=3`, Both EET+2) | M5 | 850 / 850 | 22.35% | 20.9 pt | -$225.00 | $59.50 | **-$284.50** | 0.83 | $296.08 |
| `p4_sess2_lon_ind_m1_s150` | Individual 1:3 (`$1.50/$4.50`, London Only `10-14`) | M1 | 1114 / 1114 | 21.18% | 21.8 pt | -$255.00 | $77.98 | **-$332.98** | 0.76 | $355.80 |
| `p4_sess2_ovl_ind_m1_s150` | Individual 1:3 (`$1.50/$4.50`, Overlap Only `15-19`) | M1 | 1371 / 1371 | 22.25% | 20.9 pt | -$226.50 | $95.97 | **-$322.47** | 0.81 | $338.26 |
| `p4_sess2_lon_ind_m5_s250` | Individual 1:3 (`$2.50/$7.50`, `c=3`, London Only `10-14`) | M5 | 434 / 434 | 21.89% | 20.9 pt | -$135.00 | $30.38 | **-$165.38** | 0.81 | $169.18 |
| `p4_sess2_ovl_ind_m5_s250` | Individual 1:3 (`$2.50/$7.50`, `c=3`, Overlap Only `15-19`) | M5 | 416 / 416 | 22.84% | 20.9 pt | -$90.00 | $29.12 | **-$119.12** | 0.86 | $142.91 |
| `p4_sess2_dst3_ind_m5_s250` | Individual 1:3 (`$2.50/$7.50`, `c=3`, DST `11-15` & `16-20`) | M5 | 829 / 829 | 23.28% | 21.2 pt | -$142.50 | $58.03 | **-$200.58** | 0.88 | $242.78 |
| `p4_sess2_bsk_m5_1to1` | Simultaneous Basket 1:1 (`$9.50/$9.50`, M15+M5) | M5 | 670 / 2010 | 44.18% | 21.1 pt | -$397.23 | $140.70 | **-$537.93** | 0.84 | $578.64 |
| `p4_sess2_bsk_m5_rr15` | Simultaneous Basket 1:1.5 (`$13.50/-$9.50`, M15+M5) | M5 | 642 / 1926 | 35.98% | 21.1 pt | -$437.64 | $134.82 | **-$572.46** | 0.85 | $622.59 |
| `p4_sess2_bsk_m5_h1_1to1` | Simultaneous Basket 1:1 (`$9.50/$9.50`, H1+M5) | M5 | 585 / 1755 | 45.47% | 21.1 pt | -$206.31 | $122.85 | **-$329.16** | 0.89 | $482.40 |
| `p4_sess2_lifo_m5_300` | Staggered LIFO (3 legs, 300s / 300pt, M15+M5) | M5 | 646 / 1190 | 44.89% | 21.9 pt | -$247.41 | $83.30 | **-$330.71** | 0.81 | $348.46 |
| `p4_sess2_lifo_m1_t45` | Staggered LIFO (5 legs, 30s / 45pt, M5+M1) | M1 | 3580 / 8481 | 64.11% | 21.8 pt | -$2010.55 | $593.67 | **-$2604.22** | 0.41 | $2624.30 |

---

## 3. Root-Cause Findings
1. **Even at $0.00 commission, all 14 session runs lose money (`Gross P/L = -$90.00 to -$2010.55`)**.
2. **Win-rate shortfall vs breakeven**:
   - At `1:3` R:R, theoretical `$0`-cost breakeven WR is `25.00%` (real-cost breakeven is `~25.7–26.2%`). In London + NY Overlap, QuickScalping only achieves `21.18%–23.28%` WR.
   - At `1:1` Basket (H1 bias + M5), real-cost breakeven WR is `~48.4%`; QuickScalping achieves `45.47%`.
   - With tight LIFO (`T=45` pts), `64.11%` WR creates an inverted payoff (`+$0.80` avg win vs `-$3.45` avg loss -> `PF 0.41`).
3. **Overlap vs London Open**: NY Overlap (`15:00–19:00` EET / `18:30–22:30` IST) consistently outperforms London Open (`10:00–14:00` EET / `13:30–17:30` IST) in PF (`0.81–0.86` vs `0.76–0.81`), and `UTC+3` DST shifted windows reach `23.28%` WR (`PF 0.88`), yet **all remain net negative** with the current EMA 9/21 pullback entry signal.
4. **Conclusion**: Restricting QuickScalping to London Open + London/NY Overlap **halves trade count and slightly reduces losses**, but **does not create a positive edge**. The `M1/M5 EMA 9/21 pullback + fixed tight SL` entry trigger itself lacks predictive accuracy on XAUUSD real ticks (`PaperTrading` remains the safe default).
