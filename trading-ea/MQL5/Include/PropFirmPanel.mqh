//+------------------------------------------------------------------+
//|                                              PropFirmPanel.mqh   |
//|   On-chart status panel for the scalping prop-firm EA.            |
//|   Tracks: beginning balance, equity high, drawdown, profit        |
//|   for: today / 7-day / 30-day / all-time.                         |
//+------------------------------------------------------------------+
#property strict

#include <Controls\Dialog.mqh>
#include <Controls\Label.mqh>

//--- override dialog defaults so the panel reads well
#undef  CONTROLS_DIALOG_COLOR_CLIENT_BG
#undef  CONTROLS_FONT_NAME
#define CONTROLS_DIALOG_COLOR_CLIENT_BG   clrMidnightBlue
#define CONTROLS_FONT_NAME                "Consolas"

//--- panel inputs (the EA references these via include scope)
input group           "=== Panel Parameters ==="
input int             InpPanelWidth   = 320;     // panel width (px)
input int             InpPanelHeight  = 270;     // panel height (px)
input int             InpPanelFont    = 9;       // font size
input color           InpPanelText    = clrWhite;// value text color

//+------------------------------------------------------------------+
//| Numbers that the EA will fill in before calling Update()         |
//+------------------------------------------------------------------+
struct SPanelData
  {
   double  bal_day;        // balance at start of day
   double  bal_week;       // balance at start of 7d window
   double  bal_month;      // balance at start of 30d window
   double  bal_initial;    // initial challenge balance

   double  eq_high_day;
   double  eq_high_week;
   double  eq_high_month;
   double  eq_high_all;

   double  dd_day_pct;     // negative numbers, e.g. -2.3 means -2.3%
   double  dd_week_pct;
   double  dd_month_pct;
   double  dd_all_pct;

   double  pl_day_pct;
   double  pl_week_pct;
   double  pl_month_pct;
   double  pl_all_pct;

   double  dd_limit_day;   // user-set positive limits, e.g. 3.0 means 3%
   double  dd_limit_week;
   double  dd_limit_month;
   double  dd_limit_all;
  };

//+------------------------------------------------------------------+
//| CPropFirmPanel                                                   |
//+------------------------------------------------------------------+
class CPropFirmPanel : public CAppDialog
  {
private:
   CLabel  m_h_bb, m_bb_1d, m_bb_7d, m_bb_30d, m_bb_all;
   CLabel  m_h_eh, m_eh_1d, m_eh_7d, m_eh_30d, m_eh_all;
   CLabel  m_h_dd, m_dd_1d, m_dd_7d, m_dd_30d, m_dd_all;
   CLabel  m_h_pl, m_pl_1d, m_pl_7d, m_pl_30d, m_pl_all;

   bool    CreateLabel(CLabel &lbl, const string name,
                       const int x, const int y,
                       const string txt, const color clr,
                       const int font_delta=0);
   bool    BuildLabels();

public:
                     CPropFirmPanel(void);
                    ~CPropFirmPanel(void);
   bool              OnInitPanel(const string title);
   void              OnChartEventPanel(const int id, const long &lparam,
                                       const double &dparam, const string &sparam);
   void              Update(const SPanelData &d);
  };

CPropFirmPanel::CPropFirmPanel(void) {}
CPropFirmPanel::~CPropFirmPanel(void) {}

//+------------------------------------------------------------------+
bool CPropFirmPanel::OnInitPanel(const string title)
  {
   if(!Create(0, title, 0, 10, 30, 10 + InpPanelWidth, 30 + InpPanelHeight))
      return(false);
   if(!BuildLabels())
      return(false);
   if(!Run())
      return(false);
   ChartRedraw();
   return(true);
  }

//+------------------------------------------------------------------+
void CPropFirmPanel::OnChartEventPanel(const int id, const long &lparam,
                                       const double &dparam, const string &sparam)
  {
   ChartEvent(id, lparam, dparam, sparam);
  }

//+------------------------------------------------------------------+
bool CPropFirmPanel::CreateLabel(CLabel &lbl, const string name,
                                 const int x, const int y,
                                 const string txt, const color clr,
                                 const int font_delta)
  {
   if(!lbl.Create(0, name, 0, x, y, x+1, y+1))
      return(false);
   lbl.Text(txt);
   lbl.Color(clr);
   lbl.FontSize(InpPanelFont + font_delta);
   if(!Add(lbl))
      return(false);
   return(true);
  }

