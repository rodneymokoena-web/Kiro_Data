//+------------------------------------------------------------------+
//|                                              8p_15m_sweep_EA.mq5 |
//|  8p 15m Sweep - MT5 Expert Advisor                               |
//|                                                                  |
//|  Rules (short shown, long is the mirror):                        |
//|  1. At 20:00 NY take the most recent 15m swing high / low formed |
//|     before 20:00.                                                |
//|  2. 20:00-22:00 NY, on M1: a wick above the 15m high = sweep.    |
//|  3. MSS level = lowest low between two 1m swing highs after the  |
//|     sweep extreme (the low coming from a swing high). MSS = M1   |
//|     close below it, with the break leg trading below the 15m high|
//|  4a. MSS inside the range: entry zone = OB / FVG / breaker on    |
//|     the break leg nearest the 15m high; fill only after any M1   |
//|     close back below the 15m high.                               |
//|  4b. MSS outside the range: wait for an M1 close below the 15m   |
//|     high, mark all leg FVGs, enter on the one nearest price; if  |
//|     no retest and a new FVG forms after the close, move the      |
//|     entry once to that FVG.                                      |
//|  5. Stop beyond the sweep extreme + buffer, target = R multiple. |
//+------------------------------------------------------------------+
#property copyright "8p 15m Sweep"
#property version   "1.00"
#property strict

#include <Trade\Trade.mqh>
CTrade trade;

//--- inputs
input bool   InpShowStats     = true;   // Show stats table (chart comment)

input group "Session (New York time)"
input int    InpServerMinusNY = 7;      // Server time minus New York time, hours (Pepperstone & most NY-close brokers = 7)
input int    InpWinStart      = 2000;   // Gold: Entry window start, NY HHMM
input int    InpWinEnd        = 2345;   // Gold: Entry window end, NY HHMM
input int    InpLvlEnd        = 2200;   // Gold: 15m level lines extend until, NY HHMM

input group "15m levels"
input int    InpPivLen15      = 1;      // Gold: 15m swing length (bars before it)

input group "1m structure"
input int    InpPivLen1       = 1;      // Gold: 1m swing pivot length (bars each side)
enum ENUM_ZONE { ZONE_OB=0, ZONE_FVG=1, ZONE_BREAKER=2, ZONE_NEAREST=3 };
input ENUM_ZONE InpZoneMode   = ZONE_NEAREST; // Gold: Entry zone (MSS inside range)
enum ENUM_FILL { FILL_EDGE=0, FILL_MID=1 };
input ENUM_FILL InpFillMode   = FILL_EDGE;  // Gold: Entry fill at: zone edge or zone 50%
input bool   InpNeedClosure   = true;   // Gold: Wait for close back inside the 15m range before the entry can fill
input bool   InpFvgBefore     = true;    // Gold: FVG formed before the MSS break (on the break leg) can be the entry zone
input bool   InpFvgAfter      = true;   // Gold: FVG formed after the MSS break can be the entry zone (see notes in the Pine tooltip)
input int    InpMaxWait       = 120;    // Gold: Cancel setup if no fill after N bars

input group "Risk"
input double InpRR            = 3.0;    // Gold: Target (R multiple)
input double InpBufAtr        = 0.25;  // Gold: Stop buffer (x ATR14, M1)
input double InpBeAtR         = 0.0;    // Gold: Move stop to breakeven after X R (0 = off)
enum ENUM_SIZE { SIZE_RISK=0, SIZE_FIXED=1 };
input ENUM_SIZE InpSizeMode   = SIZE_RISK; // Position size
input double InpRiskPct       = 1.0;    // Risk % of equity per trade
input double InpFixedLots     = 0.10;   // Fixed lots
input long   InpMagic         = 815150; // Magic number

input group "Target"
enum ENUM_TGT { TGT_FIXED=0, TGT_SESSION=1, TGT_4H=2 };
enum ENUM_TGTFB { TGTFB_FIXED=0, TGTFB_SKIP=1 };
input ENUM_TGT   InpTgtMode     = TGT_FIXED;   // Gold: Target: fixed R or previous session/killzone high-low
input bool       InpKz0On      = true;        // Killzone Asia
input int        InpKz0S       = 2000;     // Asia start, NY HHMM
input int        InpKz0E       = 2400;     // Asia end, NY HHMM (2400 = midnight)
input bool       InpKz1On      = true;        // Killzone London open
input int        InpKz1S       = 200;      // London open start, NY HHMM
input int        InpKz1E       = 500;      // London open end, NY HHMM (2400 = midnight)
input bool       InpKz2On      = true;        // Killzone New York AM
input int        InpKz2S       = 700;      // New York AM start, NY HHMM
input int        InpKz2E       = 1000;     // New York AM end, NY HHMM (2400 = midnight)
input bool       InpKz3On      = true;        // Killzone London close
input int        InpKz3S       = 1000;     // London close start, NY HHMM
input int        InpKz3E       = 1200;     // London close end, NY HHMM (2400 = midnight)
input bool       InpKz4On      = true;        // Killzone New York PM
input int        InpKz4S       = 1330;     // New York PM start, NY HHMM
input int        InpKz4E       = 1600;     // New York PM end, NY HHMM (2400 = midnight)
input bool       InpKz5On      = true;        // Killzone New York AM 09:30
input int        InpKz5S       = 930;      // New York AM 09:30 start, NY HHMM
input int        InpKz5E       = 1100;     // New York AM 09:30 end, NY HHMM (2400 = midnight)
input bool       InpKz6On      = true;        // Killzone New York lunch
input int        InpKz6S       = 1200;     // New York lunch start, NY HHMM
input int        InpKz6E       = 1300;     // New York lunch end, NY HHMM (2400 = midnight)
input double     InpTgtMinR     = 2.0;         // Gold: Session / 4H target: minimum R
input bool       InpT4FVG       = true;        // Gold: 4H target: include 4H FVGs
input bool       InpT4OB        = true;        // Gold: 4H target: include 4H order blocks
input int        InpT4Days      = 10;           // Gold: 4H target: look back (days)
input int        InpTgtLookH    = 48;          // Gold: Session target: look back (hours)
input ENUM_TGTFB InpTgtFallback = TGTFB_FIXED; // Gold: If no session level qualifies
input bool       InpShowKZ      = true;         // Gold: Show sessions / killzones on chart
input bool       InpExtendKZ    = true;        // Extend session highs/lows until touched

input group "Partial take profit"
input bool   InpPartOn        = false;  // Gold: Partial take profit
input double InpPartAt        = 50.0;   // Gold: Partial at % of the distance to target (50 = halfway)
input double InpPartSize      = 50.0;   // Gold: Close % of position at the partial

input group "Settings set (Gold = the inputs above, Nasdaq = below)"
enum ENUM_PRESET { PRESET_AUTO=0, PRESET_GOLD=1, PRESET_NASDAQ=2 };
input ENUM_PRESET InpPreset = PRESET_AUTO;  // Settings set (Auto: Nasdaq on NAS100 / US100 / USTEC / NDX / NQ symbols, Gold otherwise)
input int InpN_WinStart = 2000;  // Nasdaq: Entry window start, NY HHMM
input int InpN_WinEnd = 2345;  // Nasdaq: Entry window end, NY HHMM
input int InpN_LvlEnd = 2200;  // Nasdaq: 15m level lines extend until, NY HHMM
input int InpN_PivLen15 = 1;  // Nasdaq: 15m swing length (bars before it)
input int InpN_PivLen1 = 1;  // Nasdaq: 1m swing pivot length (bars each side)
input ENUM_ZONE InpN_ZoneMode = ZONE_OB;  // Nasdaq: Entry zone (MSS inside range)
input ENUM_FILL InpN_FillMode = FILL_MID;  // Nasdaq: Entry fill at: zone edge or zone 50%
input bool InpN_NeedClosure = false;  // Nasdaq: Wait for close back inside the 15m range before the entry can fill
input bool InpN_FvgBefore = false;  // Nasdaq: FVG formed before the MSS break (on the break leg) can be the entry zone
input bool InpN_FvgAfter = false;  // Nasdaq: FVG formed after the MSS break can be the entry zone (see notes in the Pine tooltip)
input int InpN_MaxWait = 120;  // Nasdaq: Cancel setup if no fill after N bars
input double InpN_RR = 3.0;  // Nasdaq: Target (R multiple)
input double InpN_BufAtr = 0.0;  // Nasdaq: Stop buffer (x ATR14, M1)
input double InpN_BeAtR = 0.0;  // Nasdaq: Move stop to breakeven after X R (0 = off)
input ENUM_TGT InpN_TgtMode = TGT_4H;  // Nasdaq: Target: fixed R or previous session/killzone high-low
input double InpN_TgtMinR = 1.5;  // Nasdaq: Session / 4H target: minimum R
input bool InpN_T4FVG = true;  // Nasdaq: 4H target: include 4H FVGs
input bool InpN_T4OB = true;  // Nasdaq: 4H target: include 4H order blocks
input int InpN_T4Days = 10;  // Nasdaq: 4H target: look back (days)
input int InpN_TgtLookH = 48;  // Nasdaq: Session target: look back (hours)
input ENUM_TGTFB InpN_TgtFallback = TGTFB_FIXED;  // Nasdaq: If no session level qualifies
input bool InpN_PartOn = false;  // Nasdaq: Partial take profit
input double InpN_PartAt = 50.0;  // Nasdaq: Partial at % of the distance to target (50 = halfway)
input double InpN_PartSize = 50.0;  // Nasdaq: Close % of position at the partial

