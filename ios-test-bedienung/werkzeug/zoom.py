# zoom.py <Ergebnisordner>: Lage nach dem Neuladen (z = Abschnitt am Bildschirm, wy = Rollweg) und größte Vergrößerung (vs) je Zoom-Prüfpunkt aus notiz-*-q.txt und messung.txt
import sys,re,glob,os
d=sys.argv[1]; sek=lambda t:sum(float(x)*f for x,f in zip(t.split(':'),(3600,60,1)))
vs=[(sek(m[1]),float(m[2])) for m in re.finditer(r'^(\d\d:\d\d:[\d.]+) .*?"vs":([\d.]+)',open(d+'/messung.txt',encoding='utf-8',errors='replace').read(),re.M)]
for f in sorted(glob.glob(d+'/notiz-*-q.txt')):
    a=None
    for z in open(f,encoding='utf-8'):
        m=re.match(r'(\S+) (ZOOM|ZOOMENDE) (.*)',z.strip())
        if not m: continue
        if m[2]=='ZOOM': a=sek(m[1])
        elif a is not None:
            w=[v for t,v in vs if a-.5<=t<=sek(m[1])+1]; davor=[v for t,v in vs if t<a]; g=max(w or davor[-1:] or [0])
            print(os.path.basename(f),m[3],round(g,2),('Geste wirkt' if g>1.05 else 'KONTROLLE OHNE WIRKUNG') if 'kontrolle' in m[3] else 'ZOOMT' if g>1.05 else 'gesperrt'); a=None
lage=[(sek(m[1]),m[2],m[3]) for m in re.finditer(r'^(\d\d:\d\d:[\d.]+) .*?"z":(\[[^\]]*\]|0|null).*?"wy":(-?\d+)',open(d+'/messung.txt',encoding='utf-8',errors='replace').read(),re.M)]
for f in sorted(glob.glob(d+'/notiz-*-n.txt')):
    r={}
    for z in open(f,encoding='utf-8'):
        m=re.match(r'(\S+) (NEULADEN|SCROLLEN) (.*?) ?(\d)$',z.strip())
        if m: r.setdefault(m[2]+' '+m[3],[]).append(([(a,b) for t,a,b in lage if t<=sek(m[1])+.9] or [('?','?')])[-1])
    for n,l in r.items():
        w=[int(re.findall(r'-?\d+',a)[0]) if n[0]=='N' and re.search(r'\d',a) else int(b) for a,b in l if b!='?']
        print(os.path.basename(f),n,w,'ANSEHEN' if not w or max(w)-min(w)>5 else 'gleich')
