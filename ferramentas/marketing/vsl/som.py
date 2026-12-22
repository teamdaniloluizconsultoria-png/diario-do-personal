# efeitos sintetizados + trilhas + voz -> audio.wav
import json,subprocess,numpy as np
SR=48000;TT=json.load(open('tempo.json'));fim=TT['fim'];DUR=round(fim+2.0,2);N=int(DUR*SR);rng=np.random.default_rng(7)
def tt(d):return np.arange(int(d*SR))/SR
def env(x,a,d):n=len(x);t=np.arange(n)/SR;return x*np.minimum(t/a,1)*np.exp(-t/d)
def bp(x,f1,f2):
    X=np.fft.rfft(x);f=np.fft.rfftfreq(len(x),1/SR);X*=1/(1+(f/f2)**6)*(1-1/(1+(f/max(f1,1))**6));return np.fft.irfft(X,len(x))
def noise(d):return rng.standard_normal(int(d*SR))
def norm(x,v):return x/np.max(np.abs(x))*v
t=tt(.3);FX={}
FX['tique']=norm(env(bp(noise(.06),1800,6000),.0005,.008),.22)
FX['pop']=norm(env(np.sin(2*np.pi*np.cumsum(420+520*np.minimum(tt(.12)/.05,1))/SR),.002,.03),.26)
FX['tap']=norm(env(bp(noise(.09),900,5200),.0005,.012)*.6+env(np.sin(2*np.pi*170*tt(.09)),.001,.02),.42)
FX['tecla']=norm(env(bp(noise(.04),1500,7000),.0004,.006),.10)
b=tt(.5);FX['slam']=norm(env(np.sin(2*np.pi*np.cumsum(48+95*np.exp(-b/.05))/SR),.002,.13)+.35*env(bp(noise(.5),200,3500),.001,.04),.62)
def sweep(d,up):
    x=noise(d);n=len(x);o=np.zeros(n);H=1024;w=np.hanning(2*H)
    for i in range(0,n-2*H,H):
        p=i/n;f=400+5200*(p if up else np.sin(np.pi*p));o[i:i+2*H]+=bp(x[i:i+2*H],f*.55,f*1.6)*w
    return o*(np.linspace(0,1,n)**2 if up else np.sin(np.pi*np.linspace(0,1,n))**2)
FX['zap']=norm(sweep(.26,0),.20);FX['sobe']=norm(sweep(1.1,1),.30)
n2=tt(.7);FX['notif']=norm(env(np.sin(2*np.pi*1046*n2)+.3*np.sin(2*np.pi*2092*n2),.003,.10)+np.pad(env(np.sin(2*np.pi*1568*tt(.55)),.003,.16),(int(.11*SR),9999))[:len(n2)],.36)
v=tt(.42);FX['vibra']=norm(np.sin(2*np.pi*155*v)*(np.sin(2*np.pi*22*v)>-.3)*np.minimum(1,(v[-1]-v)/.03),.34)
m=tt(1.2);FX['brilho']=norm(sum(np.pad(env(np.sin(2*np.pi*f*tt(1.2-i*.05)),.003,.22),(int(i*.05*SR),0))[:int(1.15*SR)] for i,f in enumerate([784,988,1175,1568])),.22)
FX['caixa']=norm(env(bp(noise(.7),3000,9000),.001,.03)[:int(.7*SR)]+.8*env(np.sin(2*np.pi*2093*tt(.7))+.6*np.sin(2*np.pi*2637*tt(.7)),.002,.16),.34)
f=tt(1.6);FX['final']=norm(sum(env(np.sin(2*np.pi*q*f),.004,.5) for q in(196,392,494,587,784)),.30)
fx=np.zeros(N+SR*3)
for nome,q,vol in json.load(open('sx.json')):
    x=FX[nome]*vol;i=max(0,int(q*SR));
    if nome=='sobe':i=max(0,int(q*SR)-len(x))
    fx[i:i+len(x)]+=x
fx=fx[:N]
def dec(p):return np.frombuffer(subprocess.run(['ffmpeg','-v','error','-i',p,'-f','f32le','-ac','1','-ar',str(SR),'-'],capture_output=True).stdout,np.float32).astype(float)
voz=dec('voz.wav')[:N];voz=np.pad(voz,(0,N-len(voz)))
an,te=dec('animada.mp3'),dec('tensao.mp3');vir=next(p['t'] for p in TT['P'] if p['s']==7)-.08;iv=int(vir*SR)
mus=np.zeros(N);a=te[:iv].copy();a[-int(.35*SR):]*=np.linspace(1,0,int(.35*SR));mus[:len(a)]+=a*1.05
# trilha animada: emenda a cada nº inteiro de compassos (118 BPM) e termina com o acorde final original
bar=4*60/118;falta=DUR-vir;L=len(an);cauda=int(min(L/SR,38)*SR);ini_f=N-L+int(.2*SR)
k=int((ini_f/SR-vir)//bar)
corte=iv+int(round((ini_f-iv)/ (bar*SR))*bar*SR);seg=an[:corte-iv+int(.03*SR)].copy()
if corte-iv>L-int(4*SR):  # precisa repetir o miolo
    um=int(round(16*bar*SR))
    seg=np.concatenate([an[:um]]*((corte-iv)//um+2))[:corte-iv+int(.03*SR)]
xf=int(.03*SR);seg[-xf:]*=np.linspace(1,0,xf);mus[iv:iv+len(seg)]+=seg[:N-iv]
z=an.copy();z[:xf]*=np.linspace(0,1,xf);q=min(len(z),N-corte);mus[corte:corte+q]+=z[:q]
fo=int(.9*SR);mus[-fo:]*=np.linspace(1,0,fo)
# a música abaixa quando a voz fala
e=np.abs(voz);w=int(.06*SR);e=np.convolve(e,np.ones(w)/w,'same');d=1-.55*np.clip(e/.05,0,1);w=int(.12*SR);d=np.convolve(d,np.ones(w)/w,'same')
rms=lambda x:np.sqrt(np.mean(x[np.abs(x)>1e-4]**2))
mus*=rms(voz)*.30/rms(mus);mus=mus-bp(mus,1200,4200)*.45  # abre espaço para a voz
mix=voz+mus*d+fx*.55
mix.astype(np.float32).tofile('mix.f32')
subprocess.run(['ffmpeg','-v','error','-y','-f','f32le','-ar',str(SR),'-ac','1','-i','mix.f32','-af','alimiter=limit=0.89:level=false,loudnorm=I=-14:TP=-1.2:LRA=7','-ar',str(SR),'audio.wav'],check=True)
sv=rms(voz);print('duração',DUR,'virada',vir,'| voz x música dB',20*np.log10(sv/rms(mus*d)),'| voz x efeitos dB',20*np.log10(sv/rms(fx*.55)))
print(subprocess.run("ffmpeg -hide_banner -i audio.wav -af ebur128=peak=true -f null - 2>&1 | grep -E 'I:|LRA:|Peak:' | tail -3",shell=True,capture_output=True,text=True).stdout)
