#!/usr/bin/env python3
"""The film's sound, made from nothing (no sample, no recording): music.py OUT.wav SECONDS [EVENTS].
100 beats a minute. EVENTS, a line each: "SECONDS NAME", NAME of click, soft, land, whoosh, key, chime."""
import sys, wave
import numpy as np
R = 48000; BEAT = .6; BAR = 2.4; T = float(sys.argv[2]); BARS = int(np.ceil(T / BAR)); n = int(R * T); rng = np.random.default_rng(7)
dry=np.zeros((2,n)); wet=np.zeros((2,n))
hz=lambda m:440*2**((m-69)/12)
bar=lambda b,beat=1:(b-1)*BAR+(beat-1)*BEAT
def put(x,at,g=1,pan=.5,send=.3):
    j=int(at*R)
    if j<0: x=x[-j:]; j=0   # what begins before the start is cut there, not left out (the first chord swells in early)
    if j>=n: return
    x=x[:n-j]; s=np.stack([x*np.cos(pan*np.pi/2),x*np.sin(pan*np.pi/2)])*g*1.414
    dry[:,j:j+x.size]+=s; wet[:,j:j+x.size]+=s*send
def low(x,f):   # gentle low pass, by spectrum
    X=np.fft.rfft(x); q=np.fft.rfftfreq(x.size,1/R); return np.fft.irfft(X/(1+(q/f)**4)**.5,x.size)
def band(x,a,b):
    X=np.fft.rfft(x); q=np.fft.rfftfreq(x.size,1/R); return np.fft.irfft(X/(1+(q/b)**6)**.5*(q/a)**2/(1+(q/a)**4)**.5,x.size)
# four chords, two bars each; they lift for the second half
A=((45,57,60,64,71),(41,57,60,64,67),(48,55,60,64,71),(43,55,59,62,69))
B=((41,57,60,64,69),(43,59,62,67,71),(45,60,64,67,72),(48,60,64,67,74))
chords=[(B if BARS*.6<b else A)[((b-1)//2)%4] for b in range(1,BARS+1)]
chords[-2:]=[(48,55,60,64,71)]*2
def level(b): # how much is playing
    last=b>BARS-2
    return dict(pad=1.1 if last else 1, arp=0 if b<2 else .5 if b<4 else .45 if last else 1, kick=0 if b<3 or last else 1,
                hat=0 if b<5 or last else 1, bass=0 if b<3 or b>BARS-1 else 1, clap=1 if BARS*.62<b<=BARS-3 else 0)
# pad: detuned, slow in and out over two bars
for b in range(1,BARS+1,2):
    N=int((2*BAR+1.6)*R); s=np.arange(N)/R; e=np.minimum(s/1.1,1)*np.clip((2*BAR+1.6-s)/1.6,0,1)
    for m in chords[b-1]:
        for d,p in ((-.06,.2),(.06,.8),(0,.5)):
            f=hz(m+d); x=sum(np.sin(2*np.pi*f*h*s+rng.random()*6.3)/h**2.0*(1+.25*np.sin(2*np.pi*.13*s+h)) for h in range(1,7))
            put(x*e,bar(b)-.35,.017*level(b)['pad'],p,.5)
seq=[4,2,3,1,4,3,2,3]
for b in range(1,BARS+1):
    c=chords[b-1]; v=level(b)
    for i in range(8):
        at=bar(b)+i*BEAT/2
        if v['arp']:
            N=int(1.1*R); s=np.arange(N)/R; f=hz(c[seq[i]]+12)
            x=np.sin(2*np.pi*f*s+1.5*np.exp(-s*10)*np.sin(2*np.pi*2*f*s))*np.exp(-s*5)
            put(x,at,.05*v['arp']*(1 if i%4==0 else .72),.5+.33*np.sin(i*1.1+b),.55)
        if v['hat'] and i%2==1:
            N=int(.06*R); s=np.arange(N)/R; put(band(rng.normal(size=N),7000,14000)*np.exp(-s*90),at,.05,.6,.1)
    for q in range(4):
        at=bar(b)+q*BEAT
        if v['kick']:
            N=int(.4*R); s=np.arange(N)/R; put(np.sin(2*np.pi*(46*s+7*(1-np.exp(-s*30))))*np.exp(-s*9),at,.34 if q%2==0 else .24,.5,.03)
        if v['clap'] and q%2==1:
            N=int(.18*R); s=np.arange(N)/R; put(band(rng.normal(size=N),900,3500)*np.exp(-s*26),at,.11,.45,.4)
    if v['bass']:
        for q,g in ((0,1),(1.5,.7),(2.5,.8)):
            N=int(.75*R); s=np.arange(N)/R; f=hz(c[0]-12 if c[0]>44 else c[0]); put((np.sin(2*np.pi*f*s)+.3*np.sin(4*np.pi*f*s))*np.exp(-s*3.2)*np.minimum(s*200,1),bar(b)+q*BEAT,.17*g*v['bass'],.5,.04)
def swell(at,dur,g):  # rises into a scene
    N=int(dur*R); s=np.arange(N)/R; put(band(rng.normal(size=N),500,5000)*(s/dur)**3,at-dur,g,.5,.6)
def boom(at,g=.4):
    N=int(2.4*R); s=np.arange(N)/R; put(np.sin(2*np.pi*(34*s+9*(1-np.exp(-s*4))))*np.exp(-s*1.7),at,g,.5,.2)
def event(at,name):
    def noise(N): return rng.normal(size=N)
    if name in('click','soft','key'):
        g,f={'click':(.22,190),'soft':(.12,150),'key':(.07,320)}[name]; N=int(.09*R); s=np.arange(N)/R
        put(np.sin(2*np.pi*f*s)*np.exp(-s*60)+low(noise(N),6000)*np.exp(-s*380)*.6,at,g,.5,.18)
    elif name=='land':
        N=int(.5*R); s=np.arange(N)/R; put(np.sin(2*np.pi*(62*s+4*(1-np.exp(-s*25))))*np.exp(-s*11)+low(noise(N),700)*np.exp(-s*45)*.8,at,.36,.5,.25)
    elif name=='whoosh':
        N=int(1.2*R); s=np.arange(N)/R; put(band(noise(N),250,2200)*np.sin(np.pi*s/1.2)**2,at-.6,.07,.5,.4)
    elif name=='chime':
        N=int(2*R); s=np.arange(N)/R; put(sum(np.sin(2*np.pi*hz(m)*s)*np.exp(-s*(3+k)) for k,m in enumerate((84,88,91))),at,.05,.6,.7)
if len(sys.argv)>3:
    for line in open(sys.argv[3]):
        w=line.split()
        if w and w[0][0]!='#': event(float(w[0]),w[1])
# a room: noise that dies in 2.2 s, other for each ear
N=int(2.2*R); s=np.arange(N)/R
for ch in (0,1):
    ir=low(rng.normal(size=N),5200)*np.exp(-s*3.1)*np.minimum(s*60,1); ir/=np.sqrt((ir**2).sum()); size=1<<int(np.ceil(np.log2(n+N)))
    wet[ch]=np.fft.irfft(np.fft.rfft(wet[ch],size)*np.fft.rfft(ir,size),size)[:n]
t=np.arange(n)/R; y=dry+wet*.8; y*=np.clip(t/1.0,0,1)*np.clip((T-.05-t)/3.0,0,1)
y=np.tanh(y/np.percentile(np.abs(y),99.95)*1.05)*.82
w=wave.open(sys.argv[1],'wb'); w.setnchannels(2); w.setsampwidth(2); w.setframerate(R); w.writeframes((y.T*32767).astype('<i2').tobytes())
