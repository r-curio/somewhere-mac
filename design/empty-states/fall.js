// The archive box, moving. scene(t, saveT) returns SVG markup for t seconds after the window opens
// and saveT seconds after the first save (null before it). Same geometry as draw_fall.py.
const INK='#1D3557',FINE='#8C9BB0',HAIR='#BCC6D2',W='#FFFFFF',T1='#FAFBFC',T2='#F3F5F8',T3='#E8ECF1',T4='#DCE2E9',RED='#D8402A',RED_L='#E4644F',RED_D='#B8321F'
const C=Math.cos(Math.PI/6),rad=d=>d*Math.PI/180
const iso=(x,y,z=0)=>[(x-y)*C,(x+y)/2-z]
const clamp=(v,a=0,b=1)=>Math.max(a,Math.min(b,v)),mix=(a,b,t)=>a+(b-a)*t,smooth=p=>{p=clamp(p);return p*p*(3-2*p)}
let out=[],defs=[],uid='f'
const path=(P,close=true)=>'M'+P.map(p=>p[0].toFixed(2)+' '+p[1].toFixed(2)).join('L')+(close?'Z':'')
function shape(P3,fill='none',stroke=INK,w=1,close=true){
  out.push(`<path d="${path(P3.map(p=>iso(...p)),close)}" fill="${fill}"${stroke?` stroke="${stroke}" stroke-width="${w}" stroke-linejoin="round" stroke-linecap="round"`:''}/>`)}
function rr(u,v,U,V,r,n=6){const q=[];for(const [cx,cy,a] of [[U-r,v+r,-90],[U-r,V-r,0],[u+r,V-r,90],[u+r,v+r,180]])for(let i=0;i<=n;i++){const t=rad(a+90*i/n);q.push([cx+r*Math.cos(t),cy+r*Math.sin(t)])}return q}

