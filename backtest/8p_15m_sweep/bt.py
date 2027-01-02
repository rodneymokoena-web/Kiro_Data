"""
Backtest of the "8p 15m Sweep" strategy on Dukascopy XAUUSD 1m BID data.
Bar-by-bar port of 8p_15m_sweep_strategy.pine (same state machine, same fill model:
limit touch fills, stop checked before target, target ignored on the fill bar).

usage: python3 bt.py START END [spread] [rr] [zone]
       DATA=file1.csv,file2.csv python3 bt.py ...   # MT5 M1 exports (tab separated, BID, server time = NY+7);
                                                    # fills then use each bar's own spread from the file
"""
import datetime as dt, glob, lzma, struct, sys, os
from zoneinfo import ZoneInfo

NY = ZoneInfo("America/New_York")
UTC = dt.timezone.utc

# ---------------- settings (Pine defaults) ----------------
# Two settings sets, like the scripts: SET=gold (default) for gold data, SET=nasdaq for Nasdaq data.
# Every value can still be overridden by its environment variable (or the positional args below).
SET = os.environ.get("SET", "gold").lower()
_GOLD = dict(rr=3.0, zone="Nearest", part_on="0", part_at="50", part_size="50", fvg_before="1", fvg_after="1",
             need_closure="1", fill="edge", win_start=(20, 0), win_end=(23, 45), piv15=1, piv1=1, maxwait=120,
             buf_atr="0.25", be_at_r=0.0, target="fixed", tgt_min_r="2.0", tgt_look_h=48, tgt_fallback="fixed")
_NAS = dict(_GOLD, zone="OB", fill="mid", need_closure="0", fvg_before="0", fvg_after="0", buf_atr="0.0", target="4h", tgt_min_r="1.5")   # Nasdaq set (from your .set file)
S = {"gold": _GOLD, "nasdaq": _NAS}[SET]

START = dt.date.fromisoformat(sys.argv[1]) if len(sys.argv) > 1 else dt.date(2026, 11, 23)
END = dt.date.fromisoformat(sys.argv[2]) if len(sys.argv) > 2 else dt.date(2026, 12, 22)
SPREAD = float(sys.argv[3]) if len(sys.argv) > 3 else 0.0     # price units, added to ask side
RR = float(sys.argv[4]) if len(sys.argv) > 4 else S["rr"]
ZONE = sys.argv[5] if len(sys.argv) > 5 else S["zone"]           # OB / FVG / Breaker / Nearest
PART_ON = os.environ.get("PART_ON", S["part_on"]) == "1"                 # partial take profit
PART_AT = float(os.environ.get("PART_AT", S["part_at"]))                 # % of the distance to target
PART_SIZE = float(os.environ.get("PART_SIZE", S["part_size"]))           # % of position closed at the partial
FVG_BEFORE = os.environ.get("FVG_BEFORE", S["fvg_before"]) == "1"        # FVG formed before / at the MSS break (break leg)
FVG_AFTER = os.environ.get("FVG_AFTER", S["fvg_after"]) == "1"           # FVG formed after the MSS break
NEED_CLOSURE = os.environ.get("NEED_CLOSURE", S["need_closure"]) == "1"  # wait for a close back inside the 15m range
FILL = os.environ.get("FILL", S["fill"])                                 # entry fill at: "edge" or "mid" (zone 50%)
WIN_START, WIN_END = S["win_start"], S["win_end"]                        # NY
PIV15, PIV1 = S["piv15"], S["piv1"]
MAXWAIT = S["maxwait"]
BUF_ATR = float(os.environ.get("BUF_ATR", S["buf_atr"]))                 # stop buffer = BUF_ATR x ATR14 (1m, Wilder)
BE_AT_R = S["be_at_r"]
TARGET = os.environ.get("TARGET", S["target"])      # "fixed" (R multiple) or "session" (previous session / killzone high-low)
KZ = [("Asia", (20, 0), (24, 0)), ("London open", (2, 0), (5, 0)), ("New York AM", (7, 0), (10, 0)),
      ("London close", (10, 0), (12, 0)), ("New York PM", (13, 30), (16, 0)), ("New York AM 09:30", (9, 30), (11, 0)),
      ("New York lunch", (12, 0), (13, 0))]
