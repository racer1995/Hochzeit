import http.server, json, socket, time, urllib.parse, sys
G = open('seite/gast.json').read()
LOG = open(sys.argv[1], 'a', buffering=1)
class H(http.server.SimpleHTTPRequestHandler):
    def __init__(s, *a): super().__init__(*a, directory='seite')
    def log_message(s, *a): pass
    def do_GET(s):
        z = time.strftime('%H:%M:%S', time.gmtime()) + ('%.1f' % (time.time() % 1))[1:]
        LOG.write(z + ' ' + urllib.parse.unquote(s.path)[:900] + '\n')
        if s.path.startswith('/mess'):
            s.send_response(204); s.end_headers(); return
        super().do_GET()
    def do_POST(s):
        b = s.rfile.read(int(s.headers.get('content-length', 0))).decode()
        LOG.write(time.strftime('%H:%M:%S', time.gmtime()) + ' POST ' + urllib.parse.unquote_plus(b)[:300] + '\n')
        d = (G if 'aktion=gast' in b else '{"ok":true}').encode()
        s.send_response(200); s.send_header('content-type', 'application/json'); s.send_header('content-length', str(len(d))); s.end_headers(); s.wfile.write(d)
PORT = int(sys.argv[2]) if len(sys.argv) > 2 else 8133
class S(http.server.ThreadingHTTPServer):
    address_family = socket.AF_INET6
try: srv = S(('::', PORT), H)
except OSError:
    S.address_family = socket.AF_INET; srv = S(('', PORT), H)
srv.serve_forever()
