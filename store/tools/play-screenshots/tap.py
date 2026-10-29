# tap.py <text> [--scroll]: taps the centre of the first on-screen element whose text or description contains <text>, scrolling down to find it.
import os, re, subprocess, sys
ADB = os.environ["ADB"]
want, scroll = sys.argv[1], "--scroll" in sys.argv
for attempt in range(8):
    subprocess.run([ADB, "shell", "uiautomator", "dump", "/sdcard/ui.xml"], capture_output=True)
    xml = subprocess.run([ADB, "exec-out", "cat", "/sdcard/ui.xml"], capture_output=True, text=True).stdout
    for m in re.finditer(r'<node [^>]*?(?:text|content-desc)="([^"]*)"[^>]*?bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"', xml):
        if want in m[1]:
            x, y = (int(m[2]) + int(m[4])) // 2, (int(m[3]) + int(m[5])) // 2
            subprocess.run([ADB, "shell", "input", "tap", str(x), str(y)])
            print("tapped", repr(m[1]), x, y); sys.exit(0)
    if not scroll: break
    subprocess.run([ADB, "shell", "input", "swipe", "540", "1400", "540", "600", "400"])
sys.exit(f"not found: {want}")
