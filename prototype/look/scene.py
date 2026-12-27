# The omaneu film: six made-up apps in the look, moulded in one white sheet, and a camera that flies over them.
# THROWAWAY (omaplane issue 8): the film's scene, with TRAJECTORY replaced by a text field and a video slab.
# Command line: see the end of the file. Writes to $OUT (default: prototype/look/out).
import bpy, numpy as np, math, sys, os
from math import sin,cos,pi,radians
from mathutils import Vector
D=os.path.dirname(os.path.abspath(__file__)); OUT=os.path.abspath(os.environ.get('OUT',D+'/out')); A=sys.argv[sys.argv.index('--')+1:]
FPS=24; N=672
bpy.ops.wm.read_factory_settings(use_empty=True); sc=bpy.context.scene
def lin(h): c=[int(h[i:i+2],16)/255 for i in (1,3,5)]; return [x/12.92 if x<=.04045 else ((x+.055)/1.055)**2.4 for x in c]+[1]
def ease(u): u=min(1,max(0,u)); return u*u*(3-2*u)
def ramp(f,a,b): return ease((f-a)/(b-a))
def lerp(a,b,u): return a+(b-a)*u
NIGHT=(552,596)
# ---------------------------------------------------------------- materials (day/night)
def mat(name,day,night,rough=.38,coat=.25,glow=0,attr=False,obj=False):
    m=bpy.data.materials.new(name); m.use_nodes=True; t=m.node_tree; b=next(n for n in t.nodes if n.type=='BSDF_PRINCIPLED')
    v=t.nodes.new('ShaderNodeValue'); mx=t.nodes.new('ShaderNodeMix'); mx.data_type='RGBA'
    A_,B_,R_=[s for s in mx.inputs if s.type=='RGBA'][0],[s for s in mx.inputs if s.type=='RGBA'][1],[s for s in mx.outputs if s.type=='RGBA'][0]
    A_.default_value=lin(day); B_.default_value=lin(night); t.links.new(v.outputs[0],mx.inputs[0]); col=R_
    for f,x in ((NIGHT[0],0),(NIGHT[1],1)): v.outputs[0].default_value=x; v.outputs[0].keyframe_insert('default_value',frame=f)
    if attr or obj:
        a=t.nodes.new('ShaderNodeVertexColor' if attr else 'ShaderNodeObjectInfo')
        if attr: a.layer_name='ink'
        m2=t.nodes.new('ShaderNodeMix'); m2.data_type='RGBA'; ins=[s for s in m2.inputs if s.type=='RGBA']
        t.links.new(a.outputs['Alpha'],m2.inputs[0]); t.links.new(col,ins[0]); t.links.new(a.outputs['Color'],ins[1]); col=[s for s in m2.outputs if s.type=='RGBA'][0]
        if obj:
            mm=t.nodes.new('ShaderNodeMath'); mm.operation='MULTIPLY'; mm.inputs[1].default_value=glow; m3=t.nodes.new('ShaderNodeMath'); m3.operation='MULTIPLY'
            t.links.new(a.outputs['Alpha'],mm.inputs[0]); t.links.new(mm.outputs[0],m3.inputs[0]); t.links.new(v.outputs[0],m3.inputs[1]); t.links.new(m3.outputs[0],b.inputs['Emission Strength']); t.links.new(col,b.inputs['Emission Color'])
    elif glow:
        mm=t.nodes.new('ShaderNodeMath'); mm.operation='MULTIPLY'; mm.inputs[1].default_value=glow; t.links.new(v.outputs[0],mm.inputs[0]); t.links.new(mm.outputs[0],b.inputs['Emission Strength']); t.links.new(col,b.inputs['Emission Color'])
    t.links.new(col,b.inputs['Base Color']); b.inputs['Roughness'].default_value=rough; b.inputs['Coat Weight'].default_value=coat; b.inputs['Coat Roughness'].default_value=.18
    return m
SHELL=mat('shell','#e9ebee','#282c34',attr=True); KEY=mat('key','#eff1f3','#30353e',rough=.3,coat=.4,obj=True,glow=.9)
INK=mat('ink','#1f242b','#eceff4',rough=.5,coat=0); MUTE=mat('mute','#8a929e','#8f98a8',rough=.6,coat=0); ORANGE=mat('orange','#ff5210','#ff7a3d',rough=.3,coat=.4,glow=1.1)
OR=lin('#ff5210')
# ---------------------------------------------------------------- the moulded sheet
STEP=.0125; X0,X1,Y0,Y1=-17,17,-10.5,10.5
xs=np.arange(X0,X1+STEP/2,STEP); ys=np.arange(Y0,Y1+STEP/2,STEP); H=np.zeros((len(ys),len(xs)),np.float32); C=np.zeros((len(ys),len(xs),4),np.float32)
def sdf(X,Y,w,h,r): qx=np.abs(X)-w/2+r; qy=np.abs(Y)-h/2+r; return np.hypot(np.maximum(qx,0),np.maximum(qy,0))+np.minimum(np.maximum(qx,qy),0)-r
def win(cx,cy,w,h,p=.5):
    i0,i1=np.searchsorted(xs,[cx-w/2-p,cx+w/2+p]); j0,j1=np.searchsorted(ys,[cy-h/2-p,cy+h/2+p]); return slice(j0,j1),slice(i0,i1)
