#!/usr/bin/env python3
"""
A TV remote in the browser, for testing on Android TV devices and emulators over adb.

    python3 tools/remote/remote.py            # then open http://localhost:8765
    python3 tools/remote/remote.py --port 9000

Also serves the project docs at /docs/ (tools/remote/docs/): architecture, presenters,
navigation, UI components, the SDK and its Plex/Jellyfin compatibility, and the database.

Needs only Python 3 and adb on the PATH (or ANDROID_HOME set). Listens on localhost only.

Keyboard on the page: arrows = D-pad, Enter = OK, Backspace/Esc = Back, H = Home,
M = Menu, Space = Play/Pause. Hold a D-pad button (or arrow key) to repeat.
"""

import argparse
import json
import os
import re
import shlex
import shutil
import subprocess
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from urllib.parse import parse_qs, urlparse

# Only these keys can be sent; the page asks by name.
KEYS = {
    "up": "KEYCODE_DPAD_UP",
    "down": "KEYCODE_DPAD_DOWN",
    "left": "KEYCODE_DPAD_LEFT",
    "right": "KEYCODE_DPAD_RIGHT",
    "ok": "KEYCODE_DPAD_CENTER",
    "back": "KEYCODE_BACK",
    "home": "KEYCODE_HOME",
    "menu": "KEYCODE_MENU",
    "playpause": "KEYCODE_MEDIA_PLAY_PAUSE",
    "rewind": "KEYCODE_MEDIA_REWIND",
    "ffwd": "KEYCODE_MEDIA_FAST_FORWARD",
    "volup": "KEYCODE_VOLUME_UP",
    "voldown": "KEYCODE_VOLUME_DOWN",
    "mute": "KEYCODE_VOLUME_MUTE",
    "search": "KEYCODE_SEARCH",
    "del": "KEYCODE_DEL",
    "enter": "KEYCODE_ENTER",
}

#: The docs, served at /docs/<page> from tools/remote/docs/<page>.html. Each page is just its
#: <section>s, with `<!-- title: … -->` on the first line; _layout.html wraps it with the header
#: and a sidebar built from DOC_PAGES (plus the open page's sections and their h3s with an id).
DOCS_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), "docs")
DOC_PAGES = [
    ("Board", ["tasks"]),
    ("Plans", ["plan-backdrop", "plan-api-layers", "plan-modules", "plan-common-sense", "plan-kids-accounts", "plan-data-layer", "plan-account-modes", "plan-library-repository"]),
    ("Guide", ["index", "architecture", "presenters", "navigation", "sessions", "components"]),
    ("Data", ["sdk", "compatibility", "database", "differences"]),
]

#: The task board's cards, read and saved by /tasks.json (the Tasks docs page). Local to this repo.
TASKS_FILE = os.path.join(os.path.dirname(os.path.abspath(__file__)), "tasks.json")
TASK_STATUSES = {"todo", "doing", "done"}


def load_tasks():
    try:
        with open(TASKS_FILE, encoding="utf-8") as f:
            return json.load(f)
    except FileNotFoundError:
        return []


def save_tasks(tasks):
    """Checks the shape, then writes atomically (temp file + rename) so a crash can't leave half a file."""
    if not isinstance(tasks, list):
        raise ValueError("tasks must be a list")
    clean = []
    for t in tasks[:500]:
        if not isinstance(t, dict) or not str(t.get("title", "")).strip():
            raise ValueError("each task needs a title")
        clean.append({
            "id": str(t.get("id", ""))[:64],
            "title": str(t["title"])[:200],
            "notes": str(t.get("notes", ""))[:4000],
            "tag": str(t.get("tag", ""))[:32],
            "status": t.get("status") if t.get("status") in TASK_STATUSES else "todo",
        })
    tmp = TASKS_FILE + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(clean, f, indent=2, ensure_ascii=False)
    os.replace(tmp, TASKS_FILE)
    return clean

APP_PACKAGE = "gives.robert.lgtv.tv"
APP_ACTIVITY = APP_PACKAGE + "/.MainActivity"


def find_adb():
    adb = shutil.which("adb")
    if adb:
        return adb
    for env in ("ANDROID_HOME", "ANDROID_SDK_ROOT"):
        root = os.environ.get(env)
        if root and os.path.exists(os.path.join(root, "platform-tools", "adb")):
            return os.path.join(root, "platform-tools", "adb")
    home = os.path.expanduser("~/Library/Android/sdk/platform-tools/adb")
    return home if os.path.exists(home) else "adb"


