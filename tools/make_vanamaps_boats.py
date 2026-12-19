"""Builds boats.lua for the VanaMaps addon: where a ferry, barge or airship is on its zone's map. Its way is in the zone's
own file (the type 6 chunks: points of a curve), and the map has that way drawn on it, but by hand: the same turns at other
lengths. So the line on the picture is traced between the places that can be told on both, and each bit of the way is matched
to its bit of the line.
   python tools/make_vanamaps_boats.py "<FINAL FANTASY XI folder>" [folder for pictures to check the traces by]
Needs numpy and Pillow."""
import heapq, io, os, struct, sys
import numpy as np
from PIL import Image, ImageDraw
ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
GAME = sys.argv[1]
TABLES={}
def path(i):
    for n in range(1,10):
        s='' if n==1 else str(n); d=GAME if n==1 else os.path.join(GAME,'ROM'+s)
        if n not in TABLES:
            try:TABLES[n]=(open(os.path.join(d,'VTABLE%s.DAT'%s),'rb').read(),open(os.path.join(d,'FTABLE%s.DAT'%s),'rb').read())
            except OSError:TABLES[n]=None
        t=TABLES[n]
        if t and i<len(t[0]) and t[0][i]==n:
            w=struct.unpack_from('<H',t[1],i*2)[0]
            return os.path.join(GAME,'ROM'+s,str(w>>7),str(w&127)+'.DAT')
def chunks(b):
    o=0
    while o+8<=len(b):
        w=struct.unpack_from('<I',b,o+4)[0]; t=w&0x7f; n=((w>>7)&0x7ffff)*16
        yield o,b[o:o+4],t,n
        if n==0:break
        o+=n
# each zone's map file
F={1:0x14C0+432,3:0x14C0+433,46:0xD02F,58:0xD02F+31,59:0xD02F+32,220:0x14C0+158,221:0x14C0+159,223:0x14C0+160,224:0x14C0+161,225:0x14C0+162,226:0x14C0+368}
SAME={47:46,227:220,228:221} # the same way and map as another
def img(z):
    b=open(path(F[z]),'rb').read()
    o=[o for o,nm,t,n in chunks(b) if t==0x20][0]+16
    body=o+17+40
    if b[o]==0xA1:
        hdr=b'DDS '+struct.pack('<7I',124,0x81007,512,512,262144,0,0)+b'\0'*44+struct.pack('<2I4s5I',32,4,b'DXT3',0,0,0,0,0)+struct.pack('<5I',0x1000,0,0,0,0)
        return Image.open(io.BytesIO(hdr+b[body+12:body+12+262144])).convert('RGB')
    body+=4; pal=b[body:body+1024]; im=Image.frombytes('P',(512,512),b[body+1024:body+1024+262144])
    im.putpalette([pal[i*4+k] for i in range(256) for k in(2,1,0)]); return im.convert('RGB').transpose(Image.FLIP_TOP_BOTTOM)
def routes(z):
    b=open(path(100+z),'rb').read(); R={}
    for o,nm,t,n in chunks(b):
        if t==6:
            d=b[o+16:o+n]; c=struct.unpack_from('<I',d,16)[0]&0xff
            r=[struct.unpack_from('<3f',d,32+48*i) for i in range(c)]
            R[nm.decode()]=r+[struct.unpack_from('<3f',d,32+48*(c-1)+16)]
    return R
# the curve the game rides through a path's points, and where along the points each step of it is
def catmull(P,n=12):
    P=np.array(P); out=[P[0]]; own=[0.]
    for i in range(len(P)-1):
        a,b=P[i],P[i+1]; p=P[i-1] if i else 2*a-b; q=P[i+2] if i+2<len(P) else 2*b-a
        for k in range(1,n+1):
            t=k/n; out.append(.5*((2*a)+(b-p)*t+(2*p-5*a+4*b-q)*t*t+(3*a-p-3*b+q)*t**3)); own.append(i+t)
    return np.array(out),np.array(own)
# how dear a step over each spot of the map is: cheap where the picture is darker than what's round it, as its lines are
def cost(z):
    a=np.asarray(img(z)).astype(float).mean(2)
    b=np.asarray(img(z).resize((64,64),Image.BOX).resize((512,512),Image.BILINEAR)).astype(float).mean(2)
    d=np.clip((b-a)/60,0,1); return (0.03 if z in(1,3) else 0.5)+(1-d)**3
