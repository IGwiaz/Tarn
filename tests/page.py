"""Checks the page in a browser: it opens, plays, updates itself, and no label overlaps another.  python3 tests/page.py"""
import asyncio, functools, hashlib, http.server, json, os, re, sys, threading
from pathlib import Path
from playwright.async_api import async_playwright

sys.path.insert(0, str(Path(__file__).resolve().parent.parent / 'tools'))
PORT = 8731
HOME = f'http://127.0.0.1:{PORT}/'
os.environ.update(TARN_BUILD='5', TARN_VERSION='0.0.5', TARN_HOME=HOME)
from stamp import ROOT, stamp

files = {'': ('text/html', stamp('app').encode())}
newer = stamp('app').replace('"build": 5', '"build": 6').encode()
files['page-6.html'] = ('text/html', newer)


def offer(**change):
    files['version.json'] = ('application/json', json.dumps({'build': 6, 'version': '0.0.6', 'shell': 1, 'notes': 'Test', 'page': 'page-6.html', 'size': len(newer), 'sha256': hashlib.sha256(newer).hexdigest(), 'downloads': {'windows': 'https://github.com/x', 'mac': 'https://github.com/x', 'android': 'https://github.com/x'}, **change}).encode())


class Web(http.server.BaseHTTPRequestHandler):
    def do_GET(self):
        p = self.path.split('?')[0].lstrip('/')
        kind, body = files.get(p) or (None, None)
        if body is None and (ROOT / 'app' / p).is_file():
            kind, body = {'css': 'text/css', 'woff2': 'font/woff2'}.get(p.split('.')[-1], 'application/octet-stream'), (ROOT / 'app' / p).read_bytes()
        self.send_response(200 if body is not None else 404)
        self.send_header('Content-Type', kind or 'text/plain')
        self.end_headers()
        self.wfile.write(body or b'')

    def log_message(self, *a): pass


SHELL = "window.GOT=[];window.TarnShell={shell:()=>1,ready:b=>GOT.push(['ready',b]),install:(b,p)=>GOT.push(['install',b,p.length]),open:u=>GOT.push(['open',u])}"
PITCH = '''(()=>{const C=window.AudioContext;window.AudioContext=class extends C{constructor(...a){super(...a);window.AC=this}};const c=AudioNode.prototype.connect;
AudioNode.prototype.connect=function(d,...r){if(d===window.AC?.destination){window.AN=AC.createAnalyser();AN.fftSize=32768;AN.smoothingTimeConstant=0;c.call(this,AN)}return c.call(this,d,...r)};
window.PEAK=()=>{const d=new Float32Array(16384);AN.getFloatFrequencyData(d);let i=2;for(let k=2;k<16382;k++)if(d[k]>d[i])i=k;return (i+.5*(d[i-1]-d[i+1])/(d[i-1]-2*d[i]+d[i+1]))*AC.sampleRate/32768}})()'''
LOOK = (Path(__file__).parent / 'overlap.js').read_text()
bad = []


def check(name, ok, more=''):
    print('ok  ' if ok else 'BAD ', name, more)
    if not ok: bad.append(name)


