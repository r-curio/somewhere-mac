"""1A redrawn: an archive box in its own lid, with sheets settling into it. Run: python3 draw_fall.py"""
import json,math
from iso import iso
INK,FINE,HAIR='#1D3557','#8C9BB0','#BCC6D2'
W,T1,T2,T3,T4='#FFFFFF','#FAFBFC','#F3F5F8','#E8ECF1','#DCE2E9'
RED,RED_L,RED_D='#D8402A','#E4644F','#B8321F'
TYPE=json.load(open('letterforms.json'))
o,B,defs=[],[],[]
def pts(P,close=True): return 'M'+'L'.join('%.2f %.2f'%p for p in P)+('Z' if close else '')
def shape(P3,fill='none',stroke=INK,w=1,close=True):
    P=[iso(*p) for p in P3]; B.extend(P)
    s=f'stroke="{stroke}" stroke-width="{w}" stroke-linejoin="round" stroke-linecap="round"' if stroke else ''
    o.append(f'<path d="{pts(P,close)}" fill="{fill}" {s}/>')
def line(*P,stroke=INK,w=1): shape(P,stroke=stroke,w=w,close=False)
def rr(u,v,U,V,r,n=6):
    q=[]
    for cx,cy,a in((U-r,v+r,-90),(U-r,V-r,0),(u+r,V-r,90),(u+r,v+r,180)):
        q+=[(cx+r*math.cos(math.radians(a+90*i/n)),cy+r*math.sin(math.radians(a+90*i/n))) for i in range(n+1)]
    return q