input bool       InpN_ShowKZ    = true;        // Nasdaq: Show sessions / killzones on chart

input group "Alerts"
input bool   InpAlertSweep    = true;   // Alert on 15m high/low sweep
input bool   InpAlertLimit    = true;   // Alert when a limit order is placed / moved
input bool   InpAlertPopup    = true;   // Pop-up alert in the terminal
input bool   InpAlertPush     = true;   // Push notification to MT5 mobile (set MetaQuotes ID in Tools > Options > Notifications)
input bool   InpAlertEmail    = true;   // Email (set up in Tools > Options > Email)

input group "Display"
input bool   InpDraw          = true;   // Draw levels, zones and MSS

//--- active settings (Gold or Nasdaq set), chosen in OnInit
string setName = "Gold";
bool       aShowKZ;
int aWinStart;
int aWinEnd;
int aLvlEnd;
int aPivLen15;
int aPivLen1;
ENUM_ZONE aZoneMode;
ENUM_FILL aFillMode;
bool aNeedClosure;
bool aFvgBefore;
bool aFvgAfter;
int aMaxWait;
double aRR;
double aBufAtr;
double aBeAtR;
ENUM_TGT aTgtMode;
double aTgtMinR;
bool aT4FVG;
bool aT4OB;
int aT4Days;
int aTgtLookH;
ENUM_TGTFB aTgtFallback;
bool aPartOn;
double aPartAt;
double aPartSize;

bool SymbolIsNasdaq()
{
   string u = _Symbol;
   StringToUpper(u);
   return StringFind(u, "NAS") >= 0 || StringFind(u, "US100") >= 0 || StringFind(u, "USTEC") >= 0 ||
          StringFind(u, "NDX") >= 0 || StringFind(u, "NQ") == 0;
}

void ApplySettingsSet()
{
   bool nas = InpPreset == PRESET_NASDAQ || (InpPreset == PRESET_AUTO && SymbolIsNasdaq());
   setName = nas ? "Nasdaq" : "Gold";
   aWinStart = nas ? InpN_WinStart : InpWinStart;
   aWinEnd = nas ? InpN_WinEnd : InpWinEnd;
   aLvlEnd = nas ? InpN_LvlEnd : InpLvlEnd;
   aPivLen15 = nas ? InpN_PivLen15 : InpPivLen15;
   aPivLen1 = nas ? InpN_PivLen1 : InpPivLen1;
   aZoneMode = nas ? InpN_ZoneMode : InpZoneMode;
   aFillMode = nas ? InpN_FillMode : InpFillMode;
   aNeedClosure = nas ? InpN_NeedClosure : InpNeedClosure;
   aFvgBefore = nas ? InpN_FvgBefore : InpFvgBefore;
   aFvgAfter = nas ? InpN_FvgAfter : InpFvgAfter;
   aMaxWait = nas ? InpN_MaxWait : InpMaxWait;
   aRR = nas ? InpN_RR : InpRR;
   aBufAtr = nas ? InpN_BufAtr : InpBufAtr;
   aBeAtR = nas ? InpN_BeAtR : InpBeAtR;
   aTgtMode = nas ? InpN_TgtMode : InpTgtMode;
   aTgtMinR = nas ? InpN_TgtMinR : InpTgtMinR;
   aT4FVG = nas ? InpN_T4FVG : InpT4FVG;
   aT4OB = nas ? InpN_T4OB : InpT4OB;
   aT4Days = nas ? InpN_T4Days : InpT4Days;
   aTgtLookH = nas ? InpN_TgtLookH : InpTgtLookH;
   aTgtFallback = nas ? InpN_TgtFallback : InpTgtFallback;
   aPartOn = nas ? InpN_PartOn : InpPartOn;
   aPartAt = nas ? InpN_PartAt : InpPartAt;
   aPartSize = nas ? InpN_PartSize : InpPartSize;
   aShowKZ = nas ? InpN_ShowKZ : InpShowKZ;
}

//--- constants
#define NBARS 1000
#define PFX   "8p15m_"

//--- M1 rates, series: r[0] = last CLOSED M1 bar
MqlRates r[];

//--- session / levels
datetime lastBarT   = 0;
bool     prevInWin  = false;
datetime winEndSrv  = 0;
bool     haveLevels = false;
double   rngH = 0, rngL = 0;

//--- state machine: 0 idle, 1 swept, 2 armed (zone set), 3 in trade, 4 MSS outside range
int      state      = 0;
int      dir        = 0;        // +1 long, -1 short
double   extreme    = 0;
datetime extremeT   = 0;
datetime lastHT     = 0;        // last swing high (short) / low (long) since the extreme
bool     haveSwing  = false;
double   swingLvl   = 0;
datetime swingT     = 0;
datetime legStartT  = 0;
datetime closureT   = 0;
bool     haveClosure= false;
bool     legScanned = false;
bool     lateAllowed= false;
bool     rangeClosed= false;
int      waited     = 0;
double   entryPx = 0, stopPx = 0, tpPx = 0;
string   zoneName   = "";
string   tradeZone  = "";
datetime armedT     = 0;        // when the current zone was set

//--- open trade
ulong    posTicket  = 0;
double   fillPx     = 0;
double   riskPts    = 0;
bool     beMoved    = false;
bool     partDone   = false;
bool     aftNear    = false;   // one-shot: an FVG forming after the MSS may replace the zone if nearer the MSS level
datetime mssBarT    = 0;
double   zoneTop = 0, zoneBot = 0;
double   partPx     = 0;

//--- stats (R)
int      nSetups = 0, nWin = 0, nLoss = 0, nBE = 0;
int      exTP = 0, exSL = 0, exBE = 0;   // final exit type: target / original stop / stop at breakeven
double   netR = 0, peakR = 0, maxDD = 0;

int      objN = 0;

//+------------------------------------------------------------------+
int OnInit()
{
   ApplySettingsSet();
   trade.SetExpertMagicNumber(InpMagic);
   trade.SetTypeFillingBySymbol(_Symbol);
   ArraySetAsSeries(r, true);
   return(INIT_SUCCEEDED);
}

void OnDeinit(const int reason)
{
   Comment("");
}

//+------------------------------------------------------------------+
//| helpers                                                          |
//+------------------------------------------------------------------+
int NYMinutes(datetime srv)
{
   datetime ny = srv - InpServerMinusNY * 3600;
   return (int)(((long)ny % 86400) / 60);
}

int HHMMtoMin(int hhmm) { return (hhmm / 100) * 60 + (hhmm % 100); }

bool InWindow(datetime srv)
{
   int m = NYMinutes(srv), a = HHMMtoMin(aWinStart), b = HHMMtoMin(aWinEnd);
   if(a < b) return (m >= a && m < b);
   return (m >= a || m < b);
}

// offset of a bar time inside r[] (r[0] = shift 1)
int Off(datetime t)
{
   int s = iBarShift(_Symbol, PERIOD_M1, t, false);
   return s - 1;
}

