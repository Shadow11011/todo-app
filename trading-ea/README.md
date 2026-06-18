# Scalping PropFirm EA (MQL5)

Pivot-breakout scalper with aggressive trailing stop, prop-firm guardrails,
filters, and an on-chart status panel. Final synthesis of the 4-part build:

1. Forex pivot-breakout EA (USDJPY / GBPUSD / EURUSD).
2. Gold / Bitcoin / Indices port (TP/SL/TSL as a % of price).
3. News calendar, RSI, and MA-distance filters.
4. Prop-firm version: lot sizing modes, day-of-week gating, multi-mode
   trailing, broker stop-level guard, drawdown caps, and a stats panel.

## Files

```
MQL5/
├── Experts/Scalping_PropFirm/Scalping_PropFirm.mq5   # main EA
└── Include/PropFirmPanel.mqh                         # on-chart panel
```

## Install

1. In MetaTrader 5, open **File → Open Data Folder**.
2. Copy `MQL5/Experts/Scalping_PropFirm/Scalping_PropFirm.mq5` into
   `<MT5 data folder>/MQL5/Experts/Scalping_PropFirm/`.
3. Copy `MQL5/Include/PropFirmPanel.mqh` into
   `<MT5 data folder>/MQL5/Include/`.
4. Open MetaEditor, open `Scalping_PropFirm.mq5`, hit **Compile (F7)**.
5. In MT5, refresh the Navigator. Drag the EA onto a chart.

## Strategy

- Identify pivot highs and pivot lows on the trading timeframe. A pivot
  high is a candle whose high is the maximum over `BarsN` candles on each
  side; pivot low is the symmetric case.
- Place `BuyStop` at the latest pivot high, `SellStop` at the latest pivot
  low, both with fixed TP and fixed SL, expiring after `ExpirationBars`.
- Once price moves `TrigPoints` in your favor, snap the SL aggressively
  to `bid - TslPoints` (BE+). After that, choose how to keep trailing:
  - `TSL_DEFAULT`: keep trailing at `TslPoints` from current price.
  - `TSL_PREV_CANDLE`: trail at the prior candle's low/high.
  - `TSL_FAST_MA`: trail at a fast EMA.
  - `TSL_ICHI_TENKAN`: trail at Ichimoku tenkan-sen.

The strategy bets that once a pivot is broken, price will move at least
the trigger distance in the breakout direction. The aggressive trail
converts most non-failures into small wins; the rare failure costs the
full initial SL.

## Why each filter exists

- **News filter**: scalping during high-impact prints (NFP, FOMC, CPI,
  rate decisions) suffers from spread widening and slippage. Pause for
  `StopBeforeMin` before and `StartAfterMin` after a matching event.
- **RSI filter**: on a higher timeframe (default H1), an RSI > 80 or < 20
  often precedes mean-reversion. Skip new entries while we're stretched.
- **MA distance filter**: if price is too far from a slow MA (default H4
  EMA 200, > 3% away), we're at risk of a snap-back. Skip entries.
- **Day filter**: lets you turn off Saturdays/Sundays for crypto, or
  block specific weekdays you don't trust.

## Prop-firm guardrails

The panel tracks beginning balance / equity high / drawdown / profit for:
today, 7-day window, 30-day window, all-time. Trading stops when:

- `MaxDD_Day` / `MaxDD_Week` / `MaxDD_Month` / `MaxDD_All` is breached.
- All-time profit % >= `ProfitTargetPct`.

Set these limits **below** the prop firm's actual caps so you have a
safety margin. e.g. firm allows 5% daily DD → set 3%.

## Lot sizing

`InpLotType`:

- `LOT_FIXED` — fixed lots, ignores risk %.
- `LOT_PCT_BALANCE` — risk = `RiskPct%` of account balance.
- `LOT_PCT_EQUITY` — risk = `RiskPct%` of current equity (accounts for
  open PnL on other EAs running on the same account).
- `LOT_PCT_FREEMARGIN` — risk = `RiskPct%` of free margin (use when
  margin is already partly tied up by other trades).

Final lots are clamped to the broker's `VOLUME_MIN`, `VOLUME_MAX`,
`VOLUME_LIMIT`, and rounded down to `VOLUME_STEP`.

## Operating notes (for long-term use)

These are deal-breakers, not nice-to-haves:

- **Broker must allow tight trailing stops.** This EA depends on snapping
  SL to ~1 pip behind price. The EA checks `SYMBOL_TRADE_STOPS_LEVEL`
  and bumps your TSL to the broker minimum if needed, but if the broker
  forces 3+ pip stop distance the strategy's win-rate profile changes
  materially. Test against your specific broker.
- **Spreads matter.** Targeting ~2 pip wins doesn't work on a 1.5 pip
  spread. Stick to the 3 lowest-spread Forex pairs (USDJPY, GBPUSD,
  EURUSD) and / or high-liquidity sessions on BTC, XAUUSD, NAS100, US30.
- **Session selection.** Best behavior is during London session and the
  London/NY overlap. Asian session is patchy.
- **Stop loss exits dominate variance.** Many small wins + occasional
  full-SL losses. The math only works if win rate stays high and you
  don't dilute by trading low-quality hours/pairs.
- **Forward-test on a demo for at least 2–3 months** before risking real
  capital. Backtests use historical tick data that doesn't reflect your
  actual live spread or slippage.

## Inputs cheat-sheet

| Group | Setting | Default | Notes |
|---|---|---|---|
| Common | `InpSystemType` | `SYS_FIXED_PIPS` | Use `SYS_PCT_PRICE` for BTC/Gold/Indices |
| Common | `InpTF` | M5 | M1–M15 reasonable; higher = fewer trades |
| Common | `InpBarsN` | 100 | Higher → fewer, more "established" pivots |
| Common | `InpStartHour` / `InpEndHour` | 06 / 21 | Session gate (server hours) |
| Forex | `InpTpPoints_FX` / `InpSlPoints_FX` | 200 / 200 | 200 pts = 20 pips |
| Forex | `InpTslPoints_FX` | 10 | The trailing distance — broker stop level matters |
| %Price | `InpTpPct_PoP` / `InpSlPct_PoP` | 0.40 | of current ask price |
| TSL | `InpTslType` | `TSL_DEFAULT` | aggressive default; switch for prop firms with stop-distance limits |
| News | `InpKeyNews` | NFP,Non-Farm,interest rate,FOMC,CPI | comma-separated keywords |
| News | `InpNewsCurrencies` | USD,EUR,GBP,JPY | filter calendar by currency |
| RSI | `InpRsiTF` / `InpRsiUpper` / `InpRsiLower` | H1 / 80 / 20 | extreme regime block |
| MA | `InpMaTF` / `InpMaPeriod` / `InpMaDistPct` | H4 / 200 / 3.0 | stretched-from-MA block |
| Lots | `InpLotType` / `InpRiskPct` | %Balance / 2.0 | risk per trade |
| Prop | `InpMaxDD_Day` ... | 3 / 7 / 7 / 7 | set under firm caps |

## License

No license claimed. Treat this as study material — your money, your
responsibility. Forward-test thoroughly.
