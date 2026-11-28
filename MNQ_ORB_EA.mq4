// +------------------------------------------------------------------+
// |                                              MNQ_ORB_EA.mq4      |
// |              MNQ Opening Range Breakout (ORB) Expert Advisor     |
// |                                                              MT4 |
// +------------------------------------------------------------------+
#property copyright "Metis_Strats"
#property link      ""
#property version   "1.00"
#property strict
#property indicator_chart_window

//+------------------------------------------------------------------+
//| Input Parameters                                                 |
//+------------------------------------------------------------------+
input group "=== Trading Symbol & Timeframe ==="
input string   SymbolName      = "MNQ1!";          // Trading symbol (e.g., MNQ1!)
input ENUM_TIMEFRAMES ChartTimeframe = PERIOD_M15; // Chart timeframe (must be M15)

input group "=== Strategy Settings ==="
input int      OpeningHourNY   = 9;                // Opening range start hour (NY time)
input int      OpeningMinuteNY = 15;               // Opening range start minute (NY time)
input int      ClosingHourNY   = 9;                // Opening range end hour (NY time)
input int      ClosingMinuteNY = 30;               // Opening range end minute (NY time)
input int      EMAPeriod       = 200;              // EMA period for trend filter
input int      MaxTradesPerDay = 1;                // Max trades per NY trading day
input double   TP_R_Multiple   = 0.5;              // Take Profit as multiple of R

input group "=== Risk Management ==="
input bool     UseFixedLot     = true;             // Use fixed lot size
input double   FixedLot        = 0.10;             // Fixed lot size
input double   RiskPercent     = 1.0;              // Risk % of equity per trade
input int      MaxSlippage     = 30;               // Maximum slippage (points)
input int      MaxSpread       = 30;               // Maximum spread (points)

input group "=== Magic Number ==="
input ulong    MagicNumber     = 123456;           // EA Magic Number

input group "=== Diagnostic Mode ==="
input bool     DiagnosticMode  = false;            // Enable diagnostic mode
input bool     DisableExecution= false;            // Disable actual order execution
input bool     VerboseLogging  = true;             // Verbose diagnostic logging

input group "=== Visualization ==="
input bool     ShowOpeningRange= true;             // Show opening range lines
input color    ORHighColor     = clrDodgerBlue;    // OR High line color
input color    ORLowColor      = clrOrangeRed;     // OR Low line color
input ENUM_LINE_STYLE ORLineStyle     = STYLE_DASH;// OR line style
input color    EMAColor        = clrGreen;         // 200 EMA color
input ENUM_LINE_STYLE EMALineStyle    = STYLE_SOLID;// EMA line style
input bool     ShowEntryMarkers= true;             // Show buy/sell entry markers
input color    BuyMarkerColor  = clrLime;          // Buy marker color
input color    SellMarkerColor = clrRed;           // Sell marker color
input color    SessionColor    = clrGray;          // Session boundary color
input bool     ShowStateLabel  = true;             // Show strategy state label
input color    StateColor      = clrAqua;          // State label color

//+------------------------------------------------------------------+
//| Global Variables                                                 |
//+------------------------------------------------------------------+
datetime       g_OR_Time = 0;                      // Time opening range was established
double         g_OR_High = 0;                      // Opening Range High
double         g_OR_Low  = 0;                      // Opening Range Low
bool           g_OR_Established = false;           // Flag: OR established
datetime       g_LastProcessedBar = 0;             // Last processed bar time
string         g_CurrentNYDate = "";               // Current NY trading date string
int            g_TradesToday = 0;                  // Trades executed today
int            g_EA_State = 0;                     // 0=Waiting for Range, 1=Range Established, 2=Waiting for Breakout, 3=Trade Executed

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

// Chart object name prefixes
const string PREFIX_OR      = "OR_";
const string PREFIX_EMA     = "EMA_";
const string PREFIX_SESSION = "SESSION_";
const string PREFIX_STATE   = "STATE_";
const string PREFIX_MARKER  = "MARKER_";

//+------------------------------------------------------------------+
//| Symbol info helper (MarketInfo-based for max compatibility)      |
//+------------------------------------------------------------------+
double GetSymbolPoint()
  {
   return MarketInfo(SymbolName, MODE_POINT);
  }

int GetSymbolDigits()
  {
   return (int)MarketInfo(SymbolName, MODE_DIGITS);
  }

double GetSymbolTickValue()
  {
   return MarketInfo(SymbolName, MODE_TICKVALUE);
  }

double GetSymbolTickSize()
  {
   return MarketInfo(SymbolName, MODE_TICKSIZE);
  }

double GetSymbolMinLot()
  {
   // MQL4 does not provide MODE_VOLUMEMIN; use conservative default
   return 0.01;
  }

double GetSymbolMaxLot()
  {
   // MQL4 does not provide MODE_VOLUMEMAX; use conservative default
   return 100.0;
  }

double GetSymbolLotStep()
  {
   // MQL4 does not provide MODE_VOLUMESTEP; use standard lot step
   return 0.01;
  }