double Dist(double top, double bot, double lvl)
{
   if(lvl > top) return lvl - top;
   if(lvl < bot) return bot - lvl;
   return 0.0;
}

bool IsFVG(int i, double &top, double &bot)
{
   if(i < 0 || i + 2 >= ArraySize(r)) return false;
   if(dir == -1 && r[i].high < r[i + 2].low) { top = r[i + 2].low; bot = r[i].high;     return true; }
   if(dir ==  1 && r[i].low  > r[i + 2].high){ top = r[i].low;     bot = r[i + 2].high; return true; }
   return false;
}

bool PivHigh(int p, int len)
{
   if(p + len >= ArraySize(r) || p - len < 0) return false;
   for(int j = 1; j <= len; j++)
   {
      if(r[p + j].high >= r[p].high) return false;
      if(r[p - j].high >  r[p].high) return false;
   }
   return true;
}

bool PivLow(int p, int len)
{
   if(p + len >= ArraySize(r) || p - len < 0) return false;
   for(int j = 1; j <= len; j++)
   {
      if(r[p + j].low <= r[p].low) return false;
      if(r[p - j].low <  r[p].low) return false;
   }
   return true;
}

//--- drawing
string NewName() { objN++; return PFX + IntegerToString(objN); }

void DrawLine(datetime t1, double p1, datetime t2, double p2, color c, ENUM_LINE_STYLE st, string txt = "")
{
   if(!InpDraw) return;
   string n = NewName();
   ObjectCreate(0, n, OBJ_TREND, 0, t1, p1, t2, p2);
   ObjectSetInteger(0, n, OBJPROP_COLOR, c);
   ObjectSetInteger(0, n, OBJPROP_STYLE, st);
   ObjectSetInteger(0, n, OBJPROP_RAY_RIGHT, false);
   ObjectSetInteger(0, n, OBJPROP_SELECTABLE, false);
   if(txt != "")
   {
      string tn = n + "_t";
      ObjectCreate(0, tn, OBJ_TEXT, 0, t2, p2);
      ObjectSetString(0, tn, OBJPROP_TEXT, txt);
      ObjectSetInteger(0, tn, OBJPROP_COLOR, c);
      ObjectSetInteger(0, tn, OBJPROP_FONTSIZE, 8);
      ObjectSetInteger(0, tn, OBJPROP_ANCHOR, ANCHOR_RIGHT_LOWER);
   }
}

string DrawRect(datetime t1, double top, datetime t2, double bot, color c, string txt)
{
   if(!InpDraw) return "";
   string n = NewName();
   ObjectCreate(0, n, OBJ_RECTANGLE, 0, t1, top, t2, bot);
   ObjectSetInteger(0, n, OBJPROP_COLOR, c);
   ObjectSetInteger(0, n, OBJPROP_FILL, true);
   ObjectSetInteger(0, n, OBJPROP_BACK, true);
   ObjectSetInteger(0, n, OBJPROP_SELECTABLE, false);
   string tn = n + "_t";
   ObjectCreate(0, tn, OBJ_TEXT, 0, t2, top);
   ObjectSetString(0, tn, OBJPROP_TEXT, txt);
   ObjectSetInteger(0, tn, OBJPROP_COLOR, clrWhite);
   ObjectSetInteger(0, tn, OBJPROP_FONTSIZE, 8);
   ObjectSetInteger(0, tn, OBJPROP_ANCHOR, ANCHOR_RIGHT_UPPER);
   return n;
}

void DrawVLine(datetime t, color c, string txt)
{
   if(!InpDraw) return;
   string n = NewName();
   ObjectCreate(0, n, OBJ_VLINE, 0, t, 0);
   ObjectSetInteger(0, n, OBJPROP_COLOR, c);
   ObjectSetInteger(0, n, OBJPROP_STYLE, STYLE_DOT);
   ObjectSetInteger(0, n, OBJPROP_BACK, true);
   ObjectSetInteger(0, n, OBJPROP_SELECTABLE, false);
   ObjectSetString(0, n, OBJPROP_TEXT, txt);
}

//--- alerts
void Notify(string msg)
{
   string m = "8p 15m Sweep | " + _Symbol + " | " + msg;
   Print(m);
   if(MQLInfoInteger(MQL_TESTER)) return;
   if(InpAlertPopup) Alert(m);
   if(InpAlertPush)  SendNotification(m);
   if(InpAlertEmail) SendMail("8p 15m Sweep " + _Symbol, m);
}

//--- 14-period ATR (Wilder / RMA, same as TradingView ta.atr) on closed M1 bars in r[]
double ATR14()
{
   int n = ArraySize(r);
   if(n < 200) return 0;
   int start = MathMin(n - 2, 500);
   double atr = 0;
   for(int i = start; i > start - 14; i--)
      atr += MathMax(r[i].high, r[i + 1].close) - MathMin(r[i].low, r[i + 1].close);
   atr /= 14.0;
   for(int i = start - 14; i >= 0; i--)
   {
      double tr = MathMax(r[i].high, r[i + 1].close) - MathMin(r[i].low, r[i + 1].close);
      atr = (atr * 13.0 + tr) / 14.0;
   }
   return atr;
}

//--- trading helpers
bool FindPosition(ulong &ticket)
{
   for(int i = PositionsTotal() - 1; i >= 0; i--)
   {
      ulong t = PositionGetTicket(i);
      if(t == 0) continue;
      if(PositionGetString(POSITION_SYMBOL) == _Symbol && PositionGetInteger(POSITION_MAGIC) == InpMagic)
      { ticket = t; return true; }
   }
   return false;
}

bool FindPending(ulong &ticket)
{
   for(int i = OrdersTotal() - 1; i >= 0; i--)
   {
      ulong t = OrderGetTicket(i);
      if(t == 0) continue;
      if(OrderGetString(ORDER_SYMBOL) == _Symbol && OrderGetInteger(ORDER_MAGIC) == InpMagic)
      { ticket = t; return true; }
   }
   return false;
}

void CancelPending()
{
   ulong t;
   while(FindPending(t))
      if(!trade.OrderDelete(t)) break;
}

double LotsFor(double rPts)
{
   double step = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   double vmin = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double vmax = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double lots = InpFixedLots;
   if(InpSizeMode == SIZE_RISK)
   {
      double tickSize = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
      double tickVal  = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE_LOSS);
      if(tickVal <= 0) tickVal = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
      if(tickSize <= 0 || tickVal <= 0 || rPts <= 0) return 0;
      double lossPerLot = rPts / tickSize * tickVal;
      double money = AccountInfoDouble(ACCOUNT_EQUITY) * InpRiskPct / 100.0;
      lots = money / lossPerLot;
   }
   lots = MathFloor(lots / step) * step;
   if(lots < vmin) return 0;
   if(lots > vmax) lots = vmax;
   return NormalizeDouble(lots, 8);
}

//+------------------------------------------------------------------+
//| 15m levels: most recent swing high / low closed before winStart  |
//| A bar is a swing high if it is higher than the aPivLen15 bars  |
//| before it and not lower than any later closed bar (up to len).   |
//+------------------------------------------------------------------+
bool Get15mLevels(datetime winStartSrv, double &h, datetime &ht, double &l, datetime &lt)
{
   MqlRates m[];
   ArraySetAsSeries(m, true);
   int got = CopyRates(_Symbol, PERIOD_M15, 0, 400, m);
   if(got < 50) return false;
   int j0 = -1;
   for(int i = 0; i < got; i++)
      if(m[i].time + 900 <= winStartSrv) { j0 = i; break; }
   if(j0 < 0) return false;
   int len = aPivLen15;
   bool fh = false, fl = false;
   for(int k = j0; k < j0 + 150 && k + len < got; k++)
   {
      bool ok = true;
      for(int j = 1; j <= len; j++) if(m[k].high <= m[k + j].high) { ok = false; break; }
      for(int j = 1; ok && j <= MathMin(k - j0, len); j++) if(m[k].high < m[k - j].high) ok = false;
      if(ok) { h = m[k].high; ht = m[k].time; fh = true; break; }
   }
   for(int k = j0; k < j0 + 150 && k + len < got; k++)
   {
      bool ok = true;
      for(int j = 1; j <= len; j++) if(m[k].low >= m[k + j].low) { ok = false; break; }
      for(int j = 1; ok && j <= MathMin(k - j0, len); j++) if(m[k].low > m[k - j].low) ok = false;
      if(ok) { l = m[k].low; lt = m[k].time; fl = true; break; }
   }
   return fh && fl;
}

