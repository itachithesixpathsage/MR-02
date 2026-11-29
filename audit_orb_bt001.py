#!/usr/bin/env python3
"""
ORB-BT-001: Trade Ledger Extraction and Execution Audit
Source: StrategyTester.htm (MT4 Strategy Tester report, HFM_ORB_EA)

This script extracts all 333 completed trades directly from the HTML report,
then performs Tasks 1-6. All observed values are taken verbatim from the HTML;
nothing is inferred or transcribed by hand.

Conventions (stated explicitly, applied uniformly):
- Prices are taken verbatim from the report (5-decimal quotes, 1 point = 0.00001).
- EURUSD 0.10 lot nominal point value = $0.10 per point (1 lot = 100,000 EUR;
  1 point move = USD 1.00 per lot). Used only to express risk distance in
  dollars for R-multiples. Realised P/L and Balance are report values, never
  recomputed.
- Reward/risk ratio and R-multiples use price distances (points), which for a
  fixed lot size are proportional to money distances.
- Ideal TP = Entry +/- 0.5 * |Entry - SL|. Quotes are rounded to the nearest
  representable price (0.00001), so an ideal half-point cannot always be
  represented exactly. Discrepancies <= 0.5 point are classed as quote
  normalization; > 0.5 point are classed as genuine configuration deviation.
- Broker timestamps: the HTML record carries no timezone label. The parameter
  string claims BrokerUTCOffsetHours=0 / BrokerUsesDST=false (broker time = UTC),
  but the HTML alone cannot establish this. NY-date conversion is therefore
  reported both as (a) broker-local date as recorded (no assumption) and
  (b) NY date under the documented offset=0 assumption, explicitly labeled.
"""

import csv
import re
import statistics
from collections import defaultdict
from datetime import datetime, timedelta, timezone
from zoneinfo import ZoneInfo

HTML = "/home/z3phyr/Desktop/StrategyTester.htm"
OUT_DIR = "/home/z3phyr/Builds/Metis_Strats/MR-02"

NY = ZoneInfo("America/New_York")
UTC = timezone.utc

# ---------------------------------------------------------------------------
# 1. Parse HTML trade table
# ---------------------------------------------------------------------------
with open(HTML, "r", encoding="utf-8") as f:
    html = f.read()

# Row pattern: <tr ...><td>N</td><td class=msdate>YYYY.MM.DD HH:MM</td><td>type</td><td>order</td><td class=mspt>size</td><td ...>price</td><td ...>SL</td><td ...>TP</td><td ...>profit?</td><td ...>balance?</td></tr>
row_re = re.compile(
    r"<tr[^>]*>\s*<td>(\d+)</td>\s*<td[^>]*>(\d{4}\.\d{2}\.\d{2} \d{2}:\d{2})</td>\s*<td>(buy|sell|t/p|s/l)</td>\s*<td>(\d+)</td>\s*<td[^>]*>([\d.]+)</td>\s*"
    r"<td[^>]*>([\d.]+)</td>\s*<td[^>]*>([\d.]+)</td>\s*<td[^>]*>([\d.]+)</td>\s*"
    r"(?:<td[^>]*>([-+]?[\d.]+)?</td>\s*<td[^>]*>([-+]?[\d.]+)?</td>)?",
    re.IGNORECASE,
)

rows = []
for m in row_re.finditer(html):
    rows.append(
        {
            "seq": int(m.group(1)),
            "time": m.group(2),
            "type": m.group(3).lower(),
            "order": int(m.group(4)),
            "size": float(m.group(5)),
            "price": float(m.group(6)),
            "sl": float(m.group(7)),
            "tp": float(m.group(8)),
            "profit": float(m.group(9)) if m.group(9) is not None else None,
            "balance": float(m.group(10)) if m.group(10) is not None else None,
        }
    )

print(f"Total rows parsed: {len(rows)}")

# Sanity: alternating open/close pairs sharing an order number
opens = [r for r in rows if r["type"] in ("buy", "sell")]
closes = [r for r in rows if r["type"] in ("t/p", "s/l")]
print(f"Open rows: {len(opens)}, Close rows: len={len(closes)}")

