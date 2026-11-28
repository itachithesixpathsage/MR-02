// +------------------------------------------------------------------+
// |                                              HFM_ORB_EA.mq4      |
// |              HFM Forex Opening Range Breakout (ORB) Expert Advisor |
// |                                                              MT4 |
// +------------------------------------------------------------------+
#property copyright "Metis_Strats"
#property link      ""
#property version   "2.00"
#property strict
#property indicator_chart_window

//+------------------------------------------------------------------+
//| Input Parameters                                                 |
//+------------------------------------------------------------------+
input group "=== Trading Symbol & Timeframe ==="
input string   SymbolName      = "EURUSD";          // Trading symbol (e.g., EURUSD, EURUSD.pro, EURUSDm)
input string   SymbolSuffix    = "b";                // Broker symbol suffix (e.g., ".pro", "m", ".ecn")
input string   SymbolPrefix    = "";                // Broker symbol prefix (rare, e.g., "HFM_")
input ENUM_TIMEFRAMES ChartTimeframe = PERIOD_M15; // Chart timeframe (must be M15)

input group "=== Strategy Settings ==="
input int      OpeningHourNY   = 9;                 // Opening range start hour (NY time)
input int      OpeningMinuteNY = 15;                // Opening range start minute (NY time)
input int      ClosingHourNY   = 9;                 // Opening range end hour (NY time)
input int      ClosingMinuteNY = 30;                // Opening range end minute (NY time)
input int      EMAPeriod       = 200;               // EMA period for trend filter
input int      MaxTradesPerDay = 1;                 // Max trades per NY trading day
input double   TP_R_Multiple   = 0.5;               // Take Profit as multiple of R

input group "=== Risk Management ==="
input bool     UseFixedLot     = true;              // Use fixed lot size
input double   FixedLot        = 0.10;              // Fixed lot size
input double   RiskPercent     = 1.0;               // Risk % of equity per trade
input int      MaxSlippage     = 30;                // Maximum slippage (points)
input int      MaxSpread       = 30;                // Maximum spread (points)
input bool     UsePipSpreadFilter = true;           // Interpret MaxSpread as pips (true) or points (false)

input group "=== Broker Time Configuration ==="
input int      BrokerUTCOffsetHours = 0;            // Broker server time offset from UTC (e.g., +2, +3)
input bool     BrokerUsesDST   = false;             // Does broker observe DST? (affects session conversion)

input group "=== Trading Costs ==="
input bool     IncludeCommission   = false;         // Include commission in backtest costs
input double   CommissionPerLot    = 0.0;           // Commission per round-turn lot (account currency)
input bool     IncludeSwap         = false;         // Include swap in backtest costs

input group "=== Magic Number ==="
input ulong    MagicNumber     = 123456;            // EA Magic Number

input group "=== Diagnostic Mode ==="
input bool     DiagnosticMode  = false;             // Enable diagnostic mode
input bool     DisableExecution= false;             // Disable actual order execution
input bool     VerboseLogging  = true;              // Verbose diagnostic logging

input group "=== Visualization ==="
input bool     ShowOpeningRange= true;              // Show opening range lines
input color    ORHighColor     = clrDodgerBlue;     // OR High line color
input color    ORLowColor      = clrOrangeRed;      // OR Low line color
input ENUM_LINE_STYLE ORLineStyle     = STYLE_DASH; // OR line style
input color    EMAColor        = clrGreen;          // 200 EMA color
input ENUM_LINE_STYLE EMALineStyle    = STYLE_SOLID;// EMA line style
input bool     ShowEntryMarkers= true;              // Show buy/sell entry markers
input color    BuyMarkerColor  = clrLime;           // Buy marker color
input color    SellMarkerColor = clrRed;            // Sell marker color
input color    SessionColor    = clrGray;           // Session boundary color
input bool     ShowStateLabel  = true;              // Show strategy state label
input color    StateColor      = clrAqua;           // State label color

//+------------------------------------------------------------------+
//| Global Variables                                                 |
//+------------------------------------------------------------------+
datetime       g_OR_Time = 0;                       // Time opening range was established
double         g_OR_High = 0;                       // Opening Range High
double         g_OR_Low  = 0;                       // Opening Range Low
bool           g_OR_Established = false;            // Flag: OR established
datetime       g_LastProcessedBar = 0;              // Last processed bar time
string         g_CurrentNYDate = "";                // Current NY trading date string
int            g_TradesToday = 0;                   // Trades executed today
int            g_EA_State = 0;                      // 0=Waiting for Range, 1=Range Established, 2=Waiting for Breakout, 3=Trade Executed

// Symbol specifications (dynamically retrieved)
int            g_SymbolDigits = 0;
double         g_SymbolPoint = 0;
double         g_SymbolTickSize = 0;
double         g_SymbolTickValue = 0;
double         g_SymbolContractSize = 0;
double         g_SymbolMinLot = 0;
double         g_SymbolMaxLot = 0;
double         g_SymbolLotStep = 0;
long           g_SymbolStopLevel = 0;
long           g_SymbolFreezeLevel = 0;
int            g_SymbolTradeMode = 0;
bool           g_SymbolInitialized = false;

// Statistics (backtesting)
int            g_Stats_TotalTrades   = 0;
int            g_Stats_WinningTrades = 0;
int            g_Stats_LosingTrades  = 0;
int            g_Stats_ConsecutiveWins  = 0;
int            g_Stats_ConsecutiveLosses= 0;
int            g_Stats_MaxConsecutiveWins = 0;
int            g_Stats_MaxConsecutiveLosses = 0;
double         g_Stats_NetProfit     = 0.0;
double         g_Stats_GrossProfit   = 0.0;
double         g_Stats_GrossLoss     = 0.0;
double         g_Stats_MaxDrawdown   = 0.0;
double         g_Stats_PeakEquity    = 0.0;
datetime       g_Stats_TradeOpenTime = 0;
double         g_Stats_TotalRR       = 0.0;
int            g_Stats_RR_Count      = 0;
int            g_Stats_CurrentConsecutiveWins = 0;
int            g_Stats_CurrentConsecutiveLosses = 0;

// History-order tracking for statistics updates (prevents double-counting on restart)
int            g_LastHistoryCount = 0;

