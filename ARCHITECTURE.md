# EA Architecture

## Overview

This document describes the architecture shared by both ORB Expert Advisors:

1. **`MNQ_ORB_EA.mq4`** — Original MNQ Futures EA (v1.00)
2. **`HFM_ORB_EA.mq4`** — Adapted HFM Forex EA (v2.00)

Both EAs share **identical strategy logic and core architecture**. The HFM version adds Forex-specific modules while preserving all original functionality.

---

## Module Structure (Common to Both EAs)

### 1. Initialization & Configuration (`OnInit`)
- Validates M15 timeframe requirement
- Validates symbol availability in Market Watch
- **MNQ**: Uses `CTrade`/`CSymbolInfo` standard library classes
- **HFM**: Uses direct `MarketInfo()` calls for maximum compatibility (no library dependency)
- Restores persistent state from terminal global variables
- Clears chart objects from previous runs

### 2. Time Conversion & DST (`BrokerTimeToNYTime`, `IsNYDaylightSavingTime`, `FindNthWeekday`)
- Converts broker server time to New York time
- Detects EST/EDT using US DST rules (2nd Sunday March → 1st Sunday November)
- **MNQ**: Assumes broker time = UTC (hardcoded)
- **HFM**: Configurable `BrokerUTCOffsetHours` input for broker-specific offset (e.g., HFM UTC+2/3)

### 3. Opening Range Logic (`IsOpeningRangeCandle`, `EstablishOpeningRange`)
- Identifies the 9:15–9:30 AM NY M15 candle
- Records High and Low of that candle
- Range remains fixed for the trading day once established
- Prevents entries before range is established

### 4. Signal Detection (`OnTick`)
- Processes only completed candles (bar index 1)
- Bullish breakout: Close > OR High AND Close > Open (body close, not wick)
- Bearish breakout: Close < OR Low AND Close < Open (body close, not wick)
- EMA 200 filter: Longs require Close > EMA200; Shorts require Close < EMA200
- Daily trade limit: Maximum 1 trade per NY trading day
- Duplicate prevention: Only processes new completed candles

### 5. Risk & Position Sizing (`ExecuteTrade`, `CalculateLotSize`)
- Fixed lot or percent-of-equity risk calculation
- **MNQ**: Futures-specific calculation (ticks × tick value)
- **HFM**: Forex-compatible calculation using dynamic symbol specs:
  - `Risk = Lots × SL_Distance_in_Points × TickValue`
  - Handles 2/3/4/5-digit pricing via `PointsToPips()`/`PipsToPoints()`
- Validates against broker min/max lot and lot step (dynamic in HFM)
- Validates stop distance against broker minimum stop level
- Spread filter: rejects trades when spread exceeds MaxSpread
- **HFM**: Configurable pip/point interpretation for MaxSpread
- SL = breakout candle low (long) / high (short)
- TP = Entry ± (0.5 × R)

### 6. Trade Execution (`ExecuteTrade`)
- **MNQ**: Uses `CTrade` standard library class
- **HFM**: Direct `OrderSend()` with full parameter validation
- Magic Number applied to all orders
- Error logging for all failures (no silent failures)
- Failed orders do NOT consume daily trade allowance
- **HFM additions**:
  - Margin validation before execution
  - Trade permission check (`MODE_TRADEALLOWED`)
  - Freeze level warning
  - Trading cost tracking (spread, commission, slippage, swap)

### 7. Daily Trade Tracking & Persistence (`SavePersistentState`, `RestorePersistentState`, `CheckDailyReset`)
- Trade count persisted via terminal global variables
- Survives EA restarts, MT4 shutdowns, timeframe changes
- Resets at start of each New York trading day
- Date tracking uses NY-converted time
- **HFM**: Extended statistics persistence (gross/net P&L, trading costs)

### 8. Chart Visualization (`UpdateChartObjects`, `AddEntryMarker`)
- OR High/Low horizontal lines
- 200 EMA horizontal line
- Strategy state label (top-left corner)
- **HFM**: Entry markers (buy/sell arrows) on execution
- Configurable colors and line styles
- Objects cleaned up on deinit and redrawn each tick

### 9. Diagnostic Mode (`DiagnosticMode`, `DisableExecution`, `DiagnosticLogBreakout`)
- Configurable diagnostic mode for component testing
- Optional order execution suppression
- Verbose logging of signal analysis
- Wick penetration detection logging
- All diagnostics logged to MT4 Experts log with timestamps
- **HFM**: Safe for live testing — `DisableExecution = true` blocks all orders

### 10. Backtesting Compatibility (`OnTester`)
- Compatible with MT4 Strategy Tester
- Uses only completed candle data (no look-ahead)
- Reconstructs opening range for each historical day
- Statistics tracked: total trades, wins, losses, net profit, drawdown
- **HFM**: Returns net profit for optimization; tracks gross/net separately

---

## HFM-Specific Modules (New in v2.00)

### Symbol Specification Management (`InitializeSymbolInfo`, `GetFullSymbolName`)
```mql4
// Dynamic retrieval of all contract specifications
g_SymbolDigits      = MarketInfo(symbol, MODE_DIGITS);
g_SymbolPoint       = MarketInfo(symbol, MODE_POINT);
g_SymbolTickSize    = MarketInfo(symbol, MODE_TICKSIZE);
g_SymbolTickValue   = MarketInfo(symbol, MODE_TICKVALUE);
g_SymbolContractSize = MarketInfo(symbol, MODE_LOTSIZE);
g_SymbolMinLot      = MarketInfo(symbol, MODE_MINLOT);
g_SymbolMaxLot      = MarketInfo(symbol, MODE_MAXLOT);
g_SymbolLotStep     = MarketInfo(symbol, MODE_LOTSTEP);
g_SymbolStopLevel   = MarketInfo(symbol, MODE_STOPLEVEL);
g_SymbolFreezeLevel = MarketInfo(symbol, MODE_FREEZELEVEL);
g_SymbolTradeMode   = MarketInfo(symbol, MODE_TRADEALLOWED);
```

