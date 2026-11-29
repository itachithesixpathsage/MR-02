# Opening Range Breakout (ORB) Expert Advisors

## Overview

This repository contains two MetaTrader 4 Expert Advisors implementing the Opening Range Breakout (ORB) strategy:

1. **`MNQ_ORB_EA.mq4`** — Original EA for MNQ Futures (Micro E-mini Nasdaq)
2. **`HFM_ORB_EA.mq4`** — Adapted EA for HFM Forex Trading (EURUSD, GBPUSD, etc.)

Both EAs share identical strategy logic but differ in instrument-specific execution, position sizing, and broker compatibility.

---

## Strategy Rules (Identical in Both EAs)

| Rule | Specification |
|------|---------------|
| **Opening Range** | 09:15–09:30 AM New York time (M15 candle) |
| **Long Entry** | Completed M15 candle closes above OR High + Close > Open + Close > EMA200 |
| **Short Entry** | Completed M15 candle closes below OR Low + Close < Open + Close < EMA200 |
| **Stop Loss** | Breakout candle low (long) / high (short) |
| **Take Profit** | 0.5 × Risk (R) |
| **Daily Limit** | Maximum 1 trade per NY trading day |
| **Timeframe** | M15 only |

---

## Deliverables

### Source Code
| File | Description |
|------|-------------|
| `MNQ_ORB_EA.mq4` | Original MNQ Futures ORB EA |
| `HFM_ORB_EA.mq4` | HFM Forex ORB EA (adapted) |

### Documentation
| File | Description |
|------|-------------|
| `README.md` | This file — installation & configuration for both EAs |
| `ARCHITECTURE.md` | EA architecture & module structure (MNQ version) |
| `STRATEGY_TESTER.md` | Strategy Tester setup & usage |
| `DIAGNOSTIC.md` | Diagnostic mode instructions |
| `VALIDATION.md` | Original MNQ validation report |
| `ADAPTATION_SUMMARY.md` | Complete summary of Forex adaptation changes |
| `FOREX_VALIDATION.md` | Forex compatibility test results (59 tests) |
| `REGRESSION_TEST_RESULTS.md` | Regression test results (108 tests, 100% pass) |
| `LIMITATIONS.md` | Known limitations & broker-specific dependencies |

---

## Installation (Both EAs)

### 1. Copy the EA File
Copy the desired `.mq4` file to your MT4 Experts directory:

```
Windows:   C:\Users\[YourUser]\AppData\Roaming\MetaQuotes\Terminal\[InstanceID]\MQL4\Experts\
Mac:       ~/Library/Application Support/MetaQuotes/Terminal/[InstanceID]/MQL4/Experts/
Linux:     ~/.wine/drive_c/users/[YourUser]/Application Data/MetaQuotes/Terminal/[InstanceID]/MQL4/Experts/
```

### 2. Compile the EA
1. Open MetaTrader 4
2. Open MetaEditor (F4 or Tools → MetaQuotes Language Editor)
3. File → Open → navigate to the `.mq4` file
4. Click **Compile** (or press F7)
5. Verify no errors or warnings in the Output tab

### 3. Add Symbol to Market Watch
1. In MT4 Market Watch, right-click → **Symbols**
2. Find your trading symbol
3. Click **Show** to add it to Market Watch
4. Note the exact symbol name for EA configuration

### 4. Attach EA to Chart
1. Open an **M15 chart** of your symbol
2. Drag the EA from Navigator onto the chart
3. Configure inputs (see Configuration sections below)
4. Enable **Algo Trading** (top toolbar) and confirm DLL imports if prompted

---

## Configuration: MNQ_ORB_EA (Futures)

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

### Symbol Configuration (MNQ)
Set `SymbolName` to your broker's exact MNQ symbol. Common variants:
- `MNQ1!`
- `MNQ`
- `MNQ.Z`
- `MNQ24` (contract-specific)

The EA validates symbol availability on initialization and will fail to load if the symbol is not found.

---

## Configuration: HFM_ORB_EA (Forex)

### Input Parameters