// Trading cost tracking
double         g_Stats_TotalSpreadCost = 0.0;
double         g_Stats_TotalCommission = 0.0;
double         g_Stats_TotalSlippageCost = 0.0;
double         g_Stats_TotalSwapCost = 0.0;

// Chart object name prefixes
const string PREFIX_OR      = "OR_";
const string PREFIX_EMA     = "EMA_";
const string PREFIX_SESSION = "SESSION_";
const string PREFIX_STATE   = "STATE_";
const string PREFIX_MARKER  = "MARKER_";

//+------------------------------------------------------------------+
//| Symbol info helper (dynamic retrieval)                           |
//+------------------------------------------------------------------+
bool InitializeSymbolInfo()
  {
   // Build full symbol name with prefix/suffix
   string fullSymbol = SymbolPrefix + SymbolName + SymbolSuffix;
   
   // Validate symbol exists
   if(MarketInfo(fullSymbol, MODE_POINT) <= 0)
     {
      Print("ERROR: Symbol '", fullSymbol, "' not found in Market Watch.");
      return false;
     }
   
   g_SymbolDigits     = (int)MarketInfo(fullSymbol, MODE_DIGITS);
   g_SymbolPoint      = MarketInfo(fullSymbol, MODE_POINT);
   g_SymbolTickSize   = MarketInfo(fullSymbol, MODE_TICKSIZE);
   g_SymbolTickValue  = MarketInfo(fullSymbol, MODE_TICKVALUE);
   g_SymbolContractSize = MarketInfo(fullSymbol, MODE_LOTSIZE);
   g_SymbolMinLot     = MarketInfo(fullSymbol, MODE_MINLOT);
   g_SymbolMaxLot     = MarketInfo(fullSymbol, MODE_MAXLOT);
   g_SymbolLotStep    = MarketInfo(fullSymbol, MODE_LOTSTEP);
   g_SymbolStopLevel  = (long)MarketInfo(fullSymbol, MODE_STOPLEVEL);
   g_SymbolFreezeLevel = (long)MarketInfo(fullSymbol, MODE_FREEZELEVEL);
   g_SymbolTradeMode  = (int)MarketInfo(fullSymbol, MODE_TRADEALLOWED);
   
   // Fallback defaults for older MT4 builds
   if(g_SymbolMinLot <= 0) g_SymbolMinLot = 0.01;
   if(g_SymbolMaxLot <= 0) g_SymbolMaxLot = 100.0;
   if(g_SymbolLotStep <= 0) g_SymbolLotStep = 0.01;
   
   g_SymbolInitialized = true;
   
   Print("=== Symbol Specifications ===");
   Print("Symbol: ", fullSymbol);
   Print("Digits: ", g_SymbolDigits);
   Print("Point: ", DoubleToString(g_SymbolPoint, 8));
   Print("Tick Size: ", DoubleToString(g_SymbolTickSize, 8));
   Print("Tick Value: ", DoubleToString(g_SymbolTickValue, 8));
   Print("Contract Size: ", DoubleToString(g_SymbolContractSize, 2));
   Print("Min Lot: ", DoubleToString(g_SymbolMinLot, 2));
   Print("Max Lot: ", DoubleToString(g_SymbolMaxLot, 2));
   Print("Lot Step: ", DoubleToString(g_SymbolLotStep, 2));
   Print("Stop Level: ", g_SymbolStopLevel, " points");
   Print("Freeze Level: ", g_SymbolFreezeLevel, " points");
   Print("Trade Mode: ", (g_SymbolTradeMode == 1 ? "Full" : (g_SymbolTradeMode == 2 ? "Long Only" : (g_SymbolTradeMode == 3 ? "Short Only" : "Closed"))));
   
   return true;
  }

//+------------------------------------------------------------------+
//| Diagnostic logging: symbol validation details                    |
//+------------------------------------------------------------------+
void PrintSymbolDiagnostics()
  {
   string fullSymbol = GetFullSymbolName();

   Print("=== Symbol Validation ===");
   Print("Chart symbol:      ", Symbol());
   Print("Configured symbol: ", SymbolName, SymbolSuffix);
   Print("Resolved symbol:   ", fullSymbol);
   Print("Environment:       ", (MQLInfoInteger(MQL_TESTER) == 1 ? "Strategy Tester" : "Live Terminal"));
   Print("Trade permission:  ", g_SymbolTradeMode, " (0=Closed, 1=Full, 2=Long Only, 3=Short Only)");
   Print("Point:             ", DoubleToString(g_SymbolPoint, 8));
   Print("Digits:            ", g_SymbolDigits);
   Print("Tick size:         ", DoubleToString(g_SymbolTickSize, 8));
   Print("Tick value:        ", DoubleToString(g_SymbolTickValue, 8));
   Print("Historical M15 bars:", iBars(fullSymbol, PERIOD_M15));
   Print("Historical M1 bars: ", iBars(fullSymbol, PERIOD_M1));
  }

string GetFullSymbolName()
  {
   return SymbolPrefix + SymbolName + SymbolSuffix;
  }

double GetSymbolPoint()
  {
   return g_SymbolPoint;
  }

int GetSymbolDigits()
  {
   return g_SymbolDigits;
  }

double GetSymbolTickValue()
  {
   return g_SymbolTickValue;
  }

double GetSymbolTickSize()
  {
   return g_SymbolTickSize;
  }

double GetSymbolContractSize()
  {
   return g_SymbolContractSize;
  }

double GetSymbolMinLot()
  {
   return g_SymbolMinLot;
  }

double GetSymbolMaxLot()
  {
   return g_SymbolMaxLot;
  }

double GetSymbolLotStep()
  {
   return g_SymbolLotStep;
  }

long GetSymbolStopLevel()
  {
   return g_SymbolStopLevel;
  }

long GetSymbolFreezeLevel()
  {
   return g_SymbolFreezeLevel;
  }

int GetSymbolSpread()
  {
   return (int)MarketInfo(GetFullSymbolName(), MODE_SPREAD);
  }

int GetSymbolTradeMode()
  {
   return g_SymbolTradeMode;
  }

bool IsSymbolTradeAllowed(int type)
  {
   // MODE_TRADEALLOWED: 1=full, 2=long only, 3=short only, 0=closed
   if(g_SymbolTradeMode == 1) return true;
   if(g_SymbolTradeMode == 2 && type == OP_BUY) return true;
   if(g_SymbolTradeMode == 3 && type == OP_SELL) return true;
   return false;
  }

