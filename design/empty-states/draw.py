"""Draws the isometric line illustrations for Somewhere's empty states. Run: python3 draw.py"""
from iso import *

# 1 archive box
d=D()
def stack():
    for i in range(3): d.poly(rect(flat(22+i*3,20-i*2,10+i*5),0,0,150,104),W)
tray(d,0,0,0,200,150,62,7,stack)
f=lambda u,v:(62+u,150,44-v)
d.poly(rect(f,0,0,76,26),W); d.line(f(10,13),f(50,13),stroke=SOFT,w=1.6)
for cx,cy in((35,30),(165,30),(35,120)): d.line((cx,cy,66),(cx,cy,290),stroke=SOFT,w=1,extra='stroke-dasharray="2 5"')
page(d,flat(28,28,108),140,94); quote(d,flat(34,34,188),128,88); photo(d,flat(24,24,276),150,100)
d.save('archive-box')

# 4 keycaps
d=D()
def hull(p):
    p=sorted(set((round(a,2),round(b,2)) for a,b in p))
    def h(q):
        o=[]
        for c in q:
            while len(o)>1 and (o[-1][0]-o[-2][0])*(c[1]-o[-2][1])-(o[-1][1]-o[-2][1])*(c[0]-o[-2][0])<=0:o.pop()
            o.append(c)
        return o[:-1]
    return h(p)+h(p[::-1])
def key(x,y,z,s=118,h=44,top=W,side=P2,ink=INK):
    b=rrect(flat(x,y,z),0,0,s,s,16);t=rrect(flat(x,y,z+h),11,9,s-11,s-13,15)
    H=hull([iso(*p) for p in b+t]);d.b+=H
    d.o.append(f'<path d="M{"L".join("%.1f %.1f"%p for p in H)}Z" fill="{side}" stroke="{INK}" stroke-width="1.4" stroke-linejoin="round"/>')
    # shaded right-hand side
    d.poly([(x+s-4,y+s-5,z),(x+s,y+15,z),(x+s-11,y+24,z+h),(x+s-15,y+s-17,z+h)],P3 if top==W else '#142742','none')
    d.line((x+s-5,y+s-5,z),(x+s-15,y+s-17,z+h),stroke=SOFT,w=1)
    d.poly(t,top); d.poly(rrect(flat(x,y,z+h),19,17,s-19,s-21,11),'none',SOFT if top==W else '#4A6C94',1)
    return flat(x+s/2,y+s/2-2,z+h)
g=key(0,0,0)
k=dict(w=4.5)
d.line(g(-22,-15),g(-8,-15),g(8,15),g(22,15),**k); d.line(g(6,-15),g(22,-15),**k)
g=key(134,0,0)
for a,b,st in((-1,-1,90),(1,-1,180),(1,1,270),(-1,1,0)):
    d.line(*(lambda c:[g(8*a,8*b)] and c)(circ(g,15*a,15*b,7,st,st+270)),**k)
d.poly(rect(g,-8,-8,8,8),'none',**k)
for a,b in((-1,-1),(1,-1),(1,1),(-1,1)): d.line(g(8*a,8*b),g(15*a,8*b),**k); d.line(g(8*a,8*b),g(8*a,15*b),**k)
g=key(268,0,-14,top=INK,side='#2B4A73')
d.line(g(12,9),g(-18,9),g(7,-22),g(7,22),stroke=W,w=4.5)
for cx,cy in((262,-18),(392,-18),(262,88)): d.line((cx+6,cy+10,44),(cx+6,cy+10,168),stroke=SOFT,w=1,extra='stroke-dasharray="2 5"')
F=flat(252,-22,172); photo(d,F,152,122,0.01)
for u,v,a,b in((-12,-12,1,1),(164,-12,-1,1),(164,134,-1,-1),(-12,134,1,-1)): d.line(F(u+a*26,v),F(u,v),F(u,v+b*26),w=3)
d.save('keycaps')

