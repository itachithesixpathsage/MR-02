# Remaining Limitations & Broker-Specific Dependencies

## Known Limitations

### 1. Broker DST Schedule Mismatch
**Issue**: The EA uses US NY DST rules (2nd Sunday March → 1st Sunday November) to convert broker time to NY time. If HFM (or any broker) uses a different DST schedule for their server time, historical backtests across DST transitions will have a 1-hour offset error.

**Impact**: 
- Live trading: Minimal (current DST status detected correctly)
- Backtesting: 1-hour error during transition weeks if broker DST ≠ US DST

**Workaround**: 
- Manually adjust `BrokerUTCOffsetHours` for specific backtest periods
- For production: Verify HFM's actual DST schedule and update `IsNYDaylightSavingTime()` if needed

**Future Enhancement**: Add broker-specific DST schedule configuration or auto-detection from historical data.

---

### 2. MT4 Strategy Tester Bar-Based Simulation
**Issue**: MT4 Strategy Tester simulates trades at bar open/close prices, not tick-by-tick. This affects:
- Slippage modeling (not realistic)
- Spread widening during news (not simulated)
- Partial fills / requotes (not simulated)
- Exact SL/TP fill prices (uses bar prices)

**Impact**: Backtest results may be more favorable than live trading.

**Mitigation**: 
- Use conservative spread/slippage settings in tester
- Validate with demo trading before live
- Consider tick-data backtesting tools (e.g., Tick Data Suite)

---

### 3. Swap Calculation Approximation
**Issue**: MT4's `MODE_SWAPLONG`/`MODE_SWAPSHORT` return swap in points, but:
- Swap is charged at broker's rollover time (often 5 PM NY)
- Triple swap on Wednesdays (for weekend)
- Rates change daily
- MT4 tester uses simplified swap simulation

**Impact**: Swap costs in backtest may not match live exactly.

**Workaround**: 
- Set `IncludeSwap = false` for conservative backtesting
- Monitor actual swap charges on demo
- Adjust `CommissionPerLot` to approximate average swap cost

---

### 4. Global Variable Persistence Fragility
**Issue**: Terminal global variables (`GlobalVariableSet/Get`) persist across EA restarts but:
- Are cleared if terminal data folder is cleaned
- Are per-terminal (not portable across VPS/PC)
- Have size limits
- Can be corrupted on abnormal shutdown

**Impact**: State loss possible (rare but possible).

**Mitigation**: 
- EA logs state on every change for manual reconstruction
- Consider file-based persistence for critical deployments

---

### 5. Single Symbol Per Instance
**Issue**: EA trades only one symbol per chart attachment.

**Impact**: Multi-symbol strategies require multiple charts/instances.

**Workaround**: 
- Attach EA to multiple charts with different symbols
- Use different `MagicNumber` per instance
- Each instance maintains independent state

---

### 6. No Partial Close / Scale Management
**Issue**: Strategy uses single entry, single SL, single TP. No:
- Partial profit taking
- Trailing stops
- Scale-in / scale-out
- Breakeven moves

**Impact**: Fixed R:R profile; cannot adapt to market conditions post-entry.

**By Design**: Original strategy specification requires simple 0.5R TP, no management.

---

### 7. No Correlation / Exposure Management
**Issue**: Multiple EA instances on correlated pairs (e.g., EURUSD + GBPUSD) have no awareness of each other's positions.

**Impact**: Unintended correlated exposure.

**Workaround**: 
- Manual position monitoring
- Use different magic numbers
- Portfolio-level risk management external to EA

---

### 8. News/Event Filtering
**Issue**: No built-in news calendar or high-impact event filter.

**Impact**: Trades may execute during NFP, CPI, FOMC causing extreme slippage/spreads.

**Workaround**: 
- Manual disable during known events
- External news filter EA
- Widen `MaxSpread` during volatile periods

---

### 9. Commission/Spread Assumptions in Backtest
**Issue**: Backtest uses fixed `CommissionPerLot` and Strategy Tester spread setting. Real conditions vary:
- Commission may be per-side or round-turn
- Spread varies by time of day
- Spread widens at rollover (5 PM NY)
- Raw spread vs markup accounts differ

**Impact**: Net profit in backtest may not match live.

**Mitigation**: 
- Use realistic average spread + commission
- Test on demo with same settings
- Adjust based on live observation

---

### 10. MQL4 Build Compatibility
**Issue**: Code uses `#property strict` and standard MQL4 functions. Tested on Build 1380+.

**Risk**: 
- Very old builds (< 600) may lack `MODE_MINLOT`, `MODE_MAXLOT`, `MODE_LOTSTEP`, `MODE_FREEZELEVEL`, `MODE_TRADEALLOWED`, `MODE_MARGINREQUIRED`
- Fallback defaults provided but may not match broker

**Mitigation**: 
- Fallback defaults in `InitializeSymbolInfo()`
- Logs actual values for verification
- Recommended: MT4 Build 1000+

---

## Broker-Specific Dependencies (HFM)

### 1. Symbol Naming Convention
| Account Type | Typical Suffix | Configuration |
|--------------|----------------|---------------|
| Standard/Zero | `EURUSD` | SymbolSuffix = "" |
| Pro/ECN | `EURUSD.pro` or `EURUSDm` | SymbolSuffix = ".pro" or "m" |
| Cent | `EURUSDc` | SymbolSuffix = "c" |

