"""Walks the shrunk release build through its screens on an emulator, by what is written on them."""
import os, re, subprocess, sys, time
import xml.etree.ElementTree as ET
os.makedirs('walk', exist_ok=True); APP = 'fun.kkpcenluv.cidian'
def adb(*a, binary=False): r = subprocess.run(['adb', *a], capture_output=True, timeout=90); return r.stdout if binary else r.stdout.decode(errors='replace')
def nodes():
    for _ in range(5):
        adb('shell', 'uiautomator', 'dump', '/sdcard/w.xml'); text = adb('exec-out', 'cat', '/sdcard/w.xml')
        try: return [(n.get('text') or '', n.get('content-desc') or '', [int(x) for x in re.findall(r'\d+', n.get('bounds'))], n.get('class')) for n in ET.fromstring(text).iter('node')]
        except ET.ParseError: time.sleep(1)
    return []
def find(what, seconds=20, end=False):
    until = time.time() + seconds
    while time.time() < until:
        seen = nodes()
        for t, d, b, c in seen: # the emulator's own launcher sometimes stalls and puts up a window
            if t == 'Wait': adb('shell', 'input', 'tap', str((b[0] + b[2]) // 2), str((b[1] + b[3]) // 2)); time.sleep(2)
        for t, d, b, c in seen:
            if what in (t, d) or (end and (t.endswith(what) or d.endswith(what))): return b
        time.sleep(0.7)
    shot('99-missing'); print([(t, d) for t, d, _, _ in nodes() if t or d][:60]); log(); sys.exit(f'not on screen: {what}')
def tap(what, **k): x0, y0, x1, y1 = find(what, **k); adb('shell', 'input', 'tap', str((x0 + x1) // 2), str((y0 + y1) // 2)); time.sleep(1.2)
def shot(name): open(f'walk/{name}.png', 'wb').write(adb('exec-out', 'screencap', '-p', binary=True))
def log(): open('walk/log.txt', 'w').write(adb('logcat', '-d')[-400000:])
print(adb('install', '-r', 'android/app/build/outputs/apk/trial/app-trial.apk'))
def start(): adb('shell', 'am', 'start', '-n', f'{APP}/cidian.ui.MainActivity')
start(); find('背单词', 90); shot('01-home'); tap('背单词'); find('盖住意思'); shot('02-sheet')
mark = [d for _, d, _, _ in nodes() if d.startswith('标记忘了 ')][0]; tap(mark); find('忘了的词，1 个'); shot('03-marked')
def here(what): return [d for _, d, _, _ in nodes() if what in d]
# What was uncovered, the place on the sheet and a run of cards all outlive the app; it opens on the sheet again.
tap('盖住意思'); shut = here('，意思盖住了')[2]; word = shut.removesuffix('，意思盖住了'); tap(shut); assert not here(shut); adb('shell', 'input', 'swipe', '500', '1300', '500', '700', '300'); time.sleep(1.5); place = here('位置 ')[0]; print(place); shot('03-uncovered')
tap('卡片'); find('撤回'); x, y = [int(n) // 2 for n in re.findall(r'(\d+)x(\d+)', adb('shell', 'wm', 'size'))[-1]]
if nodes()[0][2][2] > nodes()[0][2][3] and x < y: x, y = y, x
def touch(): adb('shell', 'input', 'tap', str(x), str(y)); time.sleep(1)
touch(); shot('03-card'); touch(); touch(); find('1 / 100'); adb('shell', 'input', 'swipe', str(x), str(y), str(x + 400), str(y), '200'); time.sleep(1); find('1 / 100'); touch(); shot('03-card-kept')
adb('shell', 'am', 'force-stop', APP); start(); find('忘了的词，1 个', 60); print('kept after a restart, on the sheet at once'); shot('03-reopened'); assert here(place), here('位置 '); b = [b for _, d, b, _ in nodes() if d == '第一批'][0]; adb('shell', 'input', 'tap', str((b[0] + b[2]) // 2), str((b[1] + b[3]) // 2)); time.sleep(1.5); assert not here(shut) and here(word + '，'), 'covered again'
tap('卡片'); find('1 / 100'); shot('03-card-again'); adb('shell', 'input', 'keyevent', 'BACK'); time.sleep(1); tap('盖住意思')
tap('选意思'); word = [d for _, d, _, _ in nodes() if d.endswith('，打开词条')][0]; tap(word); find('核心义'); shot('04-word'); adb('shell', 'input', 'keyevent', 'BACK'); time.sleep(1); find('选好了'); tap('选好了')
adb('shell', 'input', 'keyevent', 'BACK'); time.sleep(1); tap('登录同步'); shot('05-account')
tap('手迹账号'); adb('shell', 'input', 'text', 'nobody'); tap('密码'); adb('shell', 'input', 'text', 'wrong-one'); time.sleep(1); shot('06-typed')
if [1 for t, d, b, c in nodes() if d == '登录']: tap('登录')
else: adb('shell', 'input', 'keyevent', 'ENTER')
until = time.time() + 40; said = ''
while time.time() < until and not said: said = next((t for t, d, _, _ in nodes() if t.endswith('。')), ''); time.sleep(0.5)
shot('07-answer'); log(); print('the live site said:', said)
if '不对' not in said: sys.exit('sign-in did not reach the site')
crash = [l for l in adb('logcat', '-d').split('\n') if 'FATAL EXCEPTION' in l or 'no examples' in l or 'no cores' in l or 'token not kept' in l]
print(crash); sys.exit(1 if crash else 0)