EL=[]  # element list for the everyday and flat levels: kind, footprint, radius, heights (and the object that moves it)
def mould(cx,cy,w,h,r,amt,fil=.08):
    base=round(float(H[np.searchsorted(ys,cy),np.searchsorted(xs,cx)]),3); EL.append(dict(k='card' if amt>0 else 'well',x=cx,y=cy,w=w,h=h,r=min(r,w/2,h/2),z0=base+min(amt,0),z1=base+max(amt,0)))
    J,I=win(cx,cy,w,h); X,Y=np.meshgrid(xs[I]-cx,ys[J]-cy); u=np.clip(.5-sdf(X,Y,w,h,min(r,w/2,h/2))/fil,0,1); H[J,I]+=amt*(u*u*(3-2*u))
def ztop(card): return .24 if card else 0
# ---------------------------------------------------------------- parts
def obj(name,me,m,loc=(0,0,0),parent=None):
    o=bpy.data.objects.new(name,me); sc.collection.objects.link(o)
    if m: me.materials.clear(); me.materials.append(m)
    o.location=loc; o.color=(1,1,1,0)
    if parent: o.parent=parent
    return o
def rr(w,h,r,z,n=14):
    r=max(1e-3,min(r,w/2,h/2)); p=[]
    for k,(sx,sy) in enumerate(((1,1),(-1,1),(-1,-1),(1,-1))):
        for i in range(n+1): a=pi/2*(k+i/n); p.append((sx*(w/2-r)+r*cos(a),sy*(h/2-r)+r*sin(a),z))
    return p
def loft(name,w,h,r,z0,z1,bev,m,loc,dome=0,parent=None,dish=0):
    n=24 if r>.3 else 12; prof=[(0,z0),(0,z1-bev)]+[(bev*(1-cos(a)),z1-bev+bev*sin(a)) for a in np.linspace(0,pi/2,8)[1:]]
    for k in ((.02,.15,.35,.6,.85) if (dome or dish) else (.02,)): 
        i=bev+(min(w,h)/2-bev)*k; q=1-(1-k)**2; prof.append((i,z1+(dome-dish)*q))
    V=[];F=[]; L=4*(n+1)
    for i,z in prof: V+=rr(w-2*i,h-2*i,r-i,z,n)
    for a in range(len(prof)-1):
        for b in range(L): c=(b+1)%L; F.append((a*L+b,a*L+c,(a+1)*L+c,(a+1)*L+b))
    F.append(tuple((len(prof)-1)*L+b for b in range(L)))
    me=bpy.data.meshes.new(name); me.from_pydata(V,[],F)
    import bmesh; bm=bmesh.new(); bm.from_mesh(me); bmesh.ops.remove_doubles(bm,verts=bm.verts,dist=1e-5); bm.to_mesh(me); bm.free(); F=me.polygons
    me.polygons.foreach_set('use_smooth',[True]*len(F)); o=obj(name,me,m,loc,parent)
    if not parent and m in (KEY,ORANGE): EL.append(dict(k='solid' if m==KEY else 'fill',o=o,x=0,y=0,w=w,h=h,r=min(r,w/2,h/2),z0=z0,z1=z1+dome-dish))
    return o
FONT=bpy.data.fonts.load(D+'/Michroma.ttf')
def text(s,x,y,z,size,m=INK,al='CENTER',parent=None,sp=1.0):
    c=bpy.data.curves.new('t','FONT'); c.body=s; c.font=FONT; c.size=size; c.align_x=al; c.align_y='CENTER'; c.extrude=.004; c.space_character=sp; return obj('t_'+s,c,m,(x,y,z+.004),parent)
def poly(pts,m,loc,parent=None,z=.008):
    n=len(pts); me=bpy.data.meshes.new('p'); me.from_pydata([(x,y,0) for x,y in pts]+[(x,y,z) for x,y in pts],[],[tuple(range(n,2*n))]+[(i,(i+1)%n,n+(i+1)%n,n+i) for i in range(n)]); return obj('p',me,m,loc,parent)
def anim(o,path,fn,idx=-1,f0=0,f1=N,st=1):
    for f in range(f0,f1+1,st):
        v=fn(f)
        if idx<0: setattr(o,path,v)
        else: getattr(o,path)[idx]=v
        o.keyframe_insert(path,index=idx,frame=f)
def show(o,a,b):
    for f,h in ((0,a>0),(a,False),(b,True)): o.hide_render=h; o.keyframe_insert('hide_render',frame=f)
T=.24
def card(t,cx,cy,w,h):
    mould(cx,cy,w,h,.62,T,.2); text(t,cx-w/2+.5,cy+h/2-.52,T,.27,INK,'LEFT',sp=1.12)
    for k in range(3):
        x=cx+w/2-.5-k*.42; mould(x,cy+h/2-.52,.32,.32,.16,-.06,.04); EL[-1]['k']='slot'; o=loft('wb',.25,.25,.125,-.05,.045,.04,KEY,(x,cy+h/2-.52,T),dome=.02)
        if k==0: o.color=(*OR[:3],1)
def key(cx,cy,w,h,r,label='',press=(),orange=False,size=.24,z=T,travel=.11,m=INK):
    mould(cx,cy,w+.09,h+.09,r+.045,-.16,.05); EL[-1]['k']='slot'; o=loft('key',w,h,r,-.14,.13,.075,KEY,(cx,cy,z),dish=.01)
    if orange: o.color=(*OR[:3],1)
    if label: text(label,0,0,.126,size,m,parent=o)
    if press:
        def zf(f): return z-travel*max([ramp(f,p-3,p)*(1-ramp(f,p+4,p+9)) for p in press])
        a=min(press)-5; b=max(press)+11; anim(o,'location',zf,2,a,b)
    return o