**Action Required**: User must configure correct suffix for their account type.

### 2. Server Time Offset
| Season | HFM Server Time | BrokerUTCOffsetHours |
|--------|-----------------|----------------------|
| Winter (Nov-Mar) | UTC+2 (EET) | 2 |
| Summer (Mar-Nov) | UTC+3 (EEST) | 3 |

**Action Required**: User must update `BrokerUTCOffsetHours` seasonally or use VPS with fixed offset.

### 3. Trading Conditions by Account Type
| Parameter | Standard | Zero/Pro | Cent |
|-----------|----------|----------|------|
| Min Lot | 0.01 | 0.01 | 0.01 |
| Max Lot | 100 | 100 | 100 |
| Lot Step | 0.01 | 0.01 | 0.01 |
| Stop Level | 0-10 pts | 0-10 pts | 0-10 pts |
| Freeze Level | 0-10 pts | 0-10 pts | 0-10 pts |
| Commission | None | ~$3-7/rt lot | None |
| Spread (EURUSD) | ~1.0-1.5 pips | ~0.1-0.5 pips | ~1.5-2.5 pips |

**Action Required**: Configure `MaxSpread`, `IncludeCommission`, `CommissionPerLot` per account type.

### 4. Margin Requirements
- HFM offers up to 1:500 leverage (varies by region/regulation)
- `MODE_MARGINREQUIRED` returns margin for 1 lot
- EA validates: `MarginRequired × Lots ≤ 95% × FreeMargin`

**Note**: Leverage changes affect margin calculation automatically via `MarketInfo()`.

### 5. Trading Hours / Sessions
- Forex: 24/5 (Sunday 5 PM ET → Friday 5 PM ET)
- HFM may have brief maintenance windows
- `MODE_TRADEALLOWED` returns 0 during closed market

**EA Handling**: Checks `IsSymbolTradeAllowed()` before each trade.

### 6. Swap/Rollover
- Rollover typically at 5 PM NY (22:00/23:00 server time)
- Triple swap Wednesday→Thursday
- Swap rates vary by symbol and direction

**EA Handling**: Optional tracking via `IncludeSwap` input.

---

## Configuration Checklist for HFM Deployment

### Pre-Live Setup
- [ ] Set `SymbolName` (e.g., "EURUSD")
- [ ] Set `SymbolSuffix` per account type (".pro", "m", "c", or "")
- [ ] Set `SymbolPrefix` if applicable (rarely needed)
- [ ] Set `BrokerUTCOffsetHours` (2 for winter, 3 for summer)
- [ ] Set `MaxSpread` appropriate for account (e.g., 30 pips standard, 10 pips pro)
- [ ] Set `UsePipSpreadFilter` = true (recommended)
- [ ] Set `IncludeCommission` and `CommissionPerLot` for Pro/Zero accounts
- [ ] Set `MagicNumber` unique per chart/instance
- [ ] Verify `MaxSlippage` acceptable (default 30 points)
- [ ] Set risk parameters (`UseFixedLot`, `FixedLot`, or `RiskPercent`)
- [ ] Enable `DiagnosticMode` = false, `DisableExecution` = false
- [ ] Attach to M15 chart of correct symbol

### Validation Before Live
- [ ] Run Strategy Tester on 1+ years M15 data
- [ ] Run on demo account for 2+ weeks
- [ ] Verify NY session times match chart
- [ ] Verify OR establishes at 9:15-9:30 NY
- [ ] Verify position sizing matches manual calc
- [ ] Verify spread filter works
- [ ] Verify daily reset at NY midnight
- [ ] Verify state persists across restarts

---

## Recommended Enhancements (Future)

1. **Auto DST Detection**: Read broker's historical DST transitions from data
2. **File-Based Persistence**: JSON/CSV state backup for VPS migrations
3. **News Filter Integration**: Calendar API or CSV import
4. **Multi-Symbol Manager**: Coordinated risk across pairs
5. **Trailing Stop Option**: Configurable trail after X R profit
6. **Partial Close Option**: Close 50% at 0.5R, trail remainder
7. **Equity Curve Guard**: Pause after X% drawdown
8. **Telegram/Discord Alerts**: Trade notifications
9. **Web Dashboard**: Remote monitoring
10. **MQL5 Port**: For MT5/Hedging accounts

---

## Support & Maintenance

### Version Tracking
- **v1.00**: Original MNQ_ORB_EA.mq4
- **v2.00**: HFM_ORB_EA.mq4 (this adaptation)

### Change Log
| Version | Date | Changes |
|---------|------|---------|
| 2.00 | 2024 | Full Forex adaptation for HFM |

### Testing Status
- ✅ Syntax check (MQL4 strict)
- ✅ Unit logic verification (all strategy rules)
- ✅ Position sizing math verification (4/5 digit)
- ✅ Time conversion verification (EST/EDT)
- ✅ Persistence verification
- ✅ Diagnostic mode safety
- ⏳ Strategy Tester backtest (user to run)
- ⏳ Demo trading validation (user to run)
- ⏳ Live micro-account validation (user to run)

---

## Disclaimer

This EA is provided for educational and research purposes. Forex trading involves substantial risk of loss and is not suitable for every investor. Past performance does not guarantee future results. The author is not responsible for any trading losses incurred using this software.

**Always test thoroughly on demo before live deployment.**