//+------------------------------------------------------------------+
void ResetSetup()
{
   state = 0; haveSwing = false; haveClosure = false; legScanned = false;
   lateAllowed = false; aftNear = false; rangeClosed = false; waited = 0;
}

//+------------------------------------------------------------------+
//| untouched 4H FVG / OB zones for the 4H target                    |
//| A 4H FVG is a 3-bar gap; its order block is the last opposite-   |
//| colour candle at or before the first bar of the gap. A zone stays|
//| untouched until an M1 bar trades into it.                        |
//+------------------------------------------------------------------+
double   z4T[], z4B[];
datetime z4Born[];
string   z4K[];
datetime lastH4T = 0;

void Z4Add(double t, double b, datetime born, string k)
{
   int n = ArraySize(z4T);
   ArrayResize(z4T, n + 1); ArrayResize(z4B, n + 1); ArrayResize(z4Born, n + 1); ArrayResize(z4K, n + 1);
   z4T[n] = t; z4B[n] = b; z4Born[n] = born; z4K[n] = k;
}

void Z4Remove(int i)
{
   int n = ArraySize(z4T);
   for(int j = i + 1; j < n; j++) { z4T[j-1] = z4T[j]; z4B[j-1] = z4B[j]; z4Born[j-1] = z4Born[j]; z4K[j-1] = z4K[j]; }
   ArrayResize(z4T, n - 1); ArrayResize(z4B, n - 1); ArrayResize(z4Born, n - 1); ArrayResize(z4K, n - 1);
}

// build zones from one closed 4H bar `k` (index in h[], series: 0 = newest closed) and the two bars before it
void Z4FromBar(MqlRates &h[], int k, datetime born)
{
   if(k + 2 >= ArraySize(h)) return;
   double h2 = h[k + 2].high, l2 = h[k + 2].low, hk = h[k].high, lk = h[k].low;
   int fdir = (lk > h2) ? 1 : ((hk < l2) ? -1 : 0);
   if(fdir == 0) return;
   Z4Add(fdir == 1 ? lk : l2, fdir == 1 ? h2 : hk, born, "4H FVG");
   for(int j = k + 2; j <= k + 5 && j < ArraySize(h); j++)
   {
      double oj = h[j].open, cj = h[j].close;
      if((fdir == 1 && cj < oj) || (fdir == -1 && cj > oj))
      {
         Z4Add(fdir == 1 ? oj : h[j].high, fdir == 1 ? h[j].low : oj, born, "4H OB");
         break;
      }
   }
}

// once per closed M1 bar (r[0])
void UpdateZ4()
{
   datetime t4 = iTime(_Symbol, PERIOD_H4, 1);   // last fully closed H4 bar
   if(t4 != 0 && t4 != lastH4T)
   {
      MqlRates h[];
      ArraySetAsSeries(h, true);
      int need = (lastH4T == 0) ? 40 : 6;          // first run: rebuild recent history
      int got = CopyRates(_Symbol, PERIOD_H4, 1, need, h);
      if(got >= 3)
      {
         if(lastH4T == 0)
         {
            ArrayResize(z4T, 0); ArrayResize(z4B, 0); ArrayResize(z4Born, 0); ArrayResize(z4K, 0);
            for(int k = got - 3; k >= 0; k--) Z4FromBar(h, k, h[k].time + 4 * 3600);
            // drop zones already traded into since they formed (checked on 4H bars, incl. the forming one)
            MqlRates cur[];
            bool haveCur = CopyRates(_Symbol, PERIOD_H4, 0, 1, cur) == 1;
            for(int i = ArraySize(z4T) - 1; i >= 0; i--)
            {
               bool touched = false;
               for(int k = 0; k < got && !touched; k++)
                  if(h[k].time >= z4Born[i] && h[k].low <= z4T[i] && h[k].high >= z4B[i]) touched = true;
               if(!touched && haveCur && cur[0].time >= z4Born[i] && cur[0].low <= z4T[i] && cur[0].high >= z4B[i]) touched = true;
               if(touched) Z4Remove(i);
            }
         }
         else Z4FromBar(h, 0, h[0].time + 4 * 3600);
      }
      lastH4T = t4;
      while(ArraySize(z4T) > 60) Z4Remove(0);
   }
   // traded into = the bar overlaps the zone, or price jumped over it from the previous close (gap)
   double tLo = r[0].low, tHi = r[0].high;
   if(ArraySize(r) > 1) { tLo = MathMin(tLo, r[1].close); tHi = MathMax(tHi, r[1].close); }
   for(int i = ArraySize(z4T) - 1; i >= 0; i--)
      if(tLo <= z4T[i] && tHi >= z4B[i] && r[0].time >= z4Born[i]) Z4Remove(i);
}

// is the 4H zone whose near edge is the current target still untouched? (top edge for shorts, bottom edge for longs)
bool Z4EdgeExists(double tp)
{
   for(int i = 0; i < ArraySize(z4T); i++)
   {
      double edge = (dir == -1) ? z4T[i] : z4B[i];
      if(MathAbs(edge - tp) < _Point / 2) return true;
   }
   return false;
}

//+------------------------------------------------------------------+
//| session / killzone highs & lows for the session target           |
//+------------------------------------------------------------------+
#define KZMAX 24
#define NKZ 7
string   kzNames[NKZ] = {"Asia", "London open", "New York AM", "London close", "New York PM", "New York AM 09:30", "New York lunch"};
bool     kzPrevIn[NKZ];
bool     kzHave[NKZ];
double   kzCurH[NKZ], kzCurL[NKZ];
double   kzH[], kzL[];
datetime kzE[];
string   kzN[];
bool     kzHT[], kzLT[];
string   tgtName = "";
string   kzObj[NKZ];
datetime kzCurHT[NKZ], kzCurLT[NKZ];          // time of the running session's high / low
color    kzLineClr[NKZ] = {clrMediumPurple, clrDodgerBlue, clrMediumSeaGreen, clrAqua, clrOrange, clrLimeGreen, clrSilver};
double   olP[];                                  // open (untouched) session levels
bool     olHi[];
string   olObj[];
color    kzClr[NKZ] = {clrIndigo, clrMidnightBlue, clrDarkSlateGray, clrDarkCyan, clrSaddleBrown, clrDarkGreen, clrDimGray};

bool InKZ(int k, datetime srv)
{
   int a = 0, b = 0; bool on = false;
   if(k == 0) { on = InpKz0On; a = InpKz0S; b = InpKz0E; }
   else if(k == 1) { on = InpKz1On; a = InpKz1S; b = InpKz1E; }
   else if(k == 2) { on = InpKz2On; a = InpKz2S; b = InpKz2E; }
   else if(k == 3) { on = InpKz3On; a = InpKz3S; b = InpKz3E; }
   else if(k == 4) { on = InpKz4On; a = InpKz4S; b = InpKz4E; }
   else if(k == 5) { on = InpKz5On; a = InpKz5S; b = InpKz5E; }
   else if(k == 6) { on = InpKz6On; a = InpKz6S; b = InpKz6E; }
   if(!on) return false;
   int m = NYMinutes(srv), sa = HHMMtoMin(a), sb = HHMMtoMin(b);
   if(sa < sb) return (m >= sa && m < sb);
   return (m >= sa || m < sb);
}

void KZRemoveFirst()
{
   int n = ArraySize(kzH);
   for(int i = 1; i < n; i++)
   { kzH[i-1] = kzH[i]; kzL[i-1] = kzL[i]; kzE[i-1] = kzE[i]; kzN[i-1] = kzN[i]; kzHT[i-1] = kzHT[i]; kzLT[i-1] = kzLT[i]; }
   ArrayResize(kzH, n - 1); ArrayResize(kzL, n - 1); ArrayResize(kzE, n - 1);
   ArrayResize(kzN, n - 1); ArrayResize(kzHT, n - 1); ArrayResize(kzLT, n - 1);
}