//+------------------------------------------------------------------+
//| Pip/Point conversion utilities                                   |
//+------------------------------------------------------------------+
double PointsToPips(double points)
  {
   // For 3/5 digit brokers: 1 pip = 10 points
   // For 2/4 digit brokers: 1 pip = 1 point
   if(g_SymbolDigits == 3 || g_SymbolDigits == 5)
      return points / 10.0;
   return points;
  }

double PipsToPoints(double pips)
  {
   if(g_SymbolDigits == 3 || g_SymbolDigits == 5)
      return pips * 10.0;
   return pips;
  }

double NormalizePrice(double price)
  {
   return NormalizeDouble(price, g_SymbolDigits);
  }

//+------------------------------------------------------------------+
//| Convert points to price distance accounting for digits           |
//+------------------------------------------------------------------+
double PointsToPrice(int points)
  {
   return points * g_SymbolPoint;
  }

//+------------------------------------------------------------------+
//| Convert MaxSpread input (pips or points) to price distance       |
//+------------------------------------------------------------------+
double GetMaxSpreadPrice()
  {
   if(UsePipSpreadFilter)
     {
      // MaxSpread input is in pips, convert to points then price
      double maxSpreadPoints = PipsToPoints(MaxSpread);
      return maxSpreadPoints * g_SymbolPoint;
     }
   else
     {
      // MaxSpread input is in points
      return MaxSpread * g_SymbolPoint;
     }
  }

//+------------------------------------------------------------------+
//| Convert MaxSlippage input (points) to price distance             |
//+------------------------------------------------------------------+
double GetMaxSlippagePrice()
  {
   return MaxSlippage * g_SymbolPoint;
  }

//+------------------------------------------------------------------+
//| Expert Advisor initialization                                    |
//+------------------------------------------------------------------+
int OnInit()
  {
   // Validate timeframe
   ENUM_TIMEFRAMES tf = Period();
   if(tf != PERIOD_M15)
     {
      Print("ERROR: HFM_ORB_EA must run on M15 timeframe. Current: ", TimeframeToString(tf));
      return(INIT_FAILED);
     }

   // Guard: chart symbol must match configured/resolved symbol.
   // Prevents the EA from initializing on one symbol while configured for another.
   if(Symbol() != GetFullSymbolName())
     {
      Print("ERROR: Chart symbol '", Symbol(), "' does not match configured symbol '", GetFullSymbolName(), "'.");
      Print("       Set SymbolName/SymbolPrefix/SymbolSuffix to match the chart's symbol exactly,");
      Print("       or attach the EA to the correct M15 chart.");
      return(INIT_FAILED);
     }

   // Initialize symbol info (availability + contract specifications)
   if(!InitializeSymbolInfo())
     {
      return(INIT_FAILED);
     }

   // Diagnostic logging: symbol resolution, environment, permissions, specifications
   PrintSymbolDiagnostics();

   // Validate required historical data (fatal in all environments)
   int barsM15 = iBars(GetFullSymbolName(), PERIOD_M15);
   int barsM1  = iBars(GetFullSymbolName(), PERIOD_M1);
   Print("Historical data: M15 bars=", barsM15, ", M1 bars=", barsM1);
   if(barsM15 <= 0)
     {
      Print("ERROR: No historical M15 data available for symbol '", GetFullSymbolName(), "'.");
      Print("       Strategy Tester initialization requires M15 history for the configured symbol.");
      return(INIT_FAILED);
     }

   // Symbol availability vs execution permission:
   // - Symbol availability and specifications must be valid in every environment.
   // - MODE_TRADEALLOWED reflects LIVE trading permission and must not block
   //   Strategy Tester initialization; backtesting does not depend on live permissions.
   bool isTester     = (MQLInfoInteger(MQL_TESTER) == 1);
   bool tradeAllowed = IsSymbolTradeAllowed(OP_BUY) || IsSymbolTradeAllowed(OP_SELL);

   if(!tradeAllowed)
     {
      if(isTester)
        {
         Print("NOTE: Symbol '", GetFullSymbolName(), "' trade mode: ", g_SymbolTradeMode,
               " (0=Closed, 1=Full, 2=Long Only, 3=Short Only).");
         Print("      Strategy Tester detected: live trading permissions do not apply to backtesting.");
         Print("      Initialization continues; per-order permission checks remain for live trading.");
        }
      else
        {
         Print("ERROR: Symbol '", GetFullSymbolName(), "' is not available for trading (trade mode: ",
               g_SymbolTradeMode, ").");
         Print("       Live trading requires trade permission for at least one direction.");
         return(INIT_FAILED);
        }
     }

   // Restore persistent state
   RestorePersistentState();

   // Clear old chart objects
   ObjectsDeleteAll(0, PREFIX_OR);
   ObjectsDeleteAll(0, PREFIX_EMA);
   ObjectsDeleteAll(0, PREFIX_SESSION);
   ObjectsDeleteAll(0, PREFIX_STATE);
   ObjectsDeleteAll(0, PREFIX_MARKER);

   Print("=== HFM ORB EA Initialized ===");
   Print("Symbol: ", GetFullSymbolName(), " | Timeframe: M15 | Magic: ", MagicNumber);
   Print("Diagnostic Mode: ", (DiagnosticMode ? "ENABLED" : "DISABLED"));
   Print("Disable Execution: ", (DisableExecution ? "ENABLED" : "DISABLED"));
   Print("Persistent State - OR Established: ", (g_OR_Established ? "YES" : "NO"));
   Print("Trades Today: ", g_TradesToday, " / ", MaxTradesPerDay);

   return(INIT_SUCCEEDED);
  }

//+------------------------------------------------------------------+
//| Expert Advisor deinitialization                                  |
//+------------------------------------------------------------------+
void OnDeinit(const int reason)
  {
   SavePersistentState();

   ObjectsDeleteAll(0, PREFIX_OR);
   ObjectsDeleteAll(0, PREFIX_EMA);
   ObjectsDeleteAll(0, PREFIX_SESSION);
   ObjectsDeleteAll(0, PREFIX_STATE);
   ObjectsDeleteAll(0, PREFIX_MARKER);

   Print("=== HFM ORB EA Deinitialized ===");
  }

