# Sucht Flimmern in Bildfolgen: etwas ist für 1 bis 5 Bilder weg oder anders und danach wieder genau wie vorher.
# Das Rollen wird herausgerechnet, feste Teile (Menüleiste) werden an ihrer Stelle verglichen.
# python3 -I flimmer.py <video.mp4 | Ordner mit Bildern> [Ausgabeordner] [Menüleiste von,bis in % der Höhe]     Ende 1 = Flimmern gefunden
import sys,os,glob
import cv2,numpy as np
cv2.setNumThreads(2); q=sys.argv[1]; aus=sys.argv[2] if len(sys.argv)>2 else None; W,MAX=360,5
def bilder():
    if os.path.isdir(q):
        for d in sorted(glob.glob(q+'/*.jpg')+glob.glob(q+'/*.png')): yield os.path.basename(d),cv2.imread(d)
    else:
        v=cv2.VideoCapture(q)
        while True:
            ms=v.get(cv2.CAP_PROP_POS_MSEC); ok,b=v.read()
            if not ok: return
            yield f'{ms/1000:.2f}s',b
# In Abschnitten zu 600 Bildern auswerten, damit lange Aufnahmen in den Speicher passen; je 8 Bilder Überlappung
zahl=versch=0; alle=[]; info=[]
def abschnitte():
    global zahl,versch
    F,N=[],[]
    for d,b in bilder():
        zahl+=1
        if b is None: continue
        b=cv2.resize(b,(W,round(b.shape[0]*W/b.shape[1])),interpolation=cv2.INTER_AREA)
        if F and b.shape!=F[-1].shape:
            if len(F)>3: yield F,N
            F,N=[],[]
        if F and np.abs(b.astype(np.int16)-F[-1]).max()<14: continue   # unverändert
        F.append(b); N.append(d); versch+=1
        if len(F)>=600: yield F,N; F,N=F[-8:],N[-8:]
    if len(F)>3: yield F,N