void AddOpenLevel(double p, bool isHigh, datetime t0, int k)
{
   if(!aShowKZ || !InpDraw || !InpExtendKZ) return;
   string nm = NewName();
   ObjectCreate(0, nm, OBJ_TREND, 0, t0, p, r[0].time, p);
   ObjectSetInteger(0, nm, OBJPROP_COLOR, kzLineClr[k]);
   ObjectSetInteger(0, nm, OBJPROP_STYLE, STYLE_DASH);
   ObjectSetInteger(0, nm, OBJPROP_RAY_RIGHT, false);
   ObjectSetInteger(0, nm, OBJPROP_SELECTABLE, false);
   ObjectCreate(0, nm + "_t", OBJ_TEXT, 0, t0, p);
   ObjectSetString(0, nm + "_t", OBJPROP_TEXT, kzNames[k] + (isHigh ? " H" : " L"));
   ObjectSetInteger(0, nm + "_t", OBJPROP_COLOR, kzLineClr[k]);
   ObjectSetInteger(0, nm + "_t", OBJPROP_FONTSIZE, 7);
   ObjectSetInteger(0, nm + "_t", OBJPROP_ANCHOR, isHigh ? ANCHOR_LEFT_LOWER : ANCHOR_LEFT_UPPER);
   int n = ArraySize(olP);
   ArrayResize(olP, n + 1); ArrayResize(olHi, n + 1); ArrayResize(olObj, n + 1);
   olP[n] = p; olHi[n] = isHigh; olObj[n] = nm;
   if(ArraySize(olP) > 80)
   {
      for(int j = 1; j < ArraySize(olP); j++) { olP[j-1] = olP[j]; olHi[j-1] = olHi[j]; olObj[j-1] = olObj[j]; }
      ArrayResize(olP, ArraySize(olP) - 1); ArrayResize(olHi, ArraySize(olHi) - 1); ArrayResize(olObj, ArraySize(olObj) - 1);
   }
}

// extend every open session level to this bar; stop (and forget) it once a bar touches it
void ExtendOpenLevels()
{
   for(int i = ArraySize(olP) - 1; i >= 0; i--)
   {
      ObjectMove(0, olObj[i], 1, r[0].time, olP[i]);
      bool touched = olHi[i] ? r[0].high >= olP[i] : r[0].low <= olP[i];
      if(touched)
      {
         int n = ArraySize(olP);
         for(int j = i + 1; j < n; j++) { olP[j-1] = olP[j]; olHi[j-1] = olHi[j]; olObj[j-1] = olObj[j]; }
         ArrayResize(olP, n - 1); ArrayResize(olHi, n - 1); ArrayResize(olObj, n - 1);
      }
   }
}

// once per closed M1 bar (r[0])
void UpdateKZ()
{
   int n = ArraySize(kzH);
   for(int i = 0; i < n; i++)
   {
      if(r[0].high > kzH[i]) kzHT[i] = true;
      if(r[0].low  < kzL[i]) kzLT[i] = true;
   }
   for(int k = 0; k < NKZ; k++)
   {
      bool now = InKZ(k, r[0].time);
      if(kzPrevIn[k] && !now && kzHave[k])
      {
         n = ArraySize(kzH);
         ArrayResize(kzH, n + 1); ArrayResize(kzL, n + 1); ArrayResize(kzE, n + 1);
         ArrayResize(kzN, n + 1); ArrayResize(kzHT, n + 1); ArrayResize(kzLT, n + 1);
         kzH[n] = kzCurH[k]; kzL[n] = kzCurL[k]; kzE[n] = r[0].time; kzN[n] = kzNames[k];
         kzHT[n] = r[0].high > kzCurH[k]; kzLT[n] = r[0].low < kzCurL[k];
         AddOpenLevel(kzCurH[k], true, kzCurHT[k], k);
         AddOpenLevel(kzCurL[k], false, kzCurLT[k], k);
         kzHave[k] = false;
         if(ArraySize(kzH) > KZMAX) KZRemoveFirst();
      }
      if(now)
      {
         bool started = !kzHave[k];
         if(started) { kzCurH[k] = r[0].high; kzCurL[k] = r[0].low; kzHave[k] = true; kzCurHT[k] = r[0].time; kzCurLT[k] = r[0].time; }
         else
         {
            if(r[0].high > kzCurH[k]) { kzCurH[k] = r[0].high; kzCurHT[k] = r[0].time; }
            if(r[0].low  < kzCurL[k]) { kzCurL[k] = r[0].low;  kzCurLT[k] = r[0].time; }
         }
         // draw the session as a rectangle spanning its high-low, growing while it runs
         if(aShowKZ && InpDraw)
         {
            if(started)
            {
               kzObj[k] = NewName();
               ObjectCreate(0, kzObj[k], OBJ_RECTANGLE, 0, r[0].time, kzCurH[k], r[0].time + 60, kzCurL[k]);
               ObjectSetInteger(0, kzObj[k], OBJPROP_COLOR, kzClr[k]);
               ObjectSetInteger(0, kzObj[k], OBJPROP_FILL, true);
               ObjectSetInteger(0, kzObj[k], OBJPROP_BACK, true);
               ObjectSetInteger(0, kzObj[k], OBJPROP_SELECTABLE, false);
               ObjectCreate(0, kzObj[k] + "_t", OBJ_TEXT, 0, r[0].time, kzCurH[k]);
               ObjectSetString(0, kzObj[k] + "_t", OBJPROP_TEXT, kzNames[k]);
               ObjectSetInteger(0, kzObj[k] + "_t", OBJPROP_COLOR, clrSilver);
               ObjectSetInteger(0, kzObj[k] + "_t", OBJPROP_FONTSIZE, 7);
               ObjectSetInteger(0, kzObj[k] + "_t", OBJPROP_ANCHOR, ANCHOR_LEFT_LOWER);
            }
            else
            {
               ObjectMove(0, kzObj[k], 0, (datetime)ObjectGetInteger(0, kzObj[k], OBJPROP_TIME, 0), kzCurH[k]);
               ObjectMove(0, kzObj[k], 1, r[0].time + 60, kzCurL[k]);
               ObjectMove(0, kzObj[k] + "_t", 0, (datetime)ObjectGetInteger(0, kzObj[k] + "_t", OBJPROP_TIME, 0), kzCurH[k]);
            }
         }
      }
      kzPrevIn[k] = now;
   }
   ExtendOpenLevels();
}

// target for entry e, stop s: fixed R, or the nearest untaken previous session low (short) / high (long)
// at least aTgtMinR away. Returns false when nothing qualifies and the fallback is "skip".
bool GetTarget(double e, double s, double &tp, string &nm)
{
   double rk = MathAbs(e - s);
   if(aTgtMode == TGT_FIXED) { tp = e + dir * aRR * rk; nm = DoubleToString(aRR, 1) + "R"; return true; }
   bool found = false; double best = 0;
   datetime now = r[0].time;
   if(aTgtMode == TGT_4H)
   {
      // nearest untouched 4H zone beyond the entry in the trade direction; target = its near edge
      for(int i = 0; i < ArraySize(z4T); i++)
      {
         if(now - z4Born[i] > aT4Days * 86400) continue;
         if((z4K[i] == "4H FVG" && !aT4FVG) || (z4K[i] == "4H OB" && !aT4OB)) continue;
         if(dir == -1 && z4T[i] < e && e - z4T[i] >= aTgtMinR * rk && (!found || e - z4T[i] < best))
         { best = e - z4T[i]; tp = z4T[i]; nm = z4K[i]; found = true; }
         if(dir == 1 && z4B[i] > e && z4B[i] - e >= aTgtMinR * rk && (!found || z4B[i] - e < best))
         { best = z4B[i] - e; tp = z4B[i]; nm = z4K[i]; found = true; }
      }
      if(!found && aTgtFallback == TGTFB_FIXED) { tp = e + dir * aRR * rk; nm = DoubleToString(aRR, 1) + "R (no 4H zone)"; found = true; }
      return found;
   }
   for(int i = 0; i < ArraySize(kzH); i++)
   {
      if(now - kzE[i] > aTgtLookH * 3600) continue;
      if(dir == -1 && !kzLT[i] && kzL[i] < e && e - kzL[i] >= aTgtMinR * rk && (!found || e - kzL[i] < best))
      { best = e - kzL[i]; tp = kzL[i]; nm = kzN[i] + " low"; found = true; }
      if(dir == 1 && !kzHT[i] && kzH[i] > e && kzH[i] - e >= aTgtMinR * rk && (!found || kzH[i] - e < best))
      { best = kzH[i] - e; tp = kzH[i]; nm = kzN[i] + " high"; found = true; }
   }
   if(!found && aTgtFallback == TGTFB_FIXED) { tp = e + dir * aRR * rk; nm = DoubleToString(aRR, 1) + "R (no session level)"; found = true; }
   return found;
}