//+------------------------------------------------------------------+
//| Update trade statistics from closed history orders               |
//| Iterates newly-closed history orders for this EA's magic number  |
//| and symbol, updating win/loss, gross/net P&L, and drawdown.      |
//| Called on every tick; g_LastHistoryCount prevents double-count.  |
//+------------------------------------------------------------------+
void UpdateTradeStatistics()
  {
   int historyCount = OrdersHistoryTotal();
   if(historyCount <= g_LastHistoryCount)
      return;

   for(int i = g_LastHistoryCount; i < historyCount; i++)
     {
      if(!OrderSelect(i, SELECT_BY_POS, MODE_HISTORY))
         continue;

      // Only count this EA's closed market trades
      if(OrderMagicNumber() != MagicNumber)
         continue;
      if(OrderSymbol() != GetFullSymbolName())
         continue;
      if(OrderType() != OP_BUY && OrderType() != OP_SELL)
         continue;

      double profit = OrderProfit();

      if(profit > 0)
        {
         g_Stats_WinningTrades++;
         g_Stats_GrossProfit += profit;
        }
      else if(profit < 0)
        {
         g_Stats_LosingTrades++;
         g_Stats_GrossLoss += profit; // negative value accumulates as gross loss
        }

      g_Stats_NetProfit += profit;

      // Track peak equity and drawdown from current account equity
      double equity = AccountEquity();
      if(equity > g_Stats_PeakEquity)
         g_Stats_PeakEquity = equity;
      double drawdown = g_Stats_PeakEquity - equity;
      if(drawdown > g_Stats_MaxDrawdown)
         g_Stats_MaxDrawdown = drawdown;
     }

   g_LastHistoryCount = historyCount;
  }

//+------------------------------------------------------------------+
//| Expert Advisor tick function                                     |
//+------------------------------------------------------------------+
void OnTick()
  {
   // Update trade statistics from closed history orders (every tick)
   UpdateTradeStatistics();

   // Verify we are on M15
   ENUM_TIMEFRAMES tf = Period();
   if(tf != PERIOD_M15) return;
   // Verify symbol matches
   if(Symbol() != GetFullSymbolName()) return;

   // Get current time and convert to NY time
   datetime currentTime = TimeCurrent();
   datetime nyServerTime = BrokerTimeToNYTime(currentTime);
   MqlDateTime nyTime;
   TimeToStruct(nyServerTime, nyTime);

   // Check for new day reset
   CheckDailyReset(nyTime);

   // Process only completed candles (index 1)
   datetime lastBarTime = iTime(GetFullSymbolName(), PERIOD_M15, 1);
   if(lastBarTime == 0 || lastBarTime == g_LastProcessedBar)
      return; // No new completed candle

   g_LastProcessedBar = lastBarTime;

   if(VerboseLogging || DiagnosticMode)
      Print("New M15 candle closed at: ", TimeToString(lastBarTime), " | NY Time: ", TimeToString(nyServerTime));

   // --- Step 1: Establish Opening Range ---
   if(!g_OR_Established)
     {
      if(IsOpeningRangeCandle(lastBarTime, nyTime))
        {
         EstablishOpeningRange(lastBarTime);
         g_EA_State = 1; // Range Established
         SavePersistentState();
         UpdateChartObjects();
         Print("=== Opening Range Established ===");
         Print("OR High: ", DoubleToString(g_OR_High, GetSymbolDigits()));
         Print("OR Low:  ", DoubleToString(g_OR_Low, GetSymbolDigits()));
        }
      else
        {
         g_EA_State = 0; // Waiting for Range
         UpdateChartObjects();
        }
     }

   // If OR not yet established, cannot trade
   if(!g_OR_Established) return;

   g_EA_State = 2; // Waiting for Breakout

   // --- Step 2: Check daily trade limit ---
   if(g_TradesToday >= MaxTradesPerDay)
     {
      g_EA_State = 3; // Trade Executed (limit reached)
      UpdateChartObjects();
      return;
     }

   // --- Step 3: Detect breakout signals (completed candle only) ---
   int digits = GetSymbolDigits();

   double ema200 = iMA(GetFullSymbolName(), PERIOD_M15, EMAPeriod, 0, MODE_EMA, PRICE_CLOSE, 1);

   double close  = iClose(GetFullSymbolName(), PERIOD_M15, 1);
   double open   = iOpen(GetFullSymbolName(), PERIOD_M15, 1);
   double high   = iHigh(GetFullSymbolName(), PERIOD_M15, 1);
   double low    = iLow(GetFullSymbolName(), PERIOD_M15, 1);

   // Body close must be above/below range (not just wick)
   bool bullishBreakout = (close > g_OR_High) && (close > open);
   bool bearishBreakout = (close < g_OR_Low) && (close < open);

   // EMA filter
   bool aboveEMA = close > ema200;
   bool belowEMA = close < ema200;

   if(DiagnosticMode)
     {
      DiagnosticLogBreakout(close, open, high, low, ema200, g_OR_High, g_OR_Low,
                            bullishBreakout, bearishBreakout, aboveEMA, belowEMA);
     }

   // --- Long Entry ---
   if(bullishBreakout && aboveEMA && g_TradesToday < MaxTradesPerDay)
     {
      ExecuteTrade(OP_BUY, close, low, close, lastBarTime);
     }
   // --- Short Entry ---
   else if(bearishBreakout && belowEMA && g_TradesToday < MaxTradesPerDay)
     {
      ExecuteTrade(OP_SELL, close, high, close, lastBarTime);
     }

   UpdateChartObjects();
  }

//+------------------------------------------------------------------+
//| Convert broker server time to New York time                      |
//+------------------------------------------------------------------+
datetime BrokerTimeToNYTime(datetime brokerTime)
  {
   // Broker time to UTC
   datetime utcTime = brokerTime - BrokerUTCOffsetHours * 3600;
   
   // If broker uses DST, we need to account for it
   // This is a simplification - for accurate historical testing,
   // the broker's DST schedule would need to be known
   // For HFM, typically server time is UTC+2 (winter) / UTC+3 (summer)
   
   bool isNYDST = IsNYDaylightSavingTime(utcTime);
   int nyUTCOffset = isNYDST ? -4 : -5; // NY: UTC-4 (EDT) or UTC-5 (EST)
   
   return utcTime + nyUTCOffset * 3600;
  }

