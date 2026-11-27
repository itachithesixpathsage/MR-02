# Diagnostic Mode Instructions

## Overview

Diagnostic mode allows you to test individual strategy components without executing live orders. This is essential for validating the EA's logic before deploying it on a live or demo account.

## Enabling Diagnostic Mode

In the EA inputs, set:
- `DiagnosticMode = true` — Enables detailed diagnostic logging
- `DisableExecution = true` — Prevents actual order submission (recommended for testing)
- `VerboseLogging = true` — Maximum detail in logs

## Diagnostic Tests

### 1. Time Conversion Test

**Purpose**: Verify New York time to broker server time conversion and EST/EDT transitions.

**What to check in the Experts log**:
- Log messages showing NY time vs broker time
- DST detection status (EST vs EDT)
- Session boundary times (9:15 AM and 9:30 AM NY)

**Expected behavior**:
- NY time should be 4-5 hours behind broker time (assuming UTC broker)
- DST should be detected correctly based on date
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

**Sample log output**:
```
EXECUTING BUY 0.10 lots at 18255.25 SL: 18240.00 TP: 18262.88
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

## Viewing Diagnostic Logs

1. Open MetaTrader 4
2. Open the **Experts** tab in the Terminal window (Ctrl+T)
3. Look for messages prefixed with:
   - `=== MNQ ORB EA ===` — General EA events
   - `=== DIAGNOSTIC:` — Diagnostic mode output
   - `EXECUTING` — Trade execution attempts
   - `ERROR:` — Validation failures
   - `WICK PENETRATION` — Rejected wick-only signals

## Testing Checklist

Before going live, verify:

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
- [ ] DisableExecution prevents all order submissions

## Sample Diagnostic Session

```
1. Attach EA to M15 MNQ chart
2. Set DiagnosticMode = true, DisableExecution = true
3. Wait for market open (9:15 AM NY)
4. Observe "Opening Range Established" in Experts log
5. Watch for breakout signals on subsequent candles
6. Verify signals logged with correct conditions met/rejected
7. Confirm no orders actually sent (DisableExecution = true)
8. Review all diagnostic messages for correctness
9. Once satisfied, set DisableExecution = false for live trading