bool SetZone(double zT, double zB, datetime zLeft, string name)
{
   double e = (aFillMode == FILL_MID) ? (zT + zB) / 2.0 : ((dir == 1) ? zT : zB);
   double rk = MathAbs(e - stopPx);
   if(rk <= 0) return false;
   double tp; string nm;
   if(!GetTarget(e, stopPx, tp, nm)) return false;
   entryPx = e;
   tpPx = tp;
   tgtName = nm;
   zoneTop = zT; zoneBot = zB;
   zoneName = name;
   if(state != 2) armedT = TimeCurrent();
   DrawRect(zLeft, zT, winEndSrv, zB, clrDarkOrange, name);
   return true;
}

//+------------------------------------------------------------------+
//| armed setup -> in trade, as soon as the broker order fills.      |
//| Also catches a fill that opened and closed inside one bar.       |
//+------------------------------------------------------------------+
void CheckFill()
{
   if(state != 2) return;
   ulong pt;
   if(FindPosition(pt))
   {
      state = 3; posTicket = pt; beMoved = false; partDone = false;
      if(PositionSelectByTicket(pt)) fillPx = PositionGetDouble(POSITION_PRICE_OPEN);
   }
   else
   {
      // filled and already closed since the last check?
      if(!HistorySelect(TimeCurrent() - 3600, TimeCurrent() + 60)) return;
      for(int i = HistoryDealsTotal() - 1; i >= 0; i--)
      {
         ulong d = HistoryDealGetTicket(i);
         if(HistoryDealGetString(d, DEAL_SYMBOL) != _Symbol || HistoryDealGetInteger(d, DEAL_MAGIC) != InpMagic) continue;
         if(HistoryDealGetInteger(d, DEAL_ENTRY) != DEAL_ENTRY_IN) continue;
         if((datetime)HistoryDealGetInteger(d, DEAL_TIME) < armedT) break;
         ulong pid = (ulong)HistoryDealGetInteger(d, DEAL_POSITION_ID);
         if(pid == posTicket) break;          // already counted
         state = 3; posTicket = pid; beMoved = false; partDone = false;
         fillPx = HistoryDealGetDouble(d, DEAL_PRICE);
         break;
      }
      if(state != 3) return;
   }
   riskPts = MathAbs(fillPx - stopPx);
   CancelPending();
   datetime t = TimeCurrent();
   DrawLine(t, fillPx, winEndSrv, fillPx, clrWhite, STYLE_SOLID, "Entry");
   DrawLine(t, stopPx, winEndSrv, stopPx, clrRed, STYLE_DASH, "SL");
   DrawLine(t, tpPx, winEndSrv, tpPx, clrLime, STYLE_DASH, "TP");
   partPx = fillPx + dir * aPartAt / 100.0 * MathAbs(tpPx - fillPx);
   if(aPartOn) DrawLine(t, partPx, winEndSrv, partPx, clrAqua, STYLE_DOT, "Partial");
}

//+------------------------------------------------------------------+
//| partial take profit: close aPartSize % when price reaches      |
//| aPartAt % of the way to the target                             |
//+------------------------------------------------------------------+
void CheckPartial()
{
   if(!aPartOn || state != 3 || partDone) return;
   ulong pt;
   if(!FindPosition(pt)) return;
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   bool reached = (dir == 1) ? bid >= partPx : ask <= partPx;
   if(!reached) return;
   if(!PositionSelectByTicket(pt)) return;
   double vol  = PositionGetDouble(POSITION_VOLUME);
   double step = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   double vmin = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double pv   = MathFloor(vol * aPartSize / 100.0 / step) * step;
   if(pv < vmin || vol - pv < vmin) { partDone = true; return; }   // position too small to split
   if(trade.PositionClosePartial(pt, pv))
   {
      partDone = true;
      Notify("Partial TP: closed " + DoubleToString(pv, 2) + " lots @ " + DoubleToString(dir == 1 ? bid : ask, _Digits));
   }
}

