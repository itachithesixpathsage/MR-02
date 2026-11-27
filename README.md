# MNQ Opening Range Breakout (ORB) Expert Advisor

## Overview

A fully automated MetaTrader 4 Expert Advisor (EA) implementing the Opening Range Breakout (ORB) strategy for the MNQ1! futures instrument (or broker-equivalent) on the M15 timeframe.

## Deliverables

1. **Complete MQL4 source code** (`MNQ_ORB_EA.mq4`)
2. **Installation and configuration instructions** (this file)
3. **Strategy Tester instructions** (`STRATEGY_TESTER.md`)
4. **Diagnostic mode instructions** (`DIAGNOSTIC.md`)
5. **EA architecture explanation** (`ARCHITECTURE.md`)
6. **Validation report** (`VALIDATION.md`)

## Installation

### 1. Copy the EA file
Copy `MNQ_ORB_EA.mq4` to your MT4 Experts directory:

```
Windows:   C:\Users\[YourUser]\AppData\Roaming\MetaQuotes\Terminal\[InstanceID]\MQL4\Experts\
Mac:       ~/Library/Application Support/MetaQuotes/Terminal/[InstanceID]/MQL4/Experts/
Linux:     ~/.wine/drive_c/users/[YourUser]/Application Data/MetaQuotes/Terminal/[InstanceID]/MQL4/Experts/
```

### 2. Compile the EA
1. Open MetaTrader 4
2. Open MetaEditor (F4 or Tools → MetaQuotes Language Editor)
3. File → Open → navigate to `MNQ_ORB_EA.mq4`
4. Click **Compile** (or press F7)
5. Verify no errors or warnings in the Output tab

### 3. Add Symbol to Market Watch
The EA does not assume the broker uses `MNQ1!`. You must:
1. In MT4 Market Watch, right-click → **Symbols**
2. Find your MNQ futures symbol (may be `MNQ`, `MNQ1!`, `MNQ.Z`, `Micro Nasdaq`, etc.)
3. Click **Show** to add it to Market Watch
4. Note the exact symbol name for EA configuration

### 4. Attach EA to Chart
1. Open an M15 chart of your MNQ symbol
2. Drag `MNQ_ORB_EA` from Navigator onto the chart
3. Configure inputs (see Configuration section)
4. Enable **Algo Trading** (top toolbar) and confirm DLL imports if prompted

## Configuration

### Input Parameters

| Parameter | Default | Description |
|-----------|---------|-------------|
| SymbolName | `MNQ1!` | Trading symbol (must match Market Watch exactly) |
| ChartTimeframe | `PERIOD_M15` | Must be M15 |
| OpeningHourNY | `9` | Opening range start hour (New York time) |
| OpeningMinuteNY | `15` | Opening range start minute |
| ClosingHourNY | `9` | Opening range end hour |
| ClosingMinuteNY | `30` | Opening range end minute |
| EMAPeriod | `200` | EMA period for trend filter |
| MaxTradesPerDay | `1` | Maximum trades per NY trading day |
| TP_R_Multiple | `0.5` | Take profit as multiple of risk (R) |
| UseFixedLot | `true` | Use fixed lot size instead of % risk |
| FixedLot | `0.10` | Fixed lot size when UseFixedLot=true |
| RiskPercent | `1.0` | Risk % of equity when UseFixedLot=false |
| MaxSlippage | `30` | Maximum slippage in points |
| MaxSpread | `30` | Maximum spread in points |
| MagicNumber | `123456` | EA magic number for order identification |
| DiagnosticMode | `false` | Enable diagnostic/test mode |
| DisableExecution | `false` | Disable actual order execution |
| VerboseLogging | `true` | Enable verbose diagnostic logging |
| ShowOpeningRange | `true` | Show OR High/Low lines on chart |
| ORHighColor | `clrDodgerBlue` | OR High line color |
| ORLowColor | `clrOrangeRed` | OR Low line color |
| ORLineStyle | `STYLE_DASH` | OR line style |
| EMAColor | `clrGreen` | 200 EMA line color |
| ShowStateLabel | `true` | Show strategy state label on chart |

### Symbol Configuration
Set `SymbolName` to your broker's exact MNQ symbol. Common variants:
- `MNQ1!`
- `MNQ`
- `MNQ.Z`
- `MNQ24` (contract-specific)

The EA validates symbol availability on initialization and will fail to load if the symbol is not found.

### Time Zone / DST
The EA automatically detects New York EST/EDT transitions using US DST rules:
- **DST Start**: Second Sunday in March at 2:00 AM
- **DST End**: First Sunday in November at 2:00 AM

The EA converts broker server time to New York time assuming broker time is UTC. If your broker uses a different server time, you may need to adjust the conversion logic in `BrokerTimeToNYTime()`.

## Risk Disclaimer

This is a trading algorithm. Past performance does not guarantee future results. Test thoroughly on demo before using with real capital. The author is not responsible for trading losses.