def well(cx,cy,w,h,r,d=.1,fil=.09): mould(cx,cy,w,h,r,-d,fil)
def toggle(cx,cy,flips,on):
    well(cx,cy,1.36,.7,.35,.12); g=EL[-1]; o=loft('thumb',.54,.54,.27,-.1,.1,.08,KEY,(cx,cy,T),dome=.03); g.update(k='groove',o=o)
    def u(f):
        s=1.0 if on else 0.0
        for p in flips: s+=(1-2*round(s))*ramp(f,p,p+7) if f>=p+7 or f<p else (1-2*round(s))*ramp(f,p,p+7)
        return s
    if flips:
        a,b=min(flips)-1,max(flips)+8; anim(o,'location',lambda f:cx+lerp(-.33,.33,u(f)),0,a,b); anim(o,'color',lambda f:(*OR[:3],u(f)),-1,a,b)
    else: o.location.x=cx+(.33 if on else -.33); o.color=(*OR[:3],1 if on else 0)
    return o
# ---------------------------------------------------------------- MIXER
cx,cy=-8.7,3.75; card('MIXER',cx,cy,8,5.6)
for i in range(8):
    x=cx-3.15+i*.9; y=cy-.35; L=3.0; well(x,y,.3,L,.15,.12)
    for k in range(7): poly([(-.07,-.008),(.07,-.008),(.07,.008),(-.07,.008)],MUTE,(x+.3,y-L/2+.25+k*(L-.5)/6,T))
    g=lambda f,i=i:.5+.34*sin(f*.075-i*.75)*(.6+.4*sin(f*.031+i))
    k=loft('fader',.5,.34,.12,-.02,.17,.07,KEY,(x,0,T),dish=.03); anim(k,'location',lambda f:y-L/2+.22+(L-.44)*g(f),1); poly([(-.17,-.016),(.17,-.016),(.17,.016),(-.17,.016)],ORANGE,(0,0,.145),k)
    b=loft('fill',.13,1,.03,-.09,-.03,.02,ORANGE,(x,0,T)); anim(b,'scale',lambda f:max(.02,.2+(L-.44)*g(f)),1); anim(b,'location',lambda f:y-L/2+.05+(.2+(L-.44)*g(f))/2,1)
    text(str(i+1),x,cy-2.3,T,.15,MUTE)
# ---------------------------------------------------------------- CLIMATE
cx,cy=0,3.75; card('CLIMATE',cx,cy,5.8,5.6); cy-=.3; well(cx,cy,4.3,4.3,2.15,.14,.14)
TV=lambda f:lerp(.22,.72,ramp(f,205,268))
for k in range(61):
    a=radians(225-270*k/60); on=k/60; p=[(-.018,-.12),(.018,-.12),(.018,.12),(-.018,.12)]
    for m,z,lit in ((MUTE,-.14,0),(ORANGE,-.125,1)):
        o=poly(p,m,(cx+1.83*cos(a),cy+1.83*sin(a),T+z),z=.02); o.rotation_euler[2]=a-pi/2
        if lit:
            if on>.72: o.hide_render=True
            elif on>.22: show(o,next(f for f in range(200,300) if TV(f)>=on-1e-6),9999)
d=loft('dial',2.9,2.9,1.45,-.13,.3,.16,KEY,(cx,cy,T),dish=.07); anim(d,'rotation_euler',lambda f:radians(135-270*TV(f)),2,200,272)
loft('notch',.1,.42,.05,.25,.355,.02,ORANGE,(0,1.08,0),parent=d)
for v in range(17,25):
    fs=[f for f in range(0,N) if round(17+(TV(f)-.22)/.5*6)==v]
    if fs: o=text(f'{v}°',cx,cy,T+.235,.62); show(o,fs[0],fs[-1]+1 if fs[-1]<N-1 else 9999)
text('INSIDE',cx,cy-1.86,T-.14,.13,MUTE)
# ---------------------------------------------------------------- TAPE
cx,cy=8.7,3.75; card('TAPE',cx,cy,8,5.6); well(cx,cy+.45,7,2.7,1.0,.13,.12)
for s in (-1,1):
    o=loft('reel',2.1,2.1,1.05,-.12,.04,.05,KEY,(cx+s*2.1,cy+.45,T)); anim(o,'rotation_euler',lambda f:-f*.055,2,st=2)
    loft('hub',.6,.6,.3,.0,.1,.05,ORANGE,(0,0,0),dome=.03,parent=o)
    for k in range(3): a=k*2*pi/3; loft('hole',.42,.42,.21,.0,.043,.002,INK,(.68*cos(a),.68*sin(a),0),parent=o)
text('SIDE A',cx,cy+1.05,T-.13,.15,MUTE); text('SLOW ORBIT',cx,cy+.45,T-.13,.18); 
for k,(p,w) in enumerate((((),1.25),((372,),1.9),((),1.25),((),1.25))):
    x=cx-3.5+[.63,2.33,4.03,5.4][k]+.15; o=key(x,cy-1.75,w,.8,.4,press=p,orange=k==1); z=.126
    tri=lambda s,dx:poly([(dx-.1*s,-.13),(dx+.12*s,0),(dx-.1*s,.13)][::s],INK,(0,0,z),o)
    if k==0: tri(-1,-.08); tri(-1,.12)
    if k==1: tri(1,0)
    if k==2: tri(1,-.12); tri(1,.08)
    if k==3: poly([(-.11,-.11),(.11,-.11),(.11,.11),(-.11,.11)],INK,(0,0,z),o)
