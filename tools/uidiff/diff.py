#!/usr/bin/env python3
"""Compare Termiux scene dumps (test/golden/termius_look_test.dart) with the
Termius uiautomator baseline. Needs Pillow, so run it in Docker:

  docker run --rm -v "$PWD":/w -v BASELINE:/base:ro -v OUT:/out python:3.12-slim \
    sh -c 'pip -q install pillow && python /w/tools/uidiff/diff.py \
      --base /base --ours /w/build/ui_diff --out /out --round 1'

--base holds raw/<scene>.xml and android/<scene>.png of the baseline.
Writes OUT/round-N.json and OUT/thumbs/round-N/. `--report` builds the HTML
(before = first round, after = last round) from those files.

Units: dp (1080x2400 px at 420 dpi, 1 dp = 2.625 px).
"""
import argparse, base64, collections, glob, html, io, json, os, re, sys
import xml.etree.ElementTree as ET

D = 2.625
TOL = 2.0  # dp
# Termiux scene -> baseline scene (file stem in raw/ and android/)
PAIRS = {
    'welcome': '01-first-launch',
    'vaults': '56-vault-home',
    'hosts': '36-hosts-list-populated',
    'dialog-add-menu': '06-fab-menu',
    'host-editor': '94-host-editor-top',
    'keychain': '58-keychain',
    'forwarding': '60-port-forwarding',
    'snippets': '63-snippets',
    'known-hosts': '64-known-hosts',
    'connections': '54-connections-tab',
    'settings': '67-settings',
    'sftp': '50-sftp-docs-files',
}


def termius_nodes(path):
    txt = open(path, encoding='utf8').read()
    txt = txt[:txt.rfind('</hierarchy>') + 12]
    out = []
    for n in ET.fromstring(txt).iter('node'):
        m = re.match(r'\[(\d+),(\d+)\]\[(\d+),(\d+)\]', n.get('bounds', ''))
        if not m:
            continue
        l, t, r, b = [int(x) / D for x in m.groups()]
        out.append(dict(cls=n.get('class', '').split('.')[-1], label=n.get('text') or n.get('content-desc') or '',
                        click=n.get('clickable') == 'true', l=l, t=t, w=r - l, h=b - t))
    return out


def norm(s):
    # 'A-z' is the accessibility label of the sort button whose visible text is 'Az'.
    return re.sub(r'\s+', ' ', s).strip().lower().replace('a-z', 'az')


def fg_colour(img, l, t, w, h):
    """Background (most common) and text colour (farthest from it) in a box."""
    x0, y0 = max(int(l * D), 0), max(int(t * D), 0)
    x1, y1 = min(int((l + w) * D), img.width), min(int((t + h) * D), img.height)
    if x1 - x0 < 2 or y1 - y0 < 2:
        return None, None
    px = list(img.crop((x0, y0, x1, y1)).convert('RGB').getdata())
    bg = collections.Counter(px).most_common(1)[0][0]
    fg = max(px, key=lambda p: sum((a - b) ** 2 for a, b in zip(p, bg)))
    return bg, fg


def hexc(c):
    return None if c is None else '#%02x%02x%02x' % c


def cdist(a, b):
    return sum((x - y) ** 2 for x, y in zip(a, b)) ** .5


def thumb(img, width=260):
    im = img.convert('RGB')
    im = im.resize((width, int(im.height * width / im.width)))
    buf = io.BytesIO()
    im.save(buf, 'JPEG', quality=72)
    return buf.getvalue()


