"""Lists what a tour test did and when, in seconds of its recording: events.py TOUR_LOG RECORDING_START_EPOCH"""
import re
import sys
from datetime import datetime

started = float(sys.argv[2]); offset = 0.0; action = ""
for line in open(sys.argv[1], errors="replace"):
    if m := re.search(r"Test Suite 'ScreenTourUITests' started at ([\d-]+ [\d:.]+?)\.?$", line.strip()):
        offset = datetime.fromisoformat(m[1]).timestamp() - started
    elif m := re.search(r"Test Case .*?(test\w+)\]' passed \(([\d.]+)", line):
        offset += float(m[2])
    elif m := re.search(r"t = +([\d.]+)s (Tap|Swipe|Press|Drag|Long)(.*)", line):
        action = (m[2] + m[3]).strip()
    elif action and (m := re.search(r"t = +([\d.]+)s +Synthesize event", line)):
        print(f"{offset + float(m[1]):8.2f}  {action}"); action = ""
