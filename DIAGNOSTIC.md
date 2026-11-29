# Diagnostic Mode Instructions

## Overview

Diagnostic mode allows you to test individual strategy components without executing live orders. This is essential for validating the EA's logic before deploying it on a live or demo account.

**Applies to both EAs:**
- `MNQ_ORB_EA` (MNQ Futures)
- `HFM_ORB_EA` (HFM Forex)

---

## Enabling Diagnostic Mode

In the EA inputs, set:
- `DiagnosticMode = true` — Enables detailed diagnostic logging
- `DisableExecution = true` — Prevents actual order submission (recommended for testing)
- `VerboseLogging = true` — Maximum detail in logs

---

## Diagnostic Tests (Common to Both EAs)

### 1. Time Conversion Test

**Purpose**: Verify New York time to broker server time conversion and EST/EDT transitions.

**What to check in the Experts log**:
- Log messages showing NY time vs broker time
- DST detection status (EST vs EDT)
- Session boundary times (9:15 AM and 9:30 AM NY)

**Expected behavior**:
- **MNQ_ORB_EA**: NY time = Broker time - 4h (EDT) or -5h (EST) — assumes broker = UTC
- **HFM_ORB_EA**: NY time = Broker time - BrokerUTCOffsetHours - 4h/5h — configurable offset
- DST should be detected correctly based on date (US rules: 2nd Sun Mar → 1st Sun Nov)
- Opening range window identified as 9:15–9:30 AM NY

**Sample log output**:
```
=== DIAGNOSTIC: Breakout Analysis ===
Time: 2024.03.15 13:45:00
Close: 18250.25 | Open: 18245.50 | High: 18260.00 | Low: 18240.00
OR High: 18255.00 | OR Low: 18240.00
EMA200: 18248.00
Bullish Breakout: YES | Bearish Breakout: NO
Close Above EMA: YES | Close Below EMA: NO
```

### 2. Opening Range Test

**Purpose**: Verify the correct 9:15–9:30 AM NY candle is identified and the range remains fixed.

**What to check**:
- "Opening Range Established" message appears once per day
- OR High and Low values are reasonable for the instrument
- Range values don't change after establishment
- New range established on next trading day

**Sample log output**:
```
=== Opening Range Established ===
OR High: 18255.00
OR Low: 18240.00
```

### 3. Breakout Detection Test

**Purpose**: Verify bullish/bearish breakout conditions and wick penetration rejection.

**What to check**:
- Bullish breakout detected only when Close > OR High AND Close > Open
- Bearish breakout detected only when Close < OR Low AND Close < Open
- Wick penetration without qualifying close does NOT trigger signal

**Sample log output**:
```
WICK PENETRATION DETECTED: High pierced OR High but close did not. No signal.
```

### 4. EMA Filter Test

**Purpose**: Verify long signals rejected below EMA200 and short signals rejected above EMA200.

**What to check**:
- Long breakout signals rejected when Close < EMA200
- Short breakout signals rejected when Close > EMA200
- Only completed candle data used (bar index 1)

### 5. Risk Calculation Test

**Purpose**: Validate entry, SL, and 0.5R TP calculations and lot sizing.

**What to check**:
- Stop loss distance is non-zero and valid
- Take profit calculated as Entry ± (0.5 × SL distance)
- Lot size respects broker min/max and step constraints
- Invalid/zero-risk scenarios rejected

**Sample log output (MNQ)**:
```
EXECUTING BUY 0.10 lots at 18255.25 SL: 18240.00 TP: 18262.88
```

**Sample log output (HFM)**:
```
EXECUTING BUY 0.50 lots at 1.08550 SL: 1.08350 TP: 1.08650
  Spread: 15 points (0.00015) | Commission: 3.50
```

### 6. Daily Trade Limit Test

**Purpose**: Verify only one trade per NY day and persistence across restarts.

**What to check**:
- Only one trade executed per day even if multiple breakout signals occur
- Trade counter resets on next NY trading day
- State persists across EA reloads (check global variables)
- Failed orders do NOT consume daily allowance

