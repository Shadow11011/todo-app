//+------------------------------------------------------------------+
//|                                       Scalping_PropFirm.mq5      |
//|  Pivot-breakout scalper with aggressive trailing stop.            |
//|  Final propfirm-ready synthesis of the 4-part build:              |
//|    1) Forex EA  (USDJPY/GBPUSD/EURUSD)                            |
//|    2) Gold/Bitcoin/Indices (TP/SL as % of price)                  |
//|    3) Filters: News calendar / RSI / MA distance                  |
//|    4) PropFirm: drawdown caps, panel, multi-mode trailing,        |
//|                 day-of-week, lot sizing, broker stop-level guard. |
//+------------------------------------------------------------------+
#property strict
#property copyright   ""
#property version     "1.00"
#property description "Pivot-breakout scalper with prop-firm guardrails."

#include <Trade\Trade.mqh>
#include <Trade\PositionInfo.mqh>
#include <Trade\OrderInfo.mqh>

#include "..\..\Include\PropFirmPanel.mqh"

CTrade          trade;
CPositionInfo   pos_info;
COrderInfo      ord_info;
CPropFirmPanel  panel;

//==================================================================
//  ENUMS
//==================================================================
enum ENUM_SYSTEM_TYPE { SYS_FIXED_PIPS = 0, SYS_PCT_PRICE = 1 };

enum ENUM_LOT_TYPE
  {
   LOT_FIXED          = 0,
   LOT_PCT_BALANCE    = 1,
   LOT_PCT_EQUITY     = 2,
   LOT_PCT_FREEMARGIN = 3
  };

enum ENUM_TSL_TYPE
  {
   TSL_DEFAULT      = 0,   // aggressive: bid - tsl_points
   TSL_PREV_CANDLE  = 1,   // trail on prev candle low/high
   TSL_FAST_MA      = 2,   // trail on fast MA
   TSL_ICHI_TENKAN  = 3    // trail on Ichimoku tenkan-sen
  };

enum ENUM_HOUR
  {
   H_INACTIVE = 0,
   H_01=1,H_02=2,H_03=3,H_04=4,H_05=5,H_06=6,H_07=7,H_08=8,
   H_09=9,H_10=10,H_11=11,H_12=12,H_13=13,H_14=14,H_15=15,
   H_16=16,H_17=17,H_18=18,H_19=19,H_20=20,H_21=21,H_22=22,H_23=23
  };

enum ENUM_NEWS_SEP { NEWS_SEP_COMMA = 0, NEWS_SEP_SEMI = 1 };

//==================================================================
//  INPUTS
//==================================================================
input group "=== Common Trading Inputs ==="
input ENUM_SYSTEM_TYPE InpSystemType    = SYS_FIXED_PIPS; // Trade profile
input ENUM_TIMEFRAMES  InpTF            = PERIOD_M5;      // Time frame
input long             InpMagic         = 250118;         // Magic number
input string           InpComment       = "PFScalper";    // Trade comment
input int              InpBarsN         = 100;            // Pivot lookback bars (left & right)
input int              InpExpirationBars= 100;            // Order expiration (bars)
input ENUM_HOUR        InpStartHour     = H_06;           // Trading start hour
input ENUM_HOUR        InpEndHour       = H_21;           // Trading end hour
input bool             InpHideIndicators= true;           // Hide indicators in tester
input color            InpColorOn       = clrBlack;       // Chart color when trading
input color            InpColorOff      = clrPurple;      // Chart color when disabled
input color            InpColorWon      = clrDarkGreen;   // Chart color when target hit

input group "=== Lot Sizing ==="
input ENUM_LOT_TYPE    InpLotType       = LOT_PCT_BALANCE;// Lot calc method
input double           InpRiskPct       = 2.0;            // Risk % (balance/equity/freemargin)
input double           InpFixedLots     = 0.01;           // Fixed lots

input group "=== Forex Profile (fixed pips) ==="
input double InpTpPoints_FX        = 200;  // TP (points: 10 pts = 1 pip)
input double InpSlPoints_FX        = 200;  // SL (points)
input double InpTrigPoints_FX      = 15;   // Move SL to BE+ after price moves N points in profit
input double InpTslPoints_FX       = 10;   // Trailing distance (points) once active
input double InpOrderDistPoints_FX = 100;  // Min distance between price and pending stop order

input group "=== Percentage-of-price Profile (BTC/Gold/Indices) ==="
input double InpTpPct_PoP          = 0.40; // TP as % of price
input double InpSlPct_PoP          = 0.40; // SL as % of price
input double InpTrigPctOfSL_PoP    = 7.5;  // Trail trigger as % of SL
input double InpTslPctOfSL_PoP     = 5.0;  // Trail distance as % of SL
input double InpOrdDistPctOfSL_PoP = 50.0; // Min order distance as % of SL