//+------------------------------------------------------------------+
bool CPropFirmPanel::BuildLabels(void)
  {
   //--- beginning balance group
   if(!CreateLabel(m_h_bb,  "h_bb",  10, 10,  "Beginning balance",    clrGold,         1)) return(false);
   if(!CreateLabel(m_bb_1d, "bb_1d", 50, 30,  "today    = ",          InpPanelText))      return(false);
   if(!CreateLabel(m_bb_7d, "bb_7d", 50, 45,  "7 days   = ",          InpPanelText))      return(false);
   if(!CreateLabel(m_bb_30d,"bb_30d",50, 60,  "30 days  = ",          InpPanelText))      return(false);
   if(!CreateLabel(m_bb_all,"bb_all",50, 75,  "all time = ",          InpPanelText))      return(false);

   //--- equity high group
   if(!CreateLabel(m_h_eh,  "h_eh",  10, 100, "Equity high",          clrGold,         1)) return(false);
   if(!CreateLabel(m_eh_1d, "eh_1d", 50, 120, "today    = ",          InpPanelText))      return(false);
   if(!CreateLabel(m_eh_7d, "eh_7d", 50, 135, "7 days   = ",          InpPanelText))      return(false);
   if(!CreateLabel(m_eh_30d,"eh_30d",50, 150, "30 days  = ",          InpPanelText))      return(false);
   if(!CreateLabel(m_eh_all,"eh_all",50, 165, "all time = ",          InpPanelText))      return(false);

   //--- drawdown group
   if(!CreateLabel(m_h_dd,  "h_dd",  10, 190, "Drawdown",             clrGold,         1)) return(false);
   if(!CreateLabel(m_dd_1d, "dd_1d", 50, 210, "today    = ",          InpPanelText))      return(false);
   if(!CreateLabel(m_dd_7d, "dd_7d", 50, 225, "7 days   = ",          InpPanelText))      return(false);
   if(!CreateLabel(m_dd_30d,"dd_30d",50, 240, "30 days  = ",          InpPanelText))      return(false);
   if(!CreateLabel(m_dd_all,"dd_all",50, 255, "all time = ",          InpPanelText))      return(false);

   //--- profit group (laid out further right)
   const int px = 175;
   if(!CreateLabel(m_h_pl,  "h_pl",  px,    10, "Profit",             clrGold,         1)) return(false);
   if(!CreateLabel(m_pl_1d, "pl_1d", px+10, 30, "today    = ",        InpPanelText))      return(false);
   if(!CreateLabel(m_pl_7d, "pl_7d", px+10, 45, "7 days   = ",        InpPanelText))      return(false);
   if(!CreateLabel(m_pl_30d,"pl_30d",px+10, 60, "30 days  = ",        InpPanelText))      return(false);
   if(!CreateLabel(m_pl_all,"pl_all",px+10, 75, "all time = ",        InpPanelText))      return(false);

   return(true);
  }

//+------------------------------------------------------------------+
//| Render current numbers into the labels.                          |
//+------------------------------------------------------------------+
void CPropFirmPanel::Update(const SPanelData &d)
  {
   m_bb_1d.Text(StringFormat("today    = %.2f", d.bal_day));
   m_bb_7d.Text(StringFormat("7 days   = %.2f", d.bal_week));
   m_bb_30d.Text(StringFormat("30 days  = %.2f", d.bal_month));
   m_bb_all.Text(StringFormat("all time = %.2f", d.bal_initial));

   m_eh_1d.Text(StringFormat("today    = %.2f", d.eq_high_day));
   m_eh_7d.Text(StringFormat("7 days   = %.2f", d.eq_high_week));
   m_eh_30d.Text(StringFormat("30 days  = %.2f", d.eq_high_month));
   m_eh_all.Text(StringFormat("all time = %.2f", d.eq_high_all));

   m_dd_1d.Text(StringFormat("today    = %.2f%%", d.dd_day_pct));
   m_dd_7d.Text(StringFormat("7 days   = %.2f%%", d.dd_week_pct));
   m_dd_30d.Text(StringFormat("30 days  = %.2f%%", d.dd_month_pct));
   m_dd_all.Text(StringFormat("all time = %.2f%%", d.dd_all_pct));

   //--- recolor drawdowns red when over the user's safety threshold
   m_dd_1d.Color (d.dd_day_pct   < -d.dd_limit_day   ? clrTomato : InpPanelText);
   m_dd_7d.Color (d.dd_week_pct  < -d.dd_limit_week  ? clrTomato : InpPanelText);
   m_dd_30d.Color(d.dd_month_pct < -d.dd_limit_month ? clrTomato : InpPanelText);
   m_dd_all.Color(d.dd_all_pct   < -d.dd_limit_all   ? clrTomato : InpPanelText);

   m_pl_1d.Text(StringFormat("today    = %.2f%%", d.pl_day_pct));
   m_pl_7d.Text(StringFormat("7 days   = %.2f%%", d.pl_week_pct));
   m_pl_30d.Text(StringFormat("30 days  = %.2f%%", d.pl_month_pct));
   m_pl_all.Text(StringFormat("all time = %.2f%%", d.pl_all_pct));

   ChartRedraw();
  }
//+------------------------------------------------------------------+
