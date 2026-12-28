#!/usr/bin/env python3
"""Presses what says exactly this on the emulator's screen, or with --see only waits for it. Tries for half a minute."""
import re, subprocess, sys, time
import xml.etree.ElementTree as ET

see = sys.argv[1] == "--see"
words = sys.argv[-1]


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
    found = [n for n in nodes if words in (n.get("text"), n.get("content-desc"))]
    if found:
        # A switch has the name of the line it stands in.
        one = max(found, key=lambda n: (n.get("checkable") == "true", n.get("clickable") == "true"))
        left, top, right, bottom = map(int, re.findall(r"\d+", one.get("bounds")))
        if not see:
            adb("shell", "input", "tap", str((left + right) // 2), str((top + bottom) // 2))
        sys.exit()
    time.sleep(1)
sys.exit(f"nothing says {words!r}; the screen says: {said}")
