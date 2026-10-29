# scroll_to.py <text> <y>: scrolls slowly until the element containing <text> has its top at about <y> px.
import os, re, subprocess, sys
ADB = os.environ["ADB"]
want, target = sys.argv[1], int(sys.argv[2])
for attempt in range(12):
    subprocess.run([ADB, "shell", "uiautomator", "dump", "/sdcard/ui.xml"], capture_output=True)
    xml = subprocess.run([ADB, "exec-out", "cat", "/sdcard/ui.xml"], capture_output=True, text=True).stdout
    m = next((m for m in re.finditer(r'<node [^>]*?text="([^"]*)"[^>]*?bounds="\[\d+,(\d+)\]', xml) if want in m[1]), None)
    if m is None:   # not on screen yet: move one page down
        subprocess.run([ADB, "shell", "input", "swipe", "540", "1400", "540", "700", "1500"]); continue
    delta = int(m[2]) - target
    if abs(delta) < 25: print("at", m[2]); sys.exit(0)
    step = max(-700, min(700, delta))
    subprocess.run([ADB, "shell", "input", "swipe", "540", str(1000 + step // 2), "540", str(1000 - step // 2), "1500"])
sys.exit(f"could not place {want}")