# ---------------------------------------------------------------- CALC
cx,cy=-9.9,-4.2; card('CALC',cx,cy,5.6,7.4); well(cx,cy+2.0,4.7,1.15,.35,.12)
seq=[('4',286),('0',298),('8',310),('×',322),('2',334),('=',348)]; rows=['789÷','456×','123−','0.=+']; mt=dict(seq)
for j,row in enumerate(rows):
    for i,ch in enumerate(row): key(cx-1.8+i*1.2,cy+.72-j*1.12,1.0,.92,.3,ch,(mt[ch],) if ch in mt else (),orange=ch=='=',size=.34)
disp=['0','4','40','408','408 ×','2','816']; t=[0]+[f for _,f in seq]+[9999]
for k,s in enumerate(disp): show(text(s,cx+2.1,cy+2.0,T-.12,.5,INK,'RIGHT'),t[k],t[k+1])
# ---------------------------------------------------------------- SIGNAL (replaces TRAJECTORY): text fields to the standard, and a video slab
OUTLINE=mat('outline','#aab2be','#566072',rough=.6,coat=0); SLAB=mat('slab','#eff1f3','#30353e',rough=.3,coat=.4)
def ring(cx,cy,w,h,r,t,m,z,n=18):
    a=rr(w+t,h+t,r+t/2,0,n); b=rr(w-t,h-t,r-t/2,0,n); L=len(a); me=bpy.data.meshes.new('ring')
    me.from_pydata(a+b,[],[(i,(i+1)%L,L+(i+1)%L,L+i) for i in range(L)]); return obj('ring',me,m,(cx,cy,z))
def field(x,y,label,typed,focus=False):
    w,h,r=4.5,.74,.2; well(x,y,w,h,r,.1,.06); text(label,x-w/2+.05,y+.57,T,.17,INK,'LEFT')
    ring(x,y,w+.07,h+.07,r+.035,.012,OUTLINE,T+.004)
    if focus: EL.append(dict(k='ring',x=x,y=y,w=w+.21,h=h+.21,r=r+.105,z0=T,z1=T))
    t=text(typed,x-w/2+.24,y,T-.1,.22,INK,'LEFT')
    if focus:
        ring(x,y,w+.21,h+.21,r+.105,.036,ORANGE,T+.004)
        bpy.context.view_layer.update(); poly([(-.011,-.19),(.011,-.19),(.011,.19),(-.011,.19)],INK,(x-w/2+.24+t.dimensions.x+.07,y,T-.1))
cx,cy=-.55,-3.05; card('SIGNAL',cx,cy,10.6,4.9)
field(cx-2.5,cy+.38,'CALLSIGN','Midnight Drive'); field(cx-2.5,cy-.84,'MESSAGE','Holding at 408 km',True)
text('SHOWN TO DECK 3',cx-4.7,cy-1.62,T,.15,MUTE,'LEFT')
SW,SH_,TILT=3.9,3.9*9/16,radians(38)
hinge=obj('hinge',None,None,(cx+.1,cy-.2,T+.2)); hinge.rotation_euler[1]=-TILT
loft('slabbody',SW+.3,SH_+.3,.24,-.14,.04,.05,SLAB,((SW+.3)/2,0,0),parent=hinge)
EL.append(dict(k='slab',x=hinge.location.x,y=hinge.location.y,z0=hinge.location.z,z1=.04,w=SW+.3,h=SH_+.3,r=.24,tilt=TILT))
SCREEN=bpy.data.materials.new('screen'); SCREEN.use_nodes=True
pts=rr(SW,SH_,.1,0,10); me=bpy.data.meshes.new('screen'); me.from_pydata(pts,[],[tuple(range(len(pts)))])
uv=me.uv_layers.new()
for li,l in enumerate(me.loops): p=pts[l.vertex_index]; uv.data[li].uv=(p[0]/SW+.5,p[1]/SH_+.5)
scr=obj('screen',me,SCREEN,((SW+.3)/2,0,.043),hinge)
text('NOW PLAYING',cx+1.8,cy-1.9,T,.15,MUTE)
VIDEO=5.0  # seconds into the video for stills
VS,VG=1.0,12.0  # picture brightness on screen; brightness of the light it casts (deliberately strong, so it can be judged)
def picture(t,w=256,h=144):
    u,v=np.meshgrid((np.arange(w)+.5)/w,(np.arange(h)+.5)/h); col=np.zeros((h,w,3))+(.1,.12,.3)
    for c,(ax,ay,px,py) in (((1.0,.32,.04),(.9,1.3,0,1)),((.03,.7,.95),(1.4,.8,2,3)),((.85,.06,.55),(.6,1.1,4,5))):
        x=.5+.34*sin(t*ax+px); y=.5+.3*cos(t*ay+py); g=np.exp(-(((u-x)*16/9)**2+(v-y)**2)/.2)[...,None]; col=col*(1-g)+np.array(c)*g
    return col.astype(np.float32)
img=bpy.data.images.new('video',256,144,float_buffer=True)
def set_video(t):
    a=np.ones((144,256,4),np.float32); a[...,:3]=picture(t); img.pixels.foreach_set(a.ravel()); img.update()