by_order = defaultdict(lambda: {"open": None, "close": None})
for r in rows:
    if r["type"] in ("buy", "sell"):
        by_order[r["order"]]["open"] = r
    else:
        by_order[r["order"]]["close"] = r

trades = []
for order in sorted(by_order):
    o = by_order[order]["open"]
    c = by_order[order]["close"]
    assert o is not None and c is not None, order
    assert o["type"] in ("buy", "sell") and c["type"] in ("t/p", "s/l")
    trades.append(
        {
            "order": order,
            "entry_ts": o["time"],
            "direction": o["type"],
            "volume": o["size"],
            "entry_price": o["price"],
            "sl": o["sl"],
            "tp": o["tp"],
            "exit_ts": c["time"],
            "exit_type": c["type"],  # t/p or s/l
            "exit_price": c["price"],
            "pl": c["profit"],
            "balance": c["balance"],
        }
    )

print(f"Paired trades: {len(trades)}")
assert len(trades) == 333, len(trades)
assert [t["order"] for t in trades] == list(range(1, 334))

# ---------------------------------------------------------------------------
# Task 1: trade ledger CSV
# ---------------------------------------------------------------------------
ledger_path = f"{OUT_DIR}/orb_bt001_trade_ledger.csv"
with open(ledger_path, "w", newline="") as f:
    w = csv.writer(f)
    w.writerow(
        [
            "Order",
            "Entry timestamp (broker time as recorded)",
            "Direction",
            "Volume",
            "Entry price",
            "Initial stop loss",
            "Initial take profit",
            "Exit timestamp (broker time as recorded)",
            "Exit type (SL/TP)",
            "Exit price",
            "Realised P/L (USD)",
            "Balance after closing (USD)",
        ]
    )
    for t in trades:
        w.writerow(
            [
                t["order"],
                t["entry_ts"],
                t["direction"],
                f"{t['volume']:.2f}",
                f"{t['entry_price']:.5f}",
                f"{t['sl']:.5f}",
                f"{t['tp']:.5f}",
                t["exit_ts"],
                "TP" if t["exit_type"] == "t/p" else "SL",
                f"{t['exit_price']:.5f}",
                f"{t['pl']:.2f}",
                f"{t['balance']:.2f}",
            ]
        )
print(f"Wrote {ledger_path}")

# ---------------------------------------------------------------------------
# Task 2: R-multiple calculations
# ---------------------------------------------------------------------------
POINT_VALUE_USD = 0.10  # EURUSD, 0.10 lot: 1 point (0.00001) = $0.10 nominal


def to_points(price_diff):
    """Convert a 5-decimal price difference to whole points (1 point = 0.00001)."""
    return round(price_diff * 100000)


def r_calc(t):
    entry, sl, tp = t["entry_price"], t["sl"], t["tp"]
    if t["direction"] == "buy":
        risk_pts = to_points(entry - sl)
        reward_pts = to_points(tp - entry)
    else:
        risk_pts = to_points(sl - entry)
        reward_pts = to_points(entry - tp)
    # points * $0.10 directly (0.10 lot EURUSD: 1 point = $0.10 nominal)
    risk_usd = risk_pts * POINT_VALUE_USD
    realized_r = t["pl"] / risk_usd if risk_usd != 0 else None
    rr_ratio = reward_pts / risk_pts if risk_pts != 0 else None
    ideal_tp = entry + (0.5 * risk_pts / 100000 if t["direction"] == "buy" else -0.5 * risk_pts / 100000)
    tp_diff_pts = to_points(tp - ideal_tp)  # signed, in points
    tp_diff_abs = abs(tp_diff_pts)
    # Quote normalization limit: 0.5 point (half of 0.00001 tick)
    if tp_diff_abs <= 0.5 + 1e-9:
        tp_flag = "OK (within quote normalization)"
    else:
        tp_flag = "CONFIG DEVIATION from 0.5R"
    return {
        "risk_pts": risk_pts,
        "reward_pts": reward_pts,
        "rr_ratio": rr_ratio,
        "risk_usd": risk_usd,
        "realized_r": realized_r,
        "ideal_tp": ideal_tp,
        "tp_diff_pts": tp_diff_pts,
        "tp_diff_abs": tp_diff_abs,
        "tp_flag": tp_flag,
    }


