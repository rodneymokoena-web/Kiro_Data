# ICT Sweep > IFVG > MSS – TradingView scripts (US100 forward-test version)

The two models are separate scripts (one model per script):

| File | What it is |
|---|---|
| `ict_swing_indicator.pine` | **Swing indicator** – draws the swing setups, entries, stop / target, sends alerts, stats table (no orders) |
| `ict_swing_strategy.pine` | **Swing strategy** – same swing logic, places the orders, Strategy Tester report |
| `ict_intraday_indicator.pine` | **Intraday indicator** – the intraday model (5m chart), alerts, stats table (no orders) |
| `ict_intraday_strategy.pine` | **Intraday strategy** – same intraday logic, places the orders, Strategy Tester report |
| `ict_erl_irl_indicator.pine` | **ERL/IRL indicator** – the intraday model with external / internal range liquidity (5m chart), alerts, table (no orders) |
| `ict_erl_irl_strategy.pine` | **ERL/IRL strategy** – same ERL/IRL logic, places the orders, Strategy Tester report |

Pine Script v5. Uses completed higher-timeframe candles only (no repainting).

## Install
1. TradingView → **Pine Editor** → select all, delete → paste the whole file (normal paste) → **Add to chart**.
2. Open a **5m chart of US100** (swing also works on 1m–1H; intraday needs 5m) (e.g. `PEPPERSTONE:NAS100`, `CAPITALCOM:US100`, or your broker's NAS100 / US100 / USTEC).
3. Strategy: **Strategy Tester** tab for the report. Indicator: *Alert → Condition: ICT Swing* (or *ICT Intraday*) *→ "Any alert() function call"*. Add both indicators to the chart to watch both models.

## Rules (identical to the Python backtest)
Short described; long is the mirror image.

**Both models**
1. **Liquidity: 4H / D / W / M** – D/W/M swing highs/lows (2 candles each side, confirmed after 2 candles) plus **4H
   swing highs/lows with 10 candles each side** (only the significant ones), from completed 4H candles. Input *4H swings
   (candles each side)*, 0 = off. **Also the far edge of every fresh 4H FVG** (bearish FVG top = buy-side level, bullish
   FVG bottom = sell-side level). *Fresh* = price has not traded into the gap yet, so the level can be swept up to and
   including the 4H candle that first enters the FVG. Input *4H FVG far edge as liquidity* (on by default).

**Swing model (default, main) – "snapshot rules"** (Python: `swing_snap.py`)
2. **Sweep:** a 1H candle trades above a 4H / D / W / M swing high **and closes back below it** (a rejection sweep; input *Swing: sweep must close back through the level*).
3. **4H FVG:** the **last bullish 4H FVG of the leg that swept the level** (middle candle at or before the sweep's 4H
   candle, within 10 4H candles, no 1H close below it before the sweep).
4. **Inversion (4H IFVG):** within 80 1H candles of the sweep, the **first 1H candle that closes below that 4H FVG**,
   with **1H displacement** (≥ 1 bearish candle moving ≥ 1 ATR14) and a **1H MSS** (close below the last 1H swing low
   before the sweep extreme, 2 candles each side).
5. **Entries (two independent trades per setup):** (a) sell limit at the **4H IFVG bottom** (*4H IFVG Touch*; 50% CE optional), valid **48 h** after the 1H
   inversion; cancelled if a candle opens above the sweep extreme before the fill. (b) **second entry at a 1H breaker FVG**
   (input *Swing: second entry at a 1H breaker FVG*, on by default): the 1H order block of the drop (last up-close 1H candle, looking back 8 candles,
   before the first bearish 1H FVG of the drop) is broken by a 1H **close** below its low; sell limit at the bottom of the
   first bearish 1H FVG whose middle candle is at/after the break candle (within 24 candles). Long = mirror. Same stop and
   target; both trades can be open together (the strategy uses pyramiding 5).
6. **Stop:** above the **50% of the 1H order block of the drop**, no buffer (input *Swing: buffer beyond the initial stop*, default 0; the trailing stop keeps the 2-point buffer). 1H OB = the first candle (the last up-close
   1H candle before the drop) of the first bearish 1H FVG formed by the drop from the sweep extreme. No order block → the **previous completed 1H candle high** (low for a long) beyond the entry.
7. **Target:** the **1H swing low** where the leg that built the 4H FVG started (most recent confirmed 1H swing low,
   2 candles each side, before the 4H FVG's middle candle). *Fixed R* optional.

**Intraday model (optional)** (Python: `backtest.py`)
0. **Intraday sweep (5m chart):** a Rule 1 level is swept when (A) a **5m candle wicks through it and closes back** (high level: high above, close below), or
   (B) **1 or 2 5m candles close beyond it** and are immediately followed by **two strong displacement 5m candles** in the reversal direction (together >= 1 ATR14),
   the second closing beyond the low (high) of the last sweeping candle. The first sweep event uses the level up (input *Intraday: judge the sweep on 5m candles*; off = a 4H wick). The rest of the chain is unchanged.
1a. **Intraday model only, also:** **1H swings** (same size as the 4H swings, 10 candles each side) and the far edge of every **fresh 1H FVG**
   (inputs *Intraday: 1H swings*, *Intraday: fresh 1H FVG far edges*; both are swept by 4H wicks).
1b. **Also previous-session highs/lows** (Asia / London / NY, New York clock) added to Rule 1, kept only where the
   session extreme is also a swing on 1H or higher. Input *Intraday: previous session highs/lows*.
2. **Sweep + leg + FVG:** a wick trades through one of the Rule 1 levels. The leg into the sweep starts at the **last 4H swing low
   / high before the sweep**. A **4H FVG formed by that leg into the sweep**.
3. **4H inversion (M1):** within 20 4H candles a 4H candle **closes through** that FVG, with 4H displacement (≥ 2
   candles, ≥ 1 ATR14) **and a 1H MSS** by the 4H close. No 4H CISD.
4. **4H IFVG retest** within 48 h (cancelled if price trades beyond the sweep extreme first), then a **1H FVG** of the
   retest leg is inverted with displacement → 1H IFVG.
5. **Entry:** 1H IFVG retest → 5m MSS (or 1H CISD) with displacement → limit at the 5m MSS FVG (**5m Touch** / 50% CE);
   cancelled on a 5m close back through the entry FVG unless re-inverted.
6. **Stop / target:** beyond the **previous completed 1H candle** + 2 points; **3R**.

**Both:** stop to **breakeven at +1R** (swing model then also trails to new 1H swings); the strategy risks 1 % of equity per trade.

## Alerts (entry alerts)
Add the **indicator** to a chart (5m recommended), then *Alert -> Condition: ICT IFVG*:
- **"Any alert() function call"** - one alert that sends every message with the details (symbol, long/short, entry type, entry / SL / TP):
  - `... ENTRY ORDER (4H IFVG | 1H breaker FVG) limit <price> | SL <price> | TP <price>` - when a limit order is placed;
  - `... ENTRY FILLED (<entry type>) @ <price> | SL <price> | TP <price> | risk <pts>` - when it fills;
  - `... stop moved to breakeven ...` and `... trade closed: <target|stop|breakeven|trailed> <R>`;
  - plus the setup messages (4H / swing setup, 1H IFVG signal, 1H breaker FVG entry found).
- **Ready-made conditions** (pick them in the Condition list): *Long entry order placed*, *Short entry order placed*, *Long entry filled*,
  *Short entry filled*, *Any entry filled*, *Trade closed*. These carry a fixed text; use "Any alert() function call" if you want the prices.
Set the alert to **Once per bar close**. Alerts only fire on live (real-time) bars; the strategy script sends the same `alert()` messages and its
orders can also be alerted from the Strategy Tester (*Order fills only*). Alerts work on a 5m chart for both models.

## On the chart
- **Entry / stop / target lines** for every pending and open trade: orange = entry, red = stop, green = target, with
  price labels on the right ("LONG PENDING entry …", "SL … (breakeven)" after the stop moves, "TP … (1H swing low, 4.2R)").
  They update every candle (the stop is final at the fill) and turn gray + dotted if the order expires unfilled.
- **Stats table** (top right): model and entry, trades (W / L / BE), win rate, profit factor, total R, average hold,
  stop / target settings and the **active trade** with its entry / SL / TP.
- A 1H IFVG reached through two different 4H setups is traded once.

## Default settings
| Input | Default |
|---|---|
| Trade US100 only | **on** (other symbols: no trades, warning in the table) |
| Swing entry / stop / target | **4H IFVG Touch + 1H breaker FVG (second entry)** / **1H OB 50%** / **1H swing low** (valid 48 h) |
| Swing 1H displacement · inversion window · last-FVG lookback | 1 candle · 80 1H candles · 10 4H candles |
| Intraday entry / stop / target | 5m Touch / Previous 1H candle / 3R |
| Liquidity (both models) | **4H (10 each side) / D / W / M + fresh 4H FVG far edges** |
| 4H swing size | **10 = major swings** (default); 2 = all swings; 0 = off |
| Swing sweep | **close back through the level** (rejection); intraday uses a wick |
| Intraday also | **Asia/London/NY session highs/lows (1H+ swing)** |
| Intraday leg start / FVG into sweep / Rule 3 confirmation | Last 4H swing / on / 1H MSS (M1) |
| Stop buffer · Breakeven | 2.0 · +1R |

## Backtest reference – US100 only, 2021-04 → 2026-10
$10,000 start, 1 % risk per trade, compounded, after costs. Python backtest on MT5 4H candles.

| Model | GoatFunded | Pepperstone |
|---|---|---|
| **Swing** (snapshot rules, 4H/D/W/M + fresh 4H FVG edges, close-back sweep, trailing stop) | 253 trades · win 46 % · PF 1.68 · +64.52R · $10k → $18,462 · max DD 10.2 % | 277 trades · win 47 % · PF 1.84 · +82.05R · $10k → $21,715 · max DD 6.3 % |
| **Intraday** D/W/M + 4H/1H swings + 4H/1H fresh FVG edges + session liquidity, 5m touch | 78 trades · win 23 % · PF 1.29 · +12.05R · $10k → $11,169 · max DD 10.6 % | 85 trades · win 33 % · PF 2.14 · +44.04R · $10k → $15,318 · max DD 7.6 % |
| **Both** (1 % each) | 331 trades · PF 1.56 · +76.57R · $10k → $20,620 · max DD 12.3 % | 362 trades · PF 1.93 · +126.09R · $10k → $33,262 · max DD 12.7 % |

2021-2023 (never used for tuning) / 2024-2026: swing +36.45R / +25.49R (GoatFunded), +23.73R / +57.87R (Pepperstone);
intraday +18.07R / -2.83R (GoatFunded), +27.11R / +18.33R (Pepperstone). About 55 swing and 13 intraday trades per year.

Adding the fresh 4H FVG far edges lifted the swing model from 122 / 132 trades (+24.3R / +26.0R) to 162 / 175 trades (+35.6R / +43.8R, with the 10-candle FVG lookback) and left the intraday model almost unchanged. The second entry at the 1H breaker FVG then took the swing model to 253 / 277 trades (+62.0R / +81.6R) at about twice the drawdown (11.6 % / 6.4 %). The monthly statistics of earlier versions were not
re-computed.

**4H candles differ between MT5 and TradingView** (TradingView starts US100 4H candles at the 18:00 New York session
open, MT5 one hour later), so some 4H FVGs – and trades – differ. On TradingView's 4H candles the Python swing model
produces fewer trades and less R than on the MT5 grid (not re-measured for the FVG-edge rule).

TradingView results will differ somewhat: chart history depends on your plan, D/W/4H candles follow the symbol's
session, orders are placed at the close of the candle on which the signal is known, and the strategy cannot hold a long
and a short at the same time.

## Intraday scripts (current rules)
The intraday indicator / strategy follow the snapshot rules: 5m sweep of a Rule 1 level -> 5m IFVG + 5m break of structure within N 5m candles
(with displacement) -> limit at the latest bearish 5m FVG or 5m volume imbalance of the drop (valid 60 min) -> stop at the 5m breaker high ->
fixed 3R or major 5m swing, breakeven +1R. Only in the direction of the bias (last Rule 1 swing sweep: high swept = bearish, low swept =
bullish; input *Intraday: only trade in the direction of the bias*). The chart table shows setups, windows, stop / target, the current bias and
the trade stats. **In the Python backtest these rules lose money (about -313R / -347R over 2021-2026 with the bias filter) - forward-test only.**



## ERL / IRL scripts (`ict_erl_irl_*.pine`)
The intraday model with ICT external / internal range liquidity (short described, long mirrored). Everything not listed
here is the same as the intraday scripts (sweep rule, IFVG, BOS / MSS, displacement, bias, entry FVG / VI, breaker stop,
one trade per entry, 60-minute order, end-of-day close at 16:45 NY).
- **ERL (starts a setup):** D / W / M swings, 4H and 1H swings, Asia / London / NY session highs/lows, ICT macro window
  highs/lows. **FVG edges are not swept as liquidity** in this model.
- **IRL:** fresh D / 4H / 1H FVGs **and volume imbalances** of those candles (nothing of their timeframe has traded into
  them yet). Inputs *IRL: fresh D / 4H / 1H FVGs*, *IRL: fresh volume imbalances*.
- **TP1 = the nearest fresh bullish FVG or VI below the entry**, at least *IRL min distance* (1R) away, at its top edge
  (*50% (CE)* optional). **None -> TP1 = *Target (R)* (3R)** (*Require an IRL draw* on would skip the trade instead).
- At TP1:
  *Partial close %* (50) closes there and the stop on the rest moves to breakeven.
- **Runner = the next ERL** below TP1: the nearest unswept D / W / M / 4H / 1H swing low or session low (macros not used).
  None -> everything closes at TP1.
- Chart: IRL levels drawn at their near edge, labelled *4H / 1H / D IRL below (bullish)* / *above (bearish)*; the TP label
  shows TP1 (IRL, with its R) and TP2 (ERL).
- Not backtested; the Python backtest and the MT5 EA do not have this model yet.


## Intraday and ERL/IRL: NASDAQ and GOLD settings
The intraday (and ERL/IRL) scripts no longer have *Trade US100 only*. Instead, group **Market** has two toggles:
*Trade NASDAQ (US100 / NAS100 / USTEC / NDX / NQ)* and *Trade GOLD (XAUUSD / GOLD / GC)*. Every trading input exists twice,
in groups **"NASDAQ - ..."** and **"GOLD - ..."** (liquidity, rules 2-7, displacement, target / risk / cost). The chart symbol
picks the set automatically: a gold chart uses the GOLD inputs, a NASDAQ chart the NASDAQ inputs; any other symbol, or a
market whose toggle is off, does not trade. Display and alert switches (group *Display*) are shared. The table header shows
which set is in use. Gold starts with the same defaults except the stats-table cost (0.3). The swing scripts are unchanged.


## Killzone scripts (`ict_intraday_kz_*.pine`, `ict_swing_kz_*.pine`)
Copies of the intraday and swing models with ICT time rules (New York time); the original scripts are unchanged.
Settings group **"Time - killzones / macros / Silver Bullet"** (intraday: one per market, NASDAQ / GOLD):
1. *Entries fill only inside the enabled killzones* - Asia 20-24 (off), London 02-05, NY AM 07-10, London close 10-12 (off), NY PM 13:30-16.
2. *The sweep must be inside an enabled killzone* - intraday: the 5m sweep candle; swing: the 1H sweep candle (open or second half).
3. *Macro timing* - intraday: macro highs/lows are off as liquidity by default; the sweep (default) or the entry must be
   inside an ICT macro window. Swing: entries only inside a macro window.
4. *Time mode = Silver Bullet* (replaces 1-3) - only 03-04, 10-11, 14-15 NY; intraday: reversal + fill inside a window,
   entry = the first 5m FVG / VI after the break of structure; swing: fills inside the windows.
The entry windows are shaded on the chart (*Shade the entry windows*), and the table shows the active time filter.
Use a 5m chart (fills are timed on the chart candles). Not backtested.


## Bias source (intraday, intraday KZ and ERL/IRL scripts)
New setting **"Intraday: bias source"** (one per market, group "... - Intraday rules 2-7"), used when *only trade in the direction of
the bias* is on: **Swing sweeps (D/W/M/4H/1H)** = the old rule (default, unchanged); **Last D/W swing sweep only** = only daily /
weekly swing sweeps set the bias; **Daily candle direction** = the last completed daily candle (close above open = bullish, below =
bearish, a doji keeps the previous bias; it is the chart's own D candle). The table shows which source is used. Swing scripts unchanged.

**Default:** the killzone scripts (`ict_intraday_kz_*`) start with *Last D/W swing sweep only*; the intraday and ERL/IRL scripts keep *Swing sweeps (D/W/M/4H/1H)*.

## GOLD defaults (intraday, intraday KZ and ERL/IRL scripts)
The "GOLD - ..." settings of these scripts now start with the GOLD set of the ICT Intraday KZ Strategy report (Pepperstone XAUUSD,
2026-12-17): swing size 1, session 1H swing size 1, session level valid 1 day, macro levels off, 1H swings off, entry FVG may complete
4 candles after the reversal, entry order valid 180 min, break by close only (no wick), displacement 1 candle, MSS swing size 1,
partial close 10% (breakeven also before the first target), breakeven at +0.5R, and (KZ) all five killzones on with macro timing
off and bias source = swing sweeps. The "NASDAQ - ..." settings and the swing scripts are unchanged.

## NASDAQ defaults

The NASDAQ input sets of the intraday, intraday KZ and ERL/IRL scripts default to the report block (rows 21-70). Swing scripts and the GOLD sets are unchanged. Reload the script or use Defaults > Reset settings to pick them up.

## Intraday killzone strategy rules (NASDAQ and GOLD defaults)

Short described; long is the mirror image. Times are New York. Where two values are given, the first is the NASDAQ default and the second the GOLD default (report rows 21-70 and 71-120).

**Rule 1 - liquidity (what can be swept)**
- D / W / M swing highs and lows (swing size 1 / 1).
- 4H swings (size 10) and 1H swings (size 10): 1H swings on / off.
- Fresh FVG far edges: 4H and 1H on / on; D FVG off / on.
- Highs and lows of the enabled killzones (the five killzone checkboxes: Asia, London, NY AM, London close, NY PM), usable after the killzone ends. Each extreme must be a swing, chosen by the input "Killzone: high / low must be a" (default **5m swing**: 5m candle with 2 / 1 candles each side; or **1H swing**: also a swing on 1H or higher). A level stays sweepable 3 / 1 days. (The non-KZ intraday scripts keep the Asia / London / NY sessions with the 1H swing filter.)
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
- The EA uses magic 770401, comments `ICTm` and global variables `ICTINMS_`, so it can run next to the other EAs. Input: `NQ_MssSwing` / `AU_MssSwing`.

Backtest, 2021-04 to 2026-10, $10,000, 1% risk, report costs (`backtest/run_report.py`, variants `bos2` / `mss1` / `mss2`; BOS model with MSS swing 2 as in the scripts, MSS-only with swing 1 and 2):

| Market, broker | BOS model (trades, total R, end $) | MSS size 1 | MSS size 2 |
|---|---|---|---|
| NASDAQ Pepperstone | 262, -55.1R, $5,325 | 145, -38.5R, $6,516 | 90, -42.3R, $6,474 |
| NASDAQ GOAT | 236, -61.5R, $5,066 | 124, -50.0R, $5,823 | 77, -39.2R, $6,698 |
| GOLD Pepperstone | 1165, -238.7R, $531 | 1071, -283.1R, $531 | 995, -231.5R, $839 |
| GOLD GOAT | 1160, -188.4R, $827 | 1065, -240.1R, $730 | 986, -227.3R, $915 |

All versions lose over the full period. 2024 onward only: NASDAQ MSS size 1 is +12.2R (Pepperstone) and +0.1R (GOAT) against -8.4R / -24.6R for the BOS model; GOLD stays negative with MSS-only except the BOS model on GOAT (+1.4R).

## Swept Rule 1 level highlighted (all scripts)

For every setup the swept Rule 1 level is now drawn on the chart: a thick yellow line from the time the level became usable to the setup candle, and a yellow label "SWEPT D high" (or "4H low", "ASIA high", "KZ low", "4HFVG high" ...) on the sweep candle. The price is added to the label only in the scripts that show prices (not the intraday family). The same text is added to the entry label ("SHORT OPEN entry | swept D high") and to the "Active trade" row of the stats table, so the open trade shows which level it came from. It follows the "Entries and trades" display switch.
