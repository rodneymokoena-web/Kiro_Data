# GOLD defaults (intraday EA 1.42, intraday KZ EA 1.03)
The `AU_*` (GOLD) inputs of both EAs now start with the GOLD settings of the ICT Intraday KZ Strategy report (Pepperstone XAUUSD,
2026-12-17): swing size 1, session level valid 1 day, session 1H swing size 1 (new input `NQ_/AU_SessionPiv`, was fixed at 2),
macro levels off, 1H swings off, entry FVG may complete 4 candles after the reversal, entry order valid 180 min, break by close only,
displacement 1 candle, partial 10% at 3R, breakeven at +0.5R (also before the first target), and (KZ EA) all five killzones on,
macro timing off, bias source swing sweeps. The NASDAQ (`NQ_*`) defaults are unchanged. The report's body/range, MSS swing size
and round-trip cost settings have no EA input. The ERL/IRL EA has no gold set and the swing EAs are unchanged.

---

# Bias source (intraday, intraday KZ and ERL/IRL EAs)
New input **bias source** (`NQ_BiasSrc` / `AU_BiasSrc`, or `InpBiasSrc` in the ERL/IRL EA), used when the bias filter is on:
**Swing sweeps D/W/M/4H/1H** (default, unchanged), **Last D/W swing sweep only**, or **Daily candle direction** (the last completed
daily candle, 17:00 New York roll: close above open = bullish, below = bearish, a doji keeps the previous bias).
Versions: intraday EA 1.41, intraday KZ EA 1.02, ERL/IRL EA 1.11. **The intraday KZ EA defaults to "Last D/W swing sweep only"**; the other EAs keep "Swing sweeps". Not compiled or tested here.

---

# Killzone EAs - `ICT_Intraday_KZ_EA.mq5` and `ICT_Swing_KZ_EA.mq5`

New EAs with ICT time rules (New York time). The original EAs are unchanged.

| EA | Built from | Magic | Time rules |
|---|---|---|---|
| `ICT_Intraday_KZ_EA.mq5` | `ICT_Intraday_EA.mq5` v1.40 (NASDAQ / GOLD input sets) | 770301 | 1-4, per market (`NQ_*` / `AU_*` "time" groups) |
| `ICT_Swing_KZ_EA.mq5` | `ICT_Swing_EA.mq5` v1.52 (US100) | 770021 (+1 breaker) | 1-4 (`Time` group) |

1. **Killzone entries** (`KZEntry`): limit orders are only on the book - and the model only fills - inside the enabled
   killzones: Asia 20:00-24:00 (off), London open 02:00-05:00, NY AM 07:00-10:00, London close 10:00-12:00 (off),
   NY PM 13:30-16:00. Outside them the order is taken off and placed again in the next window while the setup is valid.
2. **Killzone sweeps** (`KZSweep`): intraday - the 5m sweep candle must be inside a killzone (a sweep outside still uses
   the level up and sets the bias); swing - the 1H sweep candle must open inside one or have its second half inside one.
3. **Macro timing** (`MacroTime`): intraday - macro highs/lows are no longer liquidity by default (`Macro = false`); the
   sweep (default) or the entry must be inside an ICT macro window (02:33-03:00, 04:03-04:30, 08:50-09:10, 09:50-10:10,
   10:50-11:10, 11:50-12:10, 13:10-13:40, 15:15-15:45, 19:50-20:10, 20:50-21:10). Swing - entries only inside a macro window.
4. **Silver Bullet** (`TimeMode = Silver Bullet`, replaces 1-3): only 03:00-04:00, 10:00-11:00, 14:00-15:00. Intraday:
   the reversal candle and the fill must be inside a window and the entry is the FIRST 5m FVG / VI after the break of
   structure. Swing: the entries fill only inside the windows.

The swing KZ EA gained `InpServerGMT` / `InpAutoGMT` (needed for New York time; set `InpServerGMT` for the Strategy Tester).
Not compiled or tested here; never backtested.

---

# MT5 Backtest Analyzer - `MT5_Backtest_Analyzer.html`

