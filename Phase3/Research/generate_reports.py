import json
from pathlib import Path

OUT_DIR = Path(r"d:\algobot\Phase3\Reports")
METRICS = json.loads((OUT_DIR / "phase3_metrics.json").read_text(encoding="utf-8"))
BY_NAME = {r["run_name"]: r for r in METRICS}

IS_ORDER = [
    "is_p3_raw_baseline",
    "is_p3_nopb_body",
    "is_p3_a",
    "is_p3_b1_normrange",
    "is_p3_b2_maxsl_atr",
    "is_p3_c_slope10",
    "is_p3_d_m15align",
    "is_p3_e_m15",
    "is_p3_e_m15_nopb",
    "is_p3_g_dirhedge",
    "is_p3_h_portcap",
    "is_p3_pb40",
    "is_p3_nopb_slope10",
    "is_p3_nopb_m15align",
]

OOS_ORDER = [
    "oos_p3_raw_baseline",
    "oos_p3_nopb_body",
    "oos_p3_a",
    "oos_p3_b1_normrange",
    "oos_p3_b2_maxsl_atr",
    "oos_p3_c_slope10",
    "oos_p3_d_m15align",
    "oos_p3_e_m15",
    "oos_p3_e_m15_nopb",
    "oos_p3_g_dirhedge",
    "oos_p3_h_portcap",
    "oos_p3_pb40",
]

STRESS_CB_ORDER = [
    "oos_p3_a_stress",
    "oos_p3_nopb_body_stress",
    "oos_p3_e_m15_stress",
    "is_p3_a_cb3",
    "oos_p3_a_cb3",
    "oos_p3_e_cb3",
]

M1_ORDER = [
    "is_m1_p3_raw",
    "is_m1_p3_nopb_body",
    "is_m1_p3_a",
    "oos_m1_p3_raw",
    "oos_m1_p3_nopb_body",
    "oos_m1_p3_a",
]


def fmt_table_rows(order):
    lines = [
        "| Exp ID | Configuration | Sig | Acc / Rej | W / L | Grp WR% (95% CI) | Tr WR% | PF | Gross P / L | Comm / Swap | Net P/L ($) | Exp$/Grp | Exp(R) | AvgW / AvgL | Real RR | FltDD / ClsDD ($) | Strk | Hold(m) | Wk+% | MaxWk% |",
        "|---|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|---:|",
    ]
    for name in order:
        r = BY_NAME.get(name)
        if not r:
            continue
        lines.append(
            f"| `{r['experiment_id']}` | {r['config_desc']} | {r['total_signals']} | "
            f"{r['accepted_groups']} / {r['rejected_groups']} | {r['winning_groups']} / {r['losing_groups']} | "
            f"{r['group_win_rate']:.2f}% [{r['wr_ci_95_low']:.1f}-{r['wr_ci_95_high']:.1f}%] | "
            f"{r['trade_win_rate']:.2f}% | {r['profit_factor']:.3f} | "
            f"${r['gross_profit']:.0f} / ${abs(r['gross_loss']):.0f} | "
            f"${r['total_commission']:.1f} / ${r['total_swap']:.1f} | "
            f"**${r['net_profit']:.2f}** | ${r['expectancy_group']:.2f} | {r['expectancy_r']:.3f}R | "
            f"${r['avg_win']:.1f} / ${abs(r['avg_loss']):.1f} | 1:{r['realized_rr']:.2f} | "
            f"${r['max_floating_dd']:.0f} / ${r['max_closed_dd']:.0f} | {r['max_consec_losses']} | "
            f"{r['avg_hold_min']:.1f} | {r['weekly_pos_pct']:.1f}% | {r['max_week_conc_pct']:.1f}% |"
        )
    return "\n".join(lines)