# 7 plan chest
d=D(); X,Y,Zt=250,150,250
d.box(0,0,0,X,Y,Zt); 
d.box(-6,-6,Zt,X+6,Y+6,Zt+10)
n=4;dh=54
for i in range(n):
    z=14+i*(dh+3); pull=[0,168,112,56][i] if i else 0
    if i==0:
        d.poly([(12,Y,z),(X-12,Y,z),(X-12,Y,z+dh),(12,Y,z+dh)],W); yy=Y
    else:
        d.poly([(12,Y,z),(X-12,Y,z),(X-12,Y,z+dh),(12,Y,z+dh)],P3)
        yy=Y+pull
        def fill(z=z,i=i,yy=yy):
            for j in range(3): d.poly(rect(flat(26+j*4,Y+4,z+dh-26+j*6),0,0,X-60,yy-Y-16+j*2),W,w=1.1)
            if i==1: photo(d,flat(40,yy-90,z+dh-12),104,72,5)
            if i==2: d.poly(rect(flat(60,yy-44,z+dh-12),0,0,90,30),'#DDE3EA',w=1.1)
        tray(d,12,Y,z,X-12,yy,z+dh-8,5,fill)
    f=lambda u,v,yy=yy,z=z:(X/2-30+u,yy,z+36-v)
    d.poly(rect(f,0,0,60,18),W,w=1.2); d.line(f(8,9),f(40,9),stroke=SOFT,w=1.5)
    d.poly(circ(lambda u,v,yy=yy,z=z:(X/2+u,yy,z+9-v),0,0,4),INK,'none')
d.save('plan-chest')

# 9 gallery room
d=D(); L,R,H,t=330,470,210,10
d.poly([(0,0,0),(R,0,0),(R,L,0),(0,L,0)],P1)
for i in range(1,8): d.line((R*i/8,0,0),(R*i/8,L,0),stroke='#DDD8CC',w=1)
d.poly([(0,0,0),(0,L,0),(0,L,H),(0,0,H)],P2); d.poly([(0,0,0),(R,0,0),(R,0,H),(0,0,H)],W)
d.poly([(-t,-t,H),(R,-t,H),(R,0,H),(0,0,H),(0,L,H),(-t,L,H)],W)
d.poly([(-t,L,-t),(0,L,-t),(0,L,H),(-t,L,H)],P1); d.poly([(R,-t,-t),(R,0,-t),(R,0,H),(R,-t,H)],P3)
d.poly([(0,L,-t),(R,L,-t),(R,L,0),(0,L,0)],P2); d.poly([(R,0,-t),(R,L,-t),(R,L,0),(R,0,0)],P3)
def frame(f,w,h,pic=False,dash=False):
    if dash:
        d.poly(rect(f,0,0,w,h),W,INK,1.6,extra='stroke-dasharray="5 5"')
        d.line(f(w/2-9,h/2),f(w/2+9,h/2),w=2); d.line(f(w/2,h/2-9),f(w/2,h/2+9),w=2);return
    if pic: photo(d,f,w,h,8);return
    d.poly(rect(f,0,0,w,h),P1); d.poly(rect(f,6,6,w-6,h-6),W,w=1)
frame(wallL(0,300,168),70,96); frame(wallL(0,214,168),92,62); frame(wallL(0,214,94),42,42); frame(wallL(0,104,168),76,104)
frame(wallR(34,0,172),84,56); frame(wallR(34,0,104),84,60); frame(wallR(142,0,176),168,124,dash=True); frame(wallR(334,0,172),62,62); frame(wallR(334,0,98),62,44); frame(wallR(412,0,172),40,92)
for a in(96,104): pass
# frames leaning by the left wall
for i in range(3):
    x=10+i*9; d.poly([(x+14,300-i*8,0),(x+14,232-i*8,0),(x,232-i*8,56),(x,300-i*8,56)],W)
# bench
bx,by=190,150
for a,b in((8,8),(152,8),(8,40),(152,40)): d.box(bx+a-4,by+b-4,0,bx+a+4,by+b+4,30)
d.box(bx,by,30,bx+160,by+48,40)
# plinth with a small sun
d.box(392,120,0,436,164,74)
px,py=iso(414,142,74); d.o.append(f'<circle cx="{px:.1f}" cy="{py-17:.1f}" r="18" fill="{SUN}"/>')
d.save('gallery-room')