A single HTML file (no install, no internet, nothing uploaded). Download it, open it in a browser and drop in:
- an MT5 **Strategy Tester journal log** (`Tester\logs\*.log` or `Tester\Agent-*\logs\*.log`, UTF-16 or UTF-8; or paste the Journal
  tab text), or the tester-style logs from `backtest/mt5_tester_log.py`, or
- an MT5 **Strategy Tester report** saved as HTML (Backtest tab -> right-click -> Report -> HTML).

It rebuilds every trade from the deals and shows: net PnL, return %, final balance, win rate (also excluding breakeven),
profit factor, expectancy, average win / loss and payoff, largest win / loss, streaks, max drawdown (money, % and duration),
recovery factor, Sharpe per trade, total / average R, max drawdown in R, SQN, trades per weekday, holding time; long vs short,
exit reasons (TP / SL / BE / trail / close), monthly, by entry hour and by weekday; balance + drawdown chart, monthly and hourly
bars, R distribution; a sortable, filterable trade list with CSV export.

Journal logs have no money per deal, so profit = price move x lots x *value per lot per 1.0 move* (guessed from the symbol:
indices 1, gold 100, xxxUSD FX 100000 - check it) minus a *cost per lot* solved so the total matches the log's final balance.
HTML reports and `mt5_tester_log.py` logs carry their own profit. Account type (hedging / netting) and breakeven tolerance can be set.

---

# ICT ERL/IRL EA (MetaTrader 5) - `ICT_ERL_IRL_EA.mq5`

A separate EA for the **ERL / IRL model** - the same rules as the TradingView *ICT ERL/IRL* scripts and the Python
backtest `intraday_snap.py` with `ERL_IRL=1`. It is built from the intraday EA below and differs only here (short described):

- **ERL starts a setup:** D/W/M swings, 4H and 1H swings, Asia/London/NY session highs/lows, ICT macro highs/lows.
  FVG edges are **not** swept as liquidity.
- **IRL:** fresh D / 4H / 1H FVGs **and volume imbalances** (`InpIrlD`, `InpIrl4H`, `InpIrl1H`, `InpIrlVI`; v1.10).
- **TP1 = the nearest fresh bullish FVG / VI below the entry**, at least `InpIrlMinR` (1R) away, at its top edge
  (`InpIrlCE` = its 50%). **None -> TP1 = `InpTargetR` (3R)** (`InpIrlRequired = true` would skip the trade instead). When price reaches it the EA closes `InpPartialPct` (50 %) at
  market and moves the stop to breakeven. The first-target price is saved at order placement in the terminal global
  variable `ICTERL_TP1_<order ticket>` (the position keeps that ticket as its identifier), so restarts keep it.
- **Broker TP = the next ERL:** the nearest unswept D/W/M/4H/1H swing low or session low below TP1 (macros not used).
  None -> the broker TP is TP1 and everything closes there.
- Everything else as the intraday EA: sweep rule, IFVG, BOS/MSS, displacement, bias, entry FVG/VI, breaker stop, 60-minute
  order, one trade per entry, flat 15 min before the 17:00 NY close, loss limits, real-account lock.
- **Own magic number 770201** (intraday EA: 770101), order comments `ICTe S/L <time>`, global variables `ICTERL_*`, so both
  EAs can run on the same account and symbol without touching each other's trades.

**Not compiled or tested here.** Compile it (F7), send me any errors, then use the Strategy Tester / demo. The Python
backtest of these rules lost money in October 2026 (Exness -25.4R, GOAT -35.8R, Pepperstone -36.5R).

---

# ICT Intraday EA (MetaTrader 5) - `ICT_Intraday_EA.mq5`

An Expert Advisor for the **intraday model only** (US100, 5m), with the same rules as the intraday TradingView scripts and
the Python backtest (`backtest/intraday_snap.py`). The swing EA is described further down.

## Status - read this first
- **Not compiled or tested here** (no MetaEditor / Strategy Tester in this environment). Brackets and calls were checked
  by script only. Compile it in MetaEditor (F7), send me any compiler errors, then run it in the Strategy Tester and on demo.