input group "=== Trailing Stop Management ==="
input ENUM_TSL_TYPE InpTslType   = TSL_DEFAULT; // Trail type (after break-even)
input int           InpPrevCandle= 1;           // Prev-candle count (if PREV_CANDLE)
input int           InpFastMA    = 12;          // Fast MA period (if FAST_MA)

input group "=== News Filter ==="
input bool          InpNewsOn        = true;
input ENUM_NEWS_SEP InpNewsSep       = NEWS_SEP_COMMA;
input string        InpKeyNews       = "NFP,Non-Farm,interest rate,FOMC,CPI";
input string        InpNewsCurrencies= "USD,EUR,GBP,JPY";
input int           InpNewsLookupDays= 7;
input int           InpStopBeforeMin = 30;      // Stop trading N min before
input int           InpStartAfterMin = 30;      // Resume trading N min after

input group "=== RSI Filter ==="
input bool          InpRsiOn         = true;
input ENUM_TIMEFRAMES InpRsiTF       = PERIOD_H1;
input int           InpRsiPeriod     = 14;
input double        InpRsiUpper      = 80;
input double        InpRsiLower      = 20;

input group "=== Moving Average Distance Filter ==="
input bool          InpMaOn          = false;
input ENUM_TIMEFRAMES InpMaTF        = PERIOD_H4;
input int           InpMaPeriod      = 200;
input double        InpMaDistPct     = 3.0;     // % away from MA to disable

input group "=== Trading Allowed by Day ==="
input bool InpMon=true, InpTue=true, InpWed=true, InpThu=true, InpFri=true, InpSat=true, InpSun=true;

input group "=== PropFirm Rule Settings ==="
input double   InpInitialBalance = 5000;       // Starting challenge balance
input double   InpProfitTargetPct= 10;         // Profit target (%) — stop after hit
input datetime InpChallengeStart = D'2025.01.01 00:00';
input double   InpMaxDD_Day      = 3;          // Max day DD (%) — safety margin under firm limit
input double   InpMaxDD_Week     = 7;
input double   InpMaxDD_Month    = 7;
input double   InpMaxDD_All      = 7;
input bool     InpResetState     = false;      // Wipe persisted state at next init

//==================================================================
//  GLOBAL STATE
//==================================================================
//--- effective trade params (filled at init/on first tick based on profile)
double g_tp_points        = 0;
double g_sl_points        = 0;
double g_trig_points      = 0;
double g_tsl_points       = 0;
double g_orderdist_points = 0;

//--- indicator handles
int    g_h_rsi       = INVALID_HANDLE;
int    g_h_ma_dist   = INVALID_HANDLE;
int    g_h_fast_ma   = INVALID_HANDLE;
int    g_h_ichimoku  = INVALID_HANDLE;

//--- bookkeeping
int    g_bars_last_traded = 0;
bool   g_trading_enabled  = true;
string g_trading_msg      = "";   // "" => no msg; "printed" => already printed

//--- propfirm tracking
double   g_bal_initial  = 0;
double   g_bal_day      = 0;
double   g_bal_week     = 0;
double   g_bal_month    = 0;
double   g_eq_high_day  = 0;
double   g_eq_high_week = 0;
double   g_eq_high_mo   = 0;
double   g_eq_high_all  = 0;
double   g_dd_day_pct   = 0;
double   g_dd_week_pct  = 0;
double   g_dd_month_pct = 0;
double   g_dd_all_pct   = 0;
double   g_pl_day_pct   = 0;
double   g_pl_week_pct  = 0;
double   g_pl_month_pct = 0;
double   g_pl_all_pct   = 0;
datetime g_next_week_roll  = 0;
datetime g_next_month_roll = 0;
int      g_last_day_seen   = -1;
bool     g_target_hit      = false;
bool     g_dd_locked       = false;

//==================================================================
//  HELPERS
//==================================================================
bool IsNewBar()
  {
   static datetime prev_time = 0;
   datetime t = iTime(_Symbol, InpTF, 0);
   if(t != prev_time)
     {
      prev_time = t;
      return true;
     }
   return false;
  }

//--- find a pivot high N bars back (left and right both = InpBarsN)
double FindHigh()
  {
   double highest = 0;
   for(int i = InpBarsN; i < InpBarsN * 4; i++)
     {
      double h = iHigh(_Symbol, InpTF, i);
      int hi_idx = iHighest(_Symbol, InpTF, MODE_HIGH, InpBarsN*2+1, i-InpBarsN);
      if(hi_idx == i && h > highest)
         return h;
     }
   return -1;
  }

double FindLow()
  {
   double lowest = DBL_MAX;
   for(int i = InpBarsN; i < InpBarsN * 4; i++)
     {
      double l = iLow(_Symbol, InpTF, i);
      int lo_idx = iLowest(_Symbol, InpTF, MODE_LOW, InpBarsN*2+1, i-InpBarsN);
      if(lo_idx == i && l < lowest)
         return l;
     }
   return -1;
  }