class Sheet:
    """Paper, w*h, curled like a cylinder across direction phi: turns from a0 to a1 degrees, with an optional s-wave."""
    def __init__(s,c,w,h,yaw=0,tilt=0,roll=0,phi=0,a0=0,a1=0,wave=0):
        s.c,s.w,s.h,s.rot,s.f=c,w,h,(yaw,tilt,roll),(math.cos(math.radians(phi)),math.sin(math.radians(phi)))
        s.R=(abs(w*s.f[0])+abs(h*s.f[1]))/2; N=200; s.N=N; ds=2*s.R/N; a=n=0; s.tab=[(0,0)]; s.ang=[]
        for i in range(N):
            t=(i+.5)/N; th=math.radians(a0+(a1-a0)*t+wave*math.sin(2*math.pi*t)); s.ang.append(th); a+=math.cos(th)*ds; n+=math.sin(th)*ds; s.tab.append((a,n))
        m=s.tab[N//2]; s.tab=[(p-m[0],q-m[1]) for p,q in s.tab]
    def turn(s,v):
        x,y,z=v; yw,ti,ro=map(math.radians,s.rot)
        x,z=x*math.cos(ro)+z*math.sin(ro),-x*math.sin(ro)+z*math.cos(ro)
        y,z=y*math.cos(ti)+z*math.sin(ti),-y*math.sin(ti)+z*math.cos(ti)
        return x*math.cos(yw)-y*math.sin(yw),x*math.sin(yw)+y*math.cos(yw),z
    def __call__(s,u,v):
        u,v=u-s.w/2,v-s.h/2; c,k=s.f; p,q=u*c+v*k,-u*k+v*c
        i=min(max((p+s.R)/(2*s.R),0),1)*s.N; j=min(int(i),s.N-1); t=i-j
        a=s.tab[j][0]*(1-t)+s.tab[j+1][0]*t; n=s.tab[j][1]*(1-t)+s.tab[j+1][1]*t
        x,y,z=s.turn((a*c-q*k,a*k+q*c,n)); return s.c[0]+x,s.c[1]+y,s.c[2]+z
    def path(s,P,close=True):
        q=[]; P=list(P)+([P[0]] if close else [])
        for (a,b),(c,d) in zip(P,P[1:]):
            m=max(1,int(math.hypot(c-a,d-b)/4)); q+=[s(a+(c-a)*i/m,b+(d-b)*i/m) for i in range(m)]
        return q+([] if close else [s(*P[-1])])
    def draw(s,P,fill='none',stroke=INK,w=1,close=True): shape(s.path(P,close),fill,stroke,w,close)
    def paper(s,r=1.5,lo='#E1E7EE',hi=W):
        # shade follows the curl: lines of equal shade are the straight rulings of the cylinder
        c,k=s.f; g=len(defs); d=s.turn((-k,c,0)); d=iso(*d); L=math.hypot(*d); nx,ny=-d[1]/L,d[0]/L
        A=iso(*s(s.w/2-c*s.R,s.h/2-k*s.R)); E=iso(*s(s.w/2+c*s.R,s.h/2+k*s.R)); D=(E[0]-A[0])*nx+(E[1]-A[1])*ny
        def lit(th):
            x,y,z=s.turn((-math.sin(th)*c,-math.sin(th)*k,math.cos(th))); return max(0,min(1,(x*-.15+y*.3+z*.94-.45)/.5))
        mix=lambda t:'#'+''.join('%02X'%round(int(lo[i:i+2],16)*(1-t)+int(hi[i:i+2],16)*t) for i in(1,3,5))
        st=''
        for i in range(0,9):
            j=min(int(i/8*s.N),s.N-1); p=s.tab[j]; P=iso(*s(s.w/2+c*s.R*(i/4-1),s.h/2+k*s.R*(i/4-1)))
            off=((P[0]-A[0])*nx+(P[1]-A[1])*ny)/D; st+=f'<stop offset="{off:.3f}" stop-color="{mix(lit(s.ang[j]))}"/>'
        defs.append(f'<linearGradient id="g{g}" gradientUnits="userSpaceOnUse" x1="{A[0]:.2f}" y1="{A[1]:.2f}" x2="{A[0]+nx*D:.2f}" y2="{A[1]+ny*D:.2f}">{st}</linearGradient>')
        s.draw(rr(0,0,s.w,s.h,r,3),f'url(#g{g})')
    def text(s,t,x,y,size,fill=INK,center=False):
        G=TYPE[t]; k=size/100
        if center:
            X=[p[0] for c in G for p in c];Y=[p[1] for c in G for p in c]; x-=(min(X)+max(X))/2*k; y-=(min(Y)+max(Y))/2*k
        d=''
        for c in G: d+=pts([iso(*s(x+p[0]*k,y+p[1]*k)) for p in c])
        o.append(f'<path d="{d}" fill="{fill}" fill-rule="nonzero"/>')

def chair(s,x,y,k):
    """Rietveld's Zig-Zag chair, projected onto a print."""
    wd=37; m=lambda a,b,z:(x+k*((a-b)*.866),y+k*((a+b)*.42-z))
    top=[(-5,74),(0,43),(37,43),(0,2.6),(37,2.6)]; t=2.6
    side=[(-5,74),(-2.2,74),(2.6,43),(40,43),(40,41.4),(5.2,2.6),(38,2.6),(38,0),(-1,0),(-1,2),(33.5,40.4),(-.4,40.4)]
    f=lambda P,c:s.draw([m(*p) for p in P],c,None)
    f([(-1,0,2.6),(38,0,2.6),(38,wd,2.6),(-1,wd,2.6)],RED_L)
    f([(38,0,0),(38,0,2.6),(38,wd,2.6),(38,wd,0)],RED)
    f([(40,0,41.4),(5.2,0,2.6),(5.2,wd,2.6),(40,wd,41.4)],RED_D)
    f([(-2.2,0,74),(2.6,0,43),(2.6,wd,43),(-2.2,wd,74)],RED)
    f([(-5,0,74),(-2.2,0,74),(-2.2,wd,74),(-5,wd,74)],RED_L)
    f([(2.6,0,43),(40,0,43),(40,wd,43),(2.6,wd,43)],RED_L)
    f([(40,0,41.4),(40,0,43),(40,wd,43),(40,wd,41.4)],RED)
    f([(a,wd,z) for a,z in side],RED_D)

def tray_back(x,y,z,X,Y,Z,t,floor=T1):
    shape([(x+t,y+t,z),(x+t,Y-t,z),(x+t,Y-t,Z),(x+t,y+t,Z)],T3); shape([(x+t,y+t,z),(X-t,y+t,z),(X-t,y+t,Z),(x+t,y+t,Z)],T2)
    shape([(x+t,y+t,z),(X-t,y+t,z),(X-t,Y-t,z),(x+t,Y-t,z)],floor)
    shape([(x,Y,Z),(x,y,Z),(X,y,Z),(X-t,y+t,Z),(x+t,y+t,Z),(x+t,Y-t,Z)],W)
def tray_front(x,y,z,X,Y,Z,t,notch=None):
    shape([(x,Y,z),(X,Y,z),(X,Y,Z),(x,Y,Z)],T1)
    if not notch:
        shape([(X,y,z),(X,Y,z),(X,Y,Z),(X,y,Z)],T3); shape([(X,y,Z),(X,Y,Z),(x,Y,Z),(x+t,Y-t,Z),(X-t,Y-t,Z),(X-t,y+t,Z)],W); return
    a,b=(y+Y)/2-notch,(y+Y)/2+notch; dp,r=13,6
    arc=[(a,Z)]+[(a+r-r*math.cos(math.radians(i*15)),Z-dp+r-r*math.sin(math.radians(i*15))) for i in range(7)]
    arc+=[(b-r+r*math.sin(math.radians(i*15)),Z-dp+r-r*math.cos(math.radians(i*15))) for i in range(7)]+[(b,Z)]
    shape([(X,p,q) for p,q in arc]+[(X-t,p,q) for p,q in arc[::-1]],T2)
    shape([(X,y,z),(X,Y,z),(X,Y,Z)]+[(X,p,q) for p,q in arc[::-1]]+[(X,y,Z)],T3)
    shape([(X,b,Z),(X,Y,Z),(x,Y,Z),(x+t,Y-t,Z),(X-t,Y-t,Z),(X-t,b,Z)],W)
    shape([(X,y,Z),(X,a,Z),(X-t,a,Z),(X-t,y+t,Z)],W)

X,Y,H,t,g,LZ=196,148,60,4.5,6,20
L=(-g-t,-g-t,-3,X+g+t,Y+g+t,LZ,t)
tray_back(*L,floor=T3); tray_back(0,0,0,X,Y,H,t)
for c,w,h,yw in(((98,75,12),164,118,-1),((104,74,18),150,112,4),((98,78,24),152,104,-4),((108,80,29),128,98,2.5)): Sheet(c,w,h,yw).paper(r=.8)
# a striped fabric swatch, cut with pinking shears, on top of the pile
SW,SH=78,62; q=Sheet((124,92,30),SW,SH,-9); z=1.5; e=[]
for i in range(26): e+=[(i*SW/26,0),((i+.5)*SW/26,z)]
for i in range(20): e+=[(SW,i*SH/20),(SW-z,(i+.5)*SH/20)]
for i in range(26): e+=[(SW-i*SW/26,SH),(SW-(i+.5)*SW/26,SH-z)]
for i in range(20): e+=[(0,SH-i*SH/20),(z,SH-(i+.5)*SH/20)]
q.draw(e,T3,INK,.7)
for i in range(6):
    x=8+i*11.4; q.draw([(x,z+.6),(x+4.6,z+.6),(x+4.6,SH-z-.6),(x,SH-z-.6)],INK,None); q.draw([(x+7.6,z+.6),(x+7.6,SH-z-.6)],stroke=FINE,w=.7,close=False)
# quote, sliding in over the back rim
s=Sheet((80,54,84),126,84,-5,15,-10,24,-27,21); s.paper(); s.text('Less, but',14,33,19); s.text('better',14,54,19); s.text('Dieter Rams',14.5,71,7.5,FINE)
tray_front(0,0,0,X,Y,H,t,notch=21)
line((5,Y,H-5),(X-5,Y,H-5),stroke=HAIR,w=.8)
# label holder
f=lambda u,v:(X/2-32+u,Y,H-15-v)
shape([f(*p) for p in rr(0,0,64,22,3)],W); shape([f(*p) for p in rr(10,3.5,54,18.5,1)],W,w=.8)
for u in(5,59): shape([f(u+1.7*math.cos(a/8*math.pi),11+1.7*math.sin(a/8*math.pi)) for a in range(16)],T4,w=.8)
G=TYPE['Somewhere']; o.append('<path d="'+''.join(pts([iso(*f(12.3+p[0]*.08,13.9+p[1]*.08)) for p in c]) for c in G)+f'" fill="{INK}"/>')
tray_front(*L)
# print of the chair
def up(sx,sy,z):
    d,e=sx/.8660254,2*(sy+z); return ((e+d)/2,(e-d)/2,z)
cx,cy=iso(X/2,Y/2,0)
s=Sheet(up(cx+92,cy-206,200),98,120,-30,27,15,62,-34,24); s.paper()
s.draw([(7,7),(91,7),(91,98),(7,98)],T3,None); s.draw([(7,69),(91,69),(91,98),(7,98)],T4,None); chair(s,47,71,.68)
# the 念 print
s=Sheet(up(cx-62,cy-276,320),88,112,-57,33,-16,118,32,-34); s.paper(); s.text('念',44,55,58,center=True)
x0,y0=min(p[0] for p in B)-4,min(p[1] for p in B)-4; w,h=max(p[0] for p in B)-x0+4,max(p[1] for p in B)-y0+4
open('box-a2-settling.svg','w').write(f'<svg xmlns="http://www.w3.org/2000/svg" width="{w:.0f}" height="{h:.0f}" viewBox="{x0:.1f} {y0:.1f} {w:.1f} {h:.1f}">\n<defs>{"".join(defs)}</defs>\n'+'\n'.join(o)+'\n</svg>\n'); print(round(w),round(h))