class Sheet{ // paper curled like a cylinder across direction phi, turning from a0 to a1 degrees
  constructor(c,w,h,o={}){const {yaw=0,tilt=0,roll=0,phi=0,a0=0,a1=0}=o
    this.c=c;this.w=w;this.h=h;this.r=[rad(yaw),rad(tilt),rad(roll)];this.f=[Math.cos(rad(phi)),Math.sin(rad(phi))]
    this.R=(Math.abs(w*this.f[0])+Math.abs(h*this.f[1]))/2;const N=this.N=80,ds=2*this.R/N;let a=0,n=0;this.tab=[[0,0]];this.ang=[]
    for(let i=0;i<N;i++){const th=rad(a0+(a1-a0)*(i+.5)/N);this.ang.push(th);a+=Math.cos(th)*ds;n+=Math.sin(th)*ds;this.tab.push([a,n])}
    const m=this.tab[N/2];this.tab=this.tab.map(p=>[p[0]-m[0],p[1]-m[1]])}
  turn([x,y,z]){const [yw,ti,ro]=this.r;[x,z]=[x*Math.cos(ro)+z*Math.sin(ro),-x*Math.sin(ro)+z*Math.cos(ro)];[y,z]=[y*Math.cos(ti)+z*Math.sin(ti),-y*Math.sin(ti)+z*Math.cos(ti)]
    return [x*Math.cos(yw)-y*Math.sin(yw),x*Math.sin(yw)+y*Math.cos(yw),z]}
  at(u,v){u-=this.w/2;v-=this.h/2;const [c,k]=this.f,p=u*c+v*k,q=-u*k+v*c,i=clamp((p+this.R)/(2*this.R))*this.N,j=Math.min(Math.floor(i),this.N-1),t=i-j
    const a=mix(this.tab[j][0],this.tab[j+1][0],t),n=mix(this.tab[j][1],this.tab[j+1][1],t),r=this.turn([a*c-q*k,a*k+q*c,n]);return [this.c[0]+r[0],this.c[1]+r[1],this.c[2]+r[2]]}
  draw(P,fill='none',stroke=INK,w=1,close=true){const L=close?[...P,P[0]]:P,q=[]
    for(let i=0;i+1<L.length;i++){const [a,b]=L[i],[c,d]=L[i+1],m=Math.max(1,Math.floor(Math.hypot(c-a,d-b)/6));for(let j=0;j<m;j++)q.push(this.at(a+(c-a)*j/m,b+(d-b)*j/m))}
    if(!close)q.push(this.at(...L[L.length-1]));shape(q,fill,stroke,w,close)}
  paper(r=1.5){const [c,k]=this.f,R=this.R,d=iso(...this.turn([-k,c,0])),L=Math.hypot(...d)||1,nx=-d[1]/L,ny=d[0]/L
    const mid=s=>iso(...this.at(this.w/2+c*R*s,this.h/2+k*R*s)),A=mid(-1),E=mid(1),D=(E[0]-A[0])*nx+(E[1]-A[1])*ny
    const lit=th=>{const [x,y,z]=this.turn([-Math.sin(th)*c,-Math.sin(th)*k,Math.cos(th)]);return clamp((x*-.15+y*.3+z*.94-.45)/.5)}
    const col=t=>'#'+[[0xE1,255],[0xE7,255],[0xEE,255]].map(([a,b])=>Math.round(mix(a,b,t)).toString(16).padStart(2,'0')).join('')
    let last=0,st='';for(let i=0;i<=8;i++){const P=mid(i/4-1),j=Math.min(Math.floor(i/8*this.N),this.N-1);last=Math.max(last,clamp(((P[0]-A[0])*nx+(P[1]-A[1])*ny)/(D||1)));st+=`<stop offset="${last.toFixed(3)}" stop-color="${col(lit(this.ang[j]))}"/>`}
    const id=uid+defs.length;defs.push(`<linearGradient id="${id}" gradientUnits="userSpaceOnUse" x1="${A[0].toFixed(2)}" y1="${A[1].toFixed(2)}" x2="${(A[0]+nx*D).toFixed(2)}" y2="${(A[1]+ny*D).toFixed(2)}">${st}</linearGradient>`)
    this.draw(rr(0,0,this.w,this.h,r,3),`url(#${id})`)}
  text(s,x,y,size,fill=INK,center=false){const G=TYPE[s],k=size/100
    if(center){const X=G.flat().map(p=>p[0]),Y=G.flat().map(p=>p[1]);x-=(Math.min(...X)+Math.max(...X))/2*k;y-=(Math.min(...Y)+Math.max(...Y))/2*k}
    out.push(`<path d="${G.map(c=>path(c.map(p=>iso(...this.at(x+p[0]*k,y+p[1]*k))))).join('')}" fill="${fill}"/>`)}
}
function chair(poly,x,y,k){const wd=37,m=([a,b,z])=>[x+k*((a-b)*.866),y+k*((a+b)*.42-z)],f=(P,c)=>poly(P.map(m),c)
  f([[-1,0,2.6],[38,0,2.6],[38,wd,2.6],[-1,wd,2.6]],RED_L);f([[38,0,0],[38,0,2.6],[38,wd,2.6],[38,wd,0]],RED)
  f([[40,0,41.4],[5.2,0,2.6],[5.2,wd,2.6],[40,wd,41.4]],RED_D);f([[-2.2,0,74],[2.6,0,43],[2.6,wd,43],[-2.2,wd,74]],RED)
  f([[-5,0,74],[-2.2,0,74],[-2.2,wd,74],[-5,wd,74]],RED_L);f([[2.6,0,43],[40,0,43],[40,wd,43],[2.6,wd,43]],RED_L);f([[40,0,41.4],[40,0,43],[40,wd,43],[40,wd,41.4]],RED)
  f([[-5,74],[-2.2,74],[2.6,43],[40,43],[40,41.4],[5.2,2.6],[38,2.6],[38,0],[-1,0],[-1,2],[33.5,40.4],[-.4,40.4]].map(([a,z])=>[a,wd,z]),RED_D)}

function trayBack(x,y,z,X,Y,Z,t,floor=T1){
  shape([[x+t,y+t,z],[x+t,Y-t,z],[x+t,Y-t,Z],[x+t,y+t,Z]],T3);shape([[x+t,y+t,z],[X-t,y+t,z],[X-t,y+t,Z],[x+t,y+t,Z]],T2)
  shape([[x+t,y+t,z],[X-t,y+t,z],[X-t,Y-t,z],[x+t,Y-t,z]],floor);shape([[x,Y,Z],[x,y,Z],[X,y,Z],[X-t,y+t,Z],[x+t,y+t,Z],[x+t,Y-t,Z]],W)}
