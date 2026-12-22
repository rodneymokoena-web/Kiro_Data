"""Build the TradingView scripts from core.pine and syntax-check them.

Usage (from the backtest folder):
    .venv/bin/python pine/build.py

Six scripts are built - one model each, as an indicator and as a strategy:
    ict_swing_indicator.pine      ict_swing_strategy.pine
    ict_intraday_indicator.pine   ict_intraday_strategy.pine
    ict_erl_irl_indicator.pine    ict_erl_irl_strategy.pine   (intraday rules + ERL / IRL: sweep ERL -> target IRL -> runner ERL)
    ict_intraday_kz_indicator.pine ict_intraday_kz_strategy.pine (intraday rules + killzones / macro timing / Silver Bullet)
    ict_swing_kz_indicator.pine   ict_swing_kz_strategy.pine  (swing rules + killzones / macro timing / Silver Bullet)

core.pine markers:
    //#I <code>   -> line only in the indicators
    //#S <code>   -> line only in the strategies
    //#W <code>   -> line only in the swing scripts
    //#N <code>   -> line in the intraday AND the ERL/IRL scripts (ERL/IRL = the intraday model plus its own changes)
    //#X <code>   -> line only in the intraday scripts (not ERL/IRL)
    //#E <code>   -> line only in the ERL/IRL scripts
    //#{W ... //#}  -> block only in the swing scripts
    //#{N ... //#}  -> block in the intraday and the ERL/IRL scripts
    //#{X ... //#}  -> block only in the intraday scripts
    //#{E ... //#}  -> block only in the ERL/IRL scripts
    //#K / //#Z / //#T <code>  -> line only in intraday-killzone / swing-killzone / both killzone models (K includes the
                    intraday N and X lines, Z includes the swing W lines)
    //@<models> <code>  -> line only in exactly these models, e.g. //@NE = intraday + ERL/IRL, //@WNE = the original scripts
    //@{<models> ... //@}  -> block only in exactly these models (top level, no nesting)
Everything else is shared, so both models keep identical common logic.
"""
from pathlib import Path

from pynescript.ast import parse

HERE = Path(__file__).parent
# file name -> (I = indicator / S = strategy, W = swing / N = intraday / E = ERL-IRL intraday / K = intraday killzones /
# Z = swing killzones)
TARGETS = {
    "ict_swing_indicator.pine": ("I", "W"),
    "ict_swing_strategy.pine": ("S", "W"),
    "ict_intraday_indicator.pine": ("I", "N"),
    "ict_intraday_strategy.pine": ("S", "N"),
    "ict_erl_irl_indicator.pine": ("I", "E"),
    "ict_erl_irl_strategy.pine": ("S", "E"),
    "ict_intraday_kz_indicator.pine": ("I", "K"),
    "ict_intraday_kz_strategy.pine": ("S", "K"),
    "ict_swing_kz_indicator.pine": ("I", "Z"),
    "ict_swing_kz_strategy.pine": ("S", "Z"),
    "ict_intraday_kz_mss_indicator.pine": ("I", "M"),
    "ict_intraday_kz_mss_strategy.pine": ("S", "M"),
}
TITLES = {
    ("I", "W"): ('indicator("ICT Swing - sweep > 4H IFVG (US100)", shorttitle="ICT Swing"', "Swing indicator"),
    ("S", "W"): ('strategy("ICT Swing Strategy - sweep > 4H IFVG (US100)", shorttitle="ICT Swing Strategy"', "Swing strategy"),
    ("I", "N"): ('indicator("ICT Intraday - 5m sweep > 5m IFVG (US100)", shorttitle="ICT Intraday"', "Intraday indicator"),
    ("S", "N"): ('strategy("ICT Intraday Strategy - 5m sweep > 5m IFVG (US100)", shorttitle="ICT Intraday Strategy"', "Intraday strategy"),
    ("I", "E"): ('indicator("ICT ERL/IRL - sweep ERL > 5m IFVG > draw to IRL (US100)", shorttitle="ICT ERL/IRL"', "ERL/IRL indicator"),
    ("S", "E"): ('strategy("ICT ERL/IRL Strategy - sweep ERL > 5m IFVG > draw to IRL (US100)", shorttitle="ICT ERL/IRL Strategy"', "ERL/IRL strategy"),
    ("I", "K"): ('indicator("ICT Intraday Killzones - killzones / macros / Silver Bullet (5m)", shorttitle="ICT Intraday KZ"', "Intraday killzone indicator"),
    ("S", "K"): ('strategy("ICT Intraday Killzones Strategy - killzones / macros / Silver Bullet (5m)", shorttitle="ICT Intraday KZ Strategy"', "Intraday killzone strategy"),
    ("I", "M"): ('indicator("ICT Intraday Killzones MSS - break = post-sweep 5m MSS only (5m)", shorttitle="ICT Intraday KZ MSS"', "Intraday killzone MSS indicator"),
    ("S", "M"): ('strategy("ICT Intraday Killzones MSS Strategy - break = post-sweep 5m MSS only (5m)", shorttitle="ICT Intraday KZ MSS Strategy"', "Intraday killzone MSS strategy"),
    ("I", "Z"): ('indicator("ICT Swing Killzones - sweep > 4H IFVG, killzone timing (US100)", shorttitle="ICT Swing KZ"', "Swing killzone indicator"),
    ("S", "Z"): ('strategy("ICT Swing Killzones Strategy - sweep > 4H IFVG, killzone timing (US100)", shorttitle="ICT Swing KZ Strategy"', "Swing killzone strategy"),
}