- **The model loses money in the backtest** (Exness US100, Oct 2026: 58 trades, -21.6R after costs; 2024-2026 with the bias
  filter: about -313R / -347R). Do not run it live on these rules.
- Fully automatic by default; REAL accounts stay signals-only unless `InpAllowRealAccount = true`.

## Install
1. Copy `ICT_Intraday_EA.mq5` to `MQL5/Experts/`, open it in MetaEditor, press F7.
2. Attach it to a **US100** chart (any timeframe; it reads M5 and H1 itself). Make sure the terminal has enough M5 and H1
   history (Tools -> Options -> Charts -> Max bars; scroll the H1 chart back).
3. **Set `InpServerGMT`** to your broker's server offset from UTC (Exness = 0; most brokers that close the day at
   17:00 New York = 2 in winter / 3 in summer). Live it is detected automatically (`InpAutoGMT`), but the **Strategy Tester
   uses `InpServerGMT`**. Sessions, ICT macro windows and the D/W/M/4H candles are all on New York time, so a wrong offset
   shifts every one of them.
4. Strategy Tester: symbol US100, any timeframe, "Every tick" or "1 minute OHLC".

## What it does on every completed 5m candle (short; long mirrored)
1. **Liquidity:** D/W/M swings (2 each side), 4H and 1H swings (10 each side), fresh D, 4H and 1H FVG far edges (D added in v1.30, `InpFvgLiqD`), Asia
   (20-24 NY) / London (2-5) / NY (7-10) session highs/lows that are also 1H+ swings (valid 7 days), ICT macro window
   highs/lows (valid 24 h). D/W/M/4H candles are built from 1H on New York time (day rolls 17:00 NY, 4H grid NY+7h), like the backtest.
2. **Sweep (5m):** (A) wick through + close back, or (B) 1-2 closes beyond then two displacement candles (>= 1 ATR14), the
   second closing beyond the first sweeping candle's low. A level is used up by its first sweep.
3. **Bias:** the last D/W/M/4H/1H swing sweep (high swept = shorts only). Sessions, FVG edges and macros don't set it.
4. **IFVG:** the intact 5m or 15m FVG nearest to the sweep, completed in the 48 5m candles before it.
5. **Reversal within 48 candles:** a 5m close through the FVG **and** a break (close or wick) of the leg-origin low or the
   post-sweep 5m MSS low, with displacement (2 candles >= 1 ATR, or one body >= 1 ATR) on the completing candle.
6. **Stop:** the high of the 5m breaker (last bearish candle at/before the broken low, 10 back), no buffer, no minimum.
7. **Entry:** sell limit at the bottom of the latest bearish 5m FVG or volume imbalance of the drop from the sweep extreme
   (may complete up to 2 candles after the reversal; a newer zone replaces the order while it is unfilled). Valid 60 min
   after the reversal close; cancelled when a 5m candle opens above the stop. If price is already through the limit it enters
   at market. One trade per entry zone / price.
8. **Exit (v1.10, `InpPartial`, default on):** the broker TP is the **next Rule 1 swing** - the nearest D/W/M/4H/1H swing low
   (short) below the 3R price that is not swept yet. When price reaches **3R** (`InpTargetR`) the EA closes **50 %**
   (`InpPartialPct`) at market and moves the stop on the rest to **breakeven**; the rest runs to that swing. No such swing ->
   the TP is 3R and everything closes there. If the volume can't be split (minimum lot), the whole position is closed at 3R.
   The +1R breakeven is **off** in this mode unless `InpBEBeforeTP1 = true`. The first target is stored per position in a
   terminal global variable (`ICTINTRA_TP1_<ticket>`), so a restart keeps it. `InpPartial = false` = the old exits
   (everything at 3R or the major 5m swing, breakeven at +1R).
9. **End of day (v1.20, `InpEODClose`, default on):** from **15 min before the market close** (`InpEODMin`, close time
   `InpEODCloseNY` = 17:00 New York, the US100 CFD daily close, every day incl. Friday) the EA closes all its positions at
   market, cancels its pending orders and places no new ones until the market reopens. Use "16:00" for the cash close.
   Needs the right `InpServerGMT` in the Strategy Tester (the cutoff is on New York time).