TGT_MIN_R = float(os.environ.get("TGT_MIN_R", S["tgt_min_r"]))
TGT_LOOK_H = S["tgt_look_h"]
NOTE = ""
if TARGET == "4h":           # the Nasdaq set uses the untouched 4H FVG/OB target; bt.py has not implemented it
    TARGET, NOTE = "fixed", " | NOTE: untouched-4H target not implemented here, using fixed R"
TGT_FALLBACK = os.environ.get("TGT_FALLBACK", S["tgt_fallback"])   # "fixed" or "skip"
RISK_PCT = 1.0
CAPITAL = 10000.0
QUIET = os.environ.get("QUIET") == "1"
DEBUG = os.environ.get("DEBUG")  # e.g. DEBUG=2026-12-17 prints the state machine for that NY date


# ---------------- data ----------------
def load_mt5(paths):
    """MT5 'Export Bars' M1 files. Server time = New York + 7h (Pepperstone, GoatFunded).
    Returns (utc_time, open, high, low, close, spread_in_price)."""
    rows = {}
    for path in paths:
        with open(path) as fh:
            next(fh)
            for ln in fh:
                f = ln.rstrip("\n").split("\t")
                y, mo, d = f[0].split(".")
                hh, mi, _ = f[1].split(":")
                ny_naive = dt.datetime(int(y), int(mo), int(d), int(hh), int(mi)) - dt.timedelta(hours=7)
                t = ny_naive.replace(tzinfo=NY).astimezone(UTC)
                rows[t] = (t, float(f[2]), float(f[3]), float(f[4]), float(f[5]), int(f[8]) * 0.01)
    return [rows[k] for k in sorted(rows)]