//+------------------------------------------------------------------+
//| Check if New York is in daylight saving time                     |
//+------------------------------------------------------------------+
bool IsNYDaylightSavingTime(datetime utcTime)
  {
   MqlDateTime dt;
   TimeToStruct(utcTime, dt);
   int year = dt.year;

   // NY DST: Second Sunday in March to First Sunday in November
   datetime marchStart = FindNthWeekday(year, 3, 0, 2); // Sunday=0, 2nd occurrence
   datetime novemberEnd = FindNthWeekday(year, 11, 0, 1); // Sunday=0, 1st occurrence

   // Set to 2:00 AM local (7:00 UTC in March, 6:00 UTC in November)
   MqlDateTime startDT, endDT;
   TimeToStruct(marchStart, startDT);
   startDT.hour = 7; // 2 AM EDT = 6 AM EST = 7 UTC (at transition)
   datetime startDST = StructToTime(startDT);

   TimeToStruct(novemberEnd, endDT);
   endDT.hour = 6; // 2 AM EST = 6 UTC (at transition)
   datetime endDST = StructToTime(endDT);

   return (utcTime >= startDST && utcTime < endDST);
  }

//+------------------------------------------------------------------+
//| Find Nth weekday of a month                                      |
//+------------------------------------------------------------------+
datetime FindNthWeekday(int year, int month, int weekday, int n)
  {
   // weekday: 0=Sunday ... 6=Saturday (MQL4 day_of_week)
   // n: 1=first, 2=second, etc.

   MqlDateTime dt;
   dt.year     = year;
   dt.mon      = month;
   dt.day      = 1;
   dt.hour     = 0;
   dt.min      = 0;
   dt.sec      = 0;
   datetime firstDay = StructToTime(dt);
   TimeToStruct(firstDay, dt);

   int firstWeekday = dt.day_of_week; // 0=Sunday ... 6=Saturday
   int daysToAdd = ((weekday - firstWeekday + 7) % 7) + (n - 1) * 7;
   dt.day += daysToAdd;
   return StructToTime(dt);
  }

//+------------------------------------------------------------------+
//| Check if current time is within opening range candle window      |
//+------------------------------------------------------------------+
bool IsOpeningRangeCandle(datetime barTime, MqlDateTime &nyTime)
  {
   datetime barNYTime = BrokerTimeToNYTime(barTime);
   MqlDateTime barNY;
   TimeToStruct(barNYTime, barNY);

   if(barNY.hour == OpeningHourNY &&
      barNY.min >= OpeningMinuteNY &&     // MQL4 uses .min not .minute
      barNY.min < ClosingMinuteNY)
      return true;

   return false;
  }

//+------------------------------------------------------------------+
//| Establish opening range from the identified candle               |
//+------------------------------------------------------------------+
void EstablishOpeningRange(datetime barTime)
  {
   g_OR_High = iHigh(GetFullSymbolName(), PERIOD_M15, 1);
   g_OR_Low  = iLow(GetFullSymbolName(), PERIOD_M15, 1);
   g_OR_Time = barTime;
   g_OR_Established = true;
   g_CurrentNYDate = TimeToString(BarTimeToNYDate(barTime), TIME_DATE);
  }

//+------------------------------------------------------------------+
//| Convert bar time to NY trading date                              |
//+------------------------------------------------------------------+
datetime BarTimeToNYDate(datetime barTime)
  {
   return BrokerTimeToNYTime(barTime);
  }

//+------------------------------------------------------------------+
//| Check daily reset at start of new NY trading day                 |
//+------------------------------------------------------------------+
void CheckDailyReset(MqlDateTime &nyTime)
  {
   string currentDate = TimeToString(StructToTime(nyTime), TIME_DATE);

   if(g_CurrentNYDate != currentDate)
     {
      g_CurrentNYDate = currentDate;
      g_TradesToday = 0;
      g_OR_Established = false;
      g_OR_High = 0;
      g_OR_Low = 0;
      g_OR_Time = 0;
      g_EA_State = 0;

      Print("=== New NY Trading Day: ", currentDate, " ===");
      Print("Daily trade counter reset. Opening range cleared.");

      SavePersistentState();
      UpdateChartObjects();
     }
  }