//+------------------------------------------------------------------+
//| runs once per closed M1 bar                                      |
//+------------------------------------------------------------------+
void ProcessBar()
{
   int n = ArraySize(r);
   datetime t = r[0].time;
   bool inWin   = InWindow(t);
   bool newSess = inWin && !prevInWin;
   bool endSess = !inWin && prevInWin;
   prevInWin = inWin;
   double buf = aBufAtr * ATR14();
   UpdateKZ();
   UpdateZ4();
   bool mssBar = false;

   //--- sync real position state
   CheckFill();
   ulong pt;
   bool hasPos = FindPosition(pt);
   if(state == 3 && !hasPos)
   {
      // trade closed: R of the whole trade = volume-weighted R over every exit deal (partial + final)
      double R = 0, totVol = 0, sumPR = 0; bool hadPartial = false; int nOut = 0;
      if(HistorySelectByPosition(posTicket))
         for(int i = 0; i < HistoryDealsTotal(); i++)
         {
            ulong d = HistoryDealGetTicket(i);
            if(HistoryDealGetInteger(d, DEAL_ENTRY) != DEAL_ENTRY_OUT) continue;
            double v = HistoryDealGetDouble(d, DEAL_VOLUME), px = HistoryDealGetDouble(d, DEAL_PRICE);
            totVol += v; sumPR += v * dir * (px - fillPx); nOut++;
         }
      hadPartial = nOut > 1;
      // final exit type from the last exit deal
      long lastReason = -1;
      if(HistorySelectByPosition(posTicket))
         for(int i = HistoryDealsTotal() - 1; i >= 0; i--)
         {
            ulong d = HistoryDealGetTicket(i);
            if(HistoryDealGetInteger(d, DEAL_ENTRY) == DEAL_ENTRY_OUT) { lastReason = HistoryDealGetInteger(d, DEAL_REASON); break; }
         }
      if(totVol > 0 && riskPts > 0) R = sumPR / totVol / riskPts;
      if(lastReason == DEAL_REASON_TP) exTP++;
      else if(lastReason == DEAL_REASON_SL) { if(beMoved) exBE++; else exSL++; }
      else if(R > 0) exTP++;
      else if(beMoved && MathAbs(R) < 0.2) exBE++;
      else exSL++;
      if(!hadPartial && beMoved && MathAbs(R) < 0.2) nBE++;
      else if(R > 0) nWin++;
      else nLoss++;
      netR += R;
      peakR = MathMax(peakR, netR);
      maxDD = MathMax(maxDD, peakR - netR);
      ResetSetup();
   }
   if(state == 3 && hasPos && aBeAtR > 0 && !beMoved)
   {
      bool reached = (dir == 1) ? r[0].high >= fillPx + aBeAtR * riskPts : r[0].low <= fillPx - aBeAtR * riskPts;
      if(reached && trade.PositionModify(posTicket, fillPx, tpPx)) beMoved = true;
   }

   //--- window end: cancel anything not filled
   if(endSess && state != 0 && state != 3) { CancelPending(); ResetSetup(); }

   //--- window open: 15m levels
   if(newSess)
   {
      haveLevels = false;
      datetime ny = t - InpServerMinusNY * 3600;
      datetime nyDay = (datetime)((long)ny - ((long)ny % 86400));
      datetime endNY = nyDay + HHMMtoMin(aWinEnd) * 60;
      if(endNY <= ny) endNY += 86400;
      winEndSrv = endNY + InpServerMinusNY * 3600;
      datetime lvlNY = nyDay + HHMMtoMin(aLvlEnd) * 60;
      if(lvlNY <= ny) lvlNY += 86400;
      datetime lvlEndSrv = lvlNY + InpServerMinusNY * 3600;
      double h, l; datetime ht, lt;
      if(Get15mLevels(t, h, ht, l, lt))
      {
         rngH = h; rngL = l; haveLevels = true;
         DrawLine(ht, rngH, lvlEndSrv, rngH, clrWhite, STYLE_SOLID, "15m recent H");
         DrawLine(lt, rngL, lvlEndSrv, rngL, clrWhite, STYLE_SOLID, "15m recent L");
      }
      DrawVLine(t, clrDodgerBlue, "8p NY open");
      DrawVLine(winEndSrv, clrGray, "Window end");
   }

   //--- 0 -> 1 : sweep
   if(state == 0 && inWin && haveLevels)
   {
      if(r[0].high > rngH && r[0].low >= rngL)
      {
         state = 1; dir = -1; extreme = r[0].high; extremeT = t; lastHT = t; haveSwing = false;
         if(InpAlertSweep) Notify("15m HIGH swept @ " + DoubleToString(rngH, _Digits) + " -> watch for bearish MSS");
         return;
      }
      else if(r[0].low < rngL && r[0].high <= rngH)
      {
         state = 1; dir = 1; extreme = r[0].low; extremeT = t; lastHT = t; haveSwing = false;
         if(InpAlertSweep) Notify("15m LOW swept @ " + DoubleToString(rngL, _Digits) + " -> watch for bullish MSS");
         return;
      }
   }

   //--- 1 : MSS search
   if(state == 1)
   {
      if(dir ==  1 && r[0].low  < extreme) { extreme = r[0].low;  extremeT = t; lastHT = t; haveSwing = false; }
      if(dir == -1 && r[0].high > extreme) { extreme = r[0].high; extremeT = t; lastHT = t; haveSwing = false; }

      // swing low coming from a swing high (short) / swing high coming from a swing low (long)
      int p = aPivLen1;
      bool newSwing = (dir == -1) ? PivHigh(p, p) : PivLow(p, p);
      int oL = Off(lastHT);
      if(newSwing && r[p].time > lastHT && oL - p >= 2 && oL <= 300 && oL < n)
      {
         double x = 0; datetime xt = 0; bool f = false;
         for(int i = oL - 1; i >= p + 1; i--)
         {
            if(dir == -1 && (!f || r[i].low  < x)) { x = r[i].low;  xt = r[i].time; f = true; }
            if(dir ==  1 && (!f || r[i].high > x)) { x = r[i].high; xt = r[i].time; f = true; }
         }
         if(f) { swingLvl = x; swingT = xt; haveSwing = true; }
         lastHT = r[p].time;
      }

      bool mss = false;
      if(haveSwing)
      {
         int os = Off(swingT);
         bool through = false;
         for(int i = 0; i <= os - 1 && i < n; i++)
            if(dir == -1 ? r[i].low < rngH : r[i].high > rngL) { through = true; break; }
         mss = through && (dir == 1 ? r[0].close > swingLvl : r[0].close < swingLvl);
      }

      if(mss)
      {
         mssBar = true;
         mssBarT = t;
         int os = MathMin(Off(swingT), 300);
         // break leg start: highest high (short) / lowest low (long) between the swing and now
         int o = 0; double lx = 0; bool lf = false;
         for(int i = 0; i <= os; i++)
         {
            if(dir == -1 && (!lf || r[i].high > lx)) { lx = r[i].high; o = i; lf = true; }
            if(dir ==  1 && (!lf || r[i].low  < lx)) { lx = r[i].low;  o = i; lf = true; }
         }
         DrawLine(swingT, swingLvl, t, swingLvl, clrAqua, STYLE_DASH, "1m mss");
         stopPx = (dir == 1) ? extreme - buf : extreme + buf;

         bool mssOut = (dir == -1) ? swingLvl > rngH : swingLvl < rngL;
         if(mssOut)
         {
            legStartT = r[o].time;
            haveClosure = !aNeedClosure || ((dir == -1) ? r[0].close < rngH : r[0].close > rngL);
            if(haveClosure) closureT = t;
            legScanned = false; lateAllowed = false; aftNear = false;
            rangeClosed = !aNeedClosure || ((dir == 1) ? r[0].close > rngL : r[0].close < rngH);
            state = 4; waited = 0;
         }
         else
         {
            double obT=0, obB=0, fvT=0, fvB=0, brT=0, brB=0;
            bool hOB=false, hFV=false, hBR=false;
            double lvl = swingLvl;   // zones nearest the 1m MSS level (the broken swing)
            // OB on the leg
            double bx = 0;
            for(int i = o; i >= 0; i--)
            {
               if(dir ==  1 && r[i].close < r[i].open && (!hOB || r[i].low  < bx)) { bx = r[i].low;  obT = r[i].open; obB = r[i].low;  hOB = true; }
               if(dir == -1 && r[i].close > r[i].open && (!hOB || r[i].high > bx)) { bx = r[i].high; obT = r[i].high; obB = r[i].open; hOB = true; }
            }
            // FVG on the leg nearest the 15m level
            double bd = 0;
            if(aFvgBefore)
               for(int i = o - 2; i >= 0; i--)
               {
                  double tt, bb;
                  if(IsFVG(i, tt, bb))
                  {
                     double d = Dist(tt, bb, lvl);
                     if(!hFV || d < bd) { bd = d; fvT = tt; fvB = bb; hFV = true; }
                  }
               }
            // breaker at the broken swing
            int o2 = Off(swingT);
            for(int i = o2; i <= o2 + 5 && i < n; i++)
               if((dir == -1 && r[i].close < r[i].open) || (dir == 1 && r[i].close > r[i].open))
               { brT = (dir == -1) ? r[i].open : r[i].high; brB = (dir == -1) ? r[i].low : r[i].open; hBR = true; break; }

            string pick = "";
            if(aZoneMode == ZONE_OB)           { if(hOB) pick = "OB"; }
            else if(aZoneMode == ZONE_FVG)     { if(hFV) pick = "FVG"; }
            else if(aZoneMode == ZONE_BREAKER) { if(hBR) pick = "BREAKER"; }
            else
            {
               double best = -1;
               if(hOB) { best = Dist(obT, obB, lvl); pick = "OB"; }
               if(hFV && (best < 0 || Dist(fvT, fvB, lvl) < best)) { best = Dist(fvT, fvB, lvl); pick = "FVG"; }
               if(hBR && (best < 0 || Dist(brT, brB, lvl) < best)) { best = Dist(brT, brB, lvl); pick = "BREAKER"; }
            }
            double zT = 0, zB = 0;
            if(pick == "OB")      { zT = obT; zB = obB; }
            if(pick == "FVG")     { zT = fvT; zB = fvB; }
            if(pick == "BREAKER") { zT = brT; zB = brB; }
            if(pick != "" && SetZone(zT, zB, t, "1m " + pick))
            {
               state = 2; waited = 0; tradeZone = pick; lateAllowed = false; nSetups++;
               aftNear = aFvgAfter && (aZoneMode == ZONE_FVG || aZoneMode == ZONE_NEAREST);
               rangeClosed = !aNeedClosure || ((dir == 1) ? r[0].close > rngL : r[0].close < rngH);
            }
            else if(pick == "" && aFvgAfter && (aZoneMode == ZONE_FVG || aZoneMode == ZONE_NEAREST))
            {
               // no zone at the MSS bar: wait for the first FVG that forms after the MSS break
               legScanned = true; haveClosure = true; closureT = t; lateAllowed = false; aftNear = false;
               rangeClosed = !aNeedClosure || ((dir == 1) ? r[0].close > rngL : r[0].close < rngH);
               state = 4; waited = 0;
            }
            else ResetSetup();
         }
      }
   }

   //--- 4 : MSS outside the range
   bool gapNow = false; double gT = 0, gB = 0;
   if(state == 4 || state == 2) gapNow = IsFVG(0, gT, gB);
   bool justSet = false;
   if(state == 4)
   {
      if(!mssBar) waited++;
      bool inval = (dir == 1) ? r[0].close < stopPx : r[0].close > stopPx;
      if(!mssBar && (inval || waited > aMaxWait)) ResetSetup();
      else
      {
         if(!rangeClosed) rangeClosed = !aNeedClosure || ((dir == 1) ? r[0].close > rngL : r[0].close < rngH);
         if(!haveClosure && ((dir == -1) ? r[0].close < rngH : r[0].close > rngL)) { haveClosure = true; closureT = t; }
         double zT = 0, zB = 0; datetime zL = 0; string zN = ""; bool found = false;
         if(haveClosure && !legScanned)
         {
            legScanned = true;
            int c = Off(closureT);
            int L = MathMin(Off(legStartT), 300);
            double bd = 0;
            int mssOff = Off(mssBarT);
            for(int i = L - 2; i >= c && (aFvgBefore || aFvgAfter); i--)
            {
               double tt, bb;
               bool isBef = i >= mssOff;     // gap completed on or before the MSS bar
               if(((isBef && aFvgBefore) || (!isBef && aFvgAfter)) && IsFVG(i, tt, bb))
               {
                  DrawRect(r[i + 1].time, tt, winEndSrv, bb, clrDimGray, "fvg");
                  double d = Dist(tt, bb, r[0].close);
                  if(!found || d < bd) { bd = d; zT = tt; zB = bb; zL = r[i + 1].time; found = true; }
               }
            }
            if(found) { zN = "1m FVG (entry)"; lateAllowed = aFvgAfter; }
            else if(!aFvgAfter) ResetSetup();
         }
         else if(haveClosure && legScanned && aFvgAfter && r[1].time >= closureT && gapNow)
         {
            zT = gT; zB = gB; zL = r[1].time; found = true; lateAllowed = false;
            zN = (closureT == mssBarT) ? "1m FVG (after MSS)" : "1m FVG (entry, after close)";
         }
         if(found)
         {
            if(SetZone(zT, zB, zL, zN))
            {
               state = 2; waited = 0; tradeZone = "FVG"; aftNear = false; nSetups++; justSet = true;
            }
            else ResetSetup();
         }
      }
   }

   //--- 2 : armed, waiting for the retest fill (real pending order)
   if(state == 2 && !mssBar && !justSet)
   {
      waited++;
      // a 4H target must still be untouched: if price traded into the target zone before the fill, pick the next one
      if(aTgtMode == TGT_4H && (tgtName == "4H FVG" || tgtName == "4H OB") && !Z4EdgeExists(tpPx))
      {
         double tpN; string nmN;
         if(GetTarget(entryPx, stopPx, tpN, nmN)) { tpPx = tpN; tgtName = nmN; }
         else waited = aMaxWait + 1;
      }
      bool inval = (dir == 1) ? r[0].close < stopPx : r[0].close > stopPx;
      if(inval || waited > aMaxWait) { CancelPending(); ResetSetup(); }
      else if(gapNow && (lateAllowed || aftNear))
      {
         // upgrade to a later FVG while unfilled: after the closure (late entry), or after the MSS (only if nearer the MSS level)
         bool isLate = lateAllowed && haveClosure && r[1].time >= closureT;
         bool go = false;
         if(isLate) go = true;
         else if(aftNear && r[0].time > mssBarT)
         {
            go = Dist(gT, gB, swingLvl) < Dist(zoneTop, zoneBot, swingLvl);
            aftNear = false;
         }
         if(go)
         {
            lateAllowed = false; aftNear = false;
            if(SetZone(gT, gB, r[1].time, isLate ? "1m FVG (late entry)" : "1m FVG (after MSS)")) tradeZone = "FVG";
         }
      }
   }
   if(state == 2 && !rangeClosed)
      rangeClosed = !aNeedClosure || ((dir == 1) ? r[0].close > rngL : r[0].close < rngH);
}