set_video(VIDEO)
nt=SCREEN.node_tree; nt.nodes.clear(); tx=nt.nodes.new('ShaderNodeTexImage'); tx.image=img; tx.extension='EXTEND'
em=nt.nodes.new('ShaderNodeEmission'); lp_=nt.nodes.new('ShaderNodeLightPath'); mul=nt.nodes.new('ShaderNodeMath'); mul.operation='MULTIPLY'; add=nt.nodes.new('ShaderNodeMath'); add.operation='ADD'
out_=nt.nodes.new('ShaderNodeOutputMaterial'); nt.links.new(tx.outputs['Color'],em.inputs['Color']); nt.links.new(lp_.outputs['Is Camera Ray'],mul.inputs[0]); nt.links.new(mul.outputs[0],add.inputs[0]); nt.links.new(add.outputs[0],em.inputs['Strength']); nt.links.new(em.outputs[0],out_.inputs[0])
def video_light(on): g=VG if on else 0; mul.inputs[1].default_value=VS-g; add.inputs[1].default_value=g
video_light(True)
# ---------------------------------------------------------------- HABITAT
cx,cy=9.3,-4.2; card('HABITAT',cx,cy,6.8,7.4)
for j,(n,sub,fl,on) in enumerate((('LIGHTS','DECK 3',(NIGHT[0]-6,),True),('GRAVITY','0.8 G',(424,),False),('AIRLOCK','SEALED',(),False),('GARDEN','WATERING',(440,),False))):
    y=cy+1.95-j*1.4; text(n,cx-2.8,y+.14,T,.24,INK,'LEFT'); text(sub,cx-2.8,y-.22,T,.14,MUTE,'LEFT'); toggle(cx+2.1,y,fl,on)
    if j<3: well(cx,y-.7,5.8,.04,.02,.03,.03)
# ---------------------------------------------------------------- wordmark, stripes
def mark():
    o=text('omaneu',-.55,-7.15,.0,1.35,ORANGE,sp=1.08); o.data.extrude=.07; o.data.bevel_depth=0; o.location.z=.06; return o
mark()
for k,hx in enumerate(('#ff5210','#ff9a45','#b8420f')):
    y=.42-k*.2; R=1.4-k*.2; col=lin(hx); X,Y=np.meshgrid(xs,ys); xc=13.6; 
    d=np.where(X<xc,np.abs(Y-y),np.where(Y>y-R,np.abs(np.hypot(X-xc,Y-(y-R))-R),np.abs(X-xc-R))); a=np.clip((.075-d)/STEP+.5,0,1)[...,None]; C[...,:3]=C[...,:3]*(1-a)+np.array(col[:3])*a; C[...,3:]=np.maximum(C[...,3:],a); H-=.02*a[...,0]
# ---------------------------------------------------------------- build the sheet
# An error-bounded quadtree over the film's height grid (FULL=1 keeps the film's full grid, to check nothing is lost).
def full_sheet():
    ny,nx=H.shape; X,Y=np.meshgrid(xs,ys); co=np.stack([X,Y,H],-1).astype(np.float32).reshape(-1); idx=np.arange(ny*nx).reshape(ny,nx)
    q=np.stack([idx[:-1,:-1],idx[:-1,1:],idx[1:,1:],idx[1:,:-1]],-1).reshape(-1).astype(np.int32); me=bpy.data.meshes.new('sheet'); me.vertices.add(ny*nx); me.vertices.foreach_set('co',co)
    nf=len(q)//4; me.loops.add(len(q)); me.loops.foreach_set('vertex_index',q); me.polygons.add(nf); me.polygons.foreach_set('loop_start',np.arange(0,len(q),4,dtype=np.int32)); me.polygons.foreach_set('use_smooth',np.ones(nf,bool))
    at=me.color_attributes.new('ink','FLOAT_COLOR','POINT'); at.data.foreach_set('color',C.reshape(-1)); me.update(); return me