ADB = find_adb()


def adb(serial, *args, timeout=15, binary=False):
    cmd = [ADB] + (["-s", serial] if serial else []) + list(args)
    out = subprocess.run(cmd, capture_output=True, timeout=timeout)
    return out.stdout if binary else out.stdout.decode(errors="replace") + out.stderr.decode(errors="replace")


def devices():
    lines = adb(None, "devices", "-l").splitlines()[1:]
    result = []
    for line in lines:
        parts = line.split()
        if len(parts) >= 2 and parts[1] == "device":
            model = next((p.split(":", 1)[1] for p in parts if p.startswith("model:")), "")
            result.append({"serial": parts[0], "model": model.replace("_", " ")})
    return result


def type_text(serial, text):
    # `input text` takes one shell word: spaces become %s, and the whole thing is shell-quoted.
    return adb(serial, "shell", "input text " + shlex.quote(text.replace(" ", "%s")))


PAGE = r"""<!doctype html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>TV Remote</title>
<style>
  :root { --bg:#14111f; --panel:#221c35; --key:#352b52; --keyhi:#4b3d73; --text:#eee8ff; --dim:#a99cc9; --accent:#9d5cff; }
  * { box-sizing:border-box } body { margin:0; background:var(--bg); color:var(--text); font:15px system-ui, sans-serif; }
  main { display:flex; gap:28px; padding:24px; flex-wrap:wrap; justify-content:center; }
  .remote { background:var(--panel); border-radius:28px; padding:22px; width:300px; display:flex; flex-direction:column; gap:16px; }
  select, input, button { font:inherit; color:var(--text); }
  select, input[type=text] { width:100%; background:var(--key); border:1px solid #4a3f6b; border-radius:10px; padding:8px 10px; }
  button { background:var(--key); border:0; border-radius:12px; padding:10px; cursor:pointer; user-select:none; }
  button:hover { background:var(--keyhi) } button:active, button.on { background:var(--accent) }
  .dpad { position:relative; width:210px; height:210px; margin:4px auto; }
  .dpad button { position:absolute; width:70px; height:70px; font-size:20px; }
  .dpad .up{left:70px;top:0} .dpad .down{left:70px;bottom:0} .dpad .left{left:0;top:70px} .dpad .right{right:0;top:70px}
  .dpad .ok{left:70px;top:70px;border-radius:50%;font-size:15px;font-weight:600}
  .row { display:grid; grid-template-columns:repeat(3,1fr); gap:8px }
  .row2 { display:grid; grid-template-columns:1fr auto; gap:8px }
  .label { color:var(--dim); font-size:12px; text-transform:uppercase; letter-spacing:.08em }
  .screen { background:var(--panel); border-radius:20px; padding:16px; flex:1 1 560px; max-width:960px; }
  .screen img { width:100%; border-radius:10px; background:#000; display:block; min-height:120px }
  #log { color:var(--dim); font-size:12px; min-height:16px; white-space:pre-wrap }
  .hint { color:var(--dim); font-size:12px; line-height:1.5 }
</style></head><body>
<main>
<section class="remote">
  <div><div class="label">Device</div>
    <div class="row2"><select id="device"></select><button id="refresh" title="Refresh devices">↻</button></div></div>
  <div class="dpad">
    <button class="up" data-key="up">▲</button><button class="left" data-key="left">◀</button>
    <button class="ok" data-key="ok">OK</button>
    <button class="right" data-key="right">▶</button><button class="down" data-key="down">▼</button>
  </div>
  <div class="row"><button data-key="back">Back</button><button data-key="home">Home</button><button data-key="menu">Menu</button></div>
  <div class="row"><button data-key="rewind">⏪</button><button data-key="playpause">⏯</button><button data-key="ffwd">⏩</button></div>
  <div class="row"><button data-key="voldown">Vol −</button><button data-key="mute">Mute</button><button data-key="volup">Vol +</button></div>
  <div><div class="label">Type text</div>
    <div class="row2"><input id="text" type="text" placeholder="Sends to the focused field"><button id="send">Send</button></div></div>
  <div class="row"><button id="launch">Open app</button><button id="restart">Restart app</button><button data-key="search">Search</button></div>
  <div id="log"></div>
  <div class="hint">Keys: arrows · Enter = OK · Backspace/Esc = Back · H = Home · M = Menu · Space = ⏯. Hold to repeat.</div>
  <a href="/docs/" style="color:#c9a8ff;font-size:13px">Docs: architecture, components, SDK &amp; database →</a>
</section>
<section class="screen">
  <div class="row2" style="margin-bottom:10px"><div class="label" style="align-self:center">Screen</div>
    <button id="live">Live view: off</button></div>
  <img id="shot" alt="">
</section>
</main>
<script>
const $ = s => document.querySelector(s);
const log = t => $('#log').textContent = t;
const serial = () => $('#device').value;

async function call(path, body) {
  const r = await fetch(path, {method: 'POST', headers: {'Content-Type': 'application/json'},
    body: JSON.stringify({serial: serial(), ...body})});
  const j = await r.json(); if (j.error) log(j.error); return j;
}
async function loadDevices() {
  const list = await (await fetch('/devices')).json();
  const sel = $('#device'), prev = localStorage.remoteSerial || sel.value;
  sel.innerHTML = list.map(d => `<option value="${d.serial}">${d.model || d.serial} · ${d.serial}</option>`).join('')
    || '<option value="">No devices — adb connect first</option>';
  if (list.some(d => d.serial === prev)) sel.value = prev;
}
$('#device').onchange = () => { localStorage.remoteSerial = serial(); };
$('#refresh').onclick = loadDevices;

// Press = one key; hold = repeat after a short delay.
let repeat = null, delay = null;
function press(key) { log(key); call('/key', {key}); }
function start(key, el) {
  stop(); el && el.classList.add('on'); press(key);
  if (['up','down','left','right','del'].includes(key))
    delay = setTimeout(() => repeat = setInterval(() => press(key), 140), 380);
}
function stop() { clearTimeout(delay); clearInterval(repeat); document.querySelectorAll('.on').forEach(e => e.classList.remove('on')); }
document.querySelectorAll('[data-key]').forEach(b => {
  b.addEventListener('pointerdown', e => { e.preventDefault(); start(b.dataset.key, b); });
  b.addEventListener('pointerup', stop); b.addEventListener('pointerleave', stop);
});
const keymap = {ArrowUp:'up', ArrowDown:'down', ArrowLeft:'left', ArrowRight:'right', Enter:'ok',
  Backspace:'back', Escape:'back', h:'home', m:'menu', ' ':'playpause'};
addEventListener('keydown', e => {
  if (e.target.tagName === 'INPUT' || e.repeat) return;
  const k = keymap[e.key]; if (k) { e.preventDefault(); start(k, document.querySelector(`[data-key="${k}"]`)); }
});
addEventListener('keyup', stop);

$('#send').onclick = async () => { const t = $('#text').value; if (t) { await call('/text', {text: t}); log('typed: ' + t); $('#text').value = ''; } };
$('#text').addEventListener('keydown', e => { if (e.key === 'Enter') $('#send').click(); });
$('#launch').onclick = () => { log('open app'); call('/app', {action: 'launch'}); };
$('#restart').onclick = () => { log('restart app'); call('/app', {action: 'restart'}); };

// Live view: fetch a fresh screenshot as soon as the last one arrives.
let live = false;
async function frame() {
  if (!live) return;
  const t = Date.now();
  try { const r = await fetch('/screen.png?serial=' + encodeURIComponent(serial()) + '&t=' + t);
        if (r.ok) { const u = URL.createObjectURL(await r.blob()); const img = $('#shot');
                    const old = img.src; img.src = u; if (old.startsWith('blob:')) URL.revokeObjectURL(old); } }
  catch (e) {}
  setTimeout(frame, Math.max(0, 250 - (Date.now() - t)));
}
$('#live').onclick = () => { live = !live; $('#live').textContent = 'Live view: ' + (live ? 'on' : 'off'); $('#live').classList.toggle('on', live); frame(); };
loadDevices();
</script></body></html>
"""