//+------------------------------------------------------------------+
//| Execute trade with validation                                    |
//+------------------------------------------------------------------+
void ExecuteTrade(int type, double entryPrice, double slPrice, double refPrice, datetime barTime)
  {
   if(DisableExecution)
     {
      Print("DIAGNOSTIC: Order execution disabled. Would execute ",
            (type==OP_BUY?"BUY":"SELL"), " at ",
            DoubleToString(entryPrice, GetSymbolDigits()));
      return;
     }

   int digits = GetSymbolDigits();
   double point = GetSymbolPoint();

   // Calculate TP based on 0.5R
   double slDistance = MathAbs(entryPrice - slPrice);
   double tpPrice = 0;
   if(type == OP_BUY)
      tpPrice = NormalizePrice(entryPrice + (slDistance * TP_R_Multiple));
   else
      tpPrice = NormalizePrice(entryPrice - (slDistance * TP_R_Multiple));

   // Validate stop loss distance (zero/invalid rejected; broker minimum enforced by stopsLevel below)
   if(slDistance <= 0)
     {
      Print("ERROR: Invalid stop loss distance: ", DoubleToString(slDistance, digits));
      return;
     }

   // Check broker minimum stop level
   long stopsLevel = GetSymbolStopLevel();
   double minStopLevel = (double)stopsLevel * point;
   if(slDistance < minStopLevel)
     {
      Print("ERROR: Stop loss too close. Required: ", DoubleToString(minStopLevel, digits),
            ", Calculated: ", DoubleToString(slDistance, digits));
      return;
   }

   // Check freeze level (for modifications, but good to validate)
   long freezeLevel = GetSymbolFreezeLevel();
   double minFreezeLevel = (double)freezeLevel * point;
   if(slDistance < minFreezeLevel && freezeLevel > 0)
     {
      Print("WARNING: Stop loss within freeze level. Freeze: ", DoubleToString(minFreezeLevel, digits),
            ", Calculated: ", DoubleToString(slDistance, digits));
     }

   // Normalize prices
   entryPrice = NormalizePrice(entryPrice);
   slPrice = NormalizePrice(slPrice);
   tpPrice = NormalizePrice(tpPrice);

   // Calculate lot size
   double lotSize = CalculateLotSize(type, entryPrice, slPrice);
   if(lotSize <= 0)
     {
      Print("ERROR: Invalid lot size calculated.");
      return;
   }

   // Validate lot size against broker constraints
   double minLot = GetSymbolMinLot();
   double maxLot = GetSymbolMaxLot();
   double lotStep = GetSymbolLotStep();

   if(lotSize < minLot) lotSize = minLot;
   if(lotSize > maxLot) lotSize = maxLot;
   lotSize = MathFloor(lotSize / lotStep) * lotStep;
   if(lotSize < minLot) lotSize = minLot;

   // Check spread filter
   int spread = GetSymbolSpread();
   double spreadPrice = (double)spread * point;
   double maxSpreadPrice = GetMaxSpreadPrice();
   if(spreadPrice > maxSpreadPrice)
     {
      Print("ERROR: Spread too high: ", DoubleToString(spreadPrice, digits),
            " > max: ", DoubleToString(maxSpreadPrice, digits),
            " (spread: ", spread, " points, max: ", (UsePipSpreadFilter ? MaxSpread + " pips" : MaxSpread + " points"), ")");
      return;
   }

   // Check trading permissions.
   // In the Strategy Tester, MODE_TRADEALLOWED reflects live-trade permission (often 0/Closed)
   // and must not block simulated order execution — backtests exist to evaluate strategy logic.
   // In live trading the permission check remains fully enforced.
   bool isTester = (MQLInfoInteger(MQL_TESTER) == 1);
   if(!isTester && !IsSymbolTradeAllowed(type))
     {
      Print("ERROR: Trading not allowed for this direction. Trade mode: ", g_SymbolTradeMode);
      return;
   }

   // Validate margin
   double marginRequired = MarketInfo(GetFullSymbolName(), MODE_MARGINREQUIRED) * lotSize;
   double freeMargin = AccountFreeMargin();
   if(marginRequired > freeMargin * 0.95) // Leave 5% buffer
     {
      Print("ERROR: Insufficient margin. Required: ", DoubleToString(marginRequired, 2),
            ", Free: ", DoubleToString(freeMargin, 2));
      return;
   }

   // Calculate trading costs for backtesting/diagnostics
   double spreadCost = spreadPrice * lotSize * GetSymbolContractSize();
   double commissionCost = IncludeCommission ? CommissionPerLot * lotSize : 0.0;
   double estimatedSlippageCost = GetMaxSlippagePrice() * lotSize * GetSymbolContractSize() * 0.5; // Assume half slippage on average

   // Execute order
   Print("EXECUTING ", (type==OP_BUY?"BUY":"SELL"), " ",
         DoubleToString(lotSize, 2), " lots at ",
         DoubleToString(entryPrice, digits),
         " SL: ", DoubleToString(slPrice, digits),
         " TP: ", DoubleToString(tpPrice, digits));
   Print("  Spread: ", spread, " points (", DoubleToString(spreadPrice, digits), ") | Commission: ", DoubleToString(commissionCost, 2));

   int ticket = OrderSend(GetFullSymbolName(), type, lotSize, entryPrice, MaxSlippage, slPrice, tpPrice, "HFM ORB", (int)MagicNumber, 0,
                          (type==OP_BUY ? clrLime : clrRed));

   if(ticket > 0)
     {
      g_TradesToday++;
      g_EA_State = 3;
      
      // Track trading costs
      g_Stats_TotalSpreadCost += spreadCost;
      g_Stats_TotalCommission += commissionCost;
      
      SavePersistentState();
      Print("ORDER EXECUTED. Ticket: ", ticket, " | Trades today: ", g_TradesToday, " / ", MaxTradesPerDay);

      g_Stats_TotalTrades++;
      g_Stats_TradeOpenTime = TimeCurrent();
      
      // Add entry marker
      if(ShowEntryMarkers)
        {
         AddEntryMarker(type, entryPrice, barTime);
        }
      
      UpdateChartObjects();
     }
   else
     {
      Print("ORDER FAILED. Error: ", GetLastError());
      // Do NOT increment trade counter on failure
     }
  }

//+------------------------------------------------------------------+
//| Calculate lot size based on risk settings (Forex-compatible)     |
//+------------------------------------------------------------------+
double CalculateLotSize(int type, double entryPrice, double slPrice)
  {
   if(UseFixedLot) return FixedLot;

   double riskAmount = 0.0;
   double slDistance = MathAbs(entryPrice - slPrice);

   if(slDistance <= 0) return 0.0;

   double accountEquity = AccountEquity();
   riskAmount = accountEquity * (RiskPercent / 100.0);

   // Forex position sizing: Risk = Lots * ContractSize * SL_Distance * TickValue / TickSize
   // Or equivalently: Risk = Lots * SL_Distance_in_Points * TickValue
   double tickValue = GetSymbolTickValue();
   double tickSize  = GetSymbolTickSize();

   if(tickValue <= 0 || tickSize <= 0) return 0.0;

   double slInTicks = slDistance / tickSize;
   double riskPerLot = slInTicks * tickValue;

   if(riskPerLot <= 0) return 0.0;

   double lotSize = riskAmount / riskPerLot;
   
   // Normalize to 2 decimal places for standard lot precision
   return NormalizeDouble(lotSize, 2);
  }

//+------------------------------------------------------------------+
//| Add entry marker to chart                                        |
//+------------------------------------------------------------------+
void AddEntryMarker(int type, double price, datetime time)
  {
   int chartID = 0;
   int subWindow = 0;
   string name = PREFIX_MARKER + IntegerToString(ObjectsTotal(chartID, 0, OBJ_ARROW)) + "_" + TimeToString(time);
   
   ObjectCreate(chartID, name, OBJ_ARROW, subWindow, time, price);
   ObjectSetInteger(0, name, OBJPROP_ARROWCODE, (type == OP_BUY ? 233 : 234)); // Up/Down arrow
   ObjectSetInteger(0, name, OBJPROP_COLOR, (type == OP_BUY ? (long)BuyMarkerColor : (long)SellMarkerColor));
   ObjectSetInteger(0, name, OBJPROP_WIDTH, 3);
   ObjectSetString(0, name, OBJPROP_TEXT, (type == OP_BUY ? "BUY" : "SELL") + " " + DoubleToString(price, GetSymbolDigits()));
  }

