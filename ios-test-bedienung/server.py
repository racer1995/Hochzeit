import http.server, json, os, signal, socket, subprocess, threading, time, urllib.parse, sys
G = open('seite/gast.json').read()
LOG = open(sys.argv[1], 'a', buffering=1)
M = {'abriss': 0, 'lang': 0, 'solo': 0, 'helfer': 0}
def gast():
    g = json.loads(G)
    if M['solo']: g.update(erwachsene=[g['erwachsene'][0], g['erwachsene'][2]], kinder=[], anrede_kinder='', solo=True)
    if M['helfer']: g.update(erwachsene=g['erwachsene'][:2], kinder=[], anrede_kinder='', helfer=True)
    return json.dumps(g)
# Bildschirmaufnahme: …&film=<name> beginnt, …&filmende beendet und wertet nebenher aus (Menüleiste, Flimmern)
AUS = os.path.dirname(os.path.abspath(sys.argv[1])); FILM = {}; FL = threading.Lock()
def film(name):
    if FILM.get('p') and FILM.get('name') == name: LOG.write('NEU GELADEN beim Filmen\n'); return
    ende()
    f = f'/tmp/{name}.mp4'; FILM.update(name=name, p=subprocess.Popen(['xcrun', 'simctl', 'io', 'booted', 'recordVideo', '--codec', 'h264', '--force', f], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)); LOG.write('FILM ' + name + '\n'); time.sleep(2)
def ende():
    p = FILM.pop('p', None)
    if not p: return
    p.send_signal(signal.SIGINT)
    try: p.wait(30)
    except subprocess.TimeoutExpired: p.kill()
    n = FILM['name']; f = f'/tmp/{n}.mp4'; b = f'{AUS}/film-{n}'; LOG.write('FILMENDE ' + n + '\n')
    a = f'python3 werkzeug/leiste_mass.py {f} {b} {"streifen" if "streifen" in n else ""}' + ('' if 'streifen' in n else f'; python3 werkzeug/flimmer.py {f} {b} 6,14.6')
    subprocess.Popen(f'(ffmpeg -nostdin -loglevel error -y -i {f} -vf crop=iw:iw*0.62:0:0,scale=402:250 -fps_mode passthrough -an -c:v libx264 -crf 20 -pix_fmt yuv420p {b}-oben.mp4; {a}; avconvert -s {f} -o /tmp/{n}-k.mp4 -p Preset960x540 --replace; [ $(stat -f%z /tmp/{n}-k.mp4) -lt 45000000 ] && cp /tmp/{n}-k.mp4 {b}.mp4) > {b}.txt 2>&1; touch {b}.fertig', shell=True)
class H(http.server.SimpleHTTPRequestHandler):
    def __init__(s, *a): super().__init__(*a, directory='seite')
    def log_message(s, *a): pass
    def do_GET(s):
        z = time.strftime('%H:%M:%S', time.gmtime()) + ('%.1f' % (time.time() % 1))[1:]
        LOG.write(z + ' ' + urllib.parse.unquote(s.path)[:900] + '\n')
        q = urllib.parse.parse_qs(urllib.parse.urlparse(s.path).query)
        if s.path.startswith('/seite.html') or s.path.startswith('/login'):
            for k in M: M[k] = int(q.get(k, ['0'])[0])
            if 'film' in q and s.path.startswith('/seite.html'):
                with FL: film(''.join(c for c in q['film'][0] if c.isalnum() or c == '-'))
            elif 'filmende' in s.path:
                with FL: ende()
        if s.path.startswith('/mess'):
            s.send_response(204); s.end_headers(); return
        super().do_GET()
    def do_POST(s):
        b = s.rfile.read(int(s.headers.get('content-length', 0))).decode()
        LOG.write(time.strftime('%H:%M:%S', time.gmtime()) + ' POST ' + urllib.parse.unquote_plus(b)[:300] + '\n')
        if 'aktion=gast' not in b:
            if M['abriss'] > 0:  # Antwort bricht mittendrin ab, wie bei einem Netzaussetzer
                M['abriss'] -= 1; LOG.write('  ABRISS\n')
                s.send_response(200); s.send_header('content-type', 'application/json'); s.send_header('content-length', '50'); s.end_headers(); s.wfile.write(b'{'); s.wfile.flush(); s.close_connection = True; return
            if M['lang']: time.sleep(M['lang'])
        d = (gast() if 'aktion=gast' in b else '{"ok":true}').encode()
        s.send_response(200); s.send_header('content-type', 'application/json'); s.send_header('content-length', str(len(d))); s.end_headers(); s.wfile.write(d)
PORT = int(sys.argv[2]) if len(sys.argv) > 2 else 8133
class S(http.server.ThreadingHTTPServer):
    address_family = socket.AF_INET6
try: srv = S(('::', PORT), H)
except OSError:
    S.address_family = socket.AF_INET; srv = S(('', PORT), H)
srv.serve_forever()