//==================================================================
//  LOT CALC
//==================================================================
double CalculateLots(const double sl_points)
  {
   double lots = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);

   double balance     = AccountInfoDouble(ACCOUNT_BALANCE);
   double equity      = AccountInfoDouble(ACCOUNT_EQUITY);
   double free_margin = AccountInfoDouble(ACCOUNT_MARGIN_FREE);
   double risk        = 0;

   switch(InpLotType)
     {
      case LOT_FIXED:          return InpFixedLots;
      case LOT_PCT_BALANCE:    risk = balance     * InpRiskPct / 100.0; break;
      case LOT_PCT_EQUITY:     risk = equity      * InpRiskPct / 100.0; break;
      case LOT_PCT_FREEMARGIN: risk = free_margin * InpRiskPct / 100.0; break;
     }

   double tick_size  = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_SIZE);
   double tick_value = SymbolInfoDouble(_Symbol, SYMBOL_TRADE_TICK_VALUE);
   double lot_step   = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_STEP);
   if(tick_size <= 0 || tick_value <= 0 || lot_step <= 0)
      return lots;

   double money_per_lot_per_point = (tick_value / tick_size) * _Point;
   double risk_per_lot            = sl_points * money_per_lot_per_point;
   if(risk_per_lot <= 0) return lots;

   lots = NormalizeDouble(risk / risk_per_lot / lot_step, 0) * lot_step;

   double v_min   = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MIN);
   double v_max   = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_MAX);
   double v_limit = SymbolInfoDouble(_Symbol, SYMBOL_VOLUME_LIMIT);

   if(v_limit > 0) lots = MathMin(lots, v_limit);
   if(v_max   > 0) lots = MathMin(lots, v_max);
   if(v_min   > 0) lots = MathMax(lots, v_min);

   return NormalizeDouble(lots, 2);
  }

//==================================================================
//  ORDER PLACEMENT
//==================================================================
datetime ExpirationTime()
  {
   return iTime(_Symbol, InpTF, 0) + InpExpirationBars * PeriodSeconds(InpTF);
  }

void ExecuteBuy(const double entry_price)
  {
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   if(ask > entry_price - g_orderdist_points * _Point)
      return;

   double tp = entry_price + g_tp_points * _Point;
   double sl = entry_price - g_sl_points * _Point;
   double lots = CalculateLots(g_sl_points);
   if(lots <= 0) return;

   trade.BuyStop(lots, entry_price, _Symbol, sl, tp,
                 ORDER_TIME_SPECIFIED, ExpirationTime(), InpComment);
   g_bars_last_traded = Bars(_Symbol, InpTF);
  }

void ExecuteSell(const double entry_price)
  {
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   if(bid < entry_price + g_orderdist_points * _Point)
      return;

   double tp = entry_price - g_tp_points * _Point;
   double sl = entry_price + g_sl_points * _Point;
   double lots = CalculateLots(g_sl_points);
   if(lots <= 0) return;

   trade.SellStop(lots, entry_price, _Symbol, sl, tp,
                  ORDER_TIME_SPECIFIED, ExpirationTime(), InpComment);
   g_bars_last_traded = Bars(_Symbol, InpTF);
  }

void CloseAllOrders()
  {
   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      if(!ord_info.SelectByIndex(i)) continue;
      if(ord_info.Symbol() != _Symbol) continue;
      if(ord_info.Magic() != (long)InpMagic) continue;
      trade.OrderDelete(ord_info.Ticket());
     }
  }

//==================================================================
//  TRAILING STOP
//==================================================================
void TrailStopLoss()
  {
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double bid = SymbolInfoDouble(_Symbol, SYMBOL_BID);
   long   stop_level = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
   double indi[1];

   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      if(!pos_info.SelectByIndex(i)) continue;
      if(pos_info.Symbol() != _Symbol) continue;
      if(pos_info.Magic()  != (long)InpMagic) continue;

      ulong  ticket  = pos_info.Ticket();
      double cur_sl  = pos_info.StopLoss();
      double cur_tp  = pos_info.TakeProfit();
      double open    = pos_info.PriceOpen();

      if(pos_info.PositionType() == POSITION_TYPE_BUY)
        {
         if(bid - open <= g_trig_points * _Point) continue;

         double new_sl = cur_sl;

         //--- step 1: first move to break-even-plus (aggressive default trail at TSL)
         if(cur_sl < open)
           {
            new_sl = bid - g_tsl_points * _Point;
           }
         else
           {
            //--- step 2: subsequent trail by selected mode
            switch(InpTslType)
              {
               case TSL_DEFAULT:
                  new_sl = bid - g_tsl_points * _Point;
                  break;
               case TSL_PREV_CANDLE:
                  new_sl = iLow(_Symbol, InpTF, MathMax(InpPrevCandle, 1));
                  break;
               case TSL_FAST_MA:
                  if(CopyBuffer(g_h_fast_ma, 0, 1, 1, indi) > 0) new_sl = indi[0];
                  break;
               case TSL_ICHI_TENKAN:
                  if(CopyBuffer(g_h_ichimoku, 0, 1, 1, indi) > 0) new_sl = indi[0];
                  break;
              }
           }

         //--- guards: only push SL up, must be below bid, respect broker stop level
         if(new_sl > cur_sl && new_sl < bid - stop_level * _Point && new_sl > 0)
            trade.PositionModify(ticket, new_sl, cur_tp);
        }
      else if(pos_info.PositionType() == POSITION_TYPE_SELL)
        {
         if(open - ask <= g_trig_points * _Point) continue;

         double new_sl = cur_sl;

         if(cur_sl > open || cur_sl == 0)
           {
            new_sl = ask + g_tsl_points * _Point;
           }
         else
           {
            switch(InpTslType)
              {
               case TSL_DEFAULT:
                  new_sl = ask + g_tsl_points * _Point;
                  break;
               case TSL_PREV_CANDLE:
                  new_sl = iHigh(_Symbol, InpTF, MathMax(InpPrevCandle, 1));
                  break;
               case TSL_FAST_MA:
                  if(CopyBuffer(g_h_fast_ma, 0, 1, 1, indi) > 0) new_sl = indi[0];
                  break;
               case TSL_ICHI_TENKAN:
                  if(CopyBuffer(g_h_ichimoku, 0, 1, 1, indi) > 0) new_sl = indi[0];
                  break;
              }
           }

         if((new_sl < cur_sl || cur_sl == 0) && new_sl > ask + stop_level * _Point && new_sl > 0)
            trade.PositionModify(ticket, new_sl, cur_tp);
        }
     }
  }

