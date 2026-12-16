"""Turns app/index.html into the page that one version of Tarn carries.

  python3 tools/stamp.py KIND OUT      KIND is app, web or docker

The build number, version and update address come from TARN_BUILD, TARN_VERSION and TARN_HOME.
"""
import json, os, re, sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def stamp(kind):
    s = (ROOT / 'app/index.html').read_text(encoding='utf-8')

    def swap(pattern, new):
        nonlocal s
        s, n = re.subn(pattern, lambda m: new, s)
        assert n == 1, f'{pattern} found {n} times'

    swap(r'<link rel="stylesheet" href="https://fonts\.googleapis[^>]*>', '<link rel="stylesheet" href="fonts.css">')
    swap(r"https://fonts\.googleapis\.com/css2\?family=Roboto[^']*", 'fonts.css')
    head = '<title>Tarn</title>'
    if kind != 'app':
        head += ('<link rel="manifest" href="manifest.webmanifest"><link rel="icon" href="icon-192.png"><meta name="theme-color" content="#07353e">'
                 '<script>if("serviceWorker" in navigator)navigator.serviceWorker.register("sw.js").catch(()=>{})</script>')
    swap(r'<title>[^<]*</title>', head)
    rel = {'build': int(os.environ.get('TARN_BUILD') or 0), 'version': os.environ.get('TARN_VERSION') or 'test', 'home': os.environ.get('TARN_HOME') or '', 'kind': kind}
    swap(r'/\*REL\*/.*?/\*END\*/', json.dumps(rel))
    return s


if __name__ == '__main__':
    out = Path(sys.argv[2])
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(stamp(sys.argv[1]), encoding='utf-8', newline='\n')