long GetSymbolStopLevel()
  {
   return (long)MarketInfo(SymbolName, MODE_STOPLEVEL);
  }

int GetSymbolSpread()
  {
   return (int)MarketInfo(SymbolName, MODE_SPREAD);
  }

bool SymbolExists(string name)
  {
   return (MarketInfo(name, MODE_POINT) > 0);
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
      Print("ERROR: MNQ_ORB_EA must run on M15 timeframe. Current: ", TimeframeToString(tf));
      return(INIT_FAILED);
     }

   // Validate symbol availability
   if(!SymbolExists(SymbolName))
     {
      Print("ERROR: Symbol '", SymbolName, "' not found. Please add it to Market Watch.");
      return(INIT_FAILED);
     }

   // Guard: chart symbol must match configured symbol
   if(Symbol() != SymbolName)
     {
      Print("ERROR: Chart symbol '", Symbol(), "' does not match configured SymbolName '", SymbolName, "'.");
      Print("       Set SymbolName to the chart's symbol exactly, or attach the EA to the correct M15 chart.");
      return(INIT_FAILED);
     }

   // Restore persistent state
   RestorePersistentState();

   // Clear old chart objects
   ObjectsDeleteAll(0, PREFIX_OR);
   ObjectsDeleteAll(0, PREFIX_EMA);
   ObjectsDeleteAll(0, PREFIX_SESSION);
   ObjectsDeleteAll(0, PREFIX_STATE);
   ObjectsDeleteAll(0, PREFIX_MARKER);

   Print("=== MNQ ORB EA Initialized ===");
   Print("Symbol: ", SymbolName, " | Timeframe: M15 | Magic: ", MagicNumber);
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

   Print("=== MNQ ORB EA Deinitialized ===");
  }

//+------------------------------------------------------------------+
//| Expert Advisor tick function                                     |
//+------------------------------------------------------------------+
void OnTick()
  {
   // Verify we are on M15
   ENUM_TIMEFRAMES tf = Period();
   if(tf != PERIOD_M15) return;
   // Verify symbol matches
   if(Symbol() != SymbolName) return;

   // Get current time and convert to NY time
   datetime currentTime = TimeCurrent();
   datetime nyServerTime = BrokerTimeToNYTime(currentTime);
   MqlDateTime nyTime;
   TimeToStruct(nyServerTime, nyTime);

   // Check for new day reset
   CheckDailyReset(nyTime);

   // Process only completed candles (index 1)
   datetime lastBarTime = iTime(SymbolName, PERIOD_M15, 1);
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
   double point = GetSymbolPoint();

   double ema200 = iMA(SymbolName, PERIOD_M15, EMAPeriod, 0, MODE_EMA, PRICE_CLOSE, 1);

   double close  = iClose(SymbolName, PERIOD_M15, 1);
   double open   = iOpen(SymbolName, PERIOD_M15, 1);
   double high   = iHigh(SymbolName, PERIOD_M15, 1);
   double low    = iLow(SymbolName, PERIOD_M15, 1);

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
   bool isNYDST = IsNYDaylightSavingTime(brokerTime);
   int utcOffset = isNYDST ? -4 : -5; // NY: UTC-4 (EDT) or UTC-5 (EST)
   return brokerTime + utcOffset * 3600;
  }

//+------------------------------------------------------------------+
//| Check if New York is in daylight saving time                     |
//+------------------------------------------------------------------+
bool IsNYDaylightSavingTime(datetime brokerTime)
  {
   MqlDateTime dt;
   TimeToStruct(brokerTime, dt);
   int year = dt.year;

   // NY DST: Second Sunday in March to First Sunday in November
   datetime marchStart = FindNthWeekday(year, 3, 0, 2); // Sunday=0, 2nd occurrence
   datetime novemberEnd = FindNthWeekday(year, 11, 0, 1); // Sunday=0, 1st occurrence

   // Set to 2:00 AM local
   MqlDateTime startDT, endDT;
   TimeToStruct(marchStart, startDT);
   startDT.hour = 2;
   datetime startDST = StructToTime(startDT);

   TimeToStruct(novemberEnd, endDT);
   endDT.hour = 2;
   datetime endDST = StructToTime(endDT);

   return (brokerTime >= startDST && brokerTime < endDST);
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
   dt.mon      = month;  // MQL4 uses .mon not .month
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
   g_OR_High = iHigh(SymbolName, PERIOD_M15, 1);
   g_OR_Low  = iLow(SymbolName, PERIOD_M15, 1);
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
      tpPrice = NormalizeDouble(entryPrice + (slDistance * TP_R_Multiple), digits);
   else
      tpPrice = NormalizeDouble(entryPrice - (slDistance * TP_R_Multiple), digits);

   // Validate stop loss distance
   if(slDistance <= 0 || slDistance < point)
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

   // Normalize prices
   entryPrice = NormalizeDouble(entryPrice, digits);
   slPrice = NormalizeDouble(slPrice, digits);
   tpPrice = NormalizeDouble(tpPrice, digits);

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
   double spreadPoints = (double)spread * point;
   if(spreadPoints > MaxSpread * point)
     {
      Print("ERROR: Spread too high: ", DoubleToString(spreadPoints, digits),
            " > max: ", DoubleToString(MaxSpread * point, digits));
      return;
   }

   // Execute order
   Print("EXECUTING ", (type==OP_BUY?"BUY":"SELL"), " ",
         DoubleToString(lotSize, 2), " lots at ",
         DoubleToString(entryPrice, digits),
         " SL: ", DoubleToString(slPrice, digits),
         " TP: ", DoubleToString(tpPrice, digits));

   int ticket = OrderSend(SymbolName, type, lotSize, entryPrice, MaxSlippage, slPrice, tpPrice, "MNQ ORB", (int)MagicNumber, 0,
                          (type==OP_BUY ? clrLime : clrRed));

   if(ticket > 0)
     {
      g_TradesToday++;
      g_EA_State = 3;
      SavePersistentState();
      Print("ORDER EXECUTED. Ticket: ", ticket, " | Trades today: ", g_TradesToday, " / ", MaxTradesPerDay);

      g_Stats_TotalTrades++;
      g_Stats_TradeOpenTime = TimeCurrent();
      UpdateChartObjects();
     }
   else
     {
      Print("ORDER FAILED. Error: ", GetLastError());
      // Do NOT increment trade counter on failure
     }
  }

