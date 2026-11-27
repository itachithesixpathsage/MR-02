# EA Architecture

## Overview

The MNQ ORB EA is structured as a modular MQL4 Expert Advisor with clear separation of concerns. The code is organized into functional modules handling time conversion, opening range logic, signal detection, risk calculation, trade execution, visualization, diagnostics, and persistence.

## Module Structure

### 1. Initialization & Configuration (`OnInit`)
- Validates M15 timeframe requirement
- Validates symbol availability in Market Watch
- Initializes `CTrade` and `CSymbolInfo` objects
- Restores persistent state from terminal global variables
- Clears chart objects from previous runs

### 2. Time Conversion & DST (`BrokerTimeToNYTime`, `IsNYDaylightSavingTime`, `FindNthWeekday`)
- Converts broker server time to New York time
- Detects EST/EDT using US DST rules (2nd Sunday March → 1st Sunday November)
- Assumes broker time is UTC; adjustable if broker uses different server time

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
- Lot size accounts for tick size, tick value, and contract specs
- Validates against broker min/max lot and lot step
- Validates stop distance against broker minimum stop level
- Spread filter: rejects trades when spread exceeds MaxSpread
- SL = breakout candle low (long) / high (short)
- TP = Entry ± (0.5 × R)

### 6. Trade Execution (`ExpertTrade`)
- Uses `CTrade` class for order execution
- Magic Number applied to all orders
- FOK (Fill or Kill) filling type
- Synchronous mode for reliability
- Error logging for all failures (no silent failures)
- Failed orders do NOT consume daily trade allowance

### 7. Daily Trade Tracking & Persistence (`SavePersistentState`, `RestorePersistentState`, `CheckDailyReset`)
- Trade count persisted via terminal global variables
- Survives EA restarts, MT4 shutdowns, timeframe changes
- Resets at start of each New York trading day
- Date tracking uses NY-converted time

### 8. Chart Visualization (`UpdateChartObjects`)
- OR High/Low horizontal lines
- 200 EMA horizontal line
- Strategy state label (top-left corner)
- Configurable colors and line styles
- Objects cleaned up on deinit and redrawn each tick

### 9. Diagnostic Mode (`DiagnosticMode`, `DisableExecution`, `DiagnosticLogBreakout`)
- Configurable diagnostic mode for component testing
- Optional order execution suppression
- Verbose logging of signal analysis
- Wick penetration detection logging
- All diagnostics logged to MT4 Experts log with timestamps

### 10. Backtesting Compatibility (`OnTester`)
- Compatible with MT4 Strategy Tester
- Uses only completed candle data (no look-ahead)
- Reconstructs opening range for each historical day
- Statistics tracked: total trades, wins, losses, net profit, drawdown

## Data Flow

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
  │   ├── Send order via CTrade
  │   └── Update trade counter on success only
  └── Update chart objects
```

## Key Design Decisions

1. **Completed candles only**: All signals use bar index 1 to prevent repainting
2. **Body close requirement**: Wick penetration alone does not trigger entries
3. **Persistent state**: Terminal global variables survive EA/MT4 restarts
4. **No silent failures**: All execution errors are logged to Experts log
5. **No interference**: Magic Number ensures EA only manages its own orders
6. **Modular functions**: Each responsibility has a dedicated function

## MQL4 Compatibility

- Uses `#property strict` for modern MQL4 builds
- Uses standard library `CTrade` and `CSymbolInfo` classes
- Compatible with MT4 Build 1340+
- Uses `ORDER_FILLING_FOK` for reliable order filling
- Synchronous trading mode to prevent context errors
