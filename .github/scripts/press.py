#!/usr/bin/env python3
"""Presses what says this on the emulator's screen, alone or before a comma ("shop, Empty").
--see only waits for it. --starts and --ends: what starts or ends with it is enough."""
import re, subprocess, sys, time
import xml.etree.ElementTree as ET

see = "--see" in sys.argv
words = sys.argv[-1]


def fits(text):
    if "--starts" in sys.argv:
        return text.startswith(words)
    if "--ends" in sys.argv:
        return text.endswith(words)
    return text.lower() == words.lower()


def adb(*args):
    return subprocess.run(["adb", *args], capture_output=True, text=True).stdout


said = []
for _ in range(20):
    adb("shell", "uiautomator dump /sdcard/screen.xml")
    try:
        nodes = list(ET.fromstring(adb("exec-out", "cat", "/sdcard/screen.xml")).iter("node"))
    except ET.ParseError:
        nodes = []
    said = [text for n in nodes for text in (n.get("text"), n.get("content-desc")) if text]
    says = lambda n, so: any(so(n.get(it) or "") for it in ("text", "content-desc"))
    found = [n for n in nodes if says(n, fits)] or [n for n in nodes if says(n, lambda text: text.startswith(words + ", "))]
    if found:
        # A switch has the name of the line it stands in: as a description, where the line has it as text.
        one = max(found, key=lambda n: (n.get("checkable") == "true", n.get("clickable") == "true", not n.get("text")))
        left, top, right, bottom = map(int, re.findall(r"\d+", one.get("bounds")))
        if not see:
            adb("shell", "input", "tap", str((left + right) // 2), str((top + bottom) // 2))
        sys.exit()
    time.sleep(1)
sys.exit(f"nothing says {words!r}; the screen says: {said}")
