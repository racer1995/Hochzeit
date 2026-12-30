# Legt den gewünschten Simulator frisch an (GERAET, IOS aus der Umgebung) und gibt die Kennung aus. IOS leer = neueste Version
import json, os, re, subprocess, sys
def j(*a): return json.loads(subprocess.check_output(['xcrun', 'simctl', 'list', *a, '-j']))
g, v = os.environ['GERAET'], os.environ.get('IOS', '')
r = [x for x in j('runtimes')['runtimes'] if x['isAvailable'] and x['name'].startswith('iOS') and x['version'].startswith(v)]
if not r: # gewünschte Version fehlt: nächstältere 18er nehmen und das laut sagen
    r = [x for x in j('runtimes')['runtimes'] if x['isAvailable'] and x['name'].startswith('iOS') and x['version'].startswith(v.split('.')[0])]; print('ACHTUNG: iOS', v, 'fehlt', file=sys.stderr)
r = sorted(r, key=lambda x: [int(n) for n in x['version'].split('.')])[-1]
t = j('devicetypes')['devicetypes']
if g == 'iPad': t = [x for x in t if re.fullmatch(r'iPad Air 11-inch.*|iPad \(.*', x['name'])]; erlaubt = {x['identifier'] for x in r.get('supportedDeviceTypes', [])}; t = [x for x in t if not erlaubt or x['identifier'] in erlaubt][-1]
else: t = next(x for x in t if x['name'] == g)
print('gewaehlt', t['name'], r['name'], file=sys.stderr)
print(subprocess.check_output(['xcrun', 'simctl', 'create', 'Zusatztest', t['identifier'], r['identifier']], text=True).strip())