# the cheapest way from a to b: along the drawn line
def wire(C,a,b):
    a=tuple(int(round(v)) for v in a); b=tuple(int(round(v)) for v in b); D={a:0}; prev={}; H=[(0,a)]
    while H:
        d,p=heapq.heappop(H)
        if p==b: break
        if d>D[p]: continue
        for dx in(-1,0,1):
            for dy in(-1,0,1):
                q=(p[0]+dx,p[1]+dy)
                if (dx or dy) and 0<=q[0]<512 and 0<=q[1]<512:
                    e=d+C[q[1],q[0]]*(dx*dx+dy*dy)**.5
                    if e<D.get(q,1e9): D[q]=e; prev[q]=p; heapq.heappush(H,(e,q))
    r=[b]
    while r[-1]!=a: r.append(prev[r[-1]])
    return np.array(r[::-1],float)
def smooth(P,w=2):
    if len(P)<2*w+1: return P
    Q=P.copy()
    for i in range(1,len(P)-1):
        k=min(w,i,len(P)-1-i); Q[i]=P[i-k:i+k+1].mean(0)
    return Q
def arc(P): return np.r_[0,np.cumsum(np.hypot(*np.diff(P,axis=0).T))]
def at(P,s,f): return np.array([np.interp(f*s[-1],s,P[:,0]),np.interp(f*s[-1],s,P[:,1])])
# The places a person can tell on both: { the path's point (-1 the last), the spot on the map (of its 512 units) }.
# A1 and A3 turn a spot of an enlarged cut of the map, as they were read off, into the map's own.
A1=lambda x,y:(150+x/6,130+y/6)
A3=lambda x,y:(80+x/4,110+y/4)
S,A,B,Cc,D,Ce,E,N=A1(805,1345),A1(878,1078),A1(735,1092),A1(567,745),A1(553,690),A1(355,640),A1(620,580),A1(245,125)
H,F3,G=A3(163,120),A3(252,322),A3(345,225); W=A3(95,215); En=A3(1185,1290); En2=A3(1212,1262)
LM={1:{'c000':[(0,S),(4.5,A),(8.5,B),(21,A1(380,1090)),(24,A1(310,1125)),(29.5,A1(270,1080)),(40.5,A1(370,885)),(44,A1(450,878)),(49,Cc),(51,D),(-1,Ce)],
 'c001':[(0,S),(4.5,A),(8,B),(12,A1(675,1045)),(18,A1(688,1000)),(22,A1(668,965)),(26,A1(685,935)),(30,A1(640,915)),(37,A1(535,998)),(39.5,A1(497,965)),(46.5,A1(608,840)),(51.5,Cc),(53,D),(-1,Ce)],
 'c002':[(0,S),(4,A),(23.5,E),(-1,N)],'c003':[(0,N),(14.8,E),(20,D),(-1,Ce)]},
 3:{'c000':[(0,H),(1,W),(3,F3),(5,A3(330,430)),(7,A3(290,540)),(12,A3(363,800)),(19,A3(265,1040)),(22,A3(350,1135)),(25.5,A3(442,1010)),(32,A3(383,560)),(34,A3(403,370)),(37,G),(-1,H)],
 'c001':[(0,H),(1,W),(2.3,F3),(7.5,A3(900,483)),(10,A3(1150,450)),(15,A3(1430,430)),(18,A3(1468,380)),(30.5,A3(1230,285)),(47.5,A3(930,412)),(53,A3(640,188)),(56,G),(-1,H)],
 'c002':[(0,H),(1,W),(3,F3),(10,A3(845,835)),(-1,En)],
 'c003':[(0,En2),(8,A3(1030,1060)),(12,A3(1030,880)),(21,A3(650,385)),(24.2,G),(-1,H)]}}