def compare(base, ours, out, rnd):
    from PIL import Image
    res = {}
    tdir = os.path.join(out, 'thumbs', f'round-{rnd}')
    os.makedirs(tdir, exist_ok=True)
    for scene, bscene in PAIRS.items():
        jp, pp = f'{ours}/{scene}.json', f'{ours}/{scene}.png'
        bx, bp = f'{base}/raw/{bscene}.xml', f'{base}/android/{bscene}.png'
        if not (os.path.exists(bx) and os.path.exists(bp)):
            continue
        timg = Image.open(bp).convert('RGB')
        open(f'{tdir}/{scene}-termius.jpg', 'wb').write(thumb(timg))
        if not os.path.exists(jp):
            res[scene] = dict(base=bscene, missing=True, rows=[], issues=1)
            continue
        oimg = Image.open(pp).convert('RGB')
        open(f'{tdir}/{scene}-termiux.jpg', 'wb').write(thumb(oimg))
        dump = json.load(open(jp))
        tn = []
        for n in termius_nodes(bx):
            if not n['label']:
                continue
            isicon = n['cls'] in ('View', 'ImageView', 'ImageButton') and n['w'] <= 40 and n['h'] <= 40
            n['icon'] = isicon
            if n['cls'] in ('TextView', 'EditText', 'Button', 'CheckedTextView') or isicon:
                tn.append(n)
        # Skip the system bars and the shared bottom navigation duplicates.
        texts = [i for i in dump['items'] if i['k'] == 'text' and i['text'].strip()]
        icons = [i for i in dump['items'] if i['k'] == 'icon']
        used = set()
        rows = []
        for n in tn:
            key = norm(n['label'])
            cand = [] if n['icon'] else [(k, i) for k, i in enumerate(texts) if k not in used and norm(i['text']) == key]
            if n['icon']:
                # icon-only control: pair with the nearest icon glyph
                ic = [(k, i) for k, i in enumerate(icons) if ('i', k) not in used
                      and abs((i['l'] + i['w'] / 2) - (n['l'] + n['w'] / 2)) < 30
                      and abs((i['t'] + i['h'] / 2) - (n['t'] + n['h'] / 2)) < 30]
                if ic:
                    cand = [(('i', k), i) for k, i in ic]
                else:  # a text button such as the 'Az' sort toggle
                    cand = [(k, i) for k, i in enumerate(texts) if k not in used and norm(i['text']) == key]
            if not cand:
                rows.append(dict(label=n['label'], status='missing', t=[n['l'], n['t'], n['w'], n['h']]))
                continue
            # nearest by top
            k, o = min(cand, key=lambda c: abs(c[1]['t'] - n['t']))
            used.add(k)
            dl, dt, dh, dw = o['l'] - n['l'], o['t'] - n['t'], o['h'] - n['h'], o['w'] - n['w']
            if n['h'] - o['h'] > 8:
                # Termius reports the whole field / row, with the text inside
                # it; ours is the text line. The line must lie inside the box.
                top, bot = n['t'] - 1, n['t'] + n['h'] + 1
                dt = 0.0 if o['t'] >= top and o['t'] + o['h'] <= bot else min(abs(o['t'] - top), abs(o['t'] + o['h'] - bot))
                dh = 0.0
            tb, tf = fg_colour(timg, n['l'], n['t'], n['w'], n['h'])
            ob, of = fg_colour(oimg, o['l'], o['t'], o['w'], o['h'])
            cbad = bool(tf and of and cdist(tf, of) > 48)
            bbad = bool(tb and ob and cdist(tb, ob) > 12)
            # Text is set in another font, so its width differs: a label that is
            # centred (or right aligned) in Termius keeps its centre (or right edge).
            pos_bad = abs(dt) > TOL or (abs(dl) > TOL and abs(dl + dw / 2) > TOL and abs(dl + dw) > TOL)
            row = dict(label=n['label'], status='ok',
                       t=[round(n['l'], 1), round(n['t'], 1), round(n['w'], 1), round(n['h'], 1)],
                       o=[round(o['l'], 1), round(o['t'], 1), round(o['w'], 1), round(o['h'], 1)],
                       d=[round(dl, 1), round(dt, 1), round(dw, 1), round(dh, 1)],
                       size=o.get('size'), tcol=hexc(tf), ocol=hexc(of), tbg=hexc(tb), obg=hexc(ob),
                       bad=dict(pos=pos_bad, h=abs(dh) > TOL, w=abs(dw) > TOL, fg=cbad, bg=bbad))
            if pos_bad or abs(dh) > TOL or cbad or bbad:
                row['status'] = 'diff'
            rows.append(row)
        extra = [i['text'] for k, i in enumerate(texts) if k not in used][:40]
        pg = [timg.getpixel((8, 1500)), oimg.getpixel((8, 1500))]
        page_bad = cdist(*pg) > 12
        issues = sum(1 for r in rows if r['status'] != 'ok') + (1 if page_bad else 0)
        boxes = [i for i in dump['items'] if i['k'] == 'box']
        res[scene] = dict(base=bscene, rows=rows, extra=extra, issues=issues,
                          page=[hexc(pg[0]), hexc(pg[1])], page_bad=page_bad,
                          radii=sorted({round(b['radius'], 1) for b in boxes if b.get('radius')}))
    json.dump(res, open(f'{out}/round-{rnd}.json', 'w'), indent=1)
    tot = sum(r['issues'] for r in res.values())
    print(f'round {rnd}: {len(res)} scenes, {tot} mismatching elements')
    for s, r in res.items():
        print(f'  {s}: {r["issues"]}' + (' (no render)' if r.get('missing') else ''))


