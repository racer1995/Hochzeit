# Misst an der Menüleiste: Lücke darüber (Inhalt scheint durch) und Überdeckung darunter, in Bildpunkten der Seite (390 breit).
# python3 -I leiste_mass.py <Bild | Video | Ordner> [Ausgabeordner] [streifen] [bei=<Unterkante der Leiste geteilt durch Seitenbreite>, wenn bekannt]
# „streifen“: Aufnahme der Prüfseite, auf der hinter der Leiste überall farbige Streifen liegen. Nur damit ist die Überdeckung darunter sicher messbar.
# Ende 1 = Lücke oder Überdeckung gefunden, 2 = Leiste nicht gefunden
import sys,os,glob
import cv2,numpy as np
q=sys.argv[1]; aus=sys.argv[2] if len(sys.argv)>2 else None; STR='streifen' in sys.argv[3:]; BEI=[float(a[4:]) for a in sys.argv[3:] if a.startswith('bei=')]; CREME=np.array([242,248,251]); W=945
def bilder():
    if q.lower().endswith(('.jpg','.jpeg','.png')): yield os.path.basename(q),cv2.imread(q)
    elif os.path.isdir(q):
        for d in sorted(glob.glob(q+'/*.jpg')+glob.glob(q+'/*.png')): yield os.path.basename(d),cv2.imread(d)
    else:
        v=cv2.VideoCapture(q)
        while True:
            ms=v.get(cv2.CAP_PROP_POS_MSEC); ok,b=v.read()
            if not ok: return
            yield f'{ms/1000:.2f}s',b
def linie(b):      # goldene Linie am unteren Rand der Leiste: ganze Breite, etwas dunkler als Creme, darüber Creme
    H=b.shape[0]; z=b[:int(H*.22)].astype(np.int16); d=np.abs(z-CREME).max(axis=2)
    c=np.r_[0,np.cumsum((d<10).mean(axis=1))]; h=int(W*.135)
    for y in range(len(z)-2,h+2,-1):
        r=z[y]; gold=(r[:,2]-r[:,0]>14)&(r[:,2]>200)&(r[:,2]<250)
        if gold.mean()>.8 and (c[y-2]-c[y-2-h])/h>.72 and (d[y-8:y-3]<8).mean()>.55: return y
    return None
def klein(b): return cv2.resize(b,(W,round(b.shape[0]*W/b.shape[1])),interpolation=cv2.INTER_AREA)
lin=[round(BEI[0]*945)-1] if BEI else [y for y in (linie(klein(b)) for _,b in bilder() if b is not None) if y is not None]
MITTE=int(np.median(lin)) if lin else None
fd=[]; ohne=0; zahl=0
for n,(f,b) in enumerate(bilder()):
    zahl=n+1
    if b is None or MITTE is None: continue
    b=klein(b); H=b.shape[0]; y=MITTE if BEI else linie(b); li=True
    if y is None or abs(y-MITTE)>40:   # Linie nicht klar zu sehen: übliche Stelle nehmen, wenn dort Creme über etwas anderem endet
        if (np.abs(b[MITTE-12:MITTE-4].astype(np.int16)-CREME).max(axis=2)<12).mean()<.5: ohne+=1; continue
        y=MITTE
    oben=max(0,y-round(W*.156)); x=b[:oben].astype(np.int16); X=np.r_[0:int(W*.09),int(W*.4):int(W*.6),int(W*.95):W]
    # Zeilen über der Leiste: Uhrzeit und Akku ausgelassen, darunter ganze Breite. Verdunkelung durch iOS ist über die Breite gleichmäßig.
    glyph=int(W*.105); lueck=np.zeros(oben,bool)
    for k in range(oben):
        r=x[k] if k>glyph else x[k][X]; m=np.median(r,axis=0); un=((np.abs(r-m).max(axis=1)>14)&(r.max(axis=1)>25)).mean()
        lueck[k]=un>.04 or (k>glyph and np.abs(m-CREME).max()>9 and m[2]-m[0]>12)
    # zusammenhängende Zeilen ab 2 Bildpunkten zählen
    def laenge(v):
        g=0;l=0
        for w in v: l=l+1 if w else 0; g=max(g,l)
        return g
    lu=laenge(lueck); un=0
    if STR:
        z=b[y+3:y+3+int(W*.3)].astype(np.int16); c=(np.abs(z-CREME).max(axis=2)<9).mean(axis=1)>.8; un=int(np.argmin(c)) if not c.all() else len(c)
    if lu>=2 or un>=2: fd.append((n,f,round(lu*390/W,1),round(un*390/W,1),li,b,y))
name=os.path.basename(q.rstrip('/'))
if not lin: print(name,'Menüleiste nicht gefunden'); sys.exit(2)
print(f'{name}: {zahl} Bilder, Leiste endet bei {min(lin)*390/W:.1f} bis {max(lin)*390/W:.1f}, ohne Leiste (Laden, Wechsel) {ohne}')
schl=[f for f in fd if f[2]>=.8 or f[3]>=.8]
print(f'  Lücke darüber: {sum(f[2]>=.8 for f in fd)} Bilder, größte {max([f[2] for f in fd] or [0])} px'+(f' | Überdeckung darunter: {sum(f[3]>=.8 for f in fd)} Bilder, größte {max([f[3] for f in fd] or [0])} px' if STR else ' | darunter hier nicht messbar'))
for f in schl[:200:8]: print(f'    bei {f[1]}: Lücke {f[2]}, Überdeckung {f[3]}')
if aus and schl:
    os.makedirs(aus,exist_ok=True)
    for f in sorted(schl,key=lambda f:-max(f[2],f[3]))[:6]: cv2.imwrite(f'{aus}/{name}-{f[0]}.jpg',f[5][:f[6]+260])
sys.exit(1 if schl else 0)