//+------------------------------------------------------------------+
//| Calculate lot size based on risk settings                        |
//+------------------------------------------------------------------+
double CalculateLotSize(int type, double entryPrice, double slPrice)
  {
   if(UseFixedLot) return FixedLot;

   double riskAmount = 0.0;
   double slDistance = MathAbs(entryPrice - slPrice);

   if(slDistance <= 0) return 0.0;

   double accountEquity = AccountInfoDouble(ACCOUNT_EQUITY);
   riskAmount = accountEquity * (RiskPercent / 100.0);

   double tickValue = GetSymbolTickValue();
   double tickSize  = GetSymbolTickSize();

   if(tickValue <= 0 || tickSize <= 0) return 0.0;

   double slInTicks = slDistance / tickSize;
   double riskPerLot = slInTicks * tickValue;

   if(riskPerLot <= 0) return 0.0;

   return NormalizeDouble(riskAmount / riskPerLot, 2);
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
   ObjectsDeleteAll(0, PREFIX_MARKER);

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
   double ema200 = iMA(SymbolName, PERIOD_M15, EMAPeriod, 0, MODE_EMA, PRICE_CLOSE, 0);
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
   GlobalVariableSet("MNQ_ORB_OR_Established", g_OR_Established ? "1" : "0");
   GlobalVariableSet("MNQ_ORB_OR_High", DoubleToString(g_OR_High, 8));
   GlobalVariableSet("MNQ_ORB_OR_Low", DoubleToString(g_OR_Low, 8));
   GlobalVariableSet("MNQ_ORB_OR_Time", TimeToString(g_OR_Time));
   GlobalVariableSet("MNQ_ORB_TradesToday", IntegerToString(g_TradesToday));
   GlobalVariableSet("MNQ_ORB_LastTradeDate", g_CurrentNYDate);
   GlobalVariableSet("MNQ_ORB_EA_State", IntegerToString(g_EA_State));
   GlobalVariableSet("MNQ_ORB_LastBar", TimeToString(g_LastProcessedBar));
  }

//+------------------------------------------------------------------+
//| Restore persistent state from global variables                   |
//+------------------------------------------------------------------+
void RestorePersistentState()
  {
   string val;
   val = GlobalVariableGet("MNQ_ORB_OR_Established");
   g_OR_Established = (val != "" && StringToInteger(val) == 1);

   val = GlobalVariableGet("MNQ_ORB_OR_High");
   g_OR_High = (val != "" ? StringToDouble(val) : 0);

   val = GlobalVariableGet("MNQ_ORB_OR_Low");
   g_OR_Low = (val != "" ? StringToDouble(val) : 0);

   val = GlobalVariableGet("MNQ_ORB_OR_Time");
   g_OR_Time = (val != "" ? StringToTime(val) : 0);

   val = GlobalVariableGet("MNQ_ORB_TradesToday");
   g_TradesToday = (val != "" ? StringToInteger(val) : 0);

   g_CurrentNYDate = GlobalVariableGet("MNQ_ORB_LastTradeDate");

   val = GlobalVariableGet("MNQ_ORB_EA_State");
   g_EA_State = (val != "" ? StringToInteger(val) : 0);

   val = GlobalVariableGet("MNQ_ORB_LastBar");
   g_LastProcessedBar = (val != "" ? StringToTime(val) : 0);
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
   return(0.0);
  }

//+------------------------------------------------------------------+
//| End of file                                                      |
//+------------------------------------------------------------------+