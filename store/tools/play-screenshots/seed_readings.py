# Writes readings.xml: 24 h of demo glucose every 5 min, the last one a minute ago.
# The curve is glucose_at() of make-demo-export.py; keep them the same.
import json, math, sys, time
from xml.sax.saxutils import escape
now = int(time.time()) - 60
def g(t):
    h = (t - now) / 3600
    return round(128 + 18 * math.sin(h / 2.3) + 32 * math.exp(-((h + 12.5) / 1.2) ** 2) - 34 * math.exp(-((h + 3.6) / 1.1) ** 2) - 16 * math.exp(-(h / 1.5) ** 2))
def trend(t):
    d = g(t) - g(t - 900)
    return "UP" if d > 30 else "UP_RIGHT" if d > 15 else "DOWN" if d < -30 else "DOWN_RIGHT" if d < -15 else "FLAT"
hist = [{"sg": g(t), "unit": "MGDL", "trend": trend(t), "ts": t, "received": t + 20} for t in range(now - 24 * 3600 + 300, now + 1, 300)]
open(sys.argv[1], "w").write("<?xml version='1.0' encoding='utf-8' standalone='yes' ?>\n<map>\n"
    f'    <string name="latest">{escape(json.dumps(hist[-1]))}</string>\n'
    f'    <string name="history">{escape(json.dumps(hist))}</string>\n</map>\n')

