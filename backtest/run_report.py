"""Backtest of the intraday KZ model with the exact NASDAQ / GOLD defaults of the TradingView report (Pine defaults, KZ scripts).
Usage: python run_report.py            (all sources, both markets, in parallel)  |  python run_report.py <source> <NQ|AU>"""
import os, subprocess, sys

COMMON = {"KZ": "1", "KZ_SWEEP": "1", "KZ_SET": "AS,LO,NY,LC,PM", "IFVG_15M": "1", "MSS_BOS": "1", "TARGET_5M": "partial",
          "TARGET_R_5M": "3", "EOD_CLOSE_NY": "17:00", "EOD_MIN": "15", "FVG_LIQ": "1", "SESSION_VALID_D": "7"}
NQ = {**COMMON, "TRADE_SYMBOLS": "US100", "PIVOT_DWM": "1", "RULE1_4H_PIVOT": "10", "INTRADAY_LIQ_TFS": "M,W,D,4H,1H",
      "FVG_LIQ_1H": "1", "FVG_LIQ_D": "0", "MACRO_LIQ": "0", "SESSION_PIV": "2", "SESSION_VALID_D": "3",
      "IFVG_LOOKBACK_5M": "12", "REVERSAL_5M": "12", "FVG_AFTER": "4", "ENTRY_VALID_MIN": "180", "BOS_WICK": "1",
      "BIAS_MODE": "daily", "BIAS_5M": "0", "ONE_PER_ENTRY": "0", "EOD_EXIT": "0", "PARTIAL_PCT": "15", "BE_BEFORE_TP1": "0",
      "BE_AT_R": "none", "DISP_5M": "1", "DISP_ATR": "1.5", "SWEEP5M_DISP_ATR": "1.5", "MSS_PIVOT": "1",
      "KZ_ENTRY": "0", "MACRO_TIME": "sweep", "COST": "1.0"}
AU = {**COMMON, "TRADE_SYMBOLS": "XAUUSD", "PIVOT_DWM": "1", "RULE1_4H_PIVOT": "10", "INTRADAY_LIQ_TFS": "M,W,D,4H",
      "FVG_LIQ_1H": "1", "FVG_LIQ_D": "1", "MACRO_LIQ": "0", "SESSION_PIV": "1", "SESSION_VALID_D": "1",
      "IFVG_LOOKBACK_5M": "48", "REVERSAL_5M": "48", "FVG_AFTER": "4", "ENTRY_VALID_MIN": "180", "BOS_WICK": "0",
      "BIAS_MODE": "swing", "BIAS_5M": "1", "ONE_PER_ENTRY": "1", "EOD_EXIT": "1", "PARTIAL_PCT": "10", "BE_BEFORE_TP1": "1",
      "BE_AT_R": "0.5", "DISP_5M": "1", "DISP_ATR": "1.0", "SWEEP5M_DISP_ATR": "1.0", "MSS_PIVOT": "1",
      "KZ_ENTRY": "1", "MACRO_TIME": "off", "COST": "0.3"}
VARIANTS = {"bos2": {"MSS_PIVOT": "2"},                                  # the current scripts: break = leg-origin low OR MSS low (the scripts use MSS size 2)
            "mss1": {"BREAK_MODE": "mss", "MSS_PIVOT": "1"},             # MSS script, MSS swing size 1 (the report default)
            "mss2": {"BREAK_MODE": "mss", "MSS_PIVOT": "2"}}
START = {"goat": "2024-01-01", "pepperstone": "2024-01-01", "goat_oos": "2021-04-01", "pepperstone_oos": "2021-04-01"}

if len(sys.argv) in (3, 4):
    src, mk = sys.argv[1], sys.argv[2]
    var = sys.argv[3] if len(sys.argv) == 4 else ""
    import backtest as B, swings as S
    B.plot_trade = lambda *a, **k: None
    B.BE_AT_R = None if os.environ["BE_AT_R"] == "none" else float(os.environ["BE_AT_R"])
    t = B.run()
    if len(t):
        cost = float(os.environ["COST"])
        t["r_net_report"] = (t["pnl_pts"] - cost) / t["risk_pts"]
        t["r_net_measured"] = t["r_net"]
    t.assign(source=src, market=mk).to_csv(f"output/report_{var + '_' if var else ''}{src}_{mk}.csv", index=False)
    print("done", src, mk, len(t))
else:
    bad = False
    for var in (VARIANTS if os.environ.get("VARIANTS") else [""]):
        ps = []
        for src, ts in START.items():
            for mk, cfg in (("NQ", NQ), ("AU", AU)):
                ps.append(subprocess.Popen([sys.executable, __file__, src, mk] + ([var] if var else []),
                                           env={**os.environ, **cfg, **VARIANTS.get(var, {}), "DATA_SOURCE": src, "TEST_START": ts, "MPLCONFIGDIR": "/tmp/mpl"}))
        bad = any([p.wait() for p in ps]) or bad
    sys.exit(bad)
