# Lädt Herunterziehen neu (soll: frisch 1, am Seitenende 0, Mitte 0, nach Ausflug 1)? Und: blendet die Anrede einmal ein? ende.py <Ergebnisordner>
import sys,re,glob
d=sys.argv[1]; s=lambda x:sum(float(a)*b for a,b in zip(x.split(':'),(3600,60,1)))
m=[l for l in open(d+'/messung.txt',encoding='utf-8',errors='replace')]; L=[s(l.split()[0]) for l in m if re.match(r'[\d:.]+ /seite\.html',l)]
soll={'frisch':1,'am Seitenende':0,'Mitte':0,'nach Ausflug':1}
for f in glob.glob(d+'/notiz-*-e.txt'):
    st=None
    for l in open(f,encoding='utf-8'):
        if ' ZIEHEN ENDE ' in l:
            n=l.split('ENDE ')[1].strip(); k=sum(st-1<=a<=s(l.split()[0])+1 for a in L); print('ok  ' if (k>0)==(soll[n]>0) else 'FEHL',n,'neu geladen:',k)
        elif ' ZIEHEN ' in l: st=s(l.split()[0])
a=[l.split('ANREDE ')[1].split()[0] for l in m if 'ANREDE ' in l]; print('ok  ' if a and set(a)=={'1'} else 'FEHL','Anrede eingeblendet:',{x:a.count(x) for x in set(a)})
# PR 115: Satz zwischen den Orten (28 px oben, 12 px unten), Fragen bei Familie in der ihr-Form, beim Einzelgast mit Begleitung in der du-Form
S={'Ende_ihr|Rede_ihr|Beitrag_ihr|findet_ihr','Ende_Begleitung|Rede_du|Beitrag_du|findet_du'}; t=[l.split('TEXTE ')[1].split() for l in m if 'TEXTE ' in l]
if t: print('ok  ' if {x[1] for x in t}==S and all(x[0]=='28/12' for x in t) else 'FEHL','Texte PR 115:',sorted({' '.join(x) for x in t}))
# PR 116: Karte oben 34, Ende Geschenke 56, Countdown zum Rand 16/16, erster Ort 12, Zeilenhöhe 1,2
b=[l.split('ABSTAND ')[1].split()[0] for l in m if 'ABSTAND ' in l]
if b:
    soll=[34,56,16,16,12,1.2]; gut=all(len(x.split('/'))==6 and all(abs(float(v)-z)<=(1 if z>2 else .02) for v,z in zip(x.split('/'),soll)) for x in b); print('ok  ' if gut else 'FEHL','Abstände PR 116:',{x:b.count(x) for x in set(b)})