### Pip/Point Conversion Utilities
```mql4
double PointsToPips(double points)   // 5/3-digit: ÷10, 4/2-digit: ×1
double PipsToPoints(double pips)     // 5/3-digit: ×10, 4/2-digit: ×1
double NormalizePrice(double price)  // Normalize to symbol digits
```

### Trading Cost Tracking
```mql4
g_Stats_TotalSpreadCost   // Bid/ask spread cost
g_Stats_TotalCommission   // Round-turn commission
g_Stats_TotalSlippageCost // Estimated slippage
g_Stats_TotalSwapCost     // Overnight swap (optional)
```

### Gross/Net Performance Separation
- `g_Stats_GrossProfit` / `g_Stats_GrossLoss` — Before costs
- `g_Stats_NetProfit` — After all trading costs

---

## Data Flow (Both EAs)

```
OnTick()
  ├── Validate timeframe & symbol
  ├── Convert broker time → NY time
  ├── Check daily reset (new NY day?)
  ├── Detect new completed candle?
  │   ├── No: return
  │   └── Yes: continue
  ├── Establish opening range (if not yet established)
  │   └── If 9:15-9:30 NY candle found: record High/Low
  ├── If range not established: return (no trading)
  ├── Check daily trade limit
  ├── Calculate EMA200 on completed candle
  ├── Detect breakout (body close vs OR, not wick)
  ├── Apply EMA filter
  ├── If signal: ExecuteTrade()
  │   ├── Validate SL distance, stop level, spread
  │   ├── Calculate lot size (fixed or % risk)
  │   ├── Validate lot size vs broker constraints
  │   ├── **HFM: Margin check, trade permissions, freeze level**
  │   ├── Send order (OrderSend / CTrade)
  │   ├── **HFM: Track trading costs on success**
  │   └── Update trade counter on success only
  └── Update chart objects
```

---

## Key Design Decisions (Preserved in Both)

1. **Completed candles only**: All signals use bar index 1 to prevent repainting
2. **Body close requirement**: Wick penetration alone does not trigger entries
3. **Persistent state**: Terminal global variables survive EA/MT4 restarts
4. **No silent failures**: All execution errors are logged to Experts log
5. **No interference**: Magic Number ensures EA only manages its own orders
6. **Modular functions**: Each responsibility has a dedicated function

---

## MQL4 Compatibility

| Feature | MNQ_ORB_EA | HFM_ORB_EA |
|---------|------------|------------|
| `#property strict` | ✅ | ✅ |
| Standard Library (`CTrade`, `CSymbolInfo`) | ✅ | ❌ (direct API) |
| `ORDER_FILLING_FOK` | Via CTrade | N/A (OrderSend) |
| Synchronous Trading Mode | ✅ | ✅ |
| MT4 Build Compatibility | 1340+ | 600+ (fallbacks) |
| Global Variable Persistence | ✅ | ✅ |

**HFM_ORB_EA** uses direct `MarketInfo()`/`OrderSend()` calls for maximum compatibility with older MT4 builds and no library dependencies. Fallback defaults provided for `MODE_MINLOT`, `MODE_MAXLOT`, `MODE_LOTSTEP`, `MODE_FREEZELEVEL`, `MODE_TRADEALLOWED`, `MODE_MARGINREQUIRED` on builds that lack them.

---

## Differences Summary

| Aspect | MNQ_ORB_EA (v1.00) | HFM_ORB_EA (v2.00) |
|--------|-------------------|-------------------|
| Instrument | MNQ Futures | Forex (any symbol) |
| Symbol Config | Single `SymbolName` | `SymbolName` + `Prefix` + `Suffix` |
| Contract Specs | Hardcoded futures values | Dynamic `MarketInfo()` retrieval |
| Position Sizing | Futures ticks × tick value | Forex points × tick value |
| Pip/Point | 1 pip = 1 point | Digit-aware conversion |
| Broker Time | Assumed UTC | Configurable UTC offset |
| Spread Filter | Points only | Pips or points (configurable) |
| Trade Execution | `CTrade` class | Direct `OrderSend()` |
| Margin Check | ❌ | ✅ |
| Trade Permissions | ❌ | ✅ |
| Freeze Level | ❌ | Warning only |
| Trading Costs | Not tracked | Spread/Comm/Slip/Swap tracked |
| Gross/Net P&L | Net only | Both tracked |
| Entry Markers | Framework only | Implemented |
| Global Var Prefix | `MNQ_ORB_` | `HFM_ORB_` |

---

## File Structure

```
MR-02/
├── MNQ_ORB_EA.mq4          # Original MNQ Futures EA
├── HFM_ORB_EA.mq4          # Adapted HFM Forex EA
├── README.md               # Installation & config (both)
├── ARCHITECTURE.md         # This file
├── STRATEGY_TESTER.md      # Backtesting guide (both)
├── DIAGNOSTIC.md           # Diagnostic mode guide (both)
├── VALIDATION.md           # MNQ requirements coverage
├── ADAPTATION_SUMMARY.md   # Forex adaptation change log
├── FOREX_VALIDATION.md     # 59 Forex test results
├── REGRESSION_TEST_RESULTS.md # 108 regression tests
└── LIMITATIONS.md          # Known limitations
```