#### Trading Symbol & Timeframe
| Parameter | Default | Description |
|-----------|---------|-------------|
| SymbolName | `EURUSD` | Base trading symbol (e.g., EURUSD, GBPUSD) |
| SymbolSuffix | `""` | Broker suffix (e.g., `.pro`, `m`, `.ecn`, `c`) |
| SymbolPrefix | `""` | Broker prefix (rare, e.g., `HFM_`) |
| ChartTimeframe | `PERIOD_M15` | Must be M15 |

#### Strategy Settings (Same as MNQ)
| Parameter | Default | Description |
|-----------|---------|-------------|
| OpeningHourNY | `9` | Opening range start hour (NY time) |
| OpeningMinuteNY | `15` | Opening range start minute |
| ClosingHourNY | `9` | Opening range end hour |
| ClosingMinuteNY | `30` | Opening range end minute |
| EMAPeriod | `200` | EMA period for trend filter |
| MaxTradesPerDay | `1` | Maximum trades per NY trading day |
| TP_R_Multiple | `0.5` | Take profit as multiple of R |

#### Risk Management
| Parameter | Default | Description |
|-----------|---------|-------------|
| UseFixedLot | `true` | Use fixed lot size |
| FixedLot | `0.10` | Fixed lot size |
| RiskPercent | `1.0` | Risk % of equity per trade |
| MaxSlippage | `30` | Maximum slippage (points) |
| MaxSpread | `30` | Maximum spread (pips by default) |
| UsePipSpreadFilter | `true` | Interpret MaxSpread as pips (true) or points (false) |

#### Broker Time Configuration
| Parameter | Default | Description |
|-----------|---------|-------------|
| BrokerUTCOffsetHours | `0` | Broker server offset from UTC (HFM: 2 winter, 3 summer) |
| BrokerUsesDST | `false` | Broker observes DST (for future enhancement) |

#### Trading Costs (Backtesting)
| Parameter | Default | Description |
|-----------|---------|-------------|
| IncludeCommission | `false` | Include commission in backtest |
| CommissionPerLot | `0.0` | Round-turn commission per lot (account currency) |
| IncludeSwap | `false` | Include swap in backtest |

#### Magic Number
| Parameter | Default | Description |
|-----------|---------|-------------|
| MagicNumber | `123456` | EA magic number for order identification |

#### Diagnostic Mode
| Parameter | Default | Description |
|-----------|---------|-------------|
| DiagnosticMode | `false` | Enable diagnostic/test mode |
| DisableExecution | `false` | Disable actual order execution |
| VerboseLogging | `true` | Enable verbose diagnostic logging |

#### Visualization (Same as MNQ)
| Parameter | Default | Description |
|-----------|---------|-------------|
| ShowOpeningRange | `true` | Show OR High/Low lines |
| ORHighColor | `clrDodgerBlue` | OR High line color |
| ORLowColor | `clrOrangeRed` | OR Low line color |
| ORLineStyle | `STYLE_DASH` | OR line style |
| EMAColor | `clrGreen` | 200 EMA line color |
| ShowEntryMarkers | `true` | Show buy/sell entry markers |
| BuyMarkerColor | `clrLime` | Buy marker color |
| SellMarkerColor | `clrRed` | Sell marker color |
| ShowStateLabel | `true` | Show strategy state label |
| StateColor | `clrAqua` | State label color |

### Symbol Configuration (HFM Forex)

**HFM Typical Symbol Formats:**
| Account Type | Symbol Example | Suffix Setting |
|--------------|----------------|----------------|
| Standard/Zero | `EURUSD` | `SymbolSuffix = ""` |
| Pro/ECN | `EURUSD.pro` or `EURUSDm` | `SymbolSuffix = ".pro"` or `"m"` |
| Cent | `EURUSDc` | `SymbolSuffix = "c"` |

**Example Configurations:**
```mql4
// HFM Standard Account - EURUSD
SymbolName = "EURUSD";
SymbolSuffix = "";

// HFM Pro Account - EURUSD
SymbolName = "EURUSD";
SymbolSuffix = ".pro";

// HFM Pro Account - GBPUSD
SymbolName = "GBPUSD";
SymbolSuffix = "m";
```