### 7. Order Execution Validation

**Purpose**: Validate order parameters before submission and test broker restrictions.

**What to check**:
- Stop distance meets broker minimum stop level
- Lot size within broker min/max
- Spread filter active
- Execution errors logged with reasons
- **HFM_ORB_EA additionally**:
  - Margin validation (95% free margin buffer)
  - Trade permission check (`MODE_TRADEALLOWED`)
  - Freeze level warning

---

## HFM_ORB_EA Additional Diagnostic Tests

### 8. Symbol Specification Test

**Purpose**: Verify dynamic symbol spec retrieval matches broker reality.

**What to check in Experts log on initialization**:
```
=== Symbol Specifications ===
Symbol: EURUSD.pro
Digits: 5
Point: 0.00001
Tick Size: 0.00001
Tick Value: 1.00000
Contract Size: 100000.00
Min Lot: 0.01
Max Lot: 100.00
Lot Step: 0.01
Stop Level: 0 points
Freeze Level: 0 points
Trade Mode: Full
```

**Verify against your HFM account specifications**.

### 9. Pip/Point Conversion Test

**Purpose**: Verify correct handling of 5-digit (Forex), 3-digit (JPY), 2-digit (Metals) pricing.

**What to check**:
- `MaxSpread` filter works in pips (default) or points
- Position sizing calculates correct lot size for risk%
- SL/TP distances normalized to symbol digits

**Test with different symbols**:
| Symbol | Digits | 1 Pip = | Test MaxSpread=30 |
|--------|--------|---------|-------------------|
| EURUSD | 5 | 10 pts | 300 pts allowed |
| USDJPY | 3 | 10 pts | 300 pts allowed |
| XAUUSD | 2 | 1 pt | 30 pts allowed |

### 10. Broker Time Offset Test

**Purpose**: Verify `BrokerUTCOffsetHours` correctly converts to NY time.

**Test procedure**:
1. Set `BrokerUTCOffsetHours = 2` (HFM winter) or `3` (HFM summer)
2. Check log: `New M15 candle closed at: [broker time] | NY Time: [converted time]`
3. Verify NY Time shows 9:15 for the opening range candle

**Expected conversions (HFM)**:
| Broker Time (UTC+2) | NY Time (EST) | In Range? |
|---------------------|---------------|-----------|
| 14:15 | 09:15 | ✅ YES |
| 14:30 | 09:30 | ❌ NO (exclusive) |

### 11. Trading Cost Tracking Test

**Purpose**: Verify spread, commission, slippage, swap costs accumulate correctly.

**What to check**:
- Each execution logs: `Spread: X pts | Commission: Y`
- Global variables persist costs across restarts:
  - `HFM_ORB_Stats_TotalSpreadCost`
  - `HFM_ORB_Stats_TotalCommission`
  - `HFM_ORB_Stats_TotalSlippageCost`
  - `HFM_ORB_Stats_TotalSwapCost`

---

## Viewing Diagnostic Logs

1. Open MetaTrader 4
2. Open the **Experts** tab in the Terminal window (Ctrl+T)
3. Look for messages prefixed with:

| Prefix | Source |
|--------|--------|
| `=== MNQ ORB EA ===` / `=== HFM ORB EA ===` | General EA events |
| `=== DIAGNOSTIC:` | Diagnostic mode output |
| `=== Symbol Specifications ===` | HFM symbol init |
| `=== Opening Range Established ===` | OR established |
| `EXECUTING` | Trade execution attempts |
| `ORDER EXECUTED` / `ORDER FAILED` | Execution results |
| `ERROR:` | Validation failures |
| `WARNING:` | Freeze level, margin warnings |
| `WICK PENETRATION` | Rejected wick-only signals |
| `=== New NY Trading Day: ===` | Daily reset |

---

## Testing Checklist