//+------------------------------------------------------------------+
//| Update chart visualization objects                               |
//+------------------------------------------------------------------+
void UpdateChartObjects()
  {
   if(!ShowOpeningRange && !ShowStateLabel && !ShowEntryMarkers) return;

   ObjectsDeleteAll(0, PREFIX_OR);
   ObjectsDeleteAll(0, PREFIX_EMA);
   ObjectsDeleteAll(0, PREFIX_SESSION);
   ObjectsDeleteAll(0, PREFIX_STATE);
   // Keep markers - only delete if explicitly needed

   int chartID = 0;
   int subWindow = 0;
   int digits = GetSymbolDigits();

   // Draw Opening Range High
   if(ShowOpeningRange && g_OR_Established)
     {
      string nameHigh = PREFIX_OR + "High";
      ObjectCreate(chartID, nameHigh, OBJ_HLINE, subWindow, 0, g_OR_High);
      ObjectSetInteger(0, nameHigh, OBJPROP_COLOR, (long)ORHighColor);
      ObjectSetInteger(0, nameHigh, OBJPROP_STYLE, (long)ORLineStyle);
      ObjectSetInteger(0, nameHigh, OBJPROP_WIDTH, 2);
      ObjectSetString(0, nameHigh, OBJPROP_TEXT, "OR High: " + DoubleToString(g_OR_High, digits));

      string nameLow = PREFIX_OR + "Low";
      ObjectCreate(chartID, nameLow, OBJ_HLINE, subWindow, 0, g_OR_Low);
      ObjectSetInteger(0, nameLow, OBJPROP_COLOR, (long)ORLowColor);
      ObjectSetInteger(0, nameLow, OBJPROP_STYLE, (long)ORLineStyle);
      ObjectSetInteger(0, nameLow, OBJPROP_WIDTH, 2);
      ObjectSetString(0, nameLow, OBJPROP_TEXT, "OR Low: " + DoubleToString(g_OR_Low, digits));
     }

   // Draw 200 EMA
   double ema200 = iMA(GetFullSymbolName(), PERIOD_M15, EMAPeriod, 0, MODE_EMA, PRICE_CLOSE, 0);
   string nameEMA = PREFIX_EMA + "200";
   ObjectCreate(chartID, nameEMA, OBJ_HLINE, subWindow, 0, ema200);
   ObjectSetInteger(0, nameEMA, OBJPROP_COLOR, (long)EMAColor);
   ObjectSetInteger(0, nameEMA, OBJPROP_STYLE, (long)EMALineStyle);
   ObjectSetInteger(0, nameEMA, OBJPROP_WIDTH, 1);
   ObjectSetString(0, nameEMA, OBJPROP_TEXT, "EMA200: " + DoubleToString(ema200, digits));

   // Show state label
   if(ShowStateLabel)
     {
      string stateText = "";
      switch(g_EA_State)
        {
         case 0: stateText = "WAITING FOR RANGE"; break;
         case 1: stateText = "RANGE ESTABLISHED"; break;
         case 2: stateText = "WAITING FOR BREAKOUT"; break;
         case 3: stateText = "TRADE EXECUTED"; break;
        }
      stateText += " | Trades Today: " + IntegerToString(g_TradesToday) + "/" + IntegerToString(MaxTradesPerDay);
      stateText += " | Spread: " + IntegerToString(GetSymbolSpread()) + " pts";

      string nameState = PREFIX_STATE + "Label";
      ObjectCreate(chartID, nameState, OBJ_LABEL, subWindow, 0, 0, 0);
      ObjectSetInteger(0, nameState, OBJPROP_CORNER, CORNER_LEFT_UPPER);
      ObjectSetInteger(0, nameState, OBJPROP_XDISTANCE, 10);
      ObjectSetInteger(0, nameState, OBJPROP_YDISTANCE, 30);
      ObjectSetInteger(0, nameState, OBJPROP_COLOR, StateColor);
      ObjectSetInteger(0, nameState, OBJPROP_FONTSIZE, 10);
      ObjectSetString(0, nameState, OBJPROP_TEXT, stateText);
     }
  }

//+------------------------------------------------------------------+
//| Diagnostic logging                                               |
//+------------------------------------------------------------------+
void DiagnosticLogBreakout(double close, double open, double high, double low,
                           double ema200, double orHigh, double orLow,
                           bool bullishBO, bool bearishBO, bool aboveEMA, bool belowEMA)
  {
   if(!DiagnosticMode) return;

   int digits = GetSymbolDigits();

   Print("=== DIAGNOSTIC: Breakout Analysis ===");
   Print("Time: ", TimeToString(TimeCurrent()));
   Print("Close: ", DoubleToString(close, digits),
         " | Open: ", DoubleToString(open, digits),
         " | High: ", DoubleToString(high, digits),
         " | Low: ", DoubleToString(low, digits));
   Print("OR High: ", DoubleToString(orHigh, digits),
         " | OR Low: ", DoubleToString(orLow, digits));
   Print("EMA200: ", DoubleToString(ema200, digits));
   Print("Bullish Breakout: ", (bullishBO ? "YES" : "NO"));
   Print("Bearish Breakout: ", (bearishBO ? "YES" : "NO"));
   Print("Close Above EMA: ", (aboveEMA ? "YES" : "NO"));
   Print("Close Below EMA: ", (belowEMA ? "YES" : "NO"));

   if(high > orHigh && close <= orHigh)
      Print("WICK PENETRATION: High pierced OR High but close did not. No signal.");
   if(low < orLow && close >= orLow)
      Print("WICK PENETRATION: Low pierced OR Low but close did not. No signal.");
  }