def load():
    if os.environ.get("DATA"):
        return load_mt5(os.environ["DATA"].split(","))
    rows = []
    for f in sorted(glob.glob(os.path.join(os.path.dirname(__file__) or ".", "data", "*.bi5"))):
        day = dt.date.fromisoformat(os.path.basename(f)[:10])
        raw = open(f, "rb").read()
        if not raw:
            continue
        b = lzma.decompress(raw)
        base = dt.datetime(day.year, day.month, day.day, tzinfo=UTC)
        for i in range(len(b) // 24):
            ts, o, c, lo, hi, v = struct.unpack(">5If", b[i * 24:(i + 1) * 24])
            if v <= 0:
                continue  # no ticks in this minute (market closed)
            rows.append((base + dt.timedelta(seconds=ts), o / 1000, hi / 1000, lo / 1000, c / 1000, 0.0))
    rows.sort()
    return rows


def build15(rows):
    """15m bars aligned to the clock; returns list of (open_time, high, low)."""
    out = {}
    for t, o, h, l, c, _ in rows:
        k = t.replace(minute=t.minute - t.minute % 15, second=0)
        if k in out:
            out[k][0] = max(out[k][0], h)
            out[k][1] = min(out[k][1], l)
        else:
            out[k] = [h, l]
    keys = sorted(out)
    return keys, [out[k][0] for k in keys], [out[k][1] for k in keys]


def levels15(k15, h15, l15, before, length=PIV15):
    """Pine f15(): most recent swing high/low using only 15m bars closed before `before`."""
    import bisect
    j0 = bisect.bisect_left(k15, before - dt.timedelta(minutes=15) + dt.timedelta(seconds=1)) - 1
    # j0 = last 15m bar with open_time + 15m <= before
    while j0 >= 0 and k15[j0] + dt.timedelta(minutes=15) > before:
        j0 -= 1
    if j0 < length + 1:
        return None

    def find(series, hi):
        for k in range(0, 151):
            idx = j0 - k
            if idx - length < 0:
                return None
            v = series[idx]
            ok = True
            for j in range(1, length + 1):
                p = series[idx - j]
                if (hi and v <= p) or (not hi and v >= p):
                    ok = False
            for j in range(1, min(k, length) + 1):
                p = series[idx + j]
                if (hi and v < p) or (not hi and v > p):
                    ok = False
            if ok:
                return v, k15[idx]
        return None

    a, b = find(h15, True), find(l15, False)
    if a is None or b is None:
        return None
    return a[0], a[1], b[0], b[1]


def in_window(t):
    n = t.astimezone(NY)
    m = n.hour * 60 + n.minute
    return WIN_START[0] * 60 + WIN_START[1] <= m < WIN_END[0] * 60 + WIN_END[1]


# ---------------- backtest ----------------
def run(rows):
    k15, h15, l15 = build15(rows)
    T = [r[0] for r in rows]; O = [r[1] for r in rows]; H = [r[2] for r in rows]
    L = [r[3] for r in rows]; C = [r[4] for r in rows]; SP = [r[5] + SPREAD for r in rows]
    N = len(rows)
    # ATR14 (Wilder RMA, as TradingView ta.atr)
    ATR = [0.0] * N
    a_ = None
    for i in range(N):
        tr = H[i] - L[i] if i == 0 else max(H[i], C[i - 1]) - min(L[i], C[i - 1])
        if i < 14:
            a_ = (a_ or 0.0) + tr
            ATR[i] = a_ / (i + 1)
            if i == 13:
                a_ = a_ / 14
        else:
            a_ = (a_ * 13 + tr) / 14
            ATR[i] = a_
    start_dt = dt.datetime(START.year, START.month, START.day, tzinfo=NY)
    end_dt = dt.datetime(END.year, END.month, END.day, 23, 59, tzinfo=NY)

    def piv_high(bi, n):
        p = bi - n
        if p - n < 0:
            return False
        return all(H[p] > H[p - j] for j in range(1, n + 1)) and all(H[p] > H[p + j] for j in range(1, n + 1))

    def piv_low(bi, n):
        p = bi - n
        if p - n < 0:
            return False
        return all(L[p] < L[p - j] for j in range(1, n + 1)) and all(L[p] < L[p + j] for j in range(1, n + 1))

    def dist(top, bot, lvl):
        return lvl - top if lvl > top else (bot - lvl if lvl < bot else 0.0)

    # killzone tracking
    kz_now_prev = [False] * len(KZ)
    kz_cur = [None] * len(KZ)                       # [hi, lo] of the running session
    kz_store = []                             # dicts: hi, lo, end, name, hiT, loT

    def kz_in(t, a, b):
        n = t.astimezone(NY); m = n.hour * 60 + n.minute
        return a[0] * 60 + a[1] <= m < b[0] * 60 + b[1]

    def target(e, s_, d, t):
        r = abs(e - s_)
        if TARGET == "fixed":
            return e + d * RR * r, f"{RR}R"
        best = None; tp = None; nm = ""
        for z in kz_store:
            if (t - z["end"]).total_seconds() > TGT_LOOK_H * 3600:
                continue
            if d == -1 and not z["loT"] and z["lo"] < e and e - z["lo"] >= TGT_MIN_R * r and (best is None or e - z["lo"] < best):
                best, tp, nm = e - z["lo"], z["lo"], z["name"] + " low"
            if d == 1 and not z["hiT"] and z["hi"] > e and z["hi"] - e >= TGT_MIN_R * r and (best is None or z["hi"] - e < best):
                best, tp, nm = z["hi"] - e, z["hi"], z["name"] + " high"
        if tp is None and TGT_FALLBACK == "fixed":
            return e + d * RR * r, f"{RR}R (no session level)"
        return tp, nm

    trades = []
    S = dict(state=0, dir=0)
    rngH = rngL = None
    prev_in = False
    st = S
    setups = 0

    def log(msg):
        if DEBUG and (t - dt.timedelta(hours=12)).astimezone(NY).date().isoformat() == DEBUG:
            print(f"   {t.astimezone(NY):%m-%d %H:%M} {msg}")

    prev_state = 0
    for bi in range(N):
        if st["state"] != prev_state:
            pass
        t = T[bi]
        o, h, l, c = O[bi], H[bi], L[bi], C[bi]
        x = lambda arr, i: arr[bi - i]
        insess = in_window(t)
        new_sess = insess and not prev_in
        end_sess = (not insess) and prev_in
        prev_in = insess
        in_hist = start_dt <= t <= end_dt

        # killzones: mark taken, store finished sessions, extend running ones
        for z in kz_store:
            if h > z["hi"]: z["hiT"] = True
            if l < z["lo"]: z["loT"] = True
        for k, (nm, a, b) in enumerate(KZ):
            now = kz_in(t, a, b)
            if kz_now_prev[k] and not now and kz_cur[k]:
                kz_store.append(dict(hi=kz_cur[k][0], lo=kz_cur[k][1], end=t, name=nm,
                                     hiT=h > kz_cur[k][0], loT=l < kz_cur[k][1]))
                kz_cur[k] = None
                del kz_store[:-24]
            if now:
                kz_cur[k] = [h, l] if kz_cur[k] is None else [max(kz_cur[k][0], h), min(kz_cur[k][1], l)]
            kz_now_prev[k] = now

        sweep = mss_flag = False
        if end_sess and st["state"] not in (0, 3):
            st["state"] = 0

        if new_sess and in_hist:
            lv = levels15(k15, h15, l15, t)
            rngH = rngL = None
            if lv and lv[1] < t and lv[3] < t:
                rngH, _, rngL, _ = lv

        d = st["dir"]
        # 0 -> 1 sweep
        if st["state"] == 0 and in_hist and insess and rngH is not None:
            if h > rngH and l >= rngL:
                st.update(state=1, dir=-1, extreme=h, extremeIdx=bi, swingLvl=None, swingIdx=None, lastH=bi, sweepT=t)
                sweep = True
            elif l < rngL and h <= rngH:
                st.update(state=1, dir=1, extreme=l, extremeIdx=bi, swingLvl=None, swingIdx=None, lastH=bi, sweepT=t)
                sweep = True
        d = st["dir"]

        # 1 : MSS search
        if st["state"] == 1 and not sweep:
            if d == 1 and l < st["extreme"]:
                st.update(extreme=l, extremeIdx=bi, swingLvl=None, swingIdx=None, lastH=bi)
            if d == -1 and h > st["extreme"]:
                st.update(extreme=h, extremeIdx=bi, swingLvl=None, swingIdx=None, lastH=bi)
            pIdx = bi - PIV1
            new_swing = piv_high(bi, PIV1) if d == -1 else piv_low(bi, PIV1)
            lh = st["lastH"]
            if new_swing and pIdx > lh and pIdx - lh >= 2 and bi - lh <= 300:
                xv = xi = None
                for i in range(bi - lh - 1, PIV1, -1):
                    if d == -1 and (xv is None or x(L, i) < xv):
                        xv, xi = x(L, i), bi - i
                    if d == 1 and (xv is None or x(H, i) > xv):
                        xv, xi = x(H, i), bi - i
                st.update(swingLvl=xv, swingIdx=xi, lastH=pIdx)

            mss = False
            if st["swingLvl"] is not None:
                ob2 = bi - st["swingIdx"]
                through = False
                if ob2 <= 300:
                    for i in range(0, ob2):
                        if (x(L, i) < rngH) if d == -1 else (x(H, i) > rngL):
                            through = True
                            break
                mss = through and (c > st["swingLvl"] if d == 1 else c < st["swingLvl"])

            if mss:
                mss_flag = True
                st["mssBar"] = bi
                ob3 = bi - st["swingIdx"]
                oo, legX = 0, None
                for i in range(0, min(ob3, 300) + 1):
                    if d == -1 and (legX is None or x(H, i) > legX):
                        legX, oo = x(H, i), i
                    if d == 1 and (legX is None or x(L, i) < legX):
                        legX, oo = x(L, i), i
                st["stopPx"] = st["extreme"] - BUF_ATR * ATR[bi] if d == 1 else st["extreme"] + BUF_ATR * ATR[bi]
                st["mssT"] = t
                mss_out = st["swingLvl"] > rngH if d == -1 else st["swingLvl"] < rngL
                if mss_out:
                    st.update(legStart=bi - oo,
                              closure=bi if (not NEED_CLOSURE or ((c < rngH) if d == -1 else (c > rngL))) else None,
                              state=4, waited=0, legScanned=False, late=False, aft=False,
                              rangeClosed=(not NEED_CLOSURE) or ((c > rngL) if d == 1 else (c < rngH)))
                else:
                    obT = obB = fvT = fvB = brT = brB = None
                    if oo <= 150:
                        bestX = None
                        for i in range(oo, -1, -1):
                            if d == 1 and x(C, i) < x(O, i) and (bestX is None or x(L, i) < bestX):
                                bestX, obT, obB = x(L, i), x(O, i), x(L, i)
                            if d == -1 and x(C, i) > x(O, i) and (bestX is None or x(H, i) > bestX):
                                bestX, obT, obB = x(H, i), x(H, i), x(O, i)
                        if oo >= 2 and FVG_BEFORE:
                            lvlF = st["swingLvl"]   # nearest the 1m MSS level
                            bestF = None
                            for i in range(oo - 2, -1, -1):
                                if (d == 1 and x(L, i) > x(H, i + 2)) or (d == -1 and x(H, i) < x(L, i + 2)):
                                    tt = x(L, i) if d == 1 else x(L, i + 2)
                                    bb = x(H, i + 2) if d == 1 else x(H, i)
                                    dd = dist(tt, bb, lvlF)
                                    if bestF is None or dd < bestF:
                                        bestF, fvT, fvB = dd, tt, bb
                    o2 = bi - st["swingIdx"]
                    if o2 <= 150:
                        for i in range(o2, o2 + 6):
                            if (d == -1 and x(C, i) < x(O, i)) or (d == 1 and x(C, i) > x(O, i)):
                                brT = x(O, i) if d == -1 else x(H, i)
                                brB = x(L, i) if d == -1 else x(O, i)
                                break
                    cands = {"OB": (obT, obB), "FVG": (fvT, fvB), "BREAKER": (brT, brB)}
                    pick = None
                    if ZONE == "OB":
                        pick = "OB" if obT is not None else None
                    elif ZONE == "FVG":
                        pick = "FVG" if fvT is not None else None
                    elif ZONE == "Breaker":
                        pick = "BREAKER" if brT is not None else None
                    else:
                        lvl = st["swingLvl"]   # nearest the 1m MSS level
                        best = None
                        for nm in ("OB", "FVG", "BREAKER"):
                            zt, zb = cands[nm]
                            if zt is not None and (best is None or dist(zt, zb, lvl) < best):
                                best, pick = dist(zt, zb, lvl), nm
                    if pick:
                        zt, zb = cands[pick]
                        e = (zt + zb) / 2 if FILL == "mid" else (zt if d == 1 else zb)
                        risk = abs(e - st["stopPx"])
                        tpv, tpn = target(e, st["stopPx"], d, t)
                        if risk > 0 and tpv is not None:
                            st.update(entry=e, tp=tpv, tgt=tpn, state=2, waited=0, zone=pick, late=False,
                                      aft=FVG_AFTER and ZONE in ("FVG", "Nearest"), zTop=zt, zBot=zb,
                                      rangeClosed=(not NEED_CLOSURE) or ((c > rngL) if d == 1 else (c < rngH)))
                            setups += 1
                        else:
                            st["state"] = 0
                    elif FVG_AFTER and ZONE in ("FVG", "Nearest"):
                        # no zone at the MSS bar: wait for the first FVG that forms after the MSS break
                        st.update(state=4, waited=0, legScanned=True, closure=bi, late=False, aft=False,
                                  rangeClosed=(not NEED_CLOSURE) or ((c > rngL) if d == 1 else (c < rngH)))
                    else:
                        st["state"] = 0

        d = st["dir"]
        gap_now = bi >= 2 and ((h < x(L, 2)) if d == -1 else (l > x(H, 2)))
        just_set = False
        # 4 : MSS outside the range
        if st["state"] == 4:
            first4 = mss_flag
            if not first4:
                st["waited"] += 1
            inval = c < st["stopPx"] if d == 1 else c > st["stopPx"]
            if not first4 and (inval or st["waited"] > MAXWAIT):
                st["state"] = 0
            else:
                if not st["rangeClosed"]:
                    st["rangeClosed"] = (not NEED_CLOSURE) or ((c > rngL) if d == 1 else (c < rngH))
                if st["closure"] is None and ((c < rngH) if d == -1 else (c > rngL)):
                    st["closure"] = bi
                zt = zb = None
                if st["closure"] is not None and not st["legScanned"]:
                    st["legScanned"] = True
                    cc = bi - st["closure"]
                    LL = min(bi - st["legStart"], 300)
                    mssOff = bi - st["mssBar"]
                    bD = None
                    for i in range(LL - 2, cc - 1, -1):
                        isBef = i >= mssOff       # gap completed on or before the MSS bar
                        if not ((isBef and FVG_BEFORE) or ((not isBef) and FVG_AFTER)):
                            continue
                        if (d == 1 and x(L, i) > x(H, i + 2)) or (d == -1 and x(H, i) < x(L, i + 2)):
                            tt = x(L, i) if d == 1 else x(L, i + 2)
                            bb = x(H, i + 2) if d == 1 else x(H, i)
                            dd = dist(tt, bb, c)
                            if bD is None or dd < bD:
                                bD, zt, zb = dd, tt, bb
                    if zt is not None:
                        st["late"] = FVG_AFTER
                    elif not FVG_AFTER:
                        st["state"] = 0
                elif st["closure"] is not None and st["legScanned"] and FVG_AFTER and bi - 1 >= st["closure"] and gap_now:
                    zt = l if d == 1 else x(L, 2)
                    zb = x(H, 2) if d == 1 else h
                    st["late"] = False
                if zt is not None and st["state"] == 4:
                    e = (zt + zb) / 2 if FILL == "mid" else (zt if d == 1 else zb)
                    risk = abs(e - st["stopPx"])
                    tpv, tpn = target(e, st["stopPx"], d, t)
                    if risk > 0 and tpv is not None:
                        st.update(entry=e, tp=tpv, tgt=tpn, state=2, waited=0, zone="FVG", aft=False, zTop=zt, zBot=zb)
                        setups += 1
                        just_set = True
                    else:
                        st["state"] = 0

        # 2 : wait for retest
        if st["state"] == 2 and not mss_flag and not just_set:
            st["waited"] += 1
            inval = c < st["stopPx"] if d == 1 else c > st["stopPx"]
            if inval or st["waited"] > MAXWAIT:
                st["state"] = 0
            else:
                # spread: longs fill on ask (bid + spread), shorts on bid
                touched = st["rangeClosed"] and (l + SP[bi] <= st["entry"] if d == 1 else h >= st["entry"])
                if not touched and gap_now and (st["late"] or st.get("aft")):
                    nT = l if d == 1 else x(L, 2)
                    nB = x(H, 2) if d == 1 else h
                    is_late = st["late"] and st.get("closure") is not None and bi - 1 >= st["closure"]
                    go = False
                    if is_late:
                        go = True
                    elif st.get("aft") and bi > st["mssBar"]:
                        go = dist(nT, nB, st["swingLvl"]) < dist(st["zTop"], st["zBot"], st["swingLvl"])
                        st["aft"] = False
                    if go:
                        st["late"] = False
                        st["aft"] = False
                        nE = (nT + nB) / 2 if FILL == "mid" else (nT if d == 1 else nB)
                        nR = abs(nE - st["stopPx"])
                        tpv, tpn = target(nE, st["stopPx"], d, t)
                        if nR > 0 and tpv is not None:
                            st.update(entry=nE, tp=tpv, tgt=tpn, zone="FVG late" if is_late else "FVG after MSS", zTop=nT, zBot=nB)
                if touched:
                    st.update(state=3, fillIdx=bi, fillT=t, curStop=st["stopPx"],
                              riskPts=abs(st["entry"] - st["stopPx"]), beMoved=False, partHit=False,
                              partPx=st["entry"] + d * PART_AT / 100 * abs(st["tp"] - st["entry"]))

        if st["state"] == 2 and not st["rangeClosed"]:
            st["rangeClosed"] = (not NEED_CLOSURE) or ((c > rngL) if d == 1 else (c < rngH))

        # 3 : manage trade (stop first, no target on fill bar)
        if st["state"] == 3:
            if d == 1:
                hitSL = l <= st["curStop"]
                hitTP = bi > st["fillIdx"] and h >= st["tp"]
            else:
                hitSL = h + SP[bi] >= st["curStop"]
                hitTP = bi > st["fillIdx"] and l + SP[bi] <= st["tp"]
            # partial: stop first, never on the fill bar
            if PART_ON and not st["partHit"] and not hitSL and bi > st["fillIdx"]:
                if (h >= st["partPx"]) if d == 1 else (l + SP[bi] <= st["partPx"]):
                    st["partHit"] = True
            if hitSL or hitTP:
                tgtR = abs(st["tp"] - st["entry"]) / st["riskPts"]
                shr = PART_SIZE / 100 if st["partHit"] else 0.0
                runR = (0.0 if st["beMoved"] else -1.0) if hitSL else tgtR
                R = shr * (PART_AT / 100 * tgtR) + (1 - shr) * runR
                be = abs(R) < 1e-9
                trades.append(dict(fill=st["fillT"], exit=t, dir="L" if d == 1 else "S", zone=st["zone"],
                                   entry=st["entry"], stop=st["stopPx"], tp=st["tp"],
                                   res="BE" if be else ("W" if R > 0 else "L"), R=R, ex=("TP" if not hitSL else ("BE" if st["beMoved"] else "SL")), tgt=st.get("tgt", "")))
                st["state"] = 0
            elif BE_AT_R > 0 and not st["beMoved"] and bi > st["fillIdx"]:
                if (h >= st["entry"] + BE_AT_R * st["riskPts"]) if d == 1 else (l <= st["entry"] - BE_AT_R * st["riskPts"]):
                    st.update(beMoved=True, curStop=st["entry"])
        if new_sess and in_hist:
            log(f"window open, 15m H {rngH} L {rngL}")
        if st["state"] != prev_state or mss_flag:
            info = ""
            if st["state"] == 1: info = f"extreme {st['extreme']}"
            if mss_flag: info += f" MSS lvl {st['swingLvl']} close {c}"
            if st["state"] in (2, 3): info += f" zone {st.get('zone')} entry {st.get('entry'):.3f} stop {st.get('stopPx'):.3f} rangeClosed {st.get('rangeClosed')}"
            log(f"state {prev_state} -> {st['state']} {info}")
        prev_state = st["state"]
    return trades, setups


def report(trades, setups, first_t, last_t):
    PART_TXT = f"{PART_SIZE:g}% closed at {PART_AT:g}% of target" if PART_ON else "off"
    n = len(trades)
    w = sum(t["res"] == "W" for t in trades); lo = sum(t["res"] == "L" for t in trades); be = n - w - lo
    netR = sum(t["R"] for t in trades)
    eq, peak, mdd, cum, peakR, mddR = CAPITAL, CAPITAL, 0.0, 0.0, 0.0, 0.0
    for t in trades:
        eq += eq * RISK_PCT / 100 * t["R"]
        peak = max(peak, eq); mdd = max(mdd, (peak - eq) / peak * 100)
        cum += t["R"]; peakR = max(peakR, cum); mddR = max(mddR, peakR - cum)
    gw = sum(t["R"] for t in trades if t["R"] > 0); gl = -sum(t["R"] for t in trades if t["R"] < 0)
    print(f"Period: {first_t:%Y-%m-%d} to {last_t:%Y-%m-%d} | extra spread {SPREAD} | target {TARGET} (RR {RR}, min R {TGT_MIN_R}, fallback {TGT_FALLBACK}) | zone {ZONE} | stop buffer {BUF_ATR} x ATR14 | fill {FILL} | wait for closure {NEED_CLOSURE} | set {SET} | FVG before {FVG_BEFORE} after {FVG_AFTER} | partial {PART_TXT}{NOTE}")
    print(f"Setups: {setups}   Trades (W/L/BE): {n} ({w}/{lo}/{be})   Fill rate: {n / setups * 100 if setups else 0:.0f}%")
    print(f"Win rate: {w / n * 100 if n else 0:.1f}%   Net R: {netR:+.2f}   Avg R: {netR / n if n else 0:+.2f}   "
          f"PF: {gw / gl if gl else float('inf'):.2f}   Max DD: {mddR:.2f}R")
    print(f"Equity @ {RISK_PCT}% risk compounding: {CAPITAL:,.0f} -> {eq:,.0f} ({(eq / CAPITAL - 1) * 100:+.1f}%), max DD {mdd:.1f}%")
    ex = {k: sum(t["ex"] == k for t in trades) for k in ("TP", "SL", "BE")}
    print(f"Exits (TP / SL / BE): {ex['TP']} / {ex['SL']} / {ex['BE']}   TP hit rate {ex['TP'] / n * 100 if n else 0:.1f}%")
    for y in sorted({t["fill"].astimezone(NY).year for t in trades}):
        s = [t for t in trades if t["fill"].astimezone(NY).year == y]
        w_ = sum(t["res"] == "W" for t in s)
        print(f"  {y}: {len(s):3d} trades, {w_:3d} W ({w_ / len(s) * 100:4.1f}%), net {sum(t['R'] for t in s):+6.1f}R")
    for side in ("L", "S"):
        s = [t for t in trades if t["dir"] == side]
        if s:
            print(f"  {'Longs ' if side == 'L' else 'Shorts'}: {len(s)} trades, {sum(t['res'] == 'W' for t in s)} W, net {sum(t['R'] for t in s):+.1f}R")
    if TARGET == "session":
        for g in ("session level", "fallback"):
            s_ = [t for t in trades if ("no session" in t["tgt"]) == (g == "fallback")]
            if s_:
                print(f"  target {g:13s}: {len(s_)} trades, {sum(t['res'] == 'W' for t in s_)} W, net {sum(t['R'] for t in s_):+.1f}R, avg win {sum(t['R'] for t in s_ if t['R'] > 0) / max(1, sum(t['R'] > 0 for t in s_)):.2f}R")
    for z in sorted({t["zone"] for t in trades}):
        s = [t for t in trades if t["zone"] == z]
        print(f"  {z:9s}: {len(s)} trades, {sum(t['res'] == 'W' for t in s)} W, net {sum(t['R'] for t in s):+.1f}R")


if __name__ == "__main__":
    rows = load()
    trades, setups = run(rows)
    if not QUIET:
        print(f"{'fill (NY)':17s} {'side':4s} {'zone':9s} {'entry':>9s} {'stop':>9s} {'target':>9s} res   R")
        for t in trades:
            print(f"{t['fill'].astimezone(NY):%Y-%m-%d %H:%M} {t['dir']:4s} {t['zone']:9s} {t['entry']:9.3f} {t['stop']:9.3f} {t['tp']:9.3f} {t['res']:3s} {t['R']:+.2f} {t['tgt']}")
        print()
    days = [r[0] for r in rows if START <= r[0].astimezone(NY).date() <= END]
    report(trades, setups, days[0].astimezone(NY), days[-1].astimezone(NY))