//==================================================================
//  FILTERS
//==================================================================
//--- helper: split CSV/semi list of trimmed uppercase tokens
int SplitTokens(const string src, const string sep, string &out[])
  {
   string raw[];
   int n = StringSplit(src, StringGetCharacter(sep, 0), raw);
   ArrayResize(out, n);
   for(int i = 0; i < n; i++)
     {
      string s = raw[i];
      StringTrimLeft(s);
      StringTrimRight(s);
      StringToUpper(s);
      out[i] = s;
     }
   return n;
  }

bool IsUpcomingNews()
  {
   static datetime last_news_avoided = 0;
   if(!InpNewsOn) return false;

   //--- still inside cooldown after a previously-avoided event?
   if(last_news_avoided > 0 &&
      TimeCurrent() - last_news_avoided < InpStartAfterMin * 60)
      return true;

   string sep = (InpNewsSep == NEWS_SEP_COMMA) ? "," : ";";
   string keys[], ccys[];
   int nk = SplitTokens(InpKeyNews, sep, keys);
   int nc = SplitTokens(InpNewsCurrencies, sep, ccys);
   if(nk == 0 || nc == 0) return false;

   MqlCalendarValue values[];
   datetime start_t = TimeCurrent();
   datetime end_t   = start_t + InpNewsLookupDays * PeriodSeconds(PERIOD_D1);
   if(CalendarValueHistory(values, start_t, end_t) <= 0) return false;

   for(int i = 0; i < ArraySize(values); i++)
     {
      MqlCalendarEvent ev;
      if(!CalendarEventById(values[i].event_id, ev)) continue;
      MqlCalendarCountry ctry;
      if(!CalendarCountryById(ev.country_id, ctry)) continue;

      string ev_ccy = ctry.currency;
      StringToUpper(ev_ccy);
      bool ccy_ok = false;
      for(int j = 0; j < nc; j++) if(ccys[j] == ev_ccy) { ccy_ok = true; break; }
      if(!ccy_ok) continue;

      string ev_name = ev.name;
      string ev_up   = ev_name;
      StringToUpper(ev_up);
      bool keyword_match = false;
      for(int j = 0; j < nk; j++)
         if(keys[j] != "" && StringFind(ev_up, keys[j]) >= 0) { keyword_match = true; break; }
      if(!keyword_match) continue;

      Comment("Next news: ", ev_ccy, " ", ev_name, " @ ", TimeToString(values[i].time));

      if((long)(values[i].time - TimeCurrent()) < InpStopBeforeMin * 60)
        {
         last_news_avoided = values[i].time;
         if(g_trading_msg == "" || g_trading_msg != "printed")
            g_trading_msg = StringFormat("Trading paused: upcoming news %s %s", ev_ccy, ev_name);
         return true;
        }
      //--- earliest matching future event is the only one that matters
      return false;
     }
   return false;
  }

bool IsRsiBlocked()
  {
   if(!InpRsiOn) return false;
   if(g_h_rsi == INVALID_HANDLE) return false;
   double buf[1];
   if(CopyBuffer(g_h_rsi, 0, 0, 1, buf) <= 0) return false;
   double v = buf[0];
   if(v > InpRsiUpper || v < InpRsiLower)
     {
      if(g_trading_msg == "" || g_trading_msg != "printed")
         g_trading_msg = StringFormat("Trading paused: RSI %.1f outside [%.0f,%.0f]",
                                      v, InpRsiLower, InpRsiUpper);
      return true;
     }
   return false;
  }