function trayFront(x,y,z,X,Y,Z,t,notch){
  shape([[x,Y,z],[X,Y,z],[X,Y,Z],[x,Y,Z]],T1)
  if(!notch){shape([[X,y,z],[X,Y,z],[X,Y,Z],[X,y,Z]],T3);shape([[X,y,Z],[X,Y,Z],[x,Y,Z],[x+t,Y-t,Z],[X-t,Y-t,Z],[X-t,y+t,Z]],W);return}
  const a=(y+Y)/2-notch,b=(y+Y)/2+notch,dp=13,r=6,arc=[[a,Z]]
  for(let i=0;i<7;i++)arc.push([a+r-r*Math.cos(rad(i*15)),Z-dp+r-r*Math.sin(rad(i*15))]);for(let i=0;i<7;i++)arc.push([b-r+r*Math.sin(rad(i*15)),Z-dp+r-r*Math.cos(rad(i*15))]);arc.push([b,Z])
  const back=[...arc].reverse()
  shape([...arc.map(([p,q])=>[X,p,q]),...back.map(([p,q])=>[X-t,p,q])],T2);shape([[X,y,z],[X,Y,z],[X,Y,Z],...back.map(([p,q])=>[X,p,q]),[X,y,Z]],T3)
  shape([[X,b,Z],[X,Y,Z],[x,Y,Z],[x+t,Y-t,Z],[X-t,Y-t,Z],[X-t,b,Z]],W);shape([[X,y,Z],[X,a,Z],[X-t,a,Z],[X-t,y+t,Z]],W)}

const BX=196,BY=148,BH=60,BT=4.5,LID=[-10.5,-10.5,-3,BX+10.5,BY+10.5,20,BT],[CX,CY]=iso(BX/2,BY/2)
const inBox=(x,y,z,o={})=>({s:iso(x,y,z),yaw:0,tilt:0,roll:0,phi:0,a0:0,a1:0,...o})
const swatch=(()=>{const w=78,h=62,z=1.5,e=[];for(let i=0;i<26;i++)e.push([i*w/26,0],[(i+.5)*w/26,z]);for(let i=0;i<20;i++)e.push([w,i*h/20],[w-z,(i+.5)*h/20]);for(let i=0;i<26;i++)e.push([w-i*w/26,h],[w-(i+.5)*w/26,h-z]);for(let i=0;i<20;i++)e.push([0,h-i*h/20],[z,h-(i+.5)*h/20]);return e})()
// Every moving thing: when it starts, how long it falls, how far, and how it swings. rest = approved pose, box = after the first save.
const ITEMS=[
  ...[[98,75,12,164,118,-1],[104,74,18,150,112,4],[98,78,24,152,104,-4],[108,80,29,128,98,2.5]].map(([x,y,z,w,h,yaw],i)=>({id:'Paper '+(i+1),w,h,at:[.2,.29,.58,.7][i],dur:[1.05,1.35,1.1,1.3][i],drop:480,sway:[16,-24,-12,22][i],turns:[.7,1.05,.8,1.2][i],lean:[8,13,-10,11][i],curl:[[24,-24],[-20,26],[28,-14],[-26,20]][i],rest:inBox(x,y,z,{yaw,phi:[-30,35,70,-55][i]}),draw:s=>s.paper(.8)})),
  {id:'Swatch',w:78,h:62,at:.95,dur:1.2,drop:470,sway:20,turns:1,lean:14,curl:[-26,26],rest:inBox(124,92,30,{yaw:-9,phi:25}),draw(s){s.draw(swatch,T3,INK,.7);for(let i=0;i<6;i++){const x=8+i*11.4;s.draw([[x,2.1],[x+4.6,2.1],[x+4.6,59.9],[x,59.9]],INK,null);s.draw([[x+7.6,2.1],[x+7.6,59.9]],'none',FINE,.7,false)}}},
  {id:'Quote',w:126,h:84,at:1.3,dur:1.6,drop:400,sway:-34,turns:1.1,lean:15,curl:[14,-12],bob:[3,0],rest:{s:iso(80,54,84),yaw:-5,tilt:15,roll:-10,phi:24,a0:-27,a1:21},box:inBox(92,72,34,{yaw:-2,phi:24}),save:[0,.75],draw(s){s.paper();s.text('Less, but',14,33,19);s.text('better',14,54,19);s.text('Dieter Rams',14.5,71,7.5,FINE)}},
  {id:'Chair',w:98,h:120,at:1.6,dur:1.8,drop:390,sway:38,turns:1.2,lean:15,curl:[16,-16],bob:[4,.33],air:true,rest:{s:[CX+92,CY-206],yaw:-30,tilt:27,roll:15,phi:62,a0:-34,a1:24},box:inBox(126,76,37,{yaw:3,phi:62}),save:[.13,.9],draw(s){s.paper();s.draw([[7,7],[91,7],[91,98],[7,98]],T3,null);s.draw([[7,69],[91,69],[91,98],[7,98]],T4,null);chair((P,c)=>s.draw(P,c,null),47,71,.68)}},
  {id:'念',w:88,h:112,at:1.9,dur:2,drop:350,sway:-40,turns:1.2,lean:16,curl:[-16,16],bob:[4.5,.66],air:true,rest:{s:[CX-62,CY-276],yaw:-57,tilt:33,roll:-16,phi:118,a0:32,a1:-34},box:inBox(72,76,40,{yaw:-4,phi:118}),save:[.3,1],draw(s){s.paper();s.text('念',44,55,58,INK,true)}},
]
const ARRIVED=3.9,LOOP=6,REST=ARRIVED+LOOP*2
function pose(it,t,saveT){
  const p=clamp((t-it.at)/it.dur);if(p<=0)return null
  const q=1-p,k=Math.pow(q,1.25),w=2*Math.PI*it.turns*q,r=it.rest
  // paper reaches a steady speed, then the air under it cushions the stop
  const o={...r,s:[r.s[0]+it.sway*Math.sin(w)*k,r.s[1]-it.drop*Math.pow(q,it.bob?1.9:1.45)]}
  o.roll+=it.lean*Math.sign(it.sway)*Math.cos(w)*k;o.tilt+=it.lean*.6*Math.sin(w*.9)*k
  const c=Math.cos(w*1.1)*Math.pow(q,.9);o.a0+=it.curl[0]*c;o.a1+=it.curl[1]*c
  if(it.bob){ // float, two slow rounds, then still
    const amp=smooth((t-it.at-it.dur+.5)/1.6)*(1-smooth((t-REST+2)/2)),a=2*Math.PI*((t-ARRIVED)/LOOP+it.bob[1])
    o.s[1]+=it.bob[0]*Math.sin(a)*amp;o.s[0]+=1.2*Math.cos(a)*amp;o.roll+=1.6*Math.cos(a)*amp;o.a0+=3*Math.sin(a+.8)*amp;o.a1-=3*Math.sin(a+.8)*amp}
  if(it.box&&saveT!=null){const v=clamp((saveT-it.save[0])/it.save[1]),e=smooth(Math.pow(v,1.25)),b=it.box
    o.s=[mix(o.s[0],b.s[0],smooth(v*1.25)),mix(o.s[1],b.s[1],e)-9*Math.sin(Math.PI*clamp(v/.45))*(1-v)]
    for(const n of ['yaw','tilt','roll','a0','a1'])o[n]=mix(o[n],b[n],smooth(v*1.05))
    const fl=Math.sin(Math.PI*v)*Math.sin(Math.PI*v*2)*12;o.a0+=fl;o.a1-=fl;o.inside=v>.5}
  return o}