rc = [r_calc(t) for t in trades]

rmultiples_path = f"{OUT_DIR}/orb_bt001_rmultiples.csv"
with open(rmultiples_path, "w", newline="") as f:
    w = csv.writer(f)
    w.writerow(
        [
            "Order",
            "Direction",
            "Entry price",
            "Initial SL",
            "Initial TP",
            "Risk distance (points)",
            "Reward distance (points)",
            "Reward/risk ratio",
            "Risk amount (USD, nominal 0.10 lot = $0.10/pt)",
            "Realised P/L (USD)",
            "Realised R",
            "Ideal TP at exactly 0.5R",
            "TP deviation (points, actual - ideal)",
            "TP flag",
            "Exit type",
        ]
    )
    for t, r in zip(trades, rc):
        w.writerow(
            [
                t["order"],
                t["direction"],
                f"{t['entry_price']:.5f}",
                f"{t['sl']:.5f}",
                f"{t['tp']:.5f}",
                f"{r['risk_pts']:.1f}",
                f"{r['reward_pts']:.1f}",
                f"{r['rr_ratio']:.6f}" if r["rr_ratio"] is not None else "",
                f"{r['risk_usd']:.2f}",
                f"{t['pl']:.2f}",
                f"{r['realized_r']:.6f}" if r["realized_r"] is not None else "",
                f"{r['ideal_tp']:.5f}",
                f"{r['tp_diff_pts']:+.4f}",
                r["tp_flag"],
                "TP" if t["exit_type"] == "t/p" else "SL",
            ]
        )
print(f"Wrote {rmultiples_path}")

# TP discrepancy report
tp_dev = [r for r in rc if r["tp_diff_abs"] > 0.5 + 1e-9]
tp_rounding = [r for r in rc if 0 < r["tp_diff_abs"] <= 0.5 + 1e-9]
tp_exact = [r for r in rc if r["tp_diff_abs"] <= 1e-9]
print(
    f"TP exact 0.5R: {len(tp_exact)}, within quote normalization: {len(tp_rounding)}, "
    f"config deviation (>0.5pt): {len(tp_dev)}"
)

tp_disc_path = f"{OUT_DIR}/orb_bt001_tp_discrepancies.csv"
with open(tp_disc_path, "w", newline="") as f:
    w = csv.writer(f)
    w.writerow(
        [
            "Order",
            "Direction",
            "Entry",
            "SL",
            "TP",
            "Risk (pts)",
            "Reward (pts)",
            "0.5 * risk (pts)",
            "Reward - 0.5*risk (pts)",
            "Ideal TP (0.5R)",
            "Assessment",
        ]
    )
    for t, r in zip(trades, rc):
        if r["tp_flag"].startswith("CONFIG"):
            half = 0.5 * r["risk_pts"]
            w.writerow(
                [
                    t["order"],
                    t["direction"],
                    f"{t['entry_price']:.5f}",
                    f"{t['sl']:.5f}",
                    f"{t['tp']:.5f}",
                    f"{r['risk_pts']:.1f}",
                    f"{r['reward_pts']:.1f}",
                    f"{half:.4f}",
                    f"{r['tp_diff_pts']:+.4f}",
                    f"{r['ideal_tp']:.5f}",
                    r["tp_flag"],
                ]
            )
print(f"Wrote {tp_disc_path} ({len(tp_dev)} deviations)")

# Aggregate R stats
realized_rs = [r["realized_r"] for r in rc]
winners = [t for t in trades if t["pl"] > 0]
losers = [t for t in trades if t["pl"] < 0]
breakevens = [t for t in trades if t["pl"] == 0]
win_rs = [r["realized_r"] for t, r in zip(trades, rc) if t["pl"] > 0]
loss_rs = [r["realized_r"] for t, r in zip(trades, rc) if t["pl"] < 0]
be_rs = [r["realized_r"] for t, r in zip(trades, rc) if t["pl"] == 0]