bool IsMaBlocked()
  {
   if(!InpMaOn) return false;
   if(g_h_ma_dist == INVALID_HANDLE) return false;
   double buf[1];
   if(CopyBuffer(g_h_ma_dist, 0, 0, 1, buf) <= 0) return false;
   double ma  = buf[0];
   double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
   double upper = ma * (1.0 + InpMaDistPct/100.0);
   double lower = ma * (1.0 - InpMaDistPct/100.0);
   if(ask > upper || ask < lower)
     {
      if(g_trading_msg == "" || g_trading_msg != "printed")
         g_trading_msg = StringFormat("Trading paused: price %.5f beyond %.1f%% of MA %.5f",
                                      ask, InpMaDistPct, ma);
      return true;
     }
   return false;
  }

bool IsTradingAllowedByDay()
  {
   MqlDateTime now;
   TimeToStruct(TimeCurrent(), now);
   bool ok = false;
   switch(now.day_of_week)
     {
      case 0: ok = InpSun; break;
      case 1: ok = InpMon; break;
      case 2: ok = InpTue; break;
      case 3: ok = InpWed; break;
      case 4: ok = InpThu; break;
      case 5: ok = InpFri; break;
      case 6: ok = InpSat; break;
     }
   if(!ok)
     {
      if(g_trading_msg == "" || g_trading_msg != "printed")
         g_trading_msg = "Trading paused: day-of-week disabled";
     }
   return ok;
  }

//==================================================================
//  PROPFIRM STATE PERSISTENCE
//  State survives MT5 restarts/recompiles via GlobalVariables.
//  Key prefix scopes the variables to magic+symbol so multiple
//  instances on the same terminal don't collide.
//==================================================================
string PfKey(const string field)
  {
   return StringFormat("PFS_%I64u_%s_%s", (long)InpMagic, _Symbol, field);
  }

void PfSetD(const string field, const double v) { GlobalVariableSet(PfKey(field), v); }
double PfGetD(const string field, const double def_v)
  {
   string k = PfKey(field);
   if(!GlobalVariableCheck(k)) return def_v;
   return GlobalVariableGet(k);
  }

void SavePropFirmState()
  {
   PfSetD("bal_initial",   g_bal_initial);
   PfSetD("bal_day",       g_bal_day);
   PfSetD("bal_week",      g_bal_week);
   PfSetD("bal_month",     g_bal_month);
   PfSetD("eq_high_day",   g_eq_high_day);
   PfSetD("eq_high_week",  g_eq_high_week);
   PfSetD("eq_high_mo",    g_eq_high_mo);
   PfSetD("eq_high_all",   g_eq_high_all);
   PfSetD("dd_day_pct",    g_dd_day_pct);
   PfSetD("dd_week_pct",   g_dd_week_pct);
   PfSetD("dd_month_pct",  g_dd_month_pct);
   PfSetD("dd_all_pct",    g_dd_all_pct);
   PfSetD("pl_day_pct",    g_pl_day_pct);
   PfSetD("pl_week_pct",   g_pl_week_pct);
   PfSetD("pl_month_pct",  g_pl_month_pct);
   PfSetD("pl_all_pct",    g_pl_all_pct);
   PfSetD("next_week_roll",  (double)g_next_week_roll);
   PfSetD("next_month_roll", (double)g_next_month_roll);
   PfSetD("last_day_seen",   (double)g_last_day_seen);
   PfSetD("target_hit",      g_target_hit ? 1.0 : 0.0);
   PfSetD("dd_locked",       g_dd_locked  ? 1.0 : 0.0);
  }

//--- returns true if any persisted state was found (i.e. this is a resume)
bool LoadPropFirmState()
  {
   if(!GlobalVariableCheck(PfKey("bal_initial"))) return false;
   g_bal_initial   = PfGetD("bal_initial",   g_bal_initial);
   g_bal_day       = PfGetD("bal_day",       g_bal_day);
   g_bal_week      = PfGetD("bal_week",      g_bal_week);
   g_bal_month     = PfGetD("bal_month",     g_bal_month);
   g_eq_high_day   = PfGetD("eq_high_day",   g_eq_high_day);
   g_eq_high_week  = PfGetD("eq_high_week",  g_eq_high_week);
   g_eq_high_mo    = PfGetD("eq_high_mo",    g_eq_high_mo);
   g_eq_high_all   = PfGetD("eq_high_all",   g_eq_high_all);
   g_dd_day_pct    = PfGetD("dd_day_pct",    g_dd_day_pct);
   g_dd_week_pct   = PfGetD("dd_week_pct",   g_dd_week_pct);
   g_dd_month_pct  = PfGetD("dd_month_pct",  g_dd_month_pct);
   g_dd_all_pct    = PfGetD("dd_all_pct",    g_dd_all_pct);
   g_pl_day_pct    = PfGetD("pl_day_pct",    g_pl_day_pct);
   g_pl_week_pct   = PfGetD("pl_week_pct",   g_pl_week_pct);
   g_pl_month_pct  = PfGetD("pl_month_pct",  g_pl_month_pct);
   g_pl_all_pct    = PfGetD("pl_all_pct",    g_pl_all_pct);
   g_next_week_roll  = (datetime)PfGetD("next_week_roll",  (double)g_next_week_roll);
   g_next_month_roll = (datetime)PfGetD("next_month_roll", (double)g_next_month_roll);
   g_last_day_seen   = (int)PfGetD("last_day_seen", (double)g_last_day_seen);
   g_target_hit      = PfGetD("target_hit", 0.0) > 0.5;
   g_dd_locked       = PfGetD("dd_locked",  0.0) > 0.5;
   return true;
  }

