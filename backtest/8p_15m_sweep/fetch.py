"""Download Dukascopy XAUUSD 1m BID candles (UTC) into data/YYYY-MM-DD.bi5 with retries."""
import datetime as dt, os, sys, time, urllib.request, lzma

SYM = "XAUUSD"
start = dt.date.fromisoformat(sys.argv[1])
end = dt.date.fromisoformat(sys.argv[2])
os.makedirs("data", exist_ok=True)

d = start
while d <= end:
    path = f"data/{d.isoformat()}.bi5"
    if d.weekday() != 5 and not (os.path.exists(path) and os.path.getsize(path) > 0):  # skip Saturdays
        url = f"https://datafeed.dukascopy.com/datafeed/{SYM}/{d.year}/{d.month - 1:02d}/{d.day:02d}/BID_candles_min_1.bi5"
        for attempt in range(12):
            try:
                req = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0"})
                data = urllib.request.urlopen(req, timeout=60).read()
                if data:
                    lzma.decompress(data)  # validate
                open(path, "wb").write(data)
                print(d, "ok", len(data), flush=True)
                break
            except Exception as e:
                print(d, "retry", attempt, type(e).__name__, str(e)[:60], flush=True)
                time.sleep(5 + attempt * 5)
        time.sleep(1.5)
    d += dt.timedelta(days=1)
print("done", flush=True)