At start it replays the 1H history (levels already swept = a 1H wick through + close back) and the last `InpWarmupDays`
(30) of 5m candles without trading, so the bias, used-up levels and any still-valid order are known; an existing pending
order with the same comment (`ICTi S/L <reversal time>`) is adopted. The chart comment shows the bias, live levels,
waiting sweeps, pending/open model trades and the model's R since start. Safety inputs (daily loss, max drawdown, max
spread, real-account lock, `InpMaxOpen`) work as in the swing EA. Netting accounts: one order/position at a time.

## NASDAQ and GOLD (v1.40)
`InpUS100Only` is gone. **`InpTradeNasdaq`** and **`InpTradeGold`** switch each market on or off, and every trading input
exists twice: **`NQ_*`** (groups "NASDAQ - ...") and **`AU_*`** (groups "GOLD - ..."): risk %, max spread, Rule 1
liquidity, rules 2-6, entry / exit (partial, breakeven, end-of-day close). When the EA starts it reads the chart symbol:
XAU / GOLD / GC* -> the GOLD inputs, US100 / NAS100 / USTEC / NDX / NQ -> the NASDAQ inputs; any other symbol, or a market
that is switched off -> the EA stays idle. The chart comment shows which set is in use. Both sets start with the same
defaults except the max spread (NASDAQ 8.0, GOLD 1.0 price units) - set your gold values in the GOLD groups.
Shared by both: mode, safety / loss limits (account-wide), time zone, history, magic number. Attach one copy of the EA to a
NASDAQ chart and one to a gold chart; they keep apart by symbol. The rules have only been backtested on US100.

## Known differences from the Python backtest
- Before the 5m warm-up, levels count as swept by a 1H wick + close back (the backtest uses 5m candles throughout).
- Session highs/lows: the backtest checks the 1H+ swing filter against all swings, including later ones; the EA activates a
  session level only once a matching swing exists (up to 7 days).
- The entry zone is refined live: if the first zone fills before a newer one completes (up to 2 candles), the EA keeps the
  first fill; the backtest uses the final zone.
- Breakeven is set after the candle closes; the broker may also hit the target on the fill candle (the backtest does not).
- Spread / slippage are real; the backtest used a fixed cost per trade.

---

# ICT Swing EA (MetaTrader 5)

`ICT_Swing_EA.mq5` — an Expert Advisor for the **swing model** (US100). It follows the same rules as the TradingView
scripts and the Python backtest.

## Status — read this first
- **Not tested in MT5.** I could not run MetaEditor or the Strategy Tester here, so this code has been checked by
  reading it (brackets, identifiers, call structure) but **not compiled or backtested**. Compile it in MetaEditor
  first and fix anything the compiler reports (send me the errors and I will fix them).
- It is a **faithful-in-spirit port, not an exact one** (see "Known differences"). Expect results to differ from the
  backtest.
- **Fully automatic by default** (`InpLiveTrading = true`): it places the limit order, cancels it when invalid or
  expired, sizes the lot from your risk %, and moves the stop to breakeven. 
- **Real-account lock:** on a REAL account it stays in signals-only mode unless you set `InpAllowRealAccount = true`.
  Demo and prop-firm evaluation accounts trade automatically. **Run it on a demo account first.**

## Automation safeguards
| Safeguard | Input | Default |
|---|---|---|
| One swing order/position at a time | `InpOneTradeAtATime` | on |
| Skip placing while the spread is wide | `InpMaxSpread` (price units) | 8.0 |
| Daily loss limit: no new trades, pending orders cancelled | `InpDailyLossPct` | 4 % |
| Max drawdown from the equity peak (stored across restarts): EA halts | `InpMaxDrawdownPct` | 8 % |
| Also close open positions when a limit is hit | `InpFlattenOnLimit` | off |
| Resume after a drawdown halt: set true for one start, then back to false | `InpResetPeak` | off |
| Real-account lock | `InpAllowRealAccount` | off |