void ClearPropFirmState()
  {
   string prefix = StringFormat("PFS_%I64u_%s_", (long)InpMagic, _Symbol);
   for(int i = GlobalVariablesTotal() - 1; i >= 0; i--)
     {
      string n = GlobalVariableName(i);
      if(StringFind(n, prefix) == 0)
         GlobalVariableDel(n);
     }
  }

//==================================================================
//  PROPFIRM TRACKING
//==================================================================
void UpdateInitialBalances()
  {
   MqlDateTime now_s;
   TimeToStruct(TimeCurrent(), now_s);

   //--- new day rollover
   if(now_s.day != g_last_day_seen)
     {
      g_bal_day      = AccountInfoDouble(ACCOUNT_BALANCE);
      g_eq_high_day  = g_bal_day;
      g_dd_day_pct   = 0;
      g_pl_day_pct   = 0;
      g_last_day_seen = now_s.day;
     }

   //--- 7-day window
   if(TimeCurrent() >= g_next_week_roll)
     {
      g_bal_week     = AccountInfoDouble(ACCOUNT_BALANCE);
      g_eq_high_week = g_bal_week;
      g_dd_week_pct  = 0;
      g_pl_week_pct  = 0;
      g_next_week_roll = TimeCurrent() + 7 * PeriodSeconds(PERIOD_D1);
     }

   //--- 30-day window
   if(TimeCurrent() >= g_next_month_roll)
     {
      g_bal_month     = AccountInfoDouble(ACCOUNT_BALANCE);
      g_eq_high_mo    = g_bal_month;
      g_dd_month_pct  = 0;
      g_pl_month_pct  = 0;
      g_next_month_roll = TimeCurrent() + 30 * PeriodSeconds(PERIOD_D1);
     }
  }

void UpdatePropFirmValues()
  {
   double eq = AccountInfoDouble(ACCOUNT_EQUITY);

   if(g_bal_day > 0)
     {
      g_pl_day_pct = (eq - g_bal_day) * 100.0 / g_bal_day;
      if(eq > g_eq_high_day) g_eq_high_day = eq;
      double dd = (eq - g_eq_high_day) * 100.0 / g_eq_high_day;
      if(dd < g_dd_day_pct) g_dd_day_pct = dd;
     }
   if(g_bal_week > 0)
     {
      g_pl_week_pct = (eq - g_bal_week) * 100.0 / g_bal_week;
      if(eq > g_eq_high_week) g_eq_high_week = eq;
      double dd = (eq - g_eq_high_week) * 100.0 / g_eq_high_week;
      if(dd < g_dd_week_pct) g_dd_week_pct = dd;
     }
   if(g_bal_month > 0)
     {
      g_pl_month_pct = (eq - g_bal_month) * 100.0 / g_bal_month;
      if(eq > g_eq_high_mo) g_eq_high_mo = eq;
      double dd = (eq - g_eq_high_mo) * 100.0 / g_eq_high_mo;
      if(dd < g_dd_month_pct) g_dd_month_pct = dd;
     }
   if(g_bal_initial > 0)
     {
      g_pl_all_pct = (eq - g_bal_initial) * 100.0 / g_bal_initial;
      if(eq > g_eq_high_all) g_eq_high_all = eq;
      double dd = (eq - g_eq_high_all) * 100.0 / g_eq_high_all;
      if(dd < g_dd_all_pct) g_dd_all_pct = dd;
     }
  }

bool IsPropFirmAllowed()
  {
   if(g_pl_all_pct >= InpProfitTargetPct)
     {
      g_target_hit = true;
      if(g_trading_msg == "" || g_trading_msg != "printed")
         g_trading_msg = "Profit target reached — stop trading.";
      return false;
     }
   if(g_dd_day_pct   < -InpMaxDD_Day  ) { g_dd_locked = true; g_trading_msg = "Day DD cap hit";   return false; }
   if(g_dd_week_pct  < -InpMaxDD_Week ) { g_dd_locked = true; g_trading_msg = "Week DD cap hit";  return false; }
   if(g_dd_month_pct < -InpMaxDD_Month) { g_dd_locked = true; g_trading_msg = "Month DD cap hit"; return false; }
   if(g_dd_all_pct   < -InpMaxDD_All  ) { g_dd_locked = true; g_trading_msg = "All-time DD cap hit"; return false; }
   return true;
  }

