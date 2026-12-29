#!/usr/bin/env python3
"""Walks the release APK on the emulator the way a new user does.

Fails unless the 3D tour, guest sign-in, plan setup and home screen work and
Android really holds the scheduled study reminders afterwards.
"""
import re, subprocess, sys, time
import xml.etree.ElementTree as ET

PKG = 'com.senshilabs.teorix'

def sh(*a, timeout=60):
    return subprocess.run(['adb', 'shell', *a], capture_output=True, text=True, timeout=timeout).stdout

def nodes():
    for _ in range(4):
        sh('uiautomator', 'dump', '/sdcard/u.xml')
        raw = sh('cat', '/sdcard/u.xml')
        try:
            root = ET.fromstring(raw[raw.index('<?xml'):])
        except (ValueError, ET.ParseError):
            time.sleep(1.5); continue
        out = []
        for n in root.iter('node'):
            t = ' '.join(filter(None, [n.get('text'), n.get('content-desc'), n.get('hint')]))
            b = list(map(int, re.findall(r'\d+', n.get('bounds', ''))))
            if len(b) == 4: out.append((t, b, n.get('class', '')))
        return out
    return []

def shot(name):
    with open(f'smoke_{name}.png', 'wb') as f:
        f.write(subprocess.run(['adb', 'exec-out', 'screencap', '-p'], capture_output=True).stdout)

def find(text, tries=12, scroll=False):
    for i in range(tries):
        seen = nodes()
        hit = [b for t, b, _ in seen if text.lower() == t.strip().lower() and b[3] - b[1] > 4] or [b for t, b, _ in seen if text.lower() in t.lower() and b[3] - b[1] > 4 and b[2] - b[0] > 4]
        if hit: return min(hit, key=lambda b: (b[2] - b[0]) * (b[3] - b[1]))
        if scroll and i % 2: sh('input', 'swipe', str(W // 2), str(H * 7 // 10), str(W // 2), str(H * 3 // 10), '300')
        time.sleep(1)
    shot('kayip')
    print('ON SCREEN:', [t for t, _, _ in seen if t][:40])
    sys.exit(f'WALK FAILED: "{text}" not found')

def tap(text, **k):
    b = find(text, **k); print('tap', text, b)
    sh('input', 'tap', str((b[0] + b[2]) // 2), str((b[1] + b[3]) // 2)); time.sleep(1.2)

W, H = map(int, re.findall(r'(\d+)x(\d+)', sh('wm', 'size'))[-1])
sh('pm', 'clear', PKG); sh('pm', 'grant', PKG, 'android.permission.POST_NOTIFICATIONS')
sh('monkey', '-p', PKG, '-c', 'android.intent.category.LAUNCHER', '1')
time.sleep(2.2); shot('1acilis')
find('Skip tour', tries=30); shot('2tur')
tap('Set off'); time.sleep(3); shot('3tur')
tap('Skip tour')
tap('Continue as Guest', scroll=True); time.sleep(1); shot('4isim')
field = [b for t, b, c in nodes() if 'EditText' in c]
if not field: sys.exit('WALK FAILED: name field not found')
b = field[0]; sh('input', 'tap', str((b[0] + b[2]) // 2), str((b[1] + b[3]) // 2)); time.sleep(1)
sh('input', 'text', 'Deniz'); time.sleep(.5); sh('input', 'keyevent', '66'); time.sleep(2)
shot('5ulke')
tap('Continue', scroll=True); time.sleep(1.5)
tap('Within 2 weeks'); tap('Continue'); tap('Continue'); shot('6hatirlatma'); tap('Continue')
tap('Skip the check', tries=20); find('Your plan is ready', tries=20); shot('7plan')
tap('Start my plan'); find('Today: 5 minutes', tries=20); time.sleep(4); shot('8ana')

alarms = sh('dumpsys', 'alarm')
mine = len(set(re.findall(r'(PendingIntent\{[0-9a-f]+)[^\n]*' + re.escape(PKG), alarms)))
pending = alarms.count('com.dexterous.flutterlocalnotifications.ScheduledNotificationReceiver')
print(f'reminder alarms: {pending} mentions, {mine} intents')
if pending == 0: sys.exit('WALK FAILED: no reminder is scheduled in Android')

tap('Today: 5 minutes'); time.sleep(3); shot('9soru')
def option():
    # The first answer is labelled "A ..." or "A".
    for t, b, _ in nodes():
        if re.match(r'A(\s|$)', t.strip()) and b[3] - b[1] > 20: return b
    return None

b = option()
if b:
    sh('input', 'tap', str((b[0] + b[2]) // 2), str((b[1] + b[3]) // 2)); time.sleep(.5); shot('10cevap'); time.sleep(1.5); shot('11aciklama')
else: print('no answer option found')
pid = sh('pidof', PKG).strip()
if not pid: sys.exit('WALK FAILED: app died')
print('WALK OK')