print(f"\nWinners: {len(winners)}, Losers: {len(losers)}, Breakeven(P/L=0): {len(breakevens)}")
print(f"Gross profit: {sum(t['pl'] for t in winners):.2f}")
print(f"Gross loss: {sum(t['pl'] for t in losers):.2f}")
print(f"Net: {sum(t['pl'] for t in trades):.2f}")
print(f"Avg realized R (all): {statistics.mean(realized_rs):.4f}")
print(f"Median realized R (all): {statistics.median(realized_rs):.4f}")
print(f"Avg winning R: {statistics.mean(win_rs):.4f}, count {len(win_rs)}")
print(f"Avg losing R: {statistics.mean(loss_rs):.4f}, count {len(loss_rs)}")
print(f"Max R: {max(realized_rs):.4f}, Min R: {min(realized_rs):.4f}")
be_pl = [t["pl"] for t in breakevens]
print(f"Breakeven P/L values: {be_pl[:20]} ... orders: {[t['order'] for t in breakevens]}")

# ---------------------------------------------------------------------------
# Task 3: Daily trade-limit audit
# ---------------------------------------------------------------------------
def parse_ts(ts):
    return datetime.strptime(ts, "%Y.%m.%d %H:%M")

def to_ny(dt_broker, offset_hours=0):
    """Assume broker time = UTC + offset_hours. Convert to NY."""
    dt_utc = dt_broker.replace(tzinfo=UTC) - timedelta(hours=offset_hours)
    return dt_utc.astimezone(NY)

# (a) broker-local date as recorded (no assumption)


by_broker_date = defaultdict(list)
for t in trades:
    by_broker_date[parse_ts(t["entry_ts"]).date()].append(t)

# (b) NY date under documented offset=0 assumption
by_ny_date = defaultdict(list)
for t in trades:
    dt_b = parse_ts(t["entry_ts"])
    dt_ny = to_ny(dt_b, offset_hours=0)
    by_ny_date[dt_ny.date()].append(t)

multi_broker = {d: ts for d, ts in by_broker_date.items() if len(ts) > 1}
multi_ny = {d: ts for d, ts in by_ny_date.items() if len(ts) > 1}

print(f"\nDistinct broker-local entry dates: {len(by_broker_date)}")
print(f"Distinct NY entry dates (offset=0 assumed): {len(by_ny_date)}")
print(f"Broker-local dates with multiple trades: {len(multi_broker)}")
print(f"NY dates (offset=0) with multiple trades: {len(multi_ny)}")
for d in sorted(multi_broker):
    print("  broker multi:", d, [t["order"] for t in multi_broker[d]])
for d in sorted(multi_ny):
    print("  NY multi:", d, [t["order"] for t in multi_ny[d]])

daily_path = f"{OUT_DIR}/orb_bt001_daily_audit.csv"
with open(daily_path, "w", newline="") as f:
    w = csv.writer(f)
    w.writerow(
        [
            "Entry date (broker time as recorded)",
            "Trades that day",
            "Order numbers",
            "NY date(s) touched : order lists (broker=UTC assumed, America/New_York)",
            "Multiple trades on broker date?",
            "Multiple trades on any single NY date?",
        ]
    )
    for d in sorted(by_broker_date):
        b = by_broker_date[d]
        ny_groups = defaultdict(list)
        for t in b:
            dt_ny = to_ny(parse_ts(t["entry_ts"]), offset_hours=0)
            ny_groups[dt_ny.date()].append(t["order"])
        ny_desc = "; ".join(
            f"{nd.isoformat()}: [{','.join(str(o) for o in orders)}]"
            for nd, orders in sorted(ny_groups.items())
        )
        w.writerow(
            [
                d.isoformat(),
                len(b),
                ",".join(str(t["order"]) for t in b),
                ny_desc,
                "YES" if len(b) > 1 else "",
                "YES" if any(len(v) > 1 for v in ny_groups.values()) else "",
            ]
        )
print(f"Wrote {daily_path}")

# Calendar gaps: consecutive entry dates more than one day apart
date_list = sorted(by_broker_date)
gaps = []
for a, b in zip(date_list, date_list[1:]):
    delta = (b - a).days
    if delta > 1:
        gaps.append((a, b, delta, a.weekday(), b.weekday()))