async def main():
    threading.Thread(target=http.server.ThreadingHTTPServer(('127.0.0.1', PORT), Web).serve_forever, daemon=True).start()
    async with async_playwright() as p:
        b = await p.chromium.launch(args=['--use-gl=swiftshader', '--enable-unsafe-swiftshader', '--autoplay-policy=no-user-gesture-required'])
        errors = []
        q = await b.new_page(viewport={'width': 1440, 'height': 900})
        q.on('pageerror', lambda e: errors.append(str(e)))
        await q.add_init_script(SHELL)
        await q.goto(HOME)
        await q.wait_for_timeout(1200)
        check('reports that it started', ['ready', 5] in await q.evaluate('GOT'))
        await q.click('#play'); await q.wait_for_timeout(1500)
        check('plays', (await q.inner_text('#play')).strip() == 'Pause')

        pressed = "[...document.querySelectorAll('#chips .sg')].map(b=>+(b.getAttribute('aria-pressed')==='true')).join('')+' '+document.querySelector('#play').innerText.trim()"
        await q.click('#chips .sg >> nth=1'); one = await q.evaluate(pressed)
        await q.click('#sing'); every = await q.evaluate(pressed)
        await q.keyboard.press('Space'); none = await q.evaluate(pressed)
        await q.keyboard.press('Space'); back = await q.evaluate(pressed)
        check('tones sing alone, together, stop and come back', [one, every, none, back] == ['010 Pause', '111 Play', '000 Play', '111 Play'], str([one, every, none, back]))
        await q.click('#sing')

        # one tone gets a room and a beat of its own, then all tones share again
        rooms = "JSON.parse(localStorage.tarn1).layers.map(l=>(l.room||'-')+(l.mode||'-')).join(' ')"
        await q.click('.who [data-v="1"]'); await q.click('[data-act=space][data-v=cave]'); await q.click('[data-act=beat][data-v=pulse]'); await q.wait_for_timeout(500); own = await q.evaluate(rooms)
        await q.click('.who [data-v=all]'); await q.click('[data-act=space][data-v=room]'); await q.click('[data-act=beat][data-v=off]'); await q.wait_for_timeout(500); shared = await q.evaluate(rooms)
        check('a tone has its own room and beat', [own, shared] == ['-- cavepulse --', '-- -- --'], str([own, shared]))

        # the pitch that leaves Tarn is the pitch on the screen, steady and sung
        c = await b.new_context(viewport={'width': 1440, 'height': 900}); t = await c.new_page()
        await t.add_init_script(PITCH); await t.goto(HOME); await t.wait_for_timeout(500)
        for i in (2, 1): await t.evaluate('i=>document.querySelector(`[data-act=rm][data-v="${i}"]`).click()', i)
        for way in ('#play', '#chips .sg'):
            await t.click(way); await t.wait_for_timeout(5000); off = {}
            for f in (40, 432, 1000, 2304, 7776, 11000):
                await t.fill('#hz', str(f)); await t.press('#hz', 'Enter'); await t.wait_for_timeout(2500)
                got = await t.evaluate('PEAK()')
                if abs(got - f) > 2: off[f] = round(got, 2)
            check('true pitch, ' + ('steady' if way == '#play' else 'sung'), not off, str(off or ''))
            if way == '#play': await t.click(way); await t.wait_for_timeout(1500)
        await c.close()

        async def update(want):
            await q.reload(); await q.wait_for_timeout(600)
            await q.click('[data-act=dlg][data-v=set]')
            await q.click('[data-act=upcheck]'); await q.wait_for_timeout(500)
            t = await q.inner_text('#upd')
            check(f'update: {want}', want in t, '' if want in t else t)
        files.pop('version.json', None); await update('Could not reach GitHub')
        offer(build=5); await update('You have the latest version')
        offer(sha256='0' * 64); await update('Version 0.0.6 is ready')
        await q.click('[data-act=upget]'); await q.wait_for_timeout(700)
        check('refuses a damaged download', 'nothing was changed' in await q.inner_text('#upd') and not any(g[0] == 'install' for g in await q.evaluate('GOT')))
        offer(shell=2); await update('Download the new app')
        await q.click('[data-act=upopen]')
        check('opens the download', ['open', 'https://github.com/x'] in await q.evaluate('GOT'))
        offer(); await update('Version 0.0.6 is ready')
        await q.click('[data-act=upget]'); await q.wait_for_timeout(1200)
        check('hands over the new page', ['install', 6, len(newer.decode())] in await q.evaluate('GOT'))

        # every language: the plain words arrive, the numbers inside them agree, and nothing is cut or overlapping
        for f in sorted((ROOT / 'app/lang').glob('*.json')):
            lang = json.loads(f.read_text(encoding='utf-8'))
            html = (ROOT / 'app/index.html').read_text(encoding='utf-8')
            gaps = [k for k, v in lang['words'].items() if not v.strip() or len(re.findall(r'\{n?\}', k)) < len({x[1] for x in re.findall(r'\{\d', v)})]
            check(f'{f.stem}: the file is complete', not gaps, str(gaps[:5]) if gaps else f"{len(lang['words'])} texts")
            c = await b.new_context(viewport={'width': 1440, 'height': 900}); q = await c.new_page(); q.on('pageerror', lambda e: errors.append(str(e)))
            await q.goto(HOME); await q.click('[data-act=dlg][data-v=set]'); await q.click(f'#set [data-act=lang][data-v={f.stem}]')
            check(f'{f.stem}: can be chosen', lang['words']['Settings'] == await q.inner_text('#set h2') and lang['words']['Tones'] in await q.inner_text('#p-tones'))
            await q.click('#set [data-act=lang][data-v=en]')
            check(f'{f.stem}: and English comes back whole', await q.inner_text('#set h2') == 'Settings' and not await q.evaluate("L=>[...document.querySelectorAll('button,h3,.soft,label span')].map(e=>e.textContent).filter(t=>L.includes(t))", [v for k, v in lang['words'].items() if v != k and v not in lang['words']]))
            await c.close()

        seen = {}
        langs = ['en'] + [f.stem for f in sorted((ROOT / 'app/lang').glob('*.json'))]
        for code in langs:
          for w, h in [(360, 740), (412, 915), (1000, 720), (1440, 900)]:
              for layout in ['clean', 'adv'] if w >= 900 else ['clean']:
                  for skin in ['lake', 'glass', 'material', 'retro']:
                      c = await b.new_context(viewport={'width': w, 'height': h}, reduced_motion='reduce')
                      q = await c.new_page(); q.on('pageerror', lambda e: errors.append(str(e)))
                      await q.goto(HOME); await q.evaluate('document.fonts.ready.then(()=>1)')
                      tap = lambda s: q.evaluate('s=>document.querySelector(s)?.click()', s)

                      async def look(where):
                          await q.wait_for_timeout(40)
                          for o in await q.evaluate(LOOK): seen.setdefault(o, f'{code} {w} {layout} {skin} {where}')
                      await tap('[data-act=dlg][data-v=set]'); await tap(f'#set [data-act=lang][data-v={code}]'); await tap(f'#set [data-act=skin][data-v={skin}]'); await tap(f'#set [data-act=layout][data-v={layout}]'); await look('settings')
                      await q.evaluate("document.querySelector('dialog[open]').close()")
                      for t in ['tones', 'layers', 'bowls', 'space', 'numbers', 'saved']: await tap(f'#tabs [data-v={t}]'); await look(t)
                      for v in ['sand', 'orbit', 'vortex', 'water']: await tap(f'#views [data-v={v}]'); await look(v)
                      for hz in ['440.123', '12543.85', '7.83']: await q.fill('#hz', hz); await q.press('#hz', 'Enter'); await look(hz)
                      await tap('#sing'); await q.wait_for_timeout(150); await look('singing')
                      await c.close()
        check('no label overlaps another', not seen, json.dumps(seen, indent=1, ensure_ascii=False) if seen else '')
        check('no errors in the page', not errors, str(errors or ''))
        await b.close()
    sys.exit(bool(bad))

asyncio.run(main())
