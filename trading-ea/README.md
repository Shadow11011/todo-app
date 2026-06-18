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

## Strategy (the technical version)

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

## Strategy (explain-it-like-I'm-five)

Imagine you're standing at the edge of a fence. The fence is the highest
point price has reached in the last few hours (that's the "pivot high").
You watch the kids on the playground. Most of the time when a kid runs
up to the fence, they bounce back. But occasionally one *jumps over* the
fence, and once they jump, they usually keep running in that direction
for a while.

The EA is doing this:

1. **Find the fence.** It scans back through the candles and finds the
   most recent local peak — a candle that's higher than the 100 candles
   on either side. That's where it parks a buy order, like setting a
   trip-wire. It does the same on the floor for the bottom fence and a
   sell order.

2. **Wait for the jump.** The order doesn't trigger unless price actually
   touches the fence. If price just hovers below all day, nothing
   happens. The order also expires after 100 bars if untouched.

3. **The jump happened — now run with the kid.** As soon as price touches
   the fence going up, the buy fills. The EA assumes: *if this person
   was willing to break through the highest point in hours, there's
   momentum behind them — they'll probably keep moving up a bit.*

4. **Lock in profit, fast.** As soon as price moves just 1.5 pips in your
   favor, the EA yanks the stop loss up to "1 pip behind current price."
   This is the whole gimmick. From this point on:
   - If price ticks up another pip → stop loss moves up another pip.
   - If price stalls and reverses 1 pip → you get stopped out with a
     tiny win.
   - If price runs hard → stop loss runs along behind it, locking in
     more and more.

5. **Or fail.** If price touches the fence and then immediately reverses
   *without* moving 1.5 pips in your favor first, the trailing never
   activates and you eat the full 20-pip stop loss.

That's it. **It's not predicting direction. It's just saying "if a
breakout starts, ride it; if it fails, fail small."** The "90% win rate"
comes from the fact that *most* fence-touches result in a few pips of
follow-through (enough to activate the trail), and then the trail closes
out with a small win even if price reverses immediately after.

The filters (news, RSI, MA distance) and prop-firm caps are all just
ways of saying *don't take the trade when the market is weird*: news
events make spreads explode, extreme RSI means the move is exhausted,
price too far from MA means it's overstretched.

## Will it actually work? (honest take)

Short answer: **it can be marginally profitable on the right broker if
you're disciplined, but the edge is fragile and you'll fight friction
every step of the way.** Here's the math.

**The asymmetry problem.** Suppose your TP is 20 pips and SL is 20 pips.
But the trailing stop means most "wins" actually close at +1 to +5 pips
(when price reverses after triggering the trail). Big trending wins
might give you the full 20. Losses are the full 20.

Pencil estimate:
- Average win: ~5 pips (mix of small early-trail closes + occasional
  trend rides).
- Average loss: ~20 pips.
- Spread cost: ~0.5 pip on USDJPY/EURUSD at a good ECN broker, more
  elsewhere. Pay this on every entry.

Break-even win rate: `loss / (win + loss) = 20 / (5 + 20) = 80%`.

If the backtest shows 90% on perfect tick data, your real-world rate
will be lower because:
- **Spread:** Already priced in above, but might be 1+ pip during
  London/NY transitions or news.
- **Slippage:** The stop order fills at the *next available price*, not
  the trigger price. On a fast move, you might fill 1–2 pips worse.
- **Broker stop level:** If your broker requires SL be 3 pips from
  price, your TSL distance is now 3 pips, not 1. That means more wins
  get stopped out for less profit, and the average win shrinks.
- **Requote-prone brokers:** A broker that rejects/requotes your SL
  modification breaks the strategy entirely.

So a backtested 90% probably lives at 82–87% in reality. That's still
above break-even — but the margin is thin.

**Where it should work:** Tight-spread ECN broker (IC Markets, Pepperstone,
Tickmill style), USDJPY/EURUSD/GBPUSD only, London + NY-overlap hours
only, news filter on, no holiday weeks. In strong trending regimes
(2023 USDJPY uptrend, 2024 BTC bull run) the trailing wins get fat and
the math works comfortably.

**Where it fails:**
- **Chop / range-bound markets.** Every pivot is a fake-out. Lots of
  small losses, the few small wins don't cover them. Strategy bleeds.
- **News spikes.** Even with the news filter, a surprise headline can
  blow through your SL for 50+ pips before it fills.
- **Bad broker.** Wide spread, slow execution, stop-level minimums, or
  weekend-gap risk on crypto wipes you out.
- **Over-optimization.** Tweaking `BarsN` and TP/SL/TSL until backtest
  is gorgeous → overfit to that exact period. Strategy fails forward.

**Long-term viability assessment:**

| Aspect | Verdict |
|---|---|
| Is the logic sound? | Yes — momentum continuation is a real, studied effect |
| Does the backtest reflect reality? | Partially — overstates by 5–10% win rate |
| Could it survive 1 year live? | Maybe, with good broker + disciplined filters |
| Could it 10x your account? | No — scalpers don't compound that fast safely |
| Is it propfirm-passable? | The right setup, yes — the DD caps + filter set are designed for it |
| Is it set-and-forget? | No — needs regime monitoring and periodic re-tuning |

**My recommendation:**

1. **Demo forward-test 3 months minimum** at the broker you'd go live with.
   Backtests lie about spread and execution. Demo doesn't lie about
   spread, only about your psychology.
2. **Track real expectancy:** `(win_rate × avg_win) − (loss_rate × avg_loss)`.
   If it's negative after 200+ trades, walk away. If positive but small,
   that's normal — scalpers are thin-margin.
3. **Use the day/week DD caps aggressively.** Set them at 60–70% of the
   prop firm's actual rule, not 100%. The caps are there to save you
   from a chop-day blowup.
4. **Don't run it on more than 3 pairs initially.** Each pair adds
   correlation risk; if EUR and GBP both stop out in the same news
   spike you double your loss.
5. **Turn it off during major events.** US elections, FOMC days, NFP
   days even with the filter on. The strategy is designed for "normal"
   market microstructure.

It's not a money-printer. It's a thin-edge mechanical system that
*might* work if you remove every operational mistake. Most people fail
on operational mistakes, not strategy mistakes.

## State persistence

The prop-firm panel state — initial balance, equity highs, rolling DD
windows, profit/loss percentages, and the rollover timestamps — is
saved to MT5 Global Variables on every bar refresh and loaded at init.
This means:

- An MT5 crash or restart **does not** reset your daily/weekly/monthly
  DD tracking.
- Recompiling and re-attaching the EA mid-day **does not** lose state.
- Each `<magic, symbol>` combination has its own isolated state slot,
  so running two instances on different pairs is safe.

To force a fresh start (e.g. starting a new prop-firm challenge), set
`InpResetState = true` on the next init; it will wipe the persisted
state for that magic+symbol on init, then you can set it back to false
on subsequent runs.

Strategy tester runs in an isolated GlobalVariables space, so persisted
live state isn't polluted by backtests.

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