//==================================================================
//  ASSIGN EFFECTIVE TRADE PARAMS BY PROFILE
//==================================================================
void AssignProfileParams()
  {
   if(InpSystemType == SYS_FIXED_PIPS)
     {
      g_tp_points        = InpTpPoints_FX;
      g_sl_points        = InpSlPoints_FX;
      g_trig_points      = InpTrigPoints_FX;
      g_tsl_points       = InpTslPoints_FX;
      g_orderdist_points = InpOrderDistPoints_FX;
     }
   else
     {
      double ask = SymbolInfoDouble(_Symbol, SYMBOL_ASK);
      if(ask <= 0 || _Point <= 0) return;
      g_tp_points        = ask * (InpTpPct_PoP/100.0) / _Point;
      g_sl_points        = ask * (InpSlPct_PoP/100.0) / _Point;
      g_trig_points      = g_sl_points * (InpTrigPctOfSL_PoP/100.0);
      g_tsl_points       = g_sl_points * (InpTslPctOfSL_PoP/100.0);
      g_orderdist_points = g_sl_points * (InpOrdDistPctOfSL_PoP/100.0);
     }

   //--- broker stop level guard: trailing distance must be >= broker minimum
   long stop_level = SymbolInfoInteger(_Symbol, SYMBOL_TRADE_STOPS_LEVEL);
   if(g_tsl_points < (double)stop_level)
     {
      PrintFormat("[%s] TSL %.0f below broker min %d. Overriding.",
                  _Symbol, g_tsl_points, (int)stop_level);
      g_tsl_points = (double)stop_level;
     }
   if(g_trig_points < g_tsl_points)
      g_trig_points = g_tsl_points;
  }

//==================================================================
//  INIT / DEINIT
//==================================================================
int OnInit()
  {
   trade.SetExpertMagicNumber(InpMagic);
   trade.SetTypeFillingBySymbol(_Symbol);

   ChartSetInteger(0, CHART_SHOW_GRID, false);
   ChartSetInteger(0, CHART_COLOR_BACKGROUND, InpColorOn);

   g_h_rsi      = iRSI(_Symbol, InpRsiTF, InpRsiPeriod, PRICE_CLOSE);
   g_h_ma_dist  = iMA(_Symbol, InpMaTF, InpMaPeriod, 0, MODE_EMA, PRICE_CLOSE);
   g_h_fast_ma  = iMA(_Symbol, InpTF,   InpFastMA,   0, MODE_EMA, PRICE_CLOSE);
   g_h_ichimoku = iIchimoku(_Symbol, InpTF, 9, 26, 52);

   if(InpHideIndicators)
     {
      ChartIndicatorDelete(0, 0, "");
     }

   //--- initial balances (default state, possibly overwritten by LoadPropFirmState)
   g_bal_initial = InpInitialBalance > 0 ? InpInitialBalance : AccountInfoDouble(ACCOUNT_BALANCE);
   g_bal_day     = AccountInfoDouble(ACCOUNT_BALANCE);
   g_bal_week    = g_bal_day;
   g_bal_month   = g_bal_day;
   g_eq_high_day = g_bal_day;
   g_eq_high_week= g_bal_day;
   g_eq_high_mo  = g_bal_day;
   g_eq_high_all = MathMax(g_bal_initial, g_bal_day);
   g_next_week_roll  = InpChallengeStart + 7 * PeriodSeconds(PERIOD_D1);
   g_next_month_roll = InpChallengeStart + 30 * PeriodSeconds(PERIOD_D1);

   MqlDateTime now_s;
   TimeToStruct(TimeCurrent(), now_s);
   g_last_day_seen = now_s.day;

   //--- persistence: wipe if requested, otherwise resume
   if(InpResetState)
     {
      ClearPropFirmState();
      Print("PropFirm state cleared by InpResetState=true");
     }
   else if(LoadPropFirmState())
     {
      PrintFormat("PropFirm state resumed: initial=%.2f eq_high_all=%.2f dd_all=%.2f%% pl_all=%.2f%%",
                  g_bal_initial, g_eq_high_all, g_dd_all_pct, g_pl_all_pct);
     }

   AssignProfileParams();

   if(!panel.OnInitPanel("PropFirm Stats"))
      Print("Panel init failed");

   return INIT_SUCCEEDED;
  }

void OnDeinit(const int reason)
  {
   panel.Destroy(reason);
   if(g_h_rsi      != INVALID_HANDLE) IndicatorRelease(g_h_rsi);
   if(g_h_ma_dist  != INVALID_HANDLE) IndicatorRelease(g_h_ma_dist);
   if(g_h_fast_ma  != INVALID_HANDLE) IndicatorRelease(g_h_fast_ma);
   if(g_h_ichimoku != INVALID_HANDLE) IndicatorRelease(g_h_ichimoku);
  }