### Before Going Live (Both EAs)
- [ ] Time conversion produces correct NY hours
- [ ] DST transitions detected (test across March/November)
- [ ] Opening range established at 9:15–9:30 AM NY
- [ ] Range values don't change during the day
- [ ] Bullish breakout: Close > OR High AND Close > Open AND Close > EMA200
- [ ] Bearish breakout: Close < OR Low AND Close < Open AND Close < EMA200
- [ ] Wick-only penetration does NOT trigger signal
- [ ] Only 1 trade per NY day
- [ ] Failed orders don't consume daily allowance
- [ ] SL = breakout candle low/high
- [ ] TP = Entry ± 0.5R
- [ ] Lot size respects broker constraints
- [ ] State persists across EA restart
- [ ] `DisableExecution = true` prevents all order submissions

### HFM_ORB_EA Additional Checks
- [ ] Symbol specs match HFM account (digits, tick value, contract size, min/max lot)
- [ ] `BrokerUTCOffsetHours` correct for test period (2 winter / 3 summer)
- [ ] `SymbolSuffix` matches Market Watch symbol exactly
- [ ] `MaxSpread` appropriate for account type (pips by default)
- [ ] `IncludeCommission` + `CommissionPerLot` set for Pro/Zero accounts
- [ ] Margin validation doesn't reject valid trades
- [ ] Trade permission check passes for both directions
- [ ] Cost tracking accumulates in global variables
- [ ] Gross/Net P&L separation visible in logs

---

## Sample Diagnostic Session

```
1. Attach EA to M15 chart (MNQ or Forex symbol)
2. Set DiagnosticMode = true, DisableExecution = true, VerboseLogging = true
3. For HFM_ORB_EA: Verify "Symbol Specifications" log on init
4. Wait for market open (9:15 AM NY)
5. Observe "Opening Range Established" in Experts log
6. Watch for breakout signals on subsequent candles
7. Verify signals logged with correct conditions met/rejected
8. Confirm no orders actually sent (DisableExecution = true)
9. Review all diagnostic messages for correctness
10. For HFM: Check pip/point conversion, margin check, cost tracking
11. Once satisfied, set DisableExecution = false for live trading
```

---

## Global Variable Inspection (Debugging Persistence)

To manually verify persisted state:

1. Open MetaEditor → Tools → **Global Variables** (or press `F3`)
2. Filter by prefix:
   - **MNQ_ORB_EA**: `MNQ_ORB_*`
   - **HFM_ORB_EA**: `HFM_ORB_*`

**Key variables to verify**:
| Variable | Expected |
|----------|----------|
| `*_OR_Established` | "1" or "0" |
| `*_OR_High` / `*_OR_Low` | Price values |
| `*_TradesToday` | 0 or 1 |
| `*_LastTradeDate` | Current NY date (YYYY.MM.DD) |
| `*_EA_State` | 0=Waiting, 1=Range, 2=Breakout, 3=Executed |
| `*_Stats_NetProfit` | Net P&L (HFM: after costs) |
| `*_Stats_TotalSpreadCost` | Accumulated spread (HFM only) |
| `*_Stats_TotalCommission` | Accumulated commission (HFM only) |

---

## Common Diagnostic Issues & Solutions

| Issue | Cause | Solution |
|-------|-------|----------|
| "Symbol not found" | Wrong SymbolName/Suffix | Match Market Watch exactly |
| OR never establishes | Wrong BrokerUTCOffsetHours | Set 2 (winter) or 3 (summer) for HFM |
| "Stop loss too close" | StopLevel > SL distance | Check `MODE_STOPLEVEL` in symbol specs |
| "Spread too high" | MaxSpread in wrong units | Set `UsePipSpreadFilter=true` for pips |
| "Insufficient margin" | Leverage too low / lot too large | Reduce FixedLot or RiskPercent |
| No trades in backtest | Spread setting too low | Increase Strategy Tester spread |
| 1-hour offset in backtest | Broker DST ≠ NY DST | Adjust BrokerUTCOffsetHours per period |