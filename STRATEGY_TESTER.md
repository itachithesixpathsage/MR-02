# Strategy Tester Instructions

## Overview

Both ORB Expert Advisors are compatible with the MT4 Strategy Tester for historical backtesting:

- **`MNQ_ORB_EA`** — MNQ Futures (Micro E-mini Nasdaq)
- **`HFM_ORB_EA`** — HFM Forex (EURUSD, GBPUSD, etc.)

---

## Setting Up a Backtest

### 1. Open Strategy Tester
In MetaTrader 4, press `Ctrl+R` or go to View → Strategy Tester.

### 2. Select EA
From the Expert Advisor dropdown, select:
- `MNQ_ORB_EA` for futures backtesting
- `HFM_ORB_EA` for forex backtesting

### 3. Select Symbol
Choose the symbol matching your EA's `SymbolName` input (plus suffix for HFM):
| EA | Symbol Example |
|----|----------------|
| MNQ_ORB_EA | `MNQ1!`, `MNQ`, `MNQ.Z` |
| HFM_ORB_EA | `EURUSD`, `EURUSD.pro`, `EURUSDm`, `GBPUSD` |

**Important**: For HFM_ORB_EA, the Strategy Tester symbol must match `SymbolName` + `SymbolSuffix` exactly (e.g., if `SymbolName=EURUSD` and `SymbolSuffix=.pro`, select `EURUSD.pro` in tester).

### 4. Select Timeframe
Choose **M15** (15-minute). Both EAs require M15.

### 5. Set Date Range
Use "From" and "To" date fields for your desired backtesting period.
- The EA reconstructs the opening range for each NY trading day in the range
- EST/EDT transitions are handled automatically across the date range

### 6. Configure Inputs

#### Common Settings (Both EAs)
| Input | Recommended | Description |
|-------|-------------|-------------|
| `MaxTradesPerDay` | `1` | Strategy limit |
| `UseFixedLot` | `true`/`false` | Fixed lot or % risk |
| `FixedLot` | `0.10` | If UseFixedLot=true |
| `RiskPercent` | `1.0` | If UseFixedLot=false |
| `DiagnosticMode` | `false` | Clean backtest results |
| `DisableExecution` | `false` | Allow simulated trades |

#### MNQ_ORB_EA Specific
| Input | Recommended | Description |
|-------|-------------|-------------|
| `SymbolName` | `MNQ1!` | Your broker's MNQ symbol |
| `MaxSpread` | `30` | Max spread in points |

#### HFM_ORB_EA Specific
| Input | Recommended | Description |
|-------|-------------|-------------|
| `SymbolName` | `EURUSD` | Base symbol (no suffix) |
| `SymbolSuffix` | `.pro` / `m` / `""` | Per your HFM account type |
| `SymbolPrefix` | `""` | Rarely needed |
| `BrokerUTCOffsetHours` | `2` or `3` | HFM: 2 (winter), 3 (summer) |
| `MaxSpread` | `30` | Interpreted as pips (default) |
| `UsePipSpreadFilter` | `true` | MaxSpread in pips |
| `IncludeCommission` | `true`/`false` | For Pro/Zero accounts |
| `CommissionPerLot` | `3.0–7.0` | Round-turn commission per lot |
| `IncludeSwap` | `false` | Optional swap tracking |

### 7. Spread & Slippage (Strategy Tester Settings)
In the Strategy Tester settings panel:
- **Spread**: Set realistic value for your symbol/account
  - MNQ: 10–30 points
  - EURUSD Standard: 10–15 points (1.0–1.5 pips)
  - EURUSD Pro/Zero: 1–5 points (0.1–0.5 pips)
- **Slippage**: Match your broker (e.g., 30 points)

### 8. Start Test
Click **Start** to begin the backtest.

---

## Backtesting Behavior (Both EAs)

### Opening Range Reconstruction
For each historical day in the test range:
1. The EA identifies the 9:15–9:30 AM NY M15 candle
2. Records High and Low as the opening range
3. Range remains fixed for that day
4. New range established on the next NY trading day

### Signal Generation
All signals use completed candles only:
- Bar index 1 (the most recently completed candle)
- No use of the current forming candle (bar 0)
- No look-ahead or future data