def b64(path):
    return 'data:image/jpeg;base64,' + base64.b64encode(open(path, 'rb').read()).decode() if os.path.exists(path) else ''


# Mismatches round 5 left, per scene (old tooling), for the round 6 report.
OFFICIAL_R5 = {'welcome': 2, 'vaults': 3, 'hosts': 7, 'dialog-add-menu': 10, 'host-editor': 15, 'keychain': 1,
               'forwarding': 3, 'snippets': 3, 'known-hosts': 3, 'connections': 4, 'settings': 19, 'sftp': 17}

# Why a mismatch is left open: (scene, lower-case label start) -> reason.
REASONS = {
    ('welcome', 'modern ssh'): 'Termius marketing copy; Termiux keeps its own welcome text.',
    ('welcome', 'built for'): 'Termius marketing copy; Termiux keeps its own welcome text.',
    ('vaults', 'hosts'): 'The Termius server glyph fills its whole 20 dp box with dark; no Material glyph is that dense '
                         '(no Termius icons allowed), so the dominant colour in the box differs.',
    ('hosts', 'quick import'): 'Termius import feature (SSH config / other clients). Termiux has no importer; a fake row would be dishonest.',
    ('hosts', 'production'): 'Follows from the missing Quick Import row above it: every row sits one row (70 dp) higher.',
    ('hosts', '1 host'): 'Follows from the missing Quick Import row.',
    ('hosts', 'hosts'): 'Follows from the missing Quick Import row.',
    ('hosts', 'demo-vm'): 'Follows from the missing Quick Import row.',
    ('hosts', 'ssh, tester'): 'Follows from the missing Quick Import row.',
    ('dialog-add-menu', 'drag handle'): "Termius exposes the handle as an accessibility node 'Drag handle'; ours is a drawn bar (same size and colour).",
    ('dialog-add-menu', 'new local'): 'Termiux has no local shell, so there is no New local row.',
    ('dialog-add-menu', 'quick import'): 'No importer (see Hosts).',
    ('dialog-add-menu', 'new host'): 'Our sheet also offers New key, New snippet and New forward rule below the divider, so it is taller and bottom anchored: rows sit higher.',
    ('dialog-add-menu', 'new group'): 'Same: Termius has New local between New host and New group, and our sheet is taller.',
    ('host-editor', 'delete sends'): 'Backspace mode option; Termiux has no such setting.',
    ('host-editor', 'mosh'): 'Termiux does not support Mosh.',
    ('host-editor', 'learn more'): 'Mosh link, see above.',
    ('host-editor', 'port, 22'): "Termius names the field by its content description 'Port, 22'; ours is the field labelled Port (same place).",
    ('host-editor', '22'): 'Termius draws the default port as grey placeholder text; ours is a real value in dark text.',
    ('host-editor', 'tester123'): 'Termius shows the saved password clear in a clipped field; Termiux masks it.',
    ('settings', 'sign in'): 'Termius account sign in; Termiux has no accounts (sync is Backup & sync).',
    ('settings', 'notifications'): 'No notification settings in Termiux.',
    ('settings', 'join our discord'): 'Termius community link; not applicable.',
    ('settings', 'share your feedback'): 'Termius community link; not applicable.',
    ('settings', 'termius dark'): 'Same row as Font & colours; the value differs (our theme, size and font).',
    ('settings', 'terminal type'): 'Termiux always uses xterm-256color; no setting.',
    ('settings', 'xterm-256color'): 'Termiux always uses xterm-256color; no setting.',
    ('settings', 'hotkeys'): 'No hotkey settings; the extra keys bar is fixed.',
    ('settings', 'use ctrl'): 'No hotkey settings.',
    ('settings', 'customize keyboard'): 'The extra keys bar is fixed (kept byte-identical on purpose).',
    ('settings', 'bell'): 'No bell settings in Termiux.',
    ('settings', 'vibration'): 'No bell settings in Termiux.',
    ('settings', 'enable autocomplete'): 'No autocomplete in Termiux.',
    ('settings', 'pinch to zoom'): 'Pinch zoom is always on in Termiux; no setting.',
    ('sftp', 'readme.txt'): "Termius lists files by kind (its checked sort), Termiux by name, so blob.bin comes first.",
    ('sftp', 'blob.bin'): 'Sort order, see readme.txt.',
    ('sftp', '6 bytes'): 'Sort order, see readme.txt.',
    ('sftp', '3.0 mb'): 'Sort order, see readme.txt.',
    ('sftp', 'tester@ip'): 'The Termius tab carries about 69 dp of leading content before its text; our scrolled tab is shorter.',
}