function item(it,o){if(!o)return
  const [sx,sy]=o.s,z=200,d=sx/C,e=2*(sy+z);it.draw(new Sheet([(e+d)/2,(e-d)/2,z],it.w,it.h,o));}
const scene=(t,saveT=null,id='f')=>drawBox(it=>pose(it,t,saveT),id)
function drawBox(poseOf,id){out=[];defs=[];uid=id
  trayBack(...LID,T3);trayBack(0,0,0,BX,BY,BH,BT)
  const late=[];for(const it of ITEMS){const o=poseOf(it);if(it.air&&o&&!o.inside)late.push([it,o]);else item(it,o)}
  trayFront(0,0,0,BX,BY,BH,BT,21);shape([[5,BY,BH-5],[BX-5,BY,BH-5]],'none',HAIR,.8,false)
  const f=([u,v])=>[BX/2-32+u,BY,BH-15-v];shape(rr(0,0,64,22,3).map(f),W);shape(rr(10,3.5,54,18.5,1).map(f),W,INK,.8)
  for(const u of [5,59])shape([...Array(16)].map((_,a)=>f([u+1.7*Math.cos(a/8*Math.PI),11+1.7*Math.sin(a/8*Math.PI)])),T4,INK,.8)
  out.push(`<path d="${TYPE.Somewhere.map(c=>path(c.map(p=>iso(...f([12.3+p[0]*.08,13.9+p[1]*.08]))))).join('')}" fill="${INK}"/>`)
  trayFront(...LID);for(const l of late)item(...l)
  return `<defs>${defs.join('')}</defs>`+out.join('')}
if(typeof module!=='undefined')module.exports={scene,ITEMS,chair,path}