It also: checks the broker's minimum stop distance and free margin before ordering; falls back to a GTC order if the
broker rejects order expiry; enters at market if price is already at or through the entry (the backtest fills on touch);
refuses to trade if the risk budget is below the minimum lot (it never over-risks); and recovers an existing order or
position after a restart or recompile. Set the two loss limits to match your prop firm's rules (they should be tighter
than the firm's own limits).

## Install
1. MT5 -> File -> Open Data Folder -> `MQL5/Experts/`, copy `ICT_Swing_EA.mq5` there.
2. Open it in MetaEditor, press F7 (Compile). It should compile with no errors.
3. Attach to a **US100** chart (NAS100 / USTEC / etc.) on any timeframe (it reads 1H/4H/D/W/MN itself).
4. Make sure the chart has enough history for D/W/MN/4H/1H (Tools -> Options -> Charts -> Max bars; scroll back once).

## The rules it implements (short; long is mirrored)
1. **Liquidity (Rule 1):** unbroken swing highs/lows on **D / W / M** (2 candles each side) and **4H** (10 each side), plus the **far edge of every fresh 4H FVG** (bearish FVG top = buy-side, bullish FVG bottom = sell-side).
   "Fresh" = no 4H candle has traded into the gap yet, so a level can be swept up to and including the 4H candle that first enters it (`InpFvgLiquidity`).
2. **Sweep (Rule 2):** a completed 1H candle trades through a level **and closes back** the other way. A level counts only
   until the first such 1H candle (checked on up to 45,000 1H candles of history). The sweep is remembered for up to 80 1H candles.
3. **4H FVG & inversion (Rule 3):** the **newest bullish 4H FVG** (for a short) that formed **into the sweep** (its middle candle is
   at/before the sweep's 4H candle, starting at most 10 4H candles before it), is complete, and is still **intact** (no 1H close below it
   between its completion and the sweep candle). A 1H candle **closes below it** with **1H displacement** (consecutive bearish closes
   moving >= 1 ATR14) and a **1H MSS** (a close, from the sweep extreme on, below the last confirmed 1H swing low that formed before the extreme).
4. **Entries (Rule 4):** two independent trades per setup (each risks `InpRiskPct`):
   (a) **4H IFVG:** a **sell limit at the 4H IFVG bottom**, valid 48 h; cancelled if a 1H candle opens above the
   sweep extreme first;
   (b) **1H breaker FVG** (`InpBreakerEntry`, magic `InpMagic`+1): the 1H order block of the drop (last up-close 1H candle, looking back 8 candles, before the
   first bearish 1H FVG of the drop) is broken by a 1H **close** below its low; the entry is a limit at the bottom of the first
   bearish 1H FVG whose middle candle is at/after that break candle (within 24 candles). Same stop and target as (a).
   Both can be open together, so `InpOneTradeAtATime` applies per entry kind.
5. **Stop:** above the **50% of the 1H order block of the drop**, no buffer (`InpSwingStopBuffer`, default 0; the trail keeps `InpStopBuffer`). The drop FVG is the first bearish 1H FVG after the sweep extreme
   (its top above the 4H IFVG bottom); the order block is the last up-close 1H candle within 4 candles back from its first candle
   (no order block: the previous completed 1H candle high/low beyond the entry, up to 24 candles back; the stop is fixed when the order is placed).
6. **Target:** the most recent confirmed **1H swing low** (2 candles each side) **before the 4H FVG's middle candle**. If it is not beyond
   the entry, the trade is **skipped** (as in the backtest); `InpUseSwingLowTgt=false` uses a fixed `InpFixedR` instead.
7. **Management:** stop to **breakeven at +1R**, then **trails to each newly confirmed 1H swing** formed after the fill (`InpTrailStructure`). Position size = account balance x risk % / stop distance.