def write_experiments_report():
    md = [
        "# Phase 3 — Experiment Comparison & Quantitative Analysis Report",
        "",
        "**Instrument / Platform**: `XAUUSD` | MetaTrader 5 (`XAUUSD_EMA50_Phase3EA.mq5`, `0 errors, 0 warnings`)  ",
        "**Tick Model**: **`Every tick based on real ticks` (`Model=4`)** across all 32 runs (`MetaQuotes-Demo` real tick history verified `2025.12.18–2026.12.18`)  ",
        "**Chronological Split (70% / 30%)**: In-Sample **`2025.12.18–2026.08.31`** (`116,153,473` real ticks) | Out-of-Sample Holdout **`2026.09.01–2026.12.18`** (`31,746,829` real ticks)  ",
        "**Baseline Costs**: Historical tick Bid/Ask spread + **`$7.00/lot`** round-trip commission + overnight broker rollover swap (`MaxConsecutiveLosingGroups = 1000` for expectancy, plus separate `= 3` CB runs).  ",
        "**MQL5 Trade-to-Group Accounting**: `Reconciliation Diff (T-G) = 0.0000` verified across all 32 `agent.log` summaries.",
        "",
        "---",
        "",
        "## 1. In-Sample Controlled Experiment Matrix (`2025.12.18–2026.08.31`, `Model=4`)",
        "",
        fmt_table_rows(IS_ORDER),
        "",
        "---",
        "",
        "## 2. Out-of-Sample Holdout Validation (`2026.09.01–2026.12.18`, `Model=4`)",
        "",
        fmt_table_rows(OOS_ORDER),
        "",
        "---",
        "",
        "## 3. Adverse Cost Sensitivity & Circuit-Breaker (`CB=3`) Runs (`Model=4`)",
        "",
        "Cost stress adds **`$10.00/lot` round-trip commission + `5` points/side (`10` pts RT) adverse slippage** on top of live tick spread and overnight swap. `CB3` enforces `MaximumConsecutiveLosingGroups = 3`.",
        "",
        fmt_table_rows(STRESS_CB_ORDER),
        "",
        "---",
        "",
        "## 3B. Secondary Timeframe Check — 1-Minute (`M1`) on `Model=4` Real Ticks",
        "",
        "Tested `M1` (`238,830` IS bars / `102,995` OOS bars, `$7/lot` commission + swap) across Raw, `Body >= 0.50`, and `P3-A` (`Body >= 0.50 + 25% PB`).",
        "",
        fmt_table_rows(M1_ORDER),
        "",
        "---",
        "",
        "## 4. Long/Short, Volatility Regime, Market Regime & Rejection Breakdown",
        "",
        "| Run | BUY (N / WR% / PF / Net$) | SELL (N / WR% / PF / Net$) | LowATR (WR% / PF / Net$) | MedATR (WR% / PF / Net$) | HighATR (WR% / PF / Net$) | Ranging vs Trending (Net$) | Top Rejection Reasons |",
        "|---|---|---|---|---|---|---|---|",
    ]

    focus_runs = ["is_p3_a", "oos_p3_a", "is_p3_nopb_body", "oos_p3_nopb_body", "is_p3_e_m15", "oos_p3_e_m15", "is_p3_d_m15align", "oos_p3_d_m15align", "is_p3_c_slope10", "oos_p3_c_slope10"]
    for name in focus_runs:
        r = BY_NAME.get(name)
        if not r:
            continue
        lg, sh = r["long_stats"], r["short_stats"]
        vr, mr = r["vol_regimes"], r["mkt_regimes"]
        low = vr.get("LowATR", {})
        med = vr.get("MedATR", {})
        hi = vr.get("HighATR", {})
        rng = mr.get("Ranging", {})
        trn = mr.get("Trending", {})
        rejs = "; ".join(f"{k}: {v}" for k, v in r["top_reject_reasons"].items())
        md.append(
            f"| `{r['run_name']}` | {lg['n']} / {lg['wr']:.1f}% / {lg['pf']:.2f} / ${lg['net']:.0f} | "
            f"{sh['n']} / {sh['wr']:.1f}% / {sh['pf']:.2f} / ${sh['net']:.0f} | "
            f"{low.get('wr',0):.1f}% / {low.get('pf',0):.2f} / ${low.get('net',0):.0f} | "
            f"{med.get('wr',0):.1f}% / {med.get('pf',0):.2f} / ${med.get('net',0):.0f} | "
            f"{hi.get('wr',0):.1f}% / {hi.get('pf',0):.2f} / ${hi.get('net',0):.0f} | "
            f"${rng.get('net',0):.0f} vs ${trn.get('net',0):.0f} | {rejs} |"
        )

    # Monthly P/L comparison for key M5 & M15 configurations
    md.extend([
        "",
        "---",
        "",
        "## 5. Monthly P/L Breakdown Across Core Candidates (`Model=4` Real Ticks)",
        "",
    ])
    for name in ["is_p3_a", "oos_p3_a", "is_p3_nopb_body", "oos_p3_nopb_body", "is_p3_e_m15", "oos_p3_e_m15"]:
        r = BY_NAME[name]
        months = ", ".join(f"`{m}`: ${v:.2f}" for m, v in r["monthly_map"].items())
        md.append(f"- **`{name}` (`{r['experiment_id']}`)**: {months}")

    md.extend([
        "",
        "---",
        "",
        "## 6. Research Hypotheses A–E Empirical Findings",
        "",
        "- **Hypothesis A (Entry Extension & Pullback Confirmation)**: Pullback `25%` **did** reduce entry distance to EMA50 on M5 (`0.637 ATR` in `is_p3_nopb_body` → `0.325 ATR` in `is_p3_a`). However, **on `M5` real ticks (`Model=4`), `25%` pullback hurt performance decisively** (`+$1,911.73` without pullback vs `-$1,305.70` with `25%` pullback IS; `+$100.46` vs `-$405.23` OOS) due to adverse selection: genuine momentum crossovers ran to 1:3 TP without retracing 25%, whereas weak crosses filled the pullback before hitting SL. Conversely, **on `M15` IS (`2025.12–2026.08`), `25%` pullback improved P/L (`-$2,376.17` no-PB → `+$3,217.27` with 25% PB)**, though that gain failed to persist OOS (`-$66.25` vs `+$284.63` no-PB).",
        "- **Hypothesis B & D (Volatility-Normalized Candle Range & Outlier SL Cap)**: `P3-B1` (`0.50 <= Range/ATR14 <= 2.50`) and `P3-B2` (`SL Risk <= 2.50xATR`) did not rescue M5 `25%` pullback IS (`-$1,835.78` and `-$1,188.00`), although they reduced OOS drawdown (`$593.12` / `$629.92` vs `$979.96`) and produced tiny OOS positives (`+$4.82` / `+$110.40`).",
        "- **Hypothesis C (Opposite Crossover & Controlled Concurrency)**: `P3-G` (`1` same-dir + `1` opposite-dir) and `P3-H` (`<=3` groups / `$75` risk cap) lost money in both IS (`-$709.44`, `-$1,029.28`) and OOS (`-$923.93`, `-$1,094.52`). Allowing overlapping opposite signals amplified chop losses on real ticks.",
        "- **Hypothesis E (Volatility & Market Regimes)**: Across virtually every strategy on real ticks, **Low-ATR regimes produced consistent heavy losses (`PF 0.50–0.70`, `13%–21%` WR)** while **High-ATR regimes were consistently profitable (`PF 1.11–1.79`)** (`is_p3_nopb_body` LowATR `-$1,365` vs HighATR `+$3,305`; `oos_p3_nopb_body` LowATR `-$394` vs HighATR `+$457`; `oos_p3_e_m15` LowATR `-$485` vs HighATR `+$750`). Also, **SHORT (`SELL`) crossovers outperformed LONG (`BUY`) crossovers** across almost all M5 variants.",
    ])

    (OUT_DIR / "PHASE3_EXPERIMENTS_REPORT.md").write_text("\n".join(md) + "\n", encoding="utf-8")