def included(letter: str, model: str) -> bool:
    """Is a //#<letter> line / block part of this model? N = intraday incl. ERL/IRL and intraday killzones, X = intraday
    (incl. killzones, not ERL/IRL), W = swing incl. swing killzones, T = both killzone models."""
    return (letter == model or (letter == "N" and model in ("E", "K", "M")) or (letter == "X" and model in ("N", "K", "M"))
            or (letter == "W" and model == "Z") or (letter == "T" and model in ("K", "Z", "M")) or (letter == "K" and model == "M"))
OLD_TITLE = {
    "I": 'indicator("ICT Sweep > IFVG > MSS (rules 1-7)", shorttitle="ICT IFVG"',
    "S": 'strategy("ICT Sweep > IFVG > MSS Strategy (rules 1-7)", shorttitle="ICT IFVG Strategy"',
}


# intraday / ERL-IRL: every one of these inputs exists twice - a NASDAQ copy and a GOLD copy (groups "NASDAQ - ..." /
# "GOLD - ..."). The chart symbol picks the set: i_x = isAu ? i_x_au : i_x_nq. Emitted at the //#MARKET line of core.pine.
PER_MARKET = """i_piv i_useD i_useW i_useM i_liq4 i_fvgLiq i_irlVI i_irlReq i_irlMinR i_irlCE i_sess i_sessPiv i_sessDays
    i_macro i_macroHrs i_liq1h i_fvgLiqD i_fvgLiq1h i_ifvgLB i_rev5 i_fvgAft i_fill5 i_ifvg15 i_mssBos i_bosWick i_bias5
    i_onePer i_tgt5 i_eod i_eodH i_eodM i_eodMin i_partPct i_beFirst i_dMin i_dAtr i_dBody i_mssPiv i_tgtR i_be i_beR
    i_cost i_risk i_qtyStep i_biasSrc i_tMode i_kzEntry i_kzSweep i_mcTime i_kzSw i_kzAs i_kzLo i_kzNy i_kzLc i_kzPm i_kzNa i_kzLu""".split()
# gold copies that start with a different default: the GOLD set of the user's TradingView report (ICT Intraday KZ Strategy,
# Pepperstone XAUUSD, 2026-12-17). Entries are Pine literals; variables a model does not have are ignored.
GOLD_DEFAULTS = {
    "i_piv": "1", "i_sessPiv": "1", "i_sessDays": "1", "i_macro": "false", "i_liq1h": "false",
    "i_fvgAft": "4", "i_fill5": "180", "i_bosWick": "false", "i_biasSrc": "BS_SW",
    "i_partPct": "10.0", "i_beFirst": "true", "i_dMin": "1", "i_mssPiv": "1",
    "i_mcTime": "MC_OFF", "i_kzEntry": "true", "i_kzAs": "true", "i_kzLc": "true",
    "i_be": "true", "i_beR": "0.5", "i_cost": "0.3",
}
MARKETS = (("nq", "NASDAQ"), ("au", "GOLD"))


NASDAQ_DEFAULTS = {
    "i_piv": "1", "i_sessDays": "3", "i_macro": "false", "i_fvgLiqD": "false",
    "i_ifvgLB": "12", "i_rev5": "12", "i_fvgAft": "4", "i_fill5": "180",
    "i_biasSrc": "BS_DAILY", "i_bias5": "false", "i_onePer": "false",
    "i_eod": "false", "i_partPct": "15.0", "i_dMin": "1", "i_dAtr": "1.5",
    "i_mssPiv": "1", "i_kzEntry": "false", "i_kzAs": "true", "i_kzLc": "true",
    "i_be": "false", "i_beR": "1.5", "i_cost": "1.0",
}


