import sys,glob,os
from PIL import Image,ImageDraw
# blatt.py <muster> <ziel> [spalten]
fs=sorted(sum([glob.glob('/tmp/it/erg/'+m) for m in sys.argv[1].split(',')],[])); S=int(sys.argv[3]) if len(sys.argv)>3 else 8; w=230;h=520
b=Image.new('RGB',(S*w,-(-len(fs)//S)*h),'white');d=ImageDraw.Draw(b)
for i,f in enumerate(fs):
    k=Image.open(f).convert('RGB'); k.thumbnail((w-6,h-20)); x,y=i%S*w,i//S*h; b.paste(k,(x,y+16)); d.text((x+2,y+2),os.path.basename(f)[5:-4],fill='red')
b.save(sys.argv[2]); print(len(fs),b.size)