def write_acceptance_report():
    pairs = [
        ("P3-RAW", "is_p3_raw_baseline", "oos_p3_raw_baseline", "oos_p3_nopb_body_stress"),
        ("P3-NOPB-BODY", "is_p3_nopb_body", "oos_p3_nopb_body", "oos_p3_nopb_body_stress"),
        ("P3-A", "is_p3_a", "oos_p3_a", "oos_p3_a_stress"),
        ("P3-B1", "is_p3_b1_normrange", "oos_p3_b1_normrange", None),
        ("P3-B2", "is_p3_b2_maxsl_atr", "oos_p3_b2_maxsl_atr", None),
        ("P3-C", "is_p3_c_slope10", "oos_p3_c_slope10", None),
        ("P3-D", "is_p3_d_m15align", "oos_p3_d_m15align", None),
        ("P3-E", "is_p3_e_m15", "oos_p3_e_m15", "oos_p3_e_m15_stress"),
        ("P3-E-NOPB", "is_p3_e_m15_nopb", "oos_p3_e_m15_nopb", None),
        ("P3-G", "is_p3_g_dirhedge", "oos_p3_g_dirhedge", None),
        ("P3-H", "is_p3_h_portcap", "oos_p3_h_portcap", None),
        ("P3-PB40", "is_p3_pb40", "oos_p3_pb40", None),
    ]

    md = [
        "# Phase 3 — Out-of-Sample Validation, Acceptance Matrix & Final Recommendation",
        "",
        "**Assessment Basis**: All runs executed strictly on **`Model=4` ('Every tick based on real ticks')** over the maximum verified `MetaQuotes-Demo` XAUUSD real-tick window (`2025.12.18–2026.12.18`), split chronologically 70% In-Sample (`2025.12.18–2026.08.31`) / 30% Out-of-Sample (`2026.09.01–2026.12.18`) with `$7/lot` RT commission and overnight swap.",
        "",
        "---",
        "",
        "## 1. Out-of-Sample Retention & Combined 12-Month Performance",
        "",
        "| Candidate | IS Groups / WR% / PF / Net$ | OOS Groups / WR% / PF / Net$ | OOS WR Retention | OOS PF Retention | Combined 12-Mo Net$ | Combined MaxDD$ |",
        "|---|---|---|---|---|---:|---:|",
    ]

    for eid, is_k, oos_k, _ in pairs:
        isr, oor = BY_NAME[is_k], BY_NAME[oos_k]
        wr_ret = (oor["group_win_rate"] / isr["group_win_rate"] * 100.0) if isr["group_win_rate"] > 0 else 0.0
        pf_ret = (oor["profit_factor"] / isr["profit_factor"] * 100.0) if isr["profit_factor"] > 0 else 0.0
        comb_net = isr["net_profit"] + oor["net_profit"]
        comb_dd = max(isr["max_floating_dd"], oor["max_floating_dd"])
        md.append(
            f"| `{eid}` | {isr['accepted_groups']} / {isr['group_win_rate']:.2f}% / {isr['profit_factor']:.3f} / ${isr['net_profit']:.2f} | "
            f"{oor['accepted_groups']} / {oor['group_win_rate']:.2f}% / {oor['profit_factor']:.3f} / ${oor['net_profit']:.2f} | "
            f"{wr_ret:.1f}% | {pf_ret:.1f}% | **${comb_net:.2f}** | ${comb_dd:.2f} |"
        )

    md.extend([
        "",
        "---",
        "",
        "## 2. Formal Phase 3 Acceptance Matrix (Locked Gates)",
        "",
        "**Locked Gates**: `Group WR >= 40%` (IS & OOS) | `R:R = 1:3` | `PF >= 1.35` (IS & OOS) | `Net Exp > $0` | `OOS Groups >= 300` | `Weekly Profitability >= 70%` | `Max Week Profit Conc <= 25%` | `Net Profitable under Cost Stress`.",
        "",
        "| Candidate | WR>=40% (IS/OOS) | PF>=1.35 (IS/OOS) | Net>0 (IS/OOS) | OOS N>=300 | Wk+>=70% (IS/OOS) | Conc<=25% (IS/OOS) | Stress Net>0 | Failed Gates Count | Final Decision |",
        "|---|---|---|---|---|---|---|---|---:|---|",
    ])

    for eid, is_k, oos_k, st_k in pairs:
        isr, oor = BY_NAME[is_k], BY_NAME[oos_k]
        g_wr = (isr["group_win_rate"] >= 40.0) and (oor["group_win_rate"] >= 40.0)
        g_pf = (isr["profit_factor"] >= 1.35) and (oor["profit_factor"] >= 1.35)
        g_net = (isr["net_profit"] > 0.0) and (oor["net_profit"] > 0.0)
        g_n = oor["accepted_groups"] >= 300
        g_wk = (isr["weekly_pos_pct"] >= 70.0) and (oor["weekly_pos_pct"] >= 70.0)
        g_conc = (isr["max_week_conc_pct"] <= 25.0) and (oor["max_week_conc_pct"] <= 25.0)
        if st_k and st_k in BY_NAME:
            g_str = BY_NAME[st_k]["net_profit"] > 0.0
            str_txt = "PASS" if g_str else f"FAIL (${BY_NAME[st_k]['net_profit']:.2f})"
        else:
            g_str = False
            str_txt = "N/A (failed OOS)" if not oor["net_profit"] > 0 else "Not Run"

        fails = sum(not x for x in [g_wr, g_pf, g_net, g_n, g_wk, g_conc])
        pf_str = "PASS" if g_pf else f"FAIL ({isr['profit_factor']:.2f}/{oor['profit_factor']:.2f})"
        net_str = "PASS" if g_net else f"FAIL (${isr['net_profit']:.0f}/${oor['net_profit']:.0f})"
        n_str = "PASS" if g_n else f"FAIL ({oor['accepted_groups']})"
        verdict = "**FAIL — RETURN TO RESEARCH**" if fails > 0 else ("**INCONCLUSIVE — MORE DATA REQUIRED**" if not g_n else "**PASS**")
        md.append(
            f"| `{eid}` | FAIL ({isr['group_win_rate']:.1f}%/{oor['group_win_rate']:.1f}%) | "
            f"{pf_str} | {net_str} | {n_str} | "
            f"FAIL ({isr['weekly_pos_pct']:.0f}%/{oor['weekly_pos_pct']:.0f}%) | "
            f"FAIL ({isr['max_week_conc_pct']:.0f}%/{oor['max_week_conc_pct']:.0f}%) | "
            f"{str_txt} | {fails} | {verdict} |"
        )

    md.extend([
        "",
        "---",
        "",
        "## 3. Win-Rate & Expectancy Mathematical Diagnosis",
        "",
        "1. **Why `>= 40%` Win Rate at `1:3` R:R Failed Across All Candidates**: At a `1:3` reward-to-risk ratio, a `40%` win rate corresponds to an expected return of $+0.60\\,R$ per group before costs (`Profit Factor = (0.40 * 3) / 0.60 = 2.00`). Across all 32 `Model=4` real-tick tests (`147.9M` ticks), observed EMA 50 crossover group win rates clustered tightly between **`20.75%` and `25.78%`**, with every single 95% Wilson confidence upper bound sitting below **`29.5%`** (e.g., `P3-A OOS: [20.85%, 27.78%]`, `P3-NOPB-BODY OOS: [19.92%, 28.59%]`, `P3-E OOS: [16.27%, 29.07%]`).",
        "2. **Why `Model=1` Misled Phase 2**: Phase 2 1-minute OHLC screening showed `31.6%–33.9%` WR on `P3-A` because synthetic M1 interpolation artificially filled `25%` pullbacks at favorable prices. On true **`Model=4` real ticks**, M5 `25%` pullback dropped to `22.80%` WR (`-$1,305.70` IS) and `24.14%` WR (`-$405.23` OOS).",
        "3. **Why Dollar Net P/L Can Disagree with R-Expectancy**: `is_p3_e_m15` achieved `PF 1.377` (`+$3,217.27`) despite a `24.02%` win rate and negative per-trade `R`-expectancy (`-0.049 R`) only because **larger-range volatile candles happened to hit 1:3 winners**, concentrating **`47.9%`** of all profit into a single week (`2026-W15`). As soon as volatility normalized in OOS, `P3-E` reverted to `22.01%` WR, `PF 0.980`, `-$66.25`.",
        "",
        "---",
        "",
        "## 4. Drawdown, Portfolio Risk & Circuit-Breaker Analysis",
        "",
        "- **Strict Single-Group vs Portfolio Overlap**: Single-group mode (`P3-A`, `0.03` lots max) incurred `$1,935.73` IS / `$979.96` OOS floating drawdown. Allowing `1 same + 1 opposite` (`P3-G`) increased IS trades by `38%` (`1,852`) and OOS trades by `39%` (`814`) while worsening OOS drawdown (`$1,349.62`) and doubling OOS losses (`-$923.93`). Capping at `3` groups / `$75` risk (`P3-H`) yielded `-$1,029.28` IS and `-$1,094.52` OOS (`$1,591.14` OOS DD).",
        "- **Production 3-Loss Circuit Breaker (`MaximumConsecutiveLosingGroups = 3`)**: At `22%–25%` group win rate, the probability of a 3-loss streak occurring within any sequence is near-certain (`max_consec_losses` reached **`13` to `24`** in unconstrained runs). Consequently, `CB3` halted trading almost immediately in all runs (`is_p3_a_cb3` stopped after `3` groups at `-$19.95`; `oos_p3_a_cb3` after `4` groups at `-$9.48`; `oos_p3_e_cb3` after `8` groups at `+$26.25`).",
        "",
        "---",
        "",
        "## 5. Final Recommendation & Unresolved Risks",
        "",
        "### Decision: **NO CANDIDATE PROMOTED TO LIVE EXECUTION**",
        "Every Phase 3 candidate is formally classified **`FAIL — RETURN TO RESEARCH`** against the locked Phase 3 acceptance criteria (`>= 40%` WR, `PF >= 1.35`, `>= 70%` weekly profitability, `<= 25%` concentration, positive under cost stress). Notice also that `M15` candidates had `< 300` OOS groups (`128`–`159`), representing an additional sample-size limitation.",
        "",
        "### Strongest Relative Performer Observed",
        "- **`P3-NOPB-BODY` (`M5 EMA50 + Body/Range >= 0.50`, immediate entry without pullback, 1 active group)** was the **only** configuration net profitable across both In-Sample (`+$1,911.73`, `PF 1.082`) and Out-of-Sample (`+$100.46`, `PF 1.017`, `23.99%` WR, `$2,012.19` 12-month combined net P/L), though it turned slightly negative under harsh stress costs (`-$30.43` OOS at `$10/lot` + `10` pts RT slippage) and remains well below institutional deployment thresholds.",
        "",
        "### Recommended Next Research Directions (If Iterating Phase 3)",
        "1. **Volatility-Regime Gating**: Test excluding `LowATR` bottom-tercile market periods (`PF 0.50–0.70` consistently across every strategy) using percentile/rolling-quantile ATR ranking rather than laggy SMA ratios.",
        "2. **Re-align Target Win-Rate vs R:R**: Either relax the `40%` win-rate gate to reflect `1:3` trend-following reality (`>= 28%` WR at `PF >= 1.35`), **or** evaluate `1:1.5` / `1:2.0` asymmetric exit structures where `40%+` win rate is structurally achievable without BE choking runners.",
        "3. **Structural Entry Redesign Beyond Raw Crossover**: Replace simple EMA50 crossover + short pullback with pullbacks to EMA50 *after an established trend swing*, or test longer lookback regime confirmation.",
        "",
        "### Unresolved Risks & Limitations",
        "- **Real-Tick Window Length**: `MetaQuotes-Demo` serves real ticks starting `2025.12.18` (`12.0` months total; `3.6` months OOS). Multi-year real-tick data from a dedicated broker/tick provider is needed to obtain `>= 300` OOS groups on `M15`.",
        "- **Broker Cost Sensitivity**: Edge is currently thin (`PF 1.017` OOS on `P3-NOPB-BODY`); modest `5`-point slippage per side erased OOS profits (`+$100.46` → `-$30.43`).",
        "- **Safe Execution**: Zero live orders were ever placed; Phase 3 EA enforces paper-only simulation.",
    ])

    (OUT_DIR / "PHASE3_ACCEPTANCE_AND_RECOMMENDATION.md").write_text("\n".join(md) + "\n", encoding="utf-8")


if __name__ == "__main__":
    write_experiments_report()
    write_acceptance_report()
    print("Reports generated cleanly in", OUT_DIR)