def _doc(slug):
    """(title, body) of docs/<slug>.html. Read on each request, so edits show on reload."""
    with open(os.path.join(DOCS_DIR, slug + ".html"), encoding="utf-8") as f:
        body = f.read()
    m = re.match(r"\s*<!--\s*title:\s*(.*?)\s*-->", body)
    return (m.group(1) if m else slug), body


def _plain(html):
    return re.sub(r"<[^>]+>", "", html).strip()


def render_doc(slug):
    """The docs page [slug] wrapped in the layout, or None if there's no such page."""
    known = [s for _, slugs in DOC_PAGES for s in slugs]
    if slug not in known:  # only listed pages, so the path can't reach other files
        return None
    title, body = _doc(slug)
    nav = []
    for group, slugs in DOC_PAGES:
        nav.append(f'<div class="grp">{group}</div>')
        for s in slugs:
            href = "/docs/" if s == "index" else f"/docs/{s}"
            nav.append(f'<a href="{href}"{" class=here" if s == slug else ""}>{_doc(s)[0]}</a>')
            if s != slug:
                continue
            # The open page's sections (h2) and their anchored h3s.
            for m in re.finditer(r'<section id="([^"]+)">\s*<h2>(.*?)</h2>|<h3 id="([^"]+)">(.*?)</h3>', body, re.S):
                if m.group(1):
                    nav.append(f'<a class="toc" href="#{m.group(1)}">{_plain(m.group(2))}</a>')
                else:
                    nav.append(f'<a class="toc2" href="#{m.group(3)}">{_plain(m.group(4))}</a>')
    with open(os.path.join(DOCS_DIR, "_layout.html"), encoding="utf-8") as f:
        layout = f.read()
    return (layout.replace("{{title}}", title)
                  .replace("{{nav}}", "\n".join(nav))
                  .replace("{{content}}", body))


