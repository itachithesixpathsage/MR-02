# ORB-BT-001: Trade Ledger Extraction and Execution Audit

**Source of truth:** `StrategyTester.htm` — MT4 Strategy Tester report, EA `HFM_ORB_EA`, server `HFMarketsSV-Demo Server 2 (Build 1492)`.
**Scope:** All 333 completed trades (666 HTML table rows: one opening + one closing record per trade), extracted programmatically directly from the HTML. No manually transcribed or inferred data is used.

**Test configuration (from report parameter string):** EURUSDb, M15, 2025-08-05 to 2026-11-27, open prices only, deposit $10,000, spread 2, fixed lot 0.10, MaxTradesPerDay 1, TP_R_Multiple 0.5, EMA 200, BrokerUTCOffsetHours 0, BrokerUsesDST false, commission disabled, swap disabled.

## Deliverables index

| # | Deliverable | File |
|---|-------------|------|
| 1 | Complete 333-trade CSV ledger | `orb_bt001_trade_ledger.csv` |
| 2 | Trade-level R-multiple calculations | `orb_bt001_rmultiples.csv` |
| 3 | TP calculation discrepancy report | `orb_bt001_tp_discrepancies.csv` |
| 4 | Daily trade-limit audit | `orb_bt001_daily_audit.csv` |
| 5 | Long-versus-short performance analysis | Section 5 below (+ `orb_bt001_directional.csv`) |
| 6 | Reconciliation against MT4 report totals | Section 6 below |
| 7 | Prioritised implementation defects | Section 7 below |

---

## Method & conventions (observed facts, labelled)