### Trade Simulation
- Entries simulated at breakout candle close
- SL = breakout candle low (long) / high (short)
- TP = Entry ± (0.5 × R)
- Trades executed via simulated order functions
- Fill-or-kill filling mode
- Broker stop-level and spread constraints applied

### Statistics Collected
The following statistics are tracked internally:

| Statistic | MNQ_ORB_EA | HFM_ORB_EA |
|-----------|------------|------------|
| Total trades executed | ✅ | ✅ |
| Winning / losing trades | ✅ | ✅ |
| Win rate | ✅ | ✅ |
| Net profit / loss | ✅ | ✅ |
| Gross profit / loss | ✅ | ✅ |
| Maximum drawdown | ✅ | ✅ |
| Average risk/reward ratio | ✅ | ✅ |
| Trade duration (bar-based) | ✅ | ✅ |
| **Total spread cost** | ❌ | ✅ |
| **Total commission** | ❌ | ✅ |
| **Total slippage cost** | ❌ | ✅ |
| **Total swap cost** | ❌ | ✅ |

---

## Interpreting Results

### Results Tab
Review the backtest results in the Strategy Tester "Results" tab:
- Total net profit
- Profit factor
- Expected payoff
- Drawdown (absolute and relative)
- Total trades

### Graph Tab
Visualize equity curve over the backtest period.

### Journal Tab
Check the EA's diagnostic output for:
- Opening range establishment times
- Signal detections and rejections
- Trade executions and failures
- Daily resets
- **HFM_ORB_EA**: Trading cost breakdown (spread, commission, etc.)

---

## HFM_ORB_EA Specific Backtesting Notes

### Symbol Selection
The Strategy Tester symbol must exactly match `SymbolName` + `SymbolSuffix`:
```
EA Inputs:          Strategy Tester Symbol:
SymbolName=EURUSD   EURUSD
SymbolSuffix=.pro   EURUSD.pro
SymbolSuffix=m      EURUSDm
SymbolSuffix=""     EURUSD
```

### Broker Time Offset
Set `BrokerUTCOffsetHours` to match the **historical** server time for your test period:
- If testing 2024.01–2024.03 (winter): `2` (UTC+2)
- If testing 2024.03–2024.11 (summer): `3` (UTC+3)
- If testing across transition: Run separate tests or use average

### Commission & Spread
For realistic net profit:
1. Enable `IncludeCommission = true` for Pro/Zero accounts
2. Set `CommissionPerLot` to your round-turn cost (e.g., $3.50–$7.00)
3. Set Strategy Tester spread to match account type
4. Net Profit = Gross P&L - Spread Costs - Commission - Slippage - Swap

### Gross vs Net Analysis
HFM_ORB_EA tracks costs separately. In Journal tab, look for:
```
ORDER EXECUTED. Ticket: 12345 | Spread: 15 pts | Commission: 3.50
```
Post-backtest, global variables persist:
- `HFM_ORB_Stats_GrossProfit`
- `HFM_ORB_Stats_GrossLoss`
- `HFM_ORB_Stats_NetProfit`
- `HFM_ORB_Stats_TotalSpreadCost`
- `HFM_ORB_Stats_TotalCommission`

---

## Tips for Accurate Backtesting

1. **Use high-quality M15 data**: Import tick data or use M15 bars from a reliable source
2. **Match broker settings**: Configure spread, slippage, and lot constraints to match your broker
3. **Test across DST transitions**: Include periods spanning March and November DST changes
4. **Test multiple date ranges**: Validate consistency across different market conditions
5. **Check symbol specification**: Verify tick size, tick value, and contract specs match your broker
6. **HFM_ORB_EA**: Run separate tests for winter/summer UTC offsets if spanning DST transition

---

## Limitations (Both EAs)

- MT4 Strategy Tester uses bar-based simulation, not tick-level precision
- SL/TP execution simulated at bar close prices
- Gaps and weekend movements not modeled
- Real-time slippage and requotes not simulated
- **HFM_ORB_EA**: Swap simulation uses MT4's simplified model (triple swap Wednesday not perfectly modeled)
- **HFM_ORB_EA**: Historical broker DST schedule assumed to match NY DST (may cause 1-hour offset in transition weeks if broker DST differs)