def single(*p): return {'c000':[(0,p[0])]+list(p[1:-1])+[(-1,p[-1])]}
sel,mh=(155,244),(401,290)
LM[220]=single(mh,sel); LM[221]=single(sel,mh)
LM[46]=single((63,289),(466,273))
LM[58]=single((387,295),(257,176)); LM[59]=single((257,176),(387,295))
LM[223]=single((183,162),(285,203)); LM[224]=single((285,203),(224,310)); LM[225]=single((285,203),(344,323)); LM[226]=single((285,203),(413,363))
# spots a dotted line goes through, to keep the trace on it
VIA={220:[(407,310),(310,374),(190,373),(170,369),(152,360),(138,345),(130,325),(131,303),(138,282),(147,262)],46:[(120,312),(190,352),(270,366),(400,355),(455,310)],58:[(386,280),(380,262),(370,250),(356,241),(310,242),(264,213)],59:[(367,236),(310,211),(264,203)],223:[(235,171)],224:[(274,211),(262,222),(250,237),(237,262)],225:[(334,260)],226:[(355,250),(398,320)]}
VIA[59]=VIA[59][::-1]; VIA[221]=VIA[220][::-1]
# a zone's routes, as rows of: the zone's x and y, the map's x and y, how far the drawn line is turned from the real one
def build(z):
    C=cost(z); R=routes(z); out={}; assert set(R)==set(LM[z]),(z,list(R))
    for k in sorted(R):
        w,own=catmull([(p[0],p[2]) for p in R[k]]); n=len(R[k])-1; lm=LM[z][k]; rows=[]
        for (i0,a),(i1,b) in zip(lm,lm[1:]):
            if i1==-1: i1=n
            pts=[a]+(VIA.get(z,[]) if len(lm)==2 else [])+[b]
            m=np.concatenate([wire(C,p,q)[(1 if j else 0):] for j,(p,q) in enumerate(zip(pts,pts[1:]))]); m=smooth(m); sm=arc(m)
            j0,j1=np.argmin(abs(own-i0)),np.argmin(abs(own-i1)); ww=w[j0:j1+1]; sw=arc(ww)
            rows+= [(*p,*at(m,sm,s/sw[-1])) for p,s in zip(ww,sw)][(1 if rows else 0):]
        P=np.array(rows); sm=arc(P[:,2:]); u=sm+1e-6*np.arange(len(sm)); h=5 if z in(1,3) else 12
        g=np.arange(0,u[-1],.5); Q=np.array([np.interp(g,u,P[:,i]) for i in range(4)]).T
        lo=np.clip(np.arange(len(g))-2*h,0,len(g)-1); hi=np.clip(np.arange(len(g))+2*h,0,len(g)-1); dl=Q[hi]-Q[lo]
        c=np.unwrap(np.arctan2(-dl[:,3],dl[:,2])-np.arctan2(dl[:,1],dl[:,0])); c-=2*np.pi*round(np.median(c)/2/np.pi)
        n2=4*h; kern=np.exp(-.5*(np.arange(-n2,n2+1)/(n2/2.5))**2); kern/=kern.sum(); c=np.convolve(np.pad(c,n2,'edge'),kern,'valid'); e=min(16,len(g)//4); c[:e]=c[e]; c[-e:]=c[-e-1]
        out[k]=np.c_[P,np.interp(u,g,c)]
    return out
# as few rows as keep within ew yalms and em map units
def simp(P,ew,em):
    keep=[0,len(P)-1]
    def rec(a,b):
        if b-a<2: return
        sg=P[a:b+1]; d=P[b]-P[a]; L=(d[:2]**2).sum() or 1
        t=np.clip(((sg[:,:2]-P[a,:2])@d[:2])/L,0,1)[:,None]; e=sg-(P[a]+t*d)
        err=np.maximum(np.hypot(e[:,0],e[:,1])/ew,np.maximum(np.hypot(e[:,2],e[:,3])/em,abs(e[:,4])/.08)); i=int(err.argmax())
        if err[i]>1: keep.append(a+i); rec(a,a+i); rec(a+i,b)
    rec(0,len(P)-1); return P[sorted(keep)]

T={z:{k:simp(v,3 if z in(1,3) else 10,0.5) for k,v in build(z).items()} for z in sorted(LM)}
for z,o in SAME.items():
    a,b=routes(z),routes(o); assert all(np.allclose(a[k],b[k]) for k in b),z
out=["-- Where a ferry, barge or airship is on its zone's map: each way it goes, as rows of the zone's x and y, the map's x and",
     "-- y (of its 512 units) and how far the line drawn there is turned from the real way (radians, anticlockwise). Generated",
     "-- by tools/make_vanamaps_boats.py from the zones' and maps' own files.",'local R = {}']
for z in T:
    out.append('R[%d] = {'%z)
    for k in sorted(T[z]):
        rows=['%.0f,%.0f,%.1f,%.1f,%.2f'%tuple(r) for r in T[z][k]]
        out.append('    {'); out+=['        '+', '.join(rows[i:i+5])+',' for i in range(0,len(rows),5)]; out.append('    },')
    out.append('}')
out+=[', '.join('R[%d]'%z for z in SAME)+' = '+', '.join('R[%d]'%o for o in SAME.values()),'return R','']
open(os.path.join(ROOT,'addons','vanacore','vanamaps','boats.lua'),'w').write('\n'.join(out))
print('boats.lua written:',{z:[len(v) for v in r.values()] for z,r in T.items()})
if len(sys.argv)>2:
    for z in T:
        im=img(z).resize((1536,1536)); d=ImageDraw.Draw(im)
        for v,c in zip(T[z].values(),('red','blue','magenta','cyan')): d.line([((p[2]+.5)*3,(p[3]+.5)*3) for p in v],fill=c)
        im.save(os.path.join(sys.argv[2],'boats%d.png'%z))