### Broker Time Configuration (Critical for HFM)

| Season | HFM Server Time | BrokerUTCOffsetHours |
|--------|-----------------|----------------------|
| Winter (Nov–Mar) | UTC+2 (EET) | `2` |
| Summer (Mar–Nov) | UTC+3 (EEST) | `3` |

**Set this correctly for your VPS/broker combination!** The EA converts broker time → UTC → NY time.

### Trading Cost Configuration

| Account Type | IncludeCommission | CommissionPerLot | Typical Spread (EURUSD) |
|--------------|-------------------|------------------|-------------------------|
| Standard | `false` | `0.0` | ~1.0–1.5 pips |
| Zero/Pro | `true` | `3.0–7.0` | ~0.1–0.5 pips |
| Cent | `false` | `0.0` | ~1.5–2.5 pips |

---

## Time Zone / DST (Both EAs)

Both EAs automatically detect New York EST/EDT transitions using US DST rules:
- **DST Start**: Second Sunday in March at 2:00 AM local
- **DST End**: First Sunday in November at 2:00 AM local

**MNQ_ORB_EA**: Assumes broker server time = UTC (hardcoded). Adjust `BrokerTimeToNYTime()` if different.

**HFM_ORB_EA**: Uses configurable `BrokerUTCOffsetHours` input. Set to match your broker's server time offset from UTC.

---

## Quick Start Checklist

### For MNQ Futures
- [ ] Copy `MNQ_ORB_EA.mq4` to Experts folder
- [ ] Compile in MetaEditor
- [ ] Add MNQ symbol to Market Watch (note exact name)
- [ ] Open M15 MNQ chart
- [ ] Attach EA, set `SymbolName` to your broker's MNQ symbol
- [ ] Configure risk settings
- [ ] Run Strategy Tester validation
- [ ] Demo trade 2+ weeks

### For HFM Forex
- [ ] Copy `HFM_ORB_EA.mq4` to Experts folder
- [ ] Compile in MetaEditor
- [ ] Add Forex symbol to Market Watch (note exact name with suffix)
- [ ] Open M15 Forex chart (e.g., EURUSD)
- [ ] Attach EA, configure:
  - [ ] `SymbolName` = base symbol (e.g., "EURUSD")
  - [ ] `SymbolSuffix` = your account suffix (e.g., ".pro")
  - [ ] `BrokerUTCOffsetHours` = 2 (winter) or 3 (summer)
  - [ ] `MaxSpread` = appropriate for account (30 pips standard, 10 pips pro)
  - [ ] `IncludeCommission` + `CommissionPerLot` for Pro/Zero accounts
  - [ ] Risk settings (FixedLot or RiskPercent)
- [ ] Run Strategy Tester validation
- [ ] Demo trade 2+ weeks

---

## Risk Disclaimer

**This is a trading algorithm. Past performance does not guarantee future results. Test thoroughly on demo before using with real capital. The author is not responsible for trading losses.**

Forex and futures trading involve substantial risk of loss and are not suitable for every investor. Only trade with risk capital you can afford to lose.

---

## Version History

| Version | Date | Description |
|---------|------|-------------|
| 1.00 | 2024 | Original MNQ_ORB_EA.mq4 |
| 2.00 | 2024 | HFM_ORB_EA.mq4 — Forex adaptation for HFM |

---

## Support Files Reference

| File | Purpose |
|------|---------|
| `ARCHITECTURE.md` | Technical architecture (MNQ version) |
| `STRATEGY_TESTER.md` | Backtesting setup guide |
| `DIAGNOSTIC.md` | Component testing guide |
| `VALIDATION.md` | Original requirements coverage |
| `ADAPTATION_SUMMARY.md` | Detailed change log for Forex adaptation |
| `FOREX_VALIDATION.md` | 59 Forex-specific test results |
| `REGRESSION_TEST_RESULTS.md` | 108 regression tests (100% pass) |
| `LIMITATIONS.md` | Known limitations & broker dependencies |