def adaptive_sheet(tol_h=4e-4,tol_n=.02,tol_c=.03,top=64):
    ny,nx=H.shape; gy,gx=np.gradient(H.astype(np.float64),STEP); N_=np.stack([-gx,-gy,np.ones_like(gx)],-1); N_/=np.linalg.norm(N_,axis=-1,keepdims=True); N_=N_.astype(np.float32)
    F=np.concatenate([H[...,None]/tol_h,N_/tol_n,C/tol_c],-1).astype(np.float32)  # everything that must survive interpolation, in units of its tolerance
    ok={}; s=top
    while s>1:
        bj,bi=(ny-1)//s,(nx-1)//s; o=np.zeros((bj,bi),bool); w=np.linspace(0,1,s+1,dtype=np.float32); ii=(np.arange(bi)[:,None]*s+np.arange(s+1)[None,:])
        for j in range(bj):
            B_=F[j*s:j*s+s+1][:,ii]  # (s+1, bi, s+1, channels)
            c00=B_[0,:,0]; c10=B_[0,:,s]; c01=B_[s,:,0]; c11=B_[s,:,s]
            it=((1-w)[:,None,None,None]*((1-w)[None,None,:,None]*c00[None,:,None]+w[None,None,:,None]*c10[None,:,None])+w[:,None,None,None]*((1-w)[None,None,:,None]*c01[None,:,None]+w[None,None,:,None]*c11[None,:,None]))
            o[j]=np.abs(B_-it).max(axis=(0,2,3))<=1
        ok[s]=o; s//=2
    leaves=[]; stack=[(j,i,top) for j in range(0,ny-1,top) for i in range(0,nx-1,top)]
    while stack:
        j,i,s=stack.pop()
        if j>=ny-1 or i>=nx-1: continue
        if s==1 or (j+s<=ny-1 and i+s<=nx-1 and ok[s][j//s,i//s]): leaves.append((j,i,s)); continue
        h=s//2; stack+=[(j,i,h),(j,i+h,h),(j+h,i,h),(j+h,i+h,h)]
    U=np.zeros((ny,nx),bool)
    for j,i,s in leaves: U[j,i]=U[j+s,i]=U[j,i+s]=U[j+s,i+s]=True
    T_=[]; 
    for j,i,s in leaves:
        a=j*nx+i; b=a+s; c=(j+s)*nx+i+s; d=c-s
        if s>1:
            bottom=np.nonzero(U[j,i:i+s])[0]+a; right=(j+np.nonzero(U[j:j+s,i+s])[0])*nx+i+s; topv=(j+s)*nx+i+s-np.nonzero(U[j+s,i+s:i:-1])[0]; left=(j+s-np.nonzero(U[j+s:j:-1,i])[0])*nx+i
            ring_=np.concatenate([bottom,right,topv,left])
        else: ring_=(a,b,c,d)
        if len(ring_)==4: T_.append((a,b,c)); T_.append((a,c,d))
        else:
            m=(j+s//2)*nx+i+s//2; r_=ring_.tolist(); T_+=[(m,r_[k],r_[(k+1)%len(r_)]) for k in range(len(r_))]
    T_=np.array(T_,np.int64); used,inv=np.unique(T_,return_inverse=True); tris=inv.reshape(-1,3).astype(np.int32)
    jj,ii_=used//nx,used%nx; co=np.stack([xs[ii_],ys[jj],H[jj,ii_]],-1).astype(np.float32)
    me=bpy.data.meshes.new('sheet'); me.vertices.add(len(used)); me.vertices.foreach_set('co',co.ravel()); me.loops.add(tris.size); me.loops.foreach_set('vertex_index',tris.ravel())
    me.polygons.add(len(tris)); me.polygons.foreach_set('loop_start',np.arange(0,tris.size,3,dtype=np.int32)); me.polygons.foreach_set('use_smooth',np.ones(len(tris),bool))
    at=me.color_attributes.new('ink','FLOAT_COLOR','POINT'); at.data.foreach_set('color',C[jj,ii_].ravel()); me.update()
    me.normals_split_custom_set_from_vertices(N_[jj,ii_]); me.update()
    print('sheet: full grid %d vertices %d triangles; adaptive %d vertices %d triangles'%(ny*nx,(ny-1)*(nx-1)*2,len(used),len(tris)))
    return me
FULL=os.environ.get('FULL')=='1'
obj('sheet',full_sheet() if FULL else adaptive_sheet(),SHELL)
B=60
for x0,x1,y0,y1 in ((-B,X0,-B,B),(X1,B,-B,B),(X0,X1,-B,Y0),(X0,X1,Y1,B)):
    me=bpy.data.meshes.new('apron'); me.from_pydata([(x0,y0,0),(x1,y0,0),(x1,y1,0),(x0,y1,0)],[],[(0,1,2,3)]); at=me.color_attributes.new('ink','FLOAT_COLOR','POINT'); at.data.foreach_set('color',[0.0]*16); obj('apron',me,SHELL)
# ---------------------------------------------------------------- light
def area(loc,tgt,size,sy,e0,e1,c0,c1):
    l=bpy.data.lights.new('a','AREA'); l.shape='RECTANGLE'; l.size=size; l.size_y=sy; o=obj('a',l,None,loc); o.rotation_euler=(Vector(tgt)-Vector(loc)).to_track_quat('-Z','Y').to_euler()
    for f,e,c in ((NIGHT[0],e0,c0),(NIGHT[1],e1,c1)): l.energy=e; l.color=c; l.keyframe_insert('energy',frame=f); l.keyframe_insert('color',frame=f)
l=bpy.data.lights.new('sun','SUN'); l.angle=radians(16); o=obj('sun',l,None); o.rotation_euler=(-Vector((-1,.8,.78))).to_track_quat('-Z','Y').to_euler()
for f,e,c in ((NIGHT[0],3.3,(1,.95,.88)),(NIGHT[1],2.3,(.66,.78,1))): l.energy=e; l.color=c; l.keyframe_insert('energy',frame=f); l.keyframe_insert('color',frame=f)
area((20,-14,18),(0,0,0),16,16,1300,900,(.82,.9,1),(1,.55,.3))
w=bpy.data.worlds.new('w'); sc.world=w; w.use_nodes=True; bg=next(n for n in w.node_tree.nodes if n.type=='BACKGROUND'); bg.inputs[0].default_value=(.8,.88,1,1)
for f,e in ((NIGHT[0],.5),(NIGHT[1],.3)): bg.inputs[1].default_value=e; bg.inputs[1].keyframe_insert('default_value',frame=f)
nt=w.node_tree; lp=nt.nodes.new('ShaderNodeLightPath'); b2=nt.nodes.new('ShaderNodeBackground'); b2.inputs[0].default_value=(.86,.88,.92,1); ms=nt.nodes.new('ShaderNodeMixShader'); out=next(n for n in nt.nodes if n.type=='OUTPUT_WORLD')
nt.links.new(lp.outputs['Is Camera Ray'],ms.inputs[0]); nt.links.new(bg.outputs[0],ms.inputs[1]); nt.links.new(b2.outputs[0],ms.inputs[2]); nt.links.new(ms.outputs[0],out.inputs[0])
# ---------------------------------------------------------------- shots: frames, eye a->b, look a->b, lens, fstop
SH={'glide':(0,119,(-15.0,-10.2,2.6),(3.0,-8.2,4.2),(-8.6,-1.2,.2),(4.0,1.8,.2),30,.22),
 'mixer':(120,191,(-13.0,-1.0,2.3),(-8.6,-1.3,3.2),(-9.8,3.3,.3),(-7.9,3.4,.2),40,.2),
 'climate':(192,275,(3.7,-1.1,2.8),(-1.9,-1.3,4.3),(.2,3.3,.3),(0,3.4,.3),40,.22),
 'calc':(276,359,(-6.4,-10.2,3.2),(-8.9,-10.6,5.4),(-9.7,-4.0,.3),(-9.9,-3.6,.2),42,.24),
 'tape':(360,407,(12.6,-1.2,2.6),(10.0,-1.7,3.3),(8.3,3.2,.3),(8.6,3.3,.3),36,.24),
 'habitat':(408,455,(5.4,-10.2,3.0),(7.4,-10.6,4.4),(9.9,-3.9,.2),(9.6,-3.8,.2),40,.24),
 'rise':(456,671,(2.5,-13.4,3.4),(0,-6.6,28.5),(.3,-2.8,.2),(0,-1.15,0),36,.6)}
def setup(n):
    a,b,e0,e1,l0,l1,lens,fs=SH[n]; c=bpy.data.cameras.new(n); c.lens=lens; c.dof.use_dof=True; c.dof.aperture_fstop=fs; o=obj(n,c,None); 
    if 'glide'!=n: o.rotation_mode='QUATERNION'
    else: o.rotation_mode='QUATERNION'
    for f in range(a-1,b+2):
        u=(f-a)/(b-a); u=ease(min(1,u*1.18)) if n=='rise' else u; p=Vector(e0).lerp(Vector(e1),u); l=Vector(l0).lerp(Vector(l1),u); 
        if n=='glide': p.z+=.5*sin(pi*u)
        o.location=p; o.rotation_quaternion=(l-p).to_track_quat('-Z','Y'); c.dof.focus_distance=(l-p).length
        o.keyframe_insert('location',frame=f); o.keyframe_insert('rotation_quaternion',frame=f); c.dof.keyframe_insert('focus_distance',frame=f)
    return o,a,b
# ---------------------------------------------------------------- views
SH['comms']=(120,191,(-4.6,-10.8,7.2),(-2.8,-10.6,8.2),(-1.3,-3.1,.2),(-1.4,-3.0,.2),40,.24)
STILL={'mixer':155,'climate':233,'calc':317,'habitat':431,'comms':155,'rest':300}
REST=(-.55,-3.05,T+15.6); REST_LENS=50
def camera(n):
    if n!='rest': return setup(n)[0]
    c=bpy.data.cameras.new(n); c.lens=REST_LENS; c.dof.use_dof=False; return obj(n,c,None,REST)
MATS=[m for m in bpy.data.materials if m!=SCREEN]
def set_mode(night):
    for m in MATS:
        m.node_tree.animation_data_clear()
        for nd in m.node_tree.nodes:
            if nd.type=='VALUE': nd.outputs[0].default_value=night
    for o in sc.collection.objects:
        if o.type!='LIGHT': continue
        l=o.data; l.animation_data_clear()
        if l.type=='SUN': l.energy,l.color=[(3.3,(1,.95,.88)),(2.3,(.66,.78,1))][night]
        else: l.energy,l.color=[(1300,(.82,.9,1)),(900,(1,.55,.3))][night]
    w.node_tree.animation_data_clear(); bg.inputs[1].default_value=(.5,.3)[night]
def setup_cycles(samples,pct=100):
    r=sc.render; r.engine='CYCLES'; r.resolution_x,r.resolution_y=1920,1080; r.resolution_percentage=pct; r.fps=FPS; r.use_persistent_data=True; r.use_motion_blur=False
    p=bpy.context.preferences.addons['cycles'].preferences; p.compute_device_type='OPTIX'; p.get_devices()
    for d in p.devices: d.use=d.type=='OPTIX'
    cy_=sc.cycles; cy_.device='GPU'; cy_.samples=samples; cy_.use_denoising=True; cy_.denoiser='OPTIX'; cy_.denoising_use_gpu=True; cy_.max_bounces=5; cy_.diffuse_bounces=3; cy_.use_adaptive_sampling=True; cy_.adaptive_threshold=.01
def view_transform():
    for v in ('Khronos PBR Neutral','AgX'):
        try: sc.view_settings.view_transform=v; return v
        except TypeError: pass
# ---------------------------------------------------------------- dump for the real-time renderer
def dump(f0=120,f1=455):
    import json
    os.makedirs(OUT+'/dump',exist_ok=True); dg=bpy.context.evaluated_depsgraph_get(); sc.frame_set(f0)
    objs=[o for o in sc.collection.objects if o.type in ('MESH','FONT','CURVE')]
    mats=[]; names=[]
    for o in objs:
        m=o.data.materials[0]
        if m.name not in names: names.append(m.name)
    day_night={'shell':('#e9ebee','#282c34',.38,.25,0,1,0),'key':('#eff1f3','#30353e',.3,.4,.9,0,1),'ink':('#1f242b','#eceff4',.5,0,0,0,0),'mute':('#8a929e','#8f98a8',.6,0,0,0,0),'orange':('#ff5210','#ff7a3d',.3,.4,1.1,0,0),'outline':('#aab2be','#566072',.6,0,0,0,0),'slab':('#eff1f3','#30353e',.3,.4,0,0,0),'screen':('#000000','#000000',1,0,0,0,0)}
    for n in names:
        d,ni,rough,coat,glow,attr,ob=day_night[n]; mats.append(dict(name=n,day=lin(d)[:3],night=lin(ni)[:3],rough=rough,coat=coat,glow=glow,attr=attr,obj=ob))
    blob=bytearray(); out=[]; tv=0; tt=0
    for o in objs:
        ev=o.evaluated_get(dg); me=ev.to_mesh(); me.calc_loop_triangles(); nl=len(me.loops); nv=len(me.vertices); nt_=len(me.loop_triangles)
        co=np.empty(nv*3,np.float32); me.vertices.foreach_get('co',co); co=co.reshape(-1,3)
        lv=np.empty(nl,np.int32); me.loops.foreach_get('vertex_index',lv)
        cn=np.empty(nl*3,np.float32); me.corner_normals.foreach_get('vector',cn); cn=cn.reshape(-1,3)
        tl=np.empty(nt_*3,np.int32); me.loop_triangles.foreach_get('loops',tl)
        col=np.zeros((nv,4),np.float32)
        if o.name in ('sheet',) or o.name.startswith('apron'):
            me.color_attributes['ink'].data.foreach_get('color',col.ravel())
        key=np.concatenate([lv[:,None],np.round(cn*2000).astype(np.int32)],1)
        _,first,inv=np.unique(key,axis=0,return_index=True,return_inverse=True)
        V=np.concatenate([co[lv[first]],cn[first],col[lv[first]]],1).astype(np.float32); I=inv.ravel()[tl].astype(np.uint32)
        out.append(dict(name=o.name,mat=names.index(o.data.materials[0].name),voff=len(blob),nv=len(V))); blob+=V.tobytes(); out[-1].update(ioff=len(blob),ni=len(I)); blob+=I.tobytes(); tv+=len(V); tt+=len(I)//3
        ev.to_mesh_clear()
    A_=np.zeros((f1-f0+1,len(objs),20),np.float32)
    for f in range(f0,f1+1):
        sc.frame_set(f)
        for k,o in enumerate(objs):
            M_=o.matrix_world; A_[f-f0,k,:12]=[M_[i][j] for i in range(3) for j in range(4)]; A_[f-f0,k,12:16]=o.color; A_[f-f0,k,16]=0 if o.hide_render else 1
    anim_off=len(blob); blob+=A_.tobytes()
    cams={}
    for n in ('mixer','climate','calc','habitat','comms','rest'):
        c=camera(n); a,b=SH[n][:2] if n!='rest' else (f0,f0)
        fr=[]
        for f in range(a,b+1):
            sc.frame_set(f); bpy.context.view_layer.update(); M_=c.matrix_world
            fr.append(dict(eye=list(M_.translation),right=list(M_.col[0][:3]),up=list(M_.col[1][:3]),fwd=list(-Vector(M_.col[2][:3])),focus=c.data.dof.focus_distance))
        cams[n]=dict(a=a,b=b,still=STILL[n] if n!='rest' else a,lens=c.data.lens,fstop=c.data.dof.aperture_fstop if n!='rest' else 0,frames=fr)
    json.dump(dict(f0=f0,f1=f1,anim=anim_off,materials=mats,objects=out,cameras=cams,rest_frame=STILL['rest']),open(OUT+'/dump/scene.json','w'))
    open(OUT+'/dump/scene.bin','wb').write(blob)
    json.dump([{**e,'o':e['o'].name} if 'o' in e else e for e in EL],open(OUT+'/dump/elements.json','w'),default=float)
    print('elements: %d'%len(EL))
    print('dump: %d objects, %d vertices, %d triangles, %.1f MB'%(len(objs),tv,tt,len(blob)/1e6))
# ---------------------------------------------------------------- command line
# blender -b -P scene.py -- export
# blender -b -P scene.py -- stills [samples]           Cycles references into out/cycles
# blender -b -P scene.py -- video SHOT MODE [samples]  Cycles frames of a shot into out/frames/cycles-SHOT-MODE
# blender -b -P scene.py -- still NAME MODE DOF LIGHT SAMPLES FILE   one picture (checks)
print('view',view_transform())
if A[0]=='export': dump()
def shoot(n,night,dof,light,path,frame=None):
    set_mode(night); video_light(light); o=camera(n); sc.camera=o
    if n!='rest': o.data.dof.use_dof=dof
    sc.frame_set(STILL[n] if frame is None else frame); r=sc.render; r.filepath=path; bpy.ops.render.render(write_still=True)
    bpy.data.objects.remove(o)
if A[0]=='stills':
    setup_cycles(int(A[1]) if len(A)>1 else 128); names=('day','night')
    for night in (0,1):
        for n in STILL:
            for dof in ((0,) if n=='rest' else (1,0)):
                for light in ((1,0) if n in ('rest','comms') else (1,)):
                    shoot(n,night,dof,light,f'{OUT}/cycles/{n}-{names[night]}{"" if dof or n=="rest" else "-nodof"}{"" if light else "-nolight"}.png')
if A[0]=='still':
    setup_cycles(int(A[5])); shoot(A[1],['day','night'].index(A[2]),int(A[3]),int(A[4]),A[6])
if A[0]=='video':
    setup_cycles(int(A[3]) if len(A)>3 else 32); night=['day','night'].index(A[2]); set_mode(night); o=camera(A[1]); sc.camera=o; a,b=SH[A[1]][:2]
    for f in range(a,b+1):
        p=f'{OUT}/frames/cycles-{A[1]}-{A[2]}/{f-a:04d}.png'
        if os.path.exists(p): continue
        sc.frame_set(f); sc.render.filepath=p; bpy.ops.render.render(write_still=True)