def split_markets(lines: list[str]) -> list[str]:
    import re
    rx = re.compile(r"^(i_\w+)(\s*)=(\s*)(input\.\w+\()(.*)\)\s*$")
    found, rest = [], []
    for ln in lines:
        m = rx.match(ln)
        if m and m.group(1) in PER_MARKET:
            found.append(m)
            rest.append(None)                      # removed here, emitted at //#MARKET
        elif m:                                    # shared display / alert inputs left in a rule group -> "Display"
            rest.append(re.sub(r"group=g(1|N|R|S|5)\b", 'group="Display"', ln))
        else:
            rest.append(ln)
    block = []
    for suf, name in MARKETS:
        for m in found:
            var, args = m.group(1), m.group(5)
            if suf == "nq" and var in NASDAQ_DEFAULTS:
                args = re.sub(r"^[^,]+", NASDAQ_DEFAULTS[var], args, count=1)
            if suf == "au" and var in GOLD_DEFAULTS:
                args = re.sub(r"^[^,]+", GOLD_DEFAULTS[var], args, count=1)
            args = re.sub(r"group=(\w+)", rf'group="{name} - " + \1', args)
            args = re.sub(r'inline="(\w+)"', rf'inline="\1_{suf}"', args)
            block.append(f"{var}_{suf} = {m.group(4)}{args})")
    block += [f"{m.group(1)} = isAu ? {m.group(1)}_au : {m.group(1)}_nq" for m in found]
    out = []
    for ln in rest:
        if ln is None:
            continue
        if ln.strip() == "//#MARKET":
            out += block
            continue
        out.append(ln)
    return out


MSS_TEXT = (                                   # MSS model: the break is the post-sweep MSS, so BOS wording becomes MSS
    ('(sw.bI == sw.origin ? "BOS" : "MSS")', '"MSS"'), ('sw.bI == sw.origin ? "BOS" : "MSS"', '"MSS"'),
    ("(leg-origin BOS or post-sweep MSS, close or wick)", "(post-sweep MSS, close or wick)"),
    ("below the leg-origin low / post-sweep MSS low", "below the post-sweep MSS low"),
    ("(leg origin or MSS low)", "(MSS low)"), ("BOS / MSS", "MSS"), ("BOS/MSS", "MSS"),
    ("breaks of structure", "MSS breaks"), ("5m break of structure", "5m MSS"), ("Break of structure", "MSS"),
    ("break of structure", "MSS"), ("BOS", "MSS"), ("a MSS", "an MSS"), ("A MSS", "An MSS"),
)


def build(kind: str, model: str) -> str:
    out, skip, depth = [], False, 0
    MODELS = set("WNEKZM")

    def at_marker(ln: str) -> bool:                # //@<models> or //@{<models> (not //@version=5)
        sel = ln[3:].lstrip("{").split(" ")[0]
        return ln.startswith("//@") and sel != "" and set(sel) <= MODELS

    for line in (HERE / "core.pine").read_text().splitlines():
        if line.startswith("//#{") or (line.startswith("//@{") and at_marker(line)):
            if depth:
                raise ValueError("nested //#{ blocks are not supported")
            depth = 1
            skip = not included(line[4], model) if line[2] == "#" else model not in line[4:].split()[0]
            continue
        if line.startswith("//#}") or line == "//@}":
            depth, skip = 0, False
            continue
        if skip:
            continue
        if at_marker(line):
            sel, _, code = line[3:].partition(" ")
            if model not in sel:
                continue
            line = code                            # may itself carry an //#I / //#S kind marker
        if line[:5] in ("//#I ", "//#S ", "//#W ", "//#N ", "//#X ", "//#E ", "//#K ", "//#Z ", "//#T "):
            if line[3] == kind or included(line[3], model):
                out.append(line[5:])
            continue
        out.append(line)
    if depth:
        raise ValueError("unclosed //#{ block")
    if model in ("N", "E", "K", "M"):
        out = split_markets(out)
    else:
        out = [ln for ln in out if ln.strip() != "//#MARKET"]
    text = "\n".join(out) + "\n"
    if model == "M":
        for a, c in MSS_TEXT:
            text = text.replace(a, c)
    title, label = TITLES[(kind, model)]
    text = text.replace(OLD_TITLE[kind], title)
    return text.replace("//  Generated from pine/core.pine by pine/build.py",
                        f"//  {label} - generated from pine/core.pine by pine/build.py")


def main() -> None:
    for name, (kind, model) in TARGETS.items():
        text = build(kind, model)
        (HERE / name).write_text(text)
        try:
            parse(text)
            status = "syntax OK"
        except Exception as e:  # pynescript raises on syntax errors
            status = f"SYNTAX ERROR: {e}"
        print(f"{name:30s} {len(text.splitlines()):4d} lines  {status}")


if __name__ == "__main__":
    main()