print(f"\nCalendar gaps between entry dates (>1 day): {len(gaps)}")
for a, b, delta, wa, wb in gaps:
    kind = "weekend" if {wa, wb} & {4, 5, 6} else "NON-WEEKEND (holiday/gap?)"
    print(f"  {a.isoformat()} -> {b.isoformat()} ({delta} days) {kind}")

# ---------------------------------------------------------------------------
# Task 4: Directional performance
# ---------------------------------------------------------------------------
def directional_with_rc(sub, rc_sub):
    wins = [t for t in sub if t["pl"] > 0]
    losses = [t for t in sub if t["pl"] < 0]
    gp = sum(t["pl"] for t in wins)
    gl = sum(t["pl"] for t in losses)
    win_rs = [r["realized_r"] for t, r in zip(sub, rc_sub) if t["pl"] > 0]
    loss_rs = [r["realized_r"] for t, r in zip(sub, rc_sub) if t["pl"] < 0]
    all_rs = [r["realized_r"] for r in rc_sub]
    return dict(
        n=len(sub),
        wins=len(wins),
        losses=len(losses),
        bes=len([t for t in sub if t["pl"] == 0]),
        gross_profit=gp,
        gross_loss=gl,
        profit_factor=(gp / abs(gl) if gl != 0 else None),
        avg_winner=(gp / len(wins) if wins else 0),
        avg_loser=(gl / len(losses) if losses else 0),
        win_rate=(len(wins) / len(sub) if sub else 0),
        expectancy=((gp + gl) / len(sub) if sub else 0),
        avg_r=(statistics.mean(all_rs) if all_rs else None),
        avg_win_r=(statistics.mean(win_rs) if win_rs else None),
        avg_loss_r=(statistics.mean(loss_rs) if loss_rs else None),
    )


buy_trades = [t for t in trades if t["direction"] == "buy"]
sell_trades = [t for t in trades if t["direction"] == "sell"]
buy_rc = [r for t, r in zip(trades, rc) if t["direction"] == "buy"]
sell_rc = [r for t, r in zip(trades, rc) if t["direction"] == "sell"]

perf_buy = directional_with_rc(buy_trades, buy_rc)
perf_sell = directional_with_rc(sell_trades, sell_rc)

print("\n=== BUY ===")
for k, v in perf_buy.items():
    print(f"  {k}: {v}")
print("=== SELL ===")
for k, v in perf_sell.items():
    print(f"  {k}: {v}")

# Simple two-proportion z-test for win-rate difference (descriptive only)
import math

p1, n1 = perf_buy["win_rate"], perf_buy["n"]
p2, n2 = perf_sell["win_rate"], perf_sell["n"]
pooled = (p1 * n1 + p2 * n2) / (n1 + n2)
se = math.sqrt(pooled * (1 - pooled) * (1 / n1 + 1 / n2))
z = (p1 - p2) / se if se else 0
print(f"\nWin-rate difference BUY-SELL: {p1 - p2:+.4f}, z={z:.2f} (descriptive only, no causal claim)")

# ---------------------------------------------------------------------------
# Task 5: Execution integrity
# ---------------------------------------------------------------------------
lots = {t["volume"] for t in trades}
print(f"\nDistinct lot sizes: {lots}")

risk_pts_list = [r["risk_pts"] for r in rc]
print(f"Stop distance stats: min={min(risk_pts_list):.1f} pts, max={max(risk_pts_list):.1f} pts")
large_stops = [(t["order"], r["risk_pts"]) for t, r in zip(trades, rc) if r["risk_pts"] > 500]
small_stops = [(t["order"], r["risk_pts"]) for t, r in zip(trades, rc) if r["risk_pts"] < 5]
print(f"Stops > 500 pts (>50 pips): {large_stops}")
print(f"Stops < 5 pts (<0.5 pip): {small_stops}")

