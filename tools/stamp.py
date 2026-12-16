"""Turns app/index.html and the languages in app/lang into the page that one version of Tarn carries.

  python3 tools/stamp.py KIND OUT      KIND is app, web, docker or draft

The build number, version and update address come from TARN_BUILD, TARN_VERSION and TARN_HOME.
"""
import base64, json, os, re, sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


FACES = {'commissioner': 'Commissioner', 'roboto-flex': 'Roboto Flex'}


def languages():
    """Every app/lang/xx.json, with the few letters its typefaces lack from xx.commissioner.woff2 and xx.roboto-flex.woff2."""
    out = {}
    for f in sorted((ROOT / 'app/lang').glob('*.json')):
        lang = json.loads(f.read_text(encoding='utf-8'))
        letters = sorted({c for w in [*lang['words'].values(), lang['name'], lang.get('letters', '')] for c in w if 0x100 <= ord(c) < 0x2000})
        span = ','.join(f'U+{ord(c):04X}' for c in letters)
        lang['fonts'] = {name: {'range': span, 'data': base64.b64encode(p.read_bytes()).decode()} for key, name in FACES.items() if (p := f.with_suffix(f'.{key}.woff2')).exists()}
        out[f.stem] = lang
    return json.dumps(out, ensure_ascii=False, separators=(',', ':')).replace('</', '<\\/')


def stamp(kind):
    s = (ROOT / 'app/index.html').read_text(encoding='utf-8')

    def swap(pattern, new):
        nonlocal s
        s, n = re.subn(pattern, lambda m: new, s)
        assert n == 1, f'{pattern} found {n} times'

    swap(r'/\*LANGS\*/.*?/\*END\*/', languages())
    if kind == 'draft':  # the page on claude.ai: languages only
        return s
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
    out.write_bytes(stamp(sys.argv[1]).encode('utf-8'))