//+------------------------------------------------------------------+
//| Save persistent state to global variables                        |
//+------------------------------------------------------------------+
void SavePersistentState()
  {
   string prefix = "HFM_ORB_";
   GlobalVariableSet(prefix + "OR_Established", g_OR_Established ? "1" : "0");
   GlobalVariableSet(prefix + "OR_High", DoubleToString(g_OR_High, 8));
   GlobalVariableSet(prefix + "OR_Low", DoubleToString(g_OR_Low, 8));
   GlobalVariableSet(prefix + "OR_Time", TimeToString(g_OR_Time));
   GlobalVariableSet(prefix + "TradesToday", IntegerToString(g_TradesToday));
   GlobalVariableSet(prefix + "LastTradeDate", g_CurrentNYDate);
   GlobalVariableSet(prefix + "EA_State", IntegerToString(g_EA_State));
   GlobalVariableSet(prefix + "LastBar", TimeToString(g_LastProcessedBar));
   GlobalVariableSet(prefix + "LastHistoryCount", IntegerToString(g_LastHistoryCount));
   
   // Save statistics
   GlobalVariableSet(prefix + "Stats_TotalTrades", IntegerToString(g_Stats_TotalTrades));
   GlobalVariableSet(prefix + "Stats_WinningTrades", IntegerToString(g_Stats_WinningTrades));
   GlobalVariableSet(prefix + "Stats_LosingTrades", IntegerToString(g_Stats_LosingTrades));
   GlobalVariableSet(prefix + "Stats_NetProfit", DoubleToString(g_Stats_NetProfit, 2));
   GlobalVariableSet(prefix + "Stats_GrossProfit", DoubleToString(g_Stats_GrossProfit, 2));
   GlobalVariableSet(prefix + "Stats_GrossLoss", DoubleToString(g_Stats_GrossLoss, 2));
   GlobalVariableSet(prefix + "Stats_MaxDrawdown", DoubleToString(g_Stats_MaxDrawdown, 2));
   GlobalVariableSet(prefix + "Stats_PeakEquity", DoubleToString(g_Stats_PeakEquity, 2));
   GlobalVariableSet(prefix + "Stats_TotalSpreadCost", DoubleToString(g_Stats_TotalSpreadCost, 2));
   GlobalVariableSet(prefix + "Stats_TotalCommission", DoubleToString(g_Stats_TotalCommission, 2));
   GlobalVariableSet(prefix + "Stats_TotalSlippageCost", DoubleToString(g_Stats_TotalSlippageCost, 2));
   GlobalVariableSet(prefix + "Stats_TotalSwapCost", DoubleToString(g_Stats_TotalSwapCost, 2));
  }

//+------------------------------------------------------------------+
//| Restore persistent state from global variables                   |
//+------------------------------------------------------------------+
void RestorePersistentState()
  {
   string prefix = "HFM_ORB_";
   string val;
   
   val = GlobalVariableGet(prefix + "OR_Established");
   g_OR_Established = (val != "" && StringToInteger(val) == 1);

   val = GlobalVariableGet(prefix + "OR_High");
   g_OR_High = (val != "" ? StringToDouble(val) : 0);

   val = GlobalVariableGet(prefix + "OR_Low");
   g_OR_Low = (val != "" ? StringToDouble(val) : 0);

   val = GlobalVariableGet(prefix + "OR_Time");
   g_OR_Time = (val != "" ? StringToTime(val) : 0);

   val = GlobalVariableGet(prefix + "TradesToday");
   g_TradesToday = (val != "" ? StringToInteger(val) : 0);

   g_CurrentNYDate = GlobalVariableGet(prefix + "LastTradeDate");

   val = GlobalVariableGet(prefix + "EA_State");
   g_EA_State = (val != "" ? StringToInteger(val) : 0);

   val = GlobalVariableGet(prefix + "LastBar");
   g_LastProcessedBar = (val != "" ? StringToTime(val) : 0);

   val = GlobalVariableGet(prefix + "LastHistoryCount");
   g_LastHistoryCount = (val != "" ? StringToInteger(val) : 0);

   // Restore statistics
   val = GlobalVariableGet(prefix + "Stats_TotalTrades");
   g_Stats_TotalTrades = (val != "" ? StringToInteger(val) : 0);

   val = GlobalVariableGet(prefix + "Stats_WinningTrades");
   g_Stats_WinningTrades = (val != "" ? StringToInteger(val) : 0);

   val = GlobalVariableGet(prefix + "Stats_LosingTrades");
   g_Stats_LosingTrades = (val != "" ? StringToInteger(val) : 0);

   val = GlobalVariableGet(prefix + "Stats_NetProfit");
   g_Stats_NetProfit = (val != "" ? StringToDouble(val) : 0.0);

   val = GlobalVariableGet(prefix + "Stats_GrossProfit");
   g_Stats_GrossProfit = (val != "" ? StringToDouble(val) : 0.0);

   val = GlobalVariableGet(prefix + "Stats_GrossLoss");
   g_Stats_GrossLoss = (val != "" ? StringToDouble(val) : 0.0);

   val = GlobalVariableGet(prefix + "Stats_MaxDrawdown");
   g_Stats_MaxDrawdown = (val != "" ? StringToDouble(val) : 0.0);

   val = GlobalVariableGet(prefix + "Stats_PeakEquity");
   g_Stats_PeakEquity = (val != "" ? StringToDouble(val) : 0.0);

   val = GlobalVariableGet(prefix + "Stats_TotalSpreadCost");
   g_Stats_TotalSpreadCost = (val != "" ? StringToDouble(val) : 0.0);

   val = GlobalVariableGet(prefix + "Stats_TotalCommission");
   g_Stats_TotalCommission = (val != "" ? StringToDouble(val) : 0.0);

   val = GlobalVariableGet(prefix + "Stats_TotalSlippageCost");
   g_Stats_TotalSlippageCost = (val != "" ? StringToDouble(val) : 0.0);

   val = GlobalVariableGet(prefix + "Stats_TotalSwapCost");
   g_Stats_TotalSwapCost = (val != "" ? StringToDouble(val) : 0.0);
  }

//+------------------------------------------------------------------+
//| Helper: Timeframe to string                                      |
//+------------------------------------------------------------------+
string TimeframeToString(ENUM_TIMEFRAMES tf)
  {
   switch(tf)
     {
      case PERIOD_M1:  return "M1";
      case PERIOD_M5:  return "M5";
      case PERIOD_M15: return "M15";
      case PERIOD_M30: return "M30";
      case PERIOD_H1:  return "H1";
      case PERIOD_H4:  return "H4";
      case PERIOD_D1:  return "D1";
      default:         return "Unknown";
     }
  }

//+------------------------------------------------------------------+
//| OnTester (for Strategy Tester compatibility)                     |
//+------------------------------------------------------------------+
double OnTester()
  {
   // Return net profit for optimization
   // Can be customized for different optimization criteria
   return g_Stats_NetProfit;
  }

//+------------------------------------------------------------------+
//| End of file                                                      |
//+------------------------------------------------------------------+