## Inputs
| Input | Default | Meaning |
|---|---|---|
| `InpLiveTrading` | **false** | false = alerts only; true = place real orders |
| `InpRiskPct` | 1.0 | % of balance risked per trade |
| `InpCloseBackSweep` | true | sweep needs a close back through the level |
| `InpPiv4H` | 10 | 4H swing size (10 major, 2 all, 0 off) |
| `InpPivDWM` | 2 | D/W/M swing size |
| `InpFvgLiquidity` | true | fresh 4H FVG far edges as extra liquidity (v1.30) |
| `InpStopBuffer` | 2.0 | points beyond the trailing stop level |
| `InpSwingStopBuffer` | 0.0 | points beyond the initial stop (v1.52) |
| `InpBE_at_R` | 1.0 | breakeven trigger in R (0 = off) |
| `InpBreakerEntry` | true | second entry at a 1H breaker FVG (v1.40; uses magic `InpMagic`+1) |

## Known differences from the tested model
- Swing levels use the broker's own D/W/MN/4H candles (these can differ from the TradingView / MT5-export candles used in the
  backtest, especially the 4H grid), and look at the last ~300 candles per timeframe.
- "Already swept" levels are decided from the 1H history the terminal holds (up to 45,000 candles). If your history is shorter, very
  old levels may be treated as unswept. Make sure the chart has enough 1H, 4H, D, W and MN history.
- Spread, slippage and commission are whatever your broker gives; the backtest used a fixed cost per trade.
- The intraday model is **not** included. Not compiled or tested here: compile in MetaEditor and demo-test first.

## NASDAQ defaults

NQ_* inputs of ICT_Intraday_EA (v1.43) and ICT_Intraday_KZ_EA (v1.04) default to the report block (rows 21-70). Swing and ERL/IRL EAs and the AU_* inputs are unchanged.

## Intraday killzone strategy rules (NASDAQ and GOLD defaults)

Short described; long is the mirror image. Times are New York. Where two values are given, the first is the NASDAQ default and the second the GOLD default (report rows 21-70 and 71-120).

**Rule 1 - liquidity (what can be swept)**
- D / W / M swing highs and lows (swing size 1 / 1).
- 4H swings (size 10) and 1H swings (size 10): 1H swings on / off.
- Fresh FVG far edges: 4H and 1H on / on; D FVG off / on.
- Highs and lows of the enabled killzones (the five killzone checkboxes: Asia, London, NY AM, London close, NY PM), usable after the killzone ends. Each extreme must be a swing, chosen by the input "Killzone: high / low must be a" (default **5m swing**: 5m candle with 2 / 1 candles each side; or **1H swing**: also a swing on 1H or higher). A level stays sweepable 3 / 1 days. (ICT_Intraday_EA keeps the Asia / London / NY sessions with the 1H swing filter.)
- Macro-window highs and lows are off (macros are a timing filter, see Time).

**Rule 2 - sweep.** A 5m candle wicks above a level and closes back below it. Also accepted: one or two 5m closes above the level followed by displacement candles that close below it.

**Rule 3 - leg, IFVG, break**
- Leg origin = the lowest low between the previous 5m swing high and the sweep extreme.
- IFVG = the nearest intact bullish 5m or 15m FVG below the sweep, completed within 12 / 48 5m candles before the sweep.
- Break = a 5m close or wick (GOLD: close only) below the leg-origin low, or below the post-sweep MSS low (MSS swing size 1).

**Rule 4 - reversal.** Within 12 / 48 5m candles of the sweep: a 5m close below the IFVG bottom and the break. The candle completing the second needs displacement: at least 1 candle moving 1.5 / 1.0 x ATR14, or one candle body of that size.

**Rule 5 - entry.** The latest bearish 5m FVG or volume imbalance formed in the drop from the sweep extreme to the reversal; it may complete up to 4 candles after the reversal. Sell limit at its bottom edge, valid 180 minutes after the reversal; cancelled if a candle opens above the stop first.

**Rule 6 - stop.** The high of the breaker (last bearish candle at or before the low that was broken), no buffer. The stop must be above the entry, else no trade.

**Rule 7 - target and management**
- First target 3R. Partial close 15% / 10% there, stop on the rest to breakeven.
- The rest runs to the next unswept Rule 1 swing below; with none, everything closes at 3R.
- Breakeven at +R before the first target: off / on at +0.5R.
- Close trades 15 minutes before the 17:00 close: off / on.
- Risk 1% per trade.