//+------------------------------------------------------------------+
//| keep the broker order in line with the setup                     |
//+------------------------------------------------------------------+
void SyncOrders()
{
   ulong pt;
   if(FindPosition(pt)) return;
   if(state != 2 || !rangeClosed) { CancelPending(); return; }

   int    digits = (int)SymbolInfoInteger(_Symbol, SYMBOL_DIGITS);
   double e  = NormalizeDouble(entryPx, digits);
   double sl = NormalizeDouble(stopPx, digits);
   double tp = NormalizeDouble(tpPx, digits);
   double lots = LotsFor(MathAbs(e - sl));
   if(lots <= 0) return;

   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double minDist = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL) * _Point;

   ulong ot;
   if(FindPending(ot))
   {
      if(OrderSelect(ot) && (MathAbs(OrderGetDouble(ORDER_PRICE_OPEN) - e) > _Point / 2 || MathAbs(OrderGetDouble(ORDER_TP) - tp) > _Point / 2))
      {
         // price no longer valid for a limit -> replace
         bool valid = (dir == -1) ? e - bid > minDist : ask - e > minDist;
         if(valid && trade.OrderModify(ot, e, sl, tp, ORDER_TIME_GTC, 0) && InpAlertLimit)
            Notify(string(dir == 1 ? "BUY" : "SELL") + " LIMIT moved to " + DoubleToString(e, _Digits) + " | SL " + DoubleToString(sl, _Digits) + " | TP " + DoubleToString(tp, _Digits) + " | " + zoneName);
         else      trade.OrderDelete(ot);
      }
      return;
   }

   string lv = " | SL " + DoubleToString(sl, _Digits) + " | TP " + DoubleToString(tp, _Digits) + " (" + tgtName + ") | " + DoubleToString(lots, 2) + " lots | " + zoneName;
   if(dir == -1)
   {
      if(bid >= e && bid < sl)            // already in the zone
      {
         if(trade.Sell(lots, _Symbol, 0, sl, tp, "8p15m S mkt") && InpAlertLimit) Notify("SELL at market (price already in zone) @ " + DoubleToString(bid, _Digits) + lv);
      }
      else if(e - bid > minDist)
      {
         if(trade.SellLimit(lots, e, _Symbol, sl, tp, ORDER_TIME_GTC, 0, "8p15m S") && InpAlertLimit) Notify("SELL LIMIT placed @ " + DoubleToString(e, _Digits) + lv);
      }
   }
   else
   {
      if(ask <= e && ask > sl)
      {
         if(trade.Buy(lots, _Symbol, 0, sl, tp, "8p15m L mkt") && InpAlertLimit) Notify("BUY at market (price already in zone) @ " + DoubleToString(ask, _Digits) + lv);
      }
      else if(ask - e > minDist)
      {
         if(trade.BuyLimit(lots, e, _Symbol, sl, tp, ORDER_TIME_GTC, 0, "8p15m L") && InpAlertLimit) Notify("BUY LIMIT placed @ " + DoubleToString(e, _Digits) + lv);
      }
   }
}

void ShowStats()
{
   if(!InpShowStats) return;
   int nT = nWin + nLoss + nBE;
   string st[] = {"idle", "swept - waiting MSS", "armed - waiting retest", "in trade", "MSS outside - waiting closure/FVG"};
   string s = "8p 15m Sweep EA (" + setName + " settings)\n";
   s += "15m H / L: " + (haveLevels ? DoubleToString(rngH, _Digits) + " / " + DoubleToString(rngL, _Digits) : "-") + "\n";
   s += "State: " + st[state] + (state >= 2 && state != 4 ? "  entry " + DoubleToString(entryPx, _Digits) + " (" + zoneName + "), TP " + DoubleToString(tpPx, _Digits) + " (" + tgtName + ")" : "") + "\n";
   s += "Setups: " + IntegerToString(nSetups) + "\n";
   s += "Trades (W/L/BE): " + IntegerToString(nT) + " (" + IntegerToString(nWin) + " / " + IntegerToString(nLoss) + " / " + IntegerToString(nBE) + ")\n";
   s += "Exits (TP / SL / BE): " + IntegerToString(exTP) + " / " + IntegerToString(exSL) + " / " + IntegerToString(exBE) + (nT > 0 ? "   TP hit rate " + DoubleToString(exTP * 100.0 / nT, 1) + "%" : "") + "\n";
   s += "Win rate: " + (nT > 0 ? DoubleToString(nWin * 100.0 / nT, 1) + "%" : "-") + "\n";
   s += "Net R: " + DoubleToString(netR, 2) + "   Max DD (R): " + DoubleToString(maxDD, 2);
   Comment(s);
}

//+------------------------------------------------------------------+
void OnTick()
{
   CheckFill();
   CheckPartial();
   datetime t1 = iTime(_Symbol, PERIOD_M1, 1);
   if(t1 == 0) return;
   if(t1 != lastBarT)
   {
      lastBarT = t1;
      int got = CopyRates(_Symbol, PERIOD_M1, 1, NBARS, r);
      if(got >= 400)
      {
         ProcessBar();
         SyncOrders();
         ShowStats();
      }
   }
}
//+------------------------------------------------------------------+
