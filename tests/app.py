"""Opens a real app and checks that it starts, takes an update, and undoes a broken one.
  python3 tests/app.py DATA_FOLDER PROGRAM [ARGUMENTS]"""
import os, re, shutil, subprocess, sys, time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / 'tools'))
from stamp import stamp

data, cmd = Path(os.path.expandvars(os.path.expanduser(sys.argv[1]))) / 'update', sys.argv[2:]
cmd[0] = str(Path(cmd[0]).resolve())
BUILD = int(os.environ['TARN_BUILD'])
page = stamp('app')


def run(want, limit=90):
    (data / 'alive').unlink(missing_ok=True)
    p = subprocess.Popen(cmd)
    end, got = time.time() + limit, ''
    while time.time() < end and got != str(want):
        time.sleep(1)
        try: got = (data / 'alive').read_text().strip()
        except OSError: pass
    time.sleep(2)
    shot = os.environ.get('TARN_SHOT')
    if shot and want == BUILD and not Path(shot).exists(): subprocess.run(shot_cmd(shot), shell=True)
    p.terminate()
    try: p.wait(15)
    except subprocess.TimeoutExpired: p.kill()
    time.sleep(2)
    return got


def shot_cmd(to):
    if sys.platform == 'darwin': return f'screencapture -x "{to}"'
    return ('powershell -command "Add-Type -AssemblyName System.Windows.Forms,System.Drawing;$b=[Windows.Forms.Screen]::PrimaryScreen.Bounds;'
            f'$i=New-Object Drawing.Bitmap $b.Width,$b.Height;[Drawing.Graphics]::FromImage($i).CopyFromScreen(0,0,0,0,$i.Size);$i.Save(\'{to}\')"')


def offer(html, build):
    data.mkdir(parents=True, exist_ok=True)
    for n, t in [('page.html', html), ('build', str(build)), ('state', 'new')]: (data / n).write_text(t, encoding='utf-8', newline='\n')


def check(name, ok, more):
    print('ok  ' if ok else 'BAD ', name, more, flush=True)
    if not ok: sys.exit(1)


shutil.rmtree(data, ignore_errors=True)
check('the app starts its own page', (g := run(BUILD)) == str(BUILD), g)
offer(page.replace(f'"build": {BUILD}', f'"build": {BUILD + 1}'), BUILD + 1)
check('an update starts', (g := run(BUILD + 1)) == str(BUILD + 1), g)
check('and is kept', (data / 'state').read_text().strip() == 'good', (data / 'state').read_text())
offer('<!DOCTYPE html><title>Broken</title>' + ' ' * 2000, BUILD + 2)
check('a broken update is undone', (g := run(BUILD)) == str(BUILD), g)