class Handler(BaseHTTPRequestHandler):
    def log_message(self, *_):
        pass

    def send(self, status, body, ctype="application/json"):
        data = body if isinstance(body, bytes) else json.dumps(body).encode()
        self.send_response(status)
        self.send_header("Content-Type", ctype)
        self.send_header("Cache-Control", "no-store")
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        self.wfile.write(data)

    def do_GET(self):
        url = urlparse(self.path)
        if url.path == "/":
            self.send(200, PAGE.encode(), "text/html; charset=utf-8")
        elif url.path == "/tasks.json":
            self.send(200, load_tasks())
        elif url.path in ("/api", "/docs"):
            self.send_response(302)
            self.send_header("Location", "/docs/")
            self.send_header("Content-Length", "0")
            self.end_headers()
        elif url.path.startswith("/docs/"):
            page = render_doc(url.path[len("/docs/"):] or "index")
            if page is None:
                self.send(404, {"error": "no such page"})
            else:
                self.send(200, page.encode(), "text/html; charset=utf-8")
        elif url.path == "/devices":
            self.send(200, devices())
        elif url.path == "/screen.png":
            serial = parse_qs(url.query).get("serial", [""])[0]
            png = adb(serial or None, "exec-out", "screencap", "-p", binary=True)
            self.send(200 if png.startswith(b"\x89PNG") else 502, png, "image/png")
        else:
            self.send(404, {"error": "not found"})

    def do_POST(self):
        try:
            raw = json.loads(self.rfile.read(int(self.headers.get("Content-Length", 0))) or b"{}")
            if self.path == "/tasks.json":
                try:
                    return self.send(200, save_tasks(raw.get("tasks") if isinstance(raw, dict) else raw))
                except ValueError as e:
                    return self.send(400, {"error": str(e)})
            body = raw
            serial = body.get("serial") or None
            if self.path == "/key":
                code = KEYS.get(body.get("key"))
                if not code:
                    return self.send(400, {"error": "unknown key"})
                adb(serial, "shell", "input", "keyevent", code)
            elif self.path == "/text":
                type_text(serial, str(body.get("text", ""))[:500])
            elif self.path == "/app":
                if body.get("action") == "restart":
                    adb(serial, "shell", "am", "force-stop", APP_PACKAGE)
                adb(serial, "shell", "am", "start", "-n", APP_ACTIVITY)
            else:
                return self.send(404, {"error": "not found"})
            self.send(200, {"ok": True})
        except subprocess.TimeoutExpired:
            self.send(504, {"error": "adb timed out — is the device still connected?"})
        except Exception as e:  # report to the page instead of dropping the connection
            self.send(500, {"error": str(e)})


def main():
    parser = argparse.ArgumentParser(description="Browser TV remote over adb")
    parser.add_argument("--port", type=int, default=8765)
    args = parser.parse_args()
    server = ThreadingHTTPServer(("127.0.0.1", args.port), Handler)
    print(f"TV remote: http://localhost:{args.port}   (adb: {ADB})   Ctrl+C to stop")
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        pass


if __name__ == "__main__":
    main()