def auswerten(F,N):
    H=F[0].shape[0]; G=[cv2.cvtColor(b,cv2.COLOR_BGR2GRAY) for b in F]
    S=[cv2.resize(g,(20,H),interpolation=cv2.INTER_AREA).astype(np.int16) for g in G]
    def rollen(a,b):   # um wie viel ist b gegen a nach oben gerollt
        o,u=int(H*.2),int(H*.88); best=(1e9,0)
        for d in range(-int(H*.45),int(H*.45)+1):
            x,y=max(o,o-d),min(u,u-d); w=np.minimum(np.abs(b[x:y:2]-a[x+d:y+d:2]),40).mean()+abs(d)*.0005
            if w<best[0]: best=(w,d)
        return best
    R=[rollen(S[i],S[i+1]) for i in range(len(S)-1)]
    def schieb(b,d): return cv2.warpAffine(b,np.float32([[1,0,0],[0,1,-d]]),(W,H),borderMode=cv2.BORDER_CONSTANT,borderValue=(255,0,255)) if d else b
    E3=np.ones((3,3),np.uint8); BER={}
    def bereich(i):    # kleinster und größter Wert rund um jeden Punkt, gleicht Bruchteile von Punkten beim Rollen aus
        if i not in BER:
            if len(BER)>14: BER.pop(min(BER))
            BER[i]=(cv2.erode(F[i],E3),cv2.dilate(F[i],E3))
        return BER[i]
    def fehlt(a,i,d=0): # Punkte aus a, die es in Bild i (um d verschoben) nicht gibt; Ergebnis je Punkt in Graustufen
        u,o=bereich(i); u,o=schieb(u,d),schieb(o,d); return cv2.max(cv2.subtract(u,a),cv2.subtract(a,o)).max(axis=2)
    SCHW,FL=26,30       # Unterschied je Punkt, Mindestzahl Punkte einer Fundstelle
    # Feste Teile von selbst finden: Punkte, die beim Rollen meistens gleich bleiben, obwohl dort etwas gezeichnet ist (Menüleiste, Knopf, Safari-Leiste)
    rl=[j for j in range(len(R)) if abs(R[j][1])>=6 and R[j][0]<=14] or [j for j in range(len(R)) if abs(R[j][1])>=1 and R[j][0]<=14]
    rl=rl[::max(1,len(rl)//80)]; FEST=np.zeros((H,W),np.float32); TEX=np.zeros((H,W),np.float32)
    for j in rl:
        FEST+=cv2.absdiff(F[j],F[j+1]).max(axis=2)<9; TEX+=cv2.absdiff(cv2.dilate(F[j],E3),cv2.erode(F[j],E3)).max(axis=2)>20
    FEST_R=FEST.copy(); FEST=((FEST>.8*len(rl))&(TEX>.8*len(rl))).astype(np.uint8)
    FEST=cv2.morphologyEx(FEST,cv2.MORPH_OPEN,np.ones((2,2),np.uint8)); KERN=((FEST_R>.96*len(rl))&(TEX>.5*len(rl))).astype(np.uint8); KERN=cv2.dilate(KERN,E3); FEST=cv2.dilate(FEST,np.ones((9,9),np.uint8))
    for y in range(H):              # ganze Zeilen einer Leiste, erkennbar an mehreren festen Zeichen
        if FEST[y].mean()>.3: FEST[y]=KERN[y]=1
    LO,LU=[int(float(x)*H/100) for x in (sys.argv[3] if len(sys.argv)>3 else '0,7.6').split(',')]; FEST[:LU]=KERN[LO:LU]=1
    NAHE=cv2.dilate(FEST,np.ones((25,25),np.uint8))>0; FEST=FEST>0; KERN=KERN>0; ZEILE=np.arange(H)[:,None]
    funde=[]
    def gruppe(m):
        m=m.copy(); m[:3]=m[-3:]=0; n,_,st,mi=cv2.connectedComponentsWithStats(cv2.dilate(m.astype(np.uint8),np.ones((7,7),np.uint8)),connectivity=8)
        r=[]
        for k in range(1,n):
            x,y,w,h=st[k][:4]; z=int(m[y:y+h,x:x+w].sum())
            if z>=FL and w>=12 and h>=12: r.append((z,x+w//2,y+h//2,w,h))
        return max(r) if r else None
    for i in range(1,len(F)-1):
        if R[i-1][0]>14: continue        # Rollweg nicht bestimmbar (Sprung, Seitenwechsel)
        B=F[i]; a=i-1; da=R[a][1]        # Punkt y in B liegt in Bild a bei y+da
        Am=schieb(F[a],da); fA0=fehlt(F[a],i)>SCHW; fAm=fehlt(Am,i)>SCHW
        if fA0.sum()<FL and fAm.sum()<FL: continue
        tex=cv2.blur((cv2.absdiff(cv2.dilate(B,E3),cv2.erode(B,E3)).max(axis=2)>20).astype(np.float32),(9,9))>.12
        fund=None
        for h in range(1,MAX+1):
            if i+h>=len(F) or max(R[j][0] for j in range(i,i+h))>14: break
            d=sum(R[j][1] for j in range(i,i+h)); c=i+h
            # fester Teil: vorher und nachher an derselben Stelle, jetzt weg, und nicht nur zufällig gleicher rollender Inhalt
            f=fA0&(fehlt(F[a],c)<9) if abs(da)+abs(d)>6 or da==d==0 else np.zeros((H,W),bool)
            if a>0: f=f&(fehlt(F[a],a-1)<9)      # davor und danach ruhig, also nicht gerade in Bewegung
            if c+1<len(F): f=f&(fehlt(F[a],c+1)<9)
            if (fehlt(F[a],c)[LO:LU]>SCHW).sum()>20: f[:LU]=False   # Leiste schiebt sich gerade seitlich oder wechselt die Markierung
            f&=KERN&~((fehlt(B,a,da)<=SCHW)&(fehlt(B,c,-d)<=SCHW))
            # rollender Inhalt: mitgewandert vorher und nachher gleich, jetzt weg, und nicht von einem festen Teil verdeckt
            g=fAm&~NAHE&(fehlt(Am,c,-d)<9)&~(((fehlt(B,a)<=SCHW)|(fehlt(B,c)<=SCHW))&tex)
            rand=int(H*.03); g&=(ZEILE+da<H-rand)&(ZEILE-d<H-rand)&(ZEILE<H-rand)&(ZEILE+da>LU+4)&(ZEILE-d>LU+4)   # am Rand noch nicht oder nicht mehr zu sehen
            for w,m in (('fester Teil',f),('rollender Inhalt',g)):
                z=gruppe(m)
                if z and (not fund or z[0]>fund[2]): fund=(i,h,z[0],z[2],z[1],w,z[3],z[4])
            if fund: break
        if fund: funde.append(fund)
    # je Fundstelle ein Bild mit vorher, während, nachher
    for f in funde:
        b=[]
        if len(alle)<40:
            b=[F[j].copy() for j in (f[0]-1,f[0],min(len(F)-1,f[0]+f[1]))]; cv2.rectangle(b[1],(int(f[4]-f[6]//2-4),int(f[3]-f[7]//2-4)),(int(f[4]+f[6]//2+4),int(f[3]+f[7]//2+4)),(0,0,255),2)
        if not any(a[0]==N[f[0]] for a in alle): alle.append((N[f[0]],f[1],f[2],f[4]*100//W,f[3]*100//H,f[5],b))
    info.append((max(abs(r[1]) for r in R)*100//H,sum(r[0]>14 for r in R),int(LU*100/H)))
for F,N in abschnitte(): auswerten(F,N)
name=os.path.basename(q.rstrip('/'))
if not info: print(name,'zu wenige verschiedene Bilder:',versch); sys.exit(2)
print(f'{name}: {zahl} Bilder, {versch} verschiedene, größter Rollweg je Bild {max(i[0] for i in info)} % der Höhe, nicht vergleichbar {sum(i[1] for i in info)}')
alle.sort(key=lambda a:a[5]!='fester Teil') # feste Teile zuerst, nur sie zählen als echter Fund
for a in alle[:20]: print(f'  FLIMMERN bei {a[0]}, {a[1]} Bild(er) lang, {a[2]} Punkte bei x {a[3]} % y {a[4]} %, {a[5]}')
if aus and alle:
    os.makedirs(aus,exist_ok=True)
    for a in alle[:20]:
        if a[6]: cv2.imwrite(f'{aus}/{name}-{a[0].split(".j")[0]}.jpg',np.hstack(a[6]))
print('  Ergebnis:',len(alle),'Fundstellen'); sys.exit(1 if alle else 0)