void OnChartEvent(const int id, const long &lparam, const double &dparam, const string &sparam)
  {
   panel.OnChartEventPanel(id, lparam, dparam, sparam);
  }

//==================================================================
//  ENABLE/DISABLE PLUMBING
//==================================================================
void DisableTrading(const string reason)
  {
   CloseAllOrders();
   g_trading_enabled = false;
   ChartSetInteger(0, CHART_COLOR_BACKGROUND, g_target_hit ? InpColorWon : InpColorOff);
   if(g_trading_msg == "" || g_trading_msg != "printed")
     {
      Print(reason);
      g_trading_msg = "printed";
     }
  }

void EnableTrading()
  {
   if(g_trading_enabled) return;
   g_trading_enabled = true;
   g_trading_msg = "";
   ChartSetInteger(0, CHART_COLOR_BACKGROUND, InpColorOn);
   Print("Trading enabled.");
  }

void RefreshPanel()
  {
   SPanelData d;
   d.bal_day      = g_bal_day;
   d.bal_week     = g_bal_week;
   d.bal_month    = g_bal_month;
   d.bal_initial  = g_bal_initial;
   d.eq_high_day  = g_eq_high_day;
   d.eq_high_week = g_eq_high_week;
   d.eq_high_month= g_eq_high_mo;
   d.eq_high_all  = g_eq_high_all;
   d.dd_day_pct   = g_dd_day_pct;
   d.dd_week_pct  = g_dd_week_pct;
   d.dd_month_pct = g_dd_month_pct;
   d.dd_all_pct   = g_dd_all_pct;
   d.pl_day_pct   = g_pl_day_pct;
   d.pl_week_pct  = g_pl_week_pct;
   d.pl_month_pct = g_pl_month_pct;
   d.pl_all_pct   = g_pl_all_pct;
   d.dd_limit_day = InpMaxDD_Day;
   d.dd_limit_week= InpMaxDD_Week;
   d.dd_limit_month=InpMaxDD_Month;
   d.dd_limit_all = InpMaxDD_All;
   panel.Update(d);
   SavePropFirmState();
  }

//==================================================================
//  ON TICK
//==================================================================
void OnTick()
  {
   //--- trail on every tick (price-sensitive)
   TrailStopLoss();

   //--- propfirm guard runs even off-bar
   UpdatePropFirmValues();

   //--- per-bar work below
   if(!IsNewBar()) return;

   UpdateInitialBalances();
   RefreshPanel();

   //--- percentage-of-price profile re-derives at every new bar so TP/SL track price
   if(InpSystemType == SYS_PCT_PRICE)
      AssignProfileParams();

   //--- gating
   bool blocked = false;
   blocked |= !IsTradingAllowedByDay();
   blocked |= IsUpcomingNews();
   blocked |= IsRsiBlocked();
   blocked |= IsMaBlocked();
   blocked |= !IsPropFirmAllowed();

   if(blocked)
     {
      DisableTrading(g_trading_msg);
      return;
     }
   EnableTrading();

   //--- session hours
   MqlDateTime t;
   TimeToStruct(TimeCurrent(), t);
   int hour = t.hour;
   if(InpStartHour != H_INACTIVE && hour < (int)InpStartHour) { CloseAllOrders(); return; }
   if(InpEndHour   != H_INACTIVE && hour >= (int)InpEndHour ) { CloseAllOrders(); return; }

   //--- count existing pending orders + positions belonging to us
   int my_buys = 0, my_sells = 0;
   for(int i = OrdersTotal() - 1; i >= 0; i--)
     {
      if(!ord_info.SelectByIndex(i)) continue;
      if(ord_info.Symbol() != _Symbol) continue;
      if(ord_info.Magic()  != (long)InpMagic) continue;
      if(ord_info.OrderType() == ORDER_TYPE_BUY_STOP)  my_buys++;
      if(ord_info.OrderType() == ORDER_TYPE_SELL_STOP) my_sells++;
     }
   for(int i = PositionsTotal() - 1; i >= 0; i--)
     {
      if(!pos_info.SelectByIndex(i)) continue;
      if(pos_info.Symbol() != _Symbol) continue;
      if(pos_info.Magic()  != (long)InpMagic) continue;
      if(pos_info.PositionType() == POSITION_TYPE_BUY)  my_buys++;
      if(pos_info.PositionType() == POSITION_TYPE_SELL) my_sells++;
     }

   //--- enforce gap since last placement (avoid stacking on the same pivot)
   int bars_now = Bars(_Symbol, InpTF);
   if(bars_now <= g_bars_last_traded) return;

   if(my_buys <= 0)
     {
      double h = FindHigh();
      if(h > 0) ExecuteBuy(h);
     }
   if(my_sells <= 0)
     {
      double l = FindLow();
      if(l > 0) ExecuteSell(l);
     }
  }
//+------------------------------------------------------------------+
