"""Writes the web version and the files the Update button reads.  python3 tools/site.py OUT"""
import hashlib, json, os, shutil, sys
from pathlib import Path
from stamp import ROOT, stamp

out = Path(sys.argv[1])
shutil.copytree(ROOT / 'app', out, dirs_exist_ok=True, ignore=shutil.ignore_patterns('lang'))
(out / 'index.html').write_bytes(stamp('web').encode('utf-8'))
(out / 'docker.html').write_bytes(stamp('docker').encode('utf-8'))
build, repo = int(os.environ['TARN_BUILD']), os.environ['GITHUB_REPOSITORY']
page = stamp('app').encode('utf-8')
(out / f'page-{build}.html').write_bytes(page)
files = f'https://github.com/{repo}/releases/latest/download/'
(out / 'version.json').write_text(json.dumps({
    'build': build, 'version': os.environ['TARN_VERSION'], 'shell': int((ROOT / 'SHELL_VERSION').read_text()),
    'notes': (ROOT / 'NOTES.txt').read_text(encoding='utf-8').strip(),
    'page': f'page-{build}.html', 'size': len(page), 'sha256': hashlib.sha256(page).hexdigest(),
    'downloads': {'android': files + 'Tarn.apk', 'mac': files + 'Tarn-Mac.zip', 'windows': files + 'Tarn.exe'},
}, indent=1), encoding='utf-8')