- Prices, timestamps, P/L and balance figures are copied verbatim from the HTML report (5-decimal quotes; 1 point = 0.00001).
- EURUSD 0.10 lot nominal point value = $0.10 per point (1 lot = 100,000 EUR). Used **only** to express initial risk distance in dollars for R-multiples. Realised P/L and balance are report values and were never recomputed.
- Realised R = reported realised P/L ÷ nominal risk amount. Because the HTML records only net realised P/L per trade (which embeds the tester's spread/cost handling — see defect D3), realised R is derived from reported money, not re-priced from ticks.
- Ideal TP = Entry ± (0.5 × |Entry − SL|). Quotes round to 0.00001, so a half-point ideal cannot always be represented. TP deviation ≤ 0.5 point is classed as quote normalization; > 0.5 point is classed as a genuine configuration deviation.
- Broker timestamps carry **no timezone label** in the HTML. The parameter string claims `BrokerUTCOffsetHours=0 / BrokerUsesDST=false` (broker time = UTC), but the HTML alone cannot establish this. All NY conversions are therefore assumption-dependent and labelled as such.
- Trades are grouped by **entry date** for the daily-limit audit (natural reading of "maximum one trade per day": one new entry per day).

---

## Task 1 — Trade ledger (extraction)

**File:** `orb_bt001_trade_ledger.csv` — 333 rows, columns:

`Order, Entry timestamp (broker time as recorded), Direction, Volume, Entry price, Initial stop loss, Initial take profit, Exit timestamp (broker time as recorded), Exit type (SL/TP), Exit price, Realised P/L (USD), Balance after closing (USD)`

- Rows parsed: 666 (333 opening + 333 closing). Pairing by **order number** (not row position): the report interleaves overlapping trades — e.g. order 131 (opened 2026-02-11 15:45) remained open while order 132 was opened and closed on 2026-02-12, and order 131 was closed on 2026-02-13. Positional pairing would misattribute data; order-number pairing is the only correct method.
- All 333 orders have exactly one open and one close; orders run 1–333 with no gaps.
- First trade: order 1, buy 2025-08-06 14:30 @ 1.16122, SL 1.16060, TP 1.16146, closed TP 2025-08-06 14:45 @ 1.16146, P/L +1.80, balance 10001.80.
- Last trade: order 333, sell 2026-11-27 15:15 @ 1.09515, SL 1.09662, TP 1.09445, closed TP 2026-11-27 15:30 @ 1.09445, P/L +6.40, balance 9798.21.
- All prices use exactly 5 decimals. All lots = 0.10.
- Balance chain verified: every closing balance = prior balance + realised P/L; final balance 9798.21 = 10,000 − 201.79.

Sample of ledger:

| Order | Entry | Dir | Lot | Entry px | SL | TP | Exit | Exit | Exit px | P/L | Balance |
|---:|---|---|---:|---:|---:|---:|---|---|---:|---:|---:|
| 1 | 2025.08.06 14:30 | buy | 0.10 | 1.16122 | 1.16060 | 1.16146 | 2025.08.06 14:45 | TP | 1.16146 | +1.80 | 10001.80 |
| 2 | 2025.08.07 14:00 | buy | 0.10 | 1.16706 | 1.16656 | 1.16727 | 2025.08.07 14:15 | SL | 1.16656 | −5.60 | 9996.20 |
| 12 | 2025.08.22 17:15 | buy | 0.10 | 1.16827 | 1.16052 | 1.17213 | 2025.08.22 18:15 | TP | 1.17213 | +38.00 | 10031.90 |

---

## Task 2 — Realised risk/reward

**File:** `orb_bt001_rmultiples.csv` — per-trade: risk distance (pts), reward distance (pts), reward/risk ratio, risk amount (USD), realised P/L, realised R, ideal 0.5R TP, TP deviation (pts), TP flag.

### Aggregate R-multiple statistics (observed, from extracted ledger)

| Statistic | Value |
|---|---|
| Realised R — mean (all 333) | −0.1900 |
| Realised R — median | 0.3148 |
| Realised R — maximum | +0.6393 (order 60) |
| Realised R — minimum | −1.7500 (order 182) |
| Winners (P/L > 0): 205 — mean realised R | +0.3791 |
| Losers (P/L < 0): 128 — mean realised R | −1.1014 |
| Gross profit / gross loss / net | $712.70 / −$914.49 / −$201.79 |
| Avg winner $3.48 / avg loser −$7.14 (matches report summary table) | |

Note: mean winning R (+0.38) is below the configured 0.5 TP multiple even though most exits are TP hits — see Task 5, defects D2/D3. Losses can exceed −1R (min −1.75) because the smallest stops (8 pts, order 182) are smaller than the per-trade cost embedded in reported P/L.

### TP vs 0.5 × initial risk distance — discrepancy report

**File:** `orb_bt001_tp_discrepancies.csv`

| Assessment | Count |
|---|---|
| TP exactly at 0.5R (deviation 0) | 3 — orders 58, 211, 314 |
| TP within quote normalization (≤ 0.5 pt) | 0 |
| **Genuine deviation from 0.5R (> 0.5 pt)** | **330** |

- Deviation range: −15.0 to +9.0 points; mean absolute deviation 2.79 pts (≈ $0.28 per trade at 0.10 lot); signed mean −1.25 pts, median −1.0 pt → systematic bias toward **tighter-than-configured TPs** (reward below 0.5R).
- Zero-reward TPs: 4 trades where TP distance = 0 pts (TP == entry): orders 210, 254, 260, 273. All four closed at TP with a **negative** P/L (−0.60, −0.10, −0.10, −0.10). A take-profit that equals the entry price and still loses money confirms TP placement is not honoring `TP_R_Multiple=0.5` relative to the initial SL.
- These are **configuration-level deviations**, not slippage: the initial SL and TP are visible in the opening record and were audited independently of the exit price. In every case the exit price equals the ordered TP/SL level exactly (0 mismatches across 333 trades), so the exit price is not the source of the discrepancy.

---

## Task 3 — Daily trade-limit audit (MaxTradesPerDay = 1)

**File:** `orb_bt001_daily_audit.csv` — one row per broker-local entry date with order lists and mapped NY date(s).

### Results (observed)

| Measure | Value |
|---|---|
| Distinct broker-local entry dates (dates as recorded in HTML) | 332 |
| Trades | 333 → exactly one broker-local date has 2 entries |
| Broker-local dates with multiple entries | 1: **2025-12-24** — order 98 @ 03:30 (buy, TP +1.50) and order 99 @ 18:15 (sell, TP +1.20) |
| Calendar span | 2025-08-05 to 2026-11-27 = 480 calendar days |
| Non-trading days | 148 (weekends + 12 weekday gaps: 2025-08-05 (period start), 08-13, 11-20, 12-23, 12-25, 2026-01-01, 01-20, 06-08, 06-12, 06-19, 08-17, 08-20 — consistent with weekends and market holidays; holidays not confirmable from HTML) |

### Timezone conversion — limitation (must be stated)

The HTML report embeds **no timezone label** for its timestamps. The parameter string asserts `BrokerUTCOffsetHours=0 / BrokerUsesDST=false`, i.e. broker time = UTC, but this is an EA configuration claim, not an independently observable fact in the report. Converting to New York calendar dates therefore requires an assumption that cannot be verified from the HTML alone.

Two audits give different answers:

| Assumption | Distinct entry dates | Dates with multiple entries | Multiple on 2025-12-24? |
|---|---|---|---|
| Broker-local date as recorded (no conversion) | 332 | 1 (2025-12-24) | YES — violation |
| Broker time = UTC → NY (America/New_York, US DST rules) | 333 | 0 | No — order 98 maps to NY 2025-12-23 22:30 EST, order 99 to NY 2025-12-24 13:15 EST |

Under the documented offset=0 assumption the one-trade-per-day limit appears respected; under broker-local dates it is violated on 2025-12-24. **Conclusion:** the audit cannot authoritatively determine whether `MaxTradesPerDay=1` was respected until the broker timezone offset is established from the EA/runtime environment, not the HTML. This is a genuine limitation, not a resolved finding.

---

## Task 4 — Directional performance (BUY vs SELL)

**File:** `orb_bt001_directional.csv` (summary table below). Descriptive statistics only — no causal claims are made from them.

| Metric | BUY (n=145) | SELL (n=188) |
|---|---|---|
| Wins | 82 | 123 |
| Losses | 63 | 65 |
| Win rate | 56.55% | 65.43% |
| Gross profit | $303.30 | $409.40 |
| Gross loss | −$472.59 | −$441.90 |
| Profit factor | 0.64 | 0.93 |
| Average winner | $3.70 | $3.33 |
| Average loser | −$7.50 | −$6.80 |
| Expectancy per trade | −$1.17 | −$0.17 |
| Avg realised R | −0.2590* | −0.1368* |

\*Realised-R column included in `orb_bt001_directional.csv`; computed per the Task 2 convention.

### Interpretation

- Report summary table is reproduced exactly by the extraction: Short positions 188 (won 65.43%), Long positions 145 (won 56.55%) ✓.
- SELL shows a higher win rate (+8.87 pp), higher profit factor (0.93 vs 0.64) and less negative expectancy (−0.17 vs −1.17) than BUY. Both directions are net-losing.
- Statistical significance of the win-rate gap: two-proportion z = −1.65 (p ≈ 0.10, two-tailed) → **not statistically significant at the 5% level**. The difference is therefore descriptive only; sample sizes (145/188) are modest and the gap could be sampling variation. No causal claim (e.g., "SELL works better because of the EMA filter") is supported by this data alone.

---

## Task 5 — Execution integrity

| Check | Result |
|---|---|
| All trades at 0.10 lots | **PASS** — 333/333 |
| Exit type matches price reached (exit px == ordered TP for t/p; == ordered SL for s/l) | **PASS** — 333/333, zero mismatches |
| Prices consistently normalized (5 decimals) | **PASS** — all entry/SL/TP/exit prices at 5 decimals |
| SL/entry/TP ordering (SL < entry < TP for buys; TP < entry < SL for sells) | **FAIL on 1 trade** — order 210: buy @ 1.16446, SL 1.16437, TP **1.16446 == entry** (zero reward distance; closed at TP with −0.60) |
| SL corresponds to breakout-candle low/high | **NOT VERIFIABLE** — HTML contains no breakout-candle OHLC; flagged unavailable, not invented |
| EMA-200 relationship at entry | **NOT VERIFIABLE** — HTML contains no EMA values; flagged unavailable, not invented |
| Opening-range levels at entry | **NOT VERIFIABLE** — HTML contains no OR high/low; flagged unavailable, not invented |
| Suspiciously large stop distances | Order 12: **775 pts (77.5 pips, $77.50 nominal risk)** — largest stop, won +38.00. Next largest: orders 159 (416 pts), 157 (410 pts), 131 (335 pts). Typical stops cluster 8–100 pts |
| Suspiciously small stop distances | Orders 182 (8 pts), 210 (9 pts), 322 (11 pts), 115/271 (16 pts) — at 0.10 lot these risk $0.80–$1.60, below the per-trade cost embedded in reported P/L; realised R can exceed −1 even when the SL is hit cleanly (order 182: −1.40 on 8 pts risk = −1.75 R) |
| TP is actually 0.5R | **FAIL systematically** — 330/333 trades deviate from 0.5 × risk (see Task 2); only orders 58, 211, 314 are exact |
| Maximum favourable / adverse monetary outcomes (intra-trade MAE/MFE) | **NOT AVAILABLE** — HTML records only exit prices, not intra-trade extremes. Largest realised profit +$38.00 (order 12); largest realised loss −$30.20 (order 250), per report summary |

---

## Task 6 — Reconciliation against MT4 report totals

Extracted-ledger vs report totals:

| Metric | Report total | Extracted from HTML | Match |
|---|---|---|---|
| Total trades | 333 | 333 | ✓ |
| Winning trades | 205 | 205 | ✓ |
| Losing trades | 128 | 128 | ✓ |
| Gross profit | $712.70 | $712.70 | ✓ |
| Gross loss | −$914.49 | −$914.49 | ✓ |
| Net profit | −$201.79 | −$201.79 | ✓ |
| Profit factor | 0.78 | 0.7793 | ✓ |
| Expected payoff (report) | −0.61 | −201.79 / 333 = −0.606 | ✓ |
| Largest profit trade | 38.00 | order 12, +38.00 | ✓ |
| Largest loss trade | −30.20 | order 250, −30.20 | ✓ |
| Avg profit / avg loss | 3.48 / −7.14 | 712.70/205 = 3.48; −914.49/128 = −7.14 | ✓ |
| Final balance | 10,000 − 201.79 = 9,798.21 | last closing balance 9798.21 | ✓ |
| Balance chain (balanceᵢ = balanceᵢ₋₁ + P/Lᵢ) | — | consistent for all 333 closes | ✓ |

**Discrepancies:** none. The extracted ledger reproduces every published report total exactly. The shortfall vs the initial deposit (−$201.79, −2.02%) is fully accounted for by the trade-level realised P/L in the report; no missing or hidden trades exist in the HTML.

---

## Task 7 — Prioritised implementation defects (source-code investigation required)

The EA itself was **not** modified or optimised per the constraints. These defects are inferred from trade-ledge
r evidence and require source-code review of `HFM_ORB_EA.mq4`:

| Priority | Defect | Evidence | Source-code area to investigate |
|---|---|---|---|
| 1 | **TP_R_Multiple not honored** | 330/333 trades have TP distance ≠ 0.5 × initial risk distance; deviations −15 to +9 pts, mean abs 2.79 pts, bias toward tighter TPs; only 3 exact (orders 58, 211, 314) | TP level calculation: how `TP_R_Multiple` is applied to risk distance; rounding/normalisation of TP |
| 2 | **Zero-reward TP exits losing money** | Orders 210, 254, 260, 273: TP == entry price, closed at TP with −0.60 / −0.10 / −0.10 / −0.10 | Guard conditions preventing TP placement at/inside entry; spread deducted on TP-level entries |
| 3 | **Unexplained per-trade cost (~$0.60)** | Reported P/L ≈ price move − $0.60 on sampled trades (e.g. order 1: +24 pts = +$2.40, reported +$1.80); 333 × $0.60 ≈ $199.80 of the −$201.79 net | Spread/slippage application on open and/or close; `MaxSlippage=30`, `UsePipSpreadFilter`, commission/swap flags |
| 4 | **MaxTradesPerDay not enforceable / possibly violated** | Two entries on broker-local date 2025-12-24 (orders 98 @03:30, 99 @18:15); whether this violates the limit depends on the unverifiable broker timezone offset | Day counter reset logic, broker-time vs NY-time session date used for the daily trade counter |
| 5 | **Broker timezone not independently established** | HTML has no timezone label; `BrokerUTCOffsetHours=0 / BrokerUsesDST=false` is a configuration claim only; NY-date audit differs under broker-local vs offset=0 assumption | Where broker time is sourced and how UTC offset/DST is applied to entry timestamps |
| 6 | **Extreme stop distances** | Order 12 risk 775 pts ($77.50) vs typical <100 pts; orders 182/210 risk 8–9 pts ($0.80–$0.90), below per-trade cost | SL placement logic (breakout low/high vs fixed points vs ATR/range), minimum stop enforcement |
| 7 | **Modelling fidelity** | Report run under "Open prices only" — entry/exit prices are bar opens; not representative of live tick execution | Not a code defect per se; flag for live-trading expectations |

### Items confirmed unavailable from the HTML (not inferred)
- Breakout-candle OHLC → cannot audit whether initial SL matches breakout candle low/high.
- EMA-200 values → cannot audit EMA filter behavior at entry.
- Opening-range high/low → cannot audit OR level usage.
- Intra-trade MAE/MFE → only realised P/L available.
- Broker timezone → NY-date conversion is assumption-dependent (see Task 3).

---

## Statement of constraints

- The EA (`HFM_ORB_EA.mq4`) was not changed.
- No strategy parameters were optimised.
- Original trade data was not modified; all ledger values are verbatim from `StrategyTester.htm`.
- No OHLC, EMA, or opening-range values were inferred where the HTML does not contain them.
- Observed facts (extracted values), calculated values (R-multiples, aggregates, z-statistic), and hypotheses (defect list, root causes) are kept separate throughout this report.