**Time (what makes it the KZ model)**
- Killzones (all five on in both sets): Asia 20:00-24:00, London 02:00-05:00, NY AM 07:00-10:00, London close 10:00-12:00, NY PM 13:30-16:00. Two more killzones are available and off by default: New York AM 09:30-11:00 and New York lunch 12:00-13:00 (they can overlap NY AM 07:00-10:00; each is tracked on its own).
- The sweep candle must be inside a killzone (a sweep outside still uses up the level and sets the bias, but starts no setup).
- Entries must fill inside a killzone: off / on.
- Macro timing: NASDAQ - the sweep must be inside a macro window (02:33-03:00, 04:03-04:30, 08:50-09:10, 09:50-10:10, 10:50-11:10, 11:50-12:10, 13:10-13:40, 15:15-15:45, 19:50-20:10, 20:50-21:10); GOLD - off.

**Bias and filters**
- Bias filter: off / on. GOLD trades only in the direction of the last swing sweep (high swept = short). NASDAQ's bias source is "Daily candle direction", which has no effect while the filter is off.
- One trade per direction and entry price: off / on.

**Backtest with these settings** (`backtest/run_report.py`, 2021-04 to 2026-10, $10,000, 1% risk, compounded): NASDAQ -38R (Pepperstone) / -3R (GOAT); GOLD -227R / -157R. 2024-2026 alone: NASDAQ +4R / +11R, GOLD -8R / +20R. No reliable edge. The Python model differs slightly from the scripts (session levels use any 1H+ swing; leg-origin swing size stays 2).

## MSS version of the intraday killzone model (`ict_intraday_kz_mss_*`, `ICT_Intraday_KZ_MSS_EA`)

Same rules, inputs and NASDAQ / GOLD defaults as the intraday KZ model, with one change: wherever the rules use the break of structure (BOS), this version uses the **post-sweep 5m MSS** only.

- **BOS (original model):** a 5m candle breaks the leg-origin low (the lowest low between the previous 5m swing high and the sweep extreme), or the post-sweep MSS low.
- **MSS (this version):** a 5m candle breaks the last confirmed 5m swing low formed after the sweep extreme (short; long mirrored). It resets when the sweep makes a new extreme. The leg-origin low is not used and not required.
- The MSS swing size is the input "MSS swing size (candles each side)" (default 1 in both sets). The original model's MSS swing is fixed at 2 candles each side.
- Close or wick (`break may be a body close OR a wick`), the reversal window, displacement, the breaker stop (the last bearish candle at or before the broken low), the entry FVG / VI and all management are unchanged.
- The EA uses magic 770401, comments `ICTm` and global variables `ICTINMS_`, so it can run next to the other EAs. Inputs: `NQ_MssSwing` / `AU_MssSwing` (MSS swing size) and `NQ_MssWick` / `AU_MssWick` (close or wick). All BOS wording is renamed to MSS.

Backtest, 2021-04 to 2026-10, $10,000, 1% risk, report costs (`backtest/run_report.py`, variants `bos2` / `mss1` / `mss2`; BOS model with MSS swing 2 as in the scripts, MSS-only with swing 1 and 2):

| Market, broker | BOS model (trades, total R, end $) | MSS size 1 | MSS size 2 |
|---|---|---|---|
| NASDAQ Pepperstone | 262, -55.1R, $5,325 | 145, -38.5R, $6,516 | 90, -42.3R, $6,474 |
| NASDAQ GOAT | 236, -61.5R, $5,066 | 124, -50.0R, $5,823 | 77, -39.2R, $6,698 |
| GOLD Pepperstone | 1165, -238.7R, $531 | 1071, -283.1R, $531 | 995, -231.5R, $839 |
| GOLD GOAT | 1160, -188.4R, $827 | 1065, -240.1R, $730 | 986, -227.3R, $915 |

All versions lose over the full period. 2024 onward only: NASDAQ MSS size 1 is +12.2R (Pepperstone) and +0.1R (GOAT) against -8.4R / -24.6R for the BOS model; GOLD stays negative with MSS-only except the BOS model on GOAT (+1.4R).