def reason(scene, row):
    lab = row['label'].lower()
    for (sc, start), why in REASONS.items():
        if sc == scene and lab.startswith(start):
            return why
    return 'Termius-only content.' if row['status'] == 'missing' else 'Layout difference.'


def report(out, html_path, numbers, before=None):
    rounds = sorted(int(re.search(r'round-(\d+)', f).group(1)) for f in glob.glob(f'{out}/round-*.json'))
    last = 6 if 6 in rounds else rounds[-1]
    first = before or rounds[0]
    A = json.load(open(f'{out}/round-{first}.json'))
    B = json.load(open(f'{out}/round-{last}.json'))
    css = ('body{font:14px Inter,system-ui,sans-serif;margin:24px;background:#f7f9fa;color:#141729}'
           'h1{font-size:22px}h2{margin-top:36px;font-size:18px}h3{font-size:14px;margin:14px 0 4px}'
           'table{border-collapse:collapse;width:100%;background:#fff;font-size:12px}'
           'td,th{border:1px solid #e6ebed;padding:3px 6px;text-align:left;vertical-align:top}th{background:#edf1f2}.bad{background:#fde8e8}.ok{color:#21b568}'
           '.imgs{display:flex;gap:12px;margin:8px 0;flex-wrap:wrap}.imgs figure{margin:0}.imgs img{width:210px;border:1px solid #d5dde0}'
           'figcaption{font-size:11px;color:#798c94}code{background:#edf1f2;padding:0 3px}.num{text-align:right}')
    tot = lambda R: sum(v['issues'] for v in R.values())
    h = [f'<!doctype html><meta charset=utf-8><title>Termiux vs Termius, round {last}</title><style>{css}</style>',
         f'<h1>Termiux vs Termius: round {last}, before and after</h1>',
         f'<p>Baseline: Termius Android 8.0.2, 1080x2400 at 420 dpi (1 dp = 2.625 px). Rendered by Flutter golden tests '
         f'(<code>test/golden/termius_look_test.dart</code>) and compared by <code>tools/uidiff/diff.py</code>. '
         f'Tolerance +-{TOL:g} dp for left/top/height; colour distance 48 (text) and 12 (background). '
         'Widths differ by font (Inter vs the Termius system font) and are not counted; a label that keeps its centre or right edge counts as aligned.</p>',
         f'<p><b>Result: {sum(OFFICIAL_R5.values())} mismatches left by round 5 (old tooling) &rarr; {tot(A)} when round 5 is re-measured with the '
         f'round {last} tooling &rarr; {tot(B)} after round {last}.</b></p>',
         f'<h2>Tooling changes in round {last} (they move the counts)</h2><ul>'
         '<li>The dump now includes text typed into fields (values such as <code>demo-vm</code> were invisible before and counted as missing).</li>'
         '<li>The sort button matches by its accessibility name <code>A-z</code> (visible text <code>Az</code>).</li>'
         '<li>For Termius nodes that are a whole field or row (much taller than the text), our text line must lie inside that box instead of matching its centre.</li>'
         '<li>The scenes now hold the baseline state: host editor host in group Production, 1000 line back buffer, '
         'a terminal and an SFTP session open (as on the baseline device), SFTP listing with modes and dates at /home/tester/docs.</li></ul>',
         f'<table><tr><th>Scene</th><th>Round 5 as left</th><th>Round 5 re-measured</th><th>Round {last}</th></tr>']
    for s in A:
        h.append(f'<tr><td>{s}</td><td class=num>{OFFICIAL_R5.get(s, "-")}</td><td class=num>{A[s]["issues"]}</td><td class=num>{B.get(s, {}).get("issues", "-")}</td></tr>')
    h.append(f'<tr><th>Total</th><th class=num>{sum(OFFICIAL_R5.values())}</th><th class=num>{tot(A)}</th><th class=num>{tot(B)}</th></tr></table>')
    for s in A:
        r = B.get(s, A[s])
        h.append(f'<h2>{s} <small>(baseline {A[s]["base"]})</small></h2><div class=imgs>')
        for cap, rnd, who in (('Termius', first, 'termius'), (f'Termiux before (round 5)', first, 'termiux'),
                              (f'Termiux after (round {last})', last, 'termiux')):
            h.append(f'<figure><img src="{b64(f"{out}/thumbs/round-{rnd}/{s}-{who}.jpg")}"><figcaption>{cap}</figcaption></figure>')
        h.append('</div>')
        if r.get('missing'):
            h.append('<p class=bad>Scene did not render.</p>')
            continue
        h.append('<table><tr><th>Element</th><th>Termius l,t,w,h (dp)</th><th>Before delta l,t,w,h</th><th>After delta l,t,w,h</th>'
                 '<th>Text colour T / X</th><th>Background T / X</th><th>Status</th></tr>')
        ab = {x['label']: x for x in A[s]['rows']}
        left = []
        for x in r['rows']:
            bf = ab.get(x['label'], {}).get('d', 'missing' if ab.get(x['label'], {}).get('status') == 'missing' else '-')
            if x['status'] == 'missing':
                left.append(x)
                h.append(f'<tr class=bad><td>{html.escape(x["label"])}</td><td>{[round(v, 1) for v in x["t"]]}</td><td>{bf}</td><td colspan=3>not present in Termiux</td><td>open</td></tr>')
                continue
            cls = '' if x['status'] == 'ok' else ' class=bad'
            if x['status'] != 'ok':
                left.append(x)
            h.append(f'<tr{cls}><td>{html.escape(x["label"])}</td><td>{x["t"]}</td><td>{bf}</td><td>{x["d"]}</td>'
                     f'<td>{x["tcol"]} / {x["ocol"]}</td><td>{x["tbg"]} / {x["obg"]}</td><td>{"ok" if x["status"] == "ok" else "open"}</td></tr>')
        h.append('</table>')
        if left:
            h.append('<h3>Still open, and why</h3><ul>')
            for x in left:
                h.append(f'<li><b>{html.escape(x["label"][:60])}</b>: {html.escape(reason(s, x))}</li>')
            h.append('</ul>')
        if r.get('extra'):
            h.append(f'<p>Only in Termiux: {html.escape(", ".join(r["extra"]))}</p>')
        if r.get('radii'):
            h.append(f'<p>Corner radii used (dp): {r["radii"]}</p>')
    open(html_path, 'w').write('\n'.join(h))
    print('wrote', html_path)


if __name__ == '__main__':
    ap = argparse.ArgumentParser()
    ap.add_argument('--base')
    ap.add_argument('--ours')
    ap.add_argument('--out', required=True)
    ap.add_argument('--round', type=int, default=1)
    ap.add_argument('--report')
    ap.add_argument('--before', type=int)
    a = ap.parse_args()
    if a.report:
        report(a.out, a.report, None, a.before)
    else:
        compare(a.base, a.ours, a.out, a.round)
