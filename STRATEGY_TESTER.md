# Strategy Tester Instructions

## Overview

The MNQ ORB EA is compatible with the MT4 Strategy Tester for historical backtesting of the Opening Range Breakout strategy.

## Setting Up a Backtest

### 1. Open Strategy Tester
In MetaTrader 4, press `Ctrl+R` or go to View → Strategy Tester.

### 2. Select EA
From the dropdown, select `MNQ_ORB_EA`.

### 3. Select Symbol
Choose your MNQ futures symbol (must match `SymbolName` input).

### 4. Select Timeframe
Choose **M15** (15-minute). The EA requires M15.

### 5. Set Date Range
Use the "From" and "To" date fields to set your desired backtesting period.
- The EA reconstructs the opening range for each NY trading day in the range
- EST/EDT transitions are handled automatically across the date range

### 6. Configure Inputs
Set EA inputs before starting the test:
- `SymbolName`: Your MNQ symbol
- `MaxTradesPerDay`: 1 (as per strategy)
- `UseFixedLot`: true/false
- `FixedLot`: Your preferred lot size
- `RiskPercent`: Your risk percentage (if not using fixed lot)
- `DiagnosticMode`: false (for clean backtest results)
- `DisableExecution`: false (for actual simulated trades)

### 7. Spread & Slippage
In the Strategy Tester settings:
- Set spread to a realistic value for MNQ (e.g., 10-30 points)
- Set slippage to match your broker (e.g., 30 points)

### 8. Start Test
Click **Start** to begin the backtest.

## Backtesting Behavior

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
- Total trades executed
- Winning / losing trades
- Win rate
- Net profit / loss
- Gross profit / loss
- Maximum drawdown
- Average risk/reward ratio
- Trade duration (bar-based)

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

## Tips for Accurate Backtesting

1. **Use high-quality M15 data**: Import tick data or use M15 bars from a reliable source
2. **Match broker settings**: Configure spread, slippage, and lot constraints to match your broker
3. **Test across DST transitions**: Include periods spanning March and November DST changes
4. **Test multiple date ranges**: Validate consistency across different market conditions
5. **Check symbol specification**: Verify tick size, tick value, and contract specs match your broker

## Limitations

- MT4 Strategy Tester uses bar-based simulation, not tick-level precision
- SL/TP execution simulated at bar close prices
- Gaps and weekend movements not modeled
- Real-time slippage and requotes not simulated