# Exit type vs price reached consistency:
# For a TP exit, exit price should equal TP; for SL exit, exit price should equal SL.
mismatch_exit = []
for t in trades:
    if t["exit_type"] == "t/p" and t["exit_price"] != t["tp"]:
        mismatch_exit.append((t["order"], t["exit_type"], t["tp"], t["exit_price"]))
    if t["exit_type"] == "s/l" and t["exit_price"] != t["sl"]:
        mismatch_exit.append((t["order"], t["exit_type"], t["sl"], t["exit_price"]))
print(f"Exit price != ordered SL/TP level: {len(mismatch_exit)} cases -> {mismatch_exit[:10]}")

# Negative-profit TP exits and positive-profit SL exits (spread/slippage territory)
neg_tp = [(t["order"], t["pl"]) for t in trades if t["exit_type"] == "t/p" and t["pl"] < 0]
pos_sl = [(t["order"], t["pl"]) for t in trades if t["exit_type"] == "s/l" and t["pl"] > 0]
print(f"TP exits with negative P/L: {neg_tp}")
print(f"SL exits with positive P/L: {pos_sl}")

# ---------------------------------------------------------------------------
# Task 6: Reconciliation
# ---------------------------------------------------------------------------
total_pl = sum(t["pl"] for t in trades)
gross_profit = sum(t["pl"] for t in winners)
gross_loss = sum(t["pl"] for t in losers)
n_win = len(winners)
n_loss = len(losers)
pf = gross_profit / abs(gross_loss) if gross_loss else None

print("\n=== RECONCILIATION ===")
print(f"Trades extracted: {len(trades)} (report: 333)")
print(f"Winners: {n_win} (report: 205)")
print(f"Losers: {n_loss} (report: 128)")
print(f"Gross profit: {gross_profit:.2f} (report: 712.70)")
print(f"Gross loss: {gross_loss:.2f} (report: -914.49)")
print(f"Net: {total_pl:.2f} (report: -201.79)")
print(f"Profit factor: {pf:.4f} (report: 0.78)")
print(f"First balance: 10000.00, Final balance: {trades[-1]['balance']:.2f}")
print(f"Implied net from balances: {trades[-1]['balance'] - 10000:.2f}")

# Sanity: consecutive balance updates
bal_ok = True
for i in range(1, len(trades)):
    if abs(trades[i]["balance"] - trades[i - 1]["balance"] - trades[i]["pl"]) > 1e-9:
        bal_ok = False
        print("  BREAK at order", trades[i]["order"])
print(f"Balance chain consistent (balance_i = balance_{i-1} + pl_i): {bal_ok}")
print(f"First trade balance start consistency: 10000 + {trades[0]['pl']:.2f} = {10000 + trades[0]['pl']:.2f} vs {trades[0]['balance']:.2f}")

# Persist summary metrics for the report
summary = dict(
    n_trades=len(trades),
    n_wins=n_win,
    n_losses=n_loss,
    n_breakeven=len(breakevens),
    gross_profit=round(gross_profit, 2),
    gross_loss=round(gross_loss, 2),
    net=round(total_pl, 2),
    profit_factor=round(pf, 4),
    avg_realized_r=round(statistics.mean(realized_rs), 6),
    median_realized_r=round(statistics.median(realized_rs), 6),
    max_r=round(max(realized_rs), 4),
    min_r=round(min(realized_rs), 4),
    avg_win_r=round(statistics.mean(win_rs), 6),
    avg_loss_r=round(statistics.mean(loss_rs), 6),
    tp_exact=len(tp_exact),
    tp_rounding=len(tp_rounding),
    tp_deviation=len(tp_dev),
    broker_dates=len(by_broker_date),
    ny_dates_assumed=len(by_ny_date),
    broker_multi_dates=len(multi_broker),
    ny_multi_dates_assumed=len(multi_ny),
    perf_buy={k: (round(v, 6) if isinstance(v, float) else v) for k, v in perf_buy.items()},
    perf_sell={k: (round(v, 6) if isinstance(v, float) else v) for k, v in perf_sell.items()},
    z_stat=round(z, 4),
    win_rate_diff=round(p1 - p2, 6),
)

import json

with open(f"{OUT_DIR}/orb_bt001_summary.json", "w") as f:
    json.dump(summary, f, indent=2, default=str)
print("\nWrote orb_bt001_summary.json")
