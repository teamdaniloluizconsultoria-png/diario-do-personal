# corta silêncio das pontas, junta com respiros curtos, trata a voz e gera palavras.json com o tempo final
import json,subprocess,numpy as np
R=json.load(open('roteiro.json'));W=json.load(open('fem/w.json'));SR=48000
GAP=[.10,.16,.16,.14,.18,.12,.40,.22,.12,.18,.24,.18,.12,.16,.20,.14,.26,.18,0]
def dec(f):
    b=subprocess.run(['ffmpeg','-v','error','-i',f,'-f','f32le','-ac','1','-ar',str(SR),'-'],capture_output=True).stdout;return np.frombuffer(b,np.float32).copy()
out=[np.zeros(int(.12*SR),np.float32)];pos=.12;P=[];S=[]
for i,t in enumerate(R):
    a=dec(f'fem/{i:02d}.mp3');e=np.abs(a);on=np.where(e>.012)[0];s=max(0,on[0]-int(.02*SR));f=min(len(a),on[-1]+int(.05*SR))
    # respiros internos longos (>0,28 s) encurtados para 0,2 s
    seg=a[s:f].copy();env=np.convolve(np.abs(seg),np.ones(480)/480,'same');q=env<.006;cortes=[];k=0
    while k<len(seg):
        if q[k]:
            j=k
            while j<len(seg) and q[j]:j+=1
            if j-k>.28*SR:cortes.append((k+int(.1*SR),j-int(.1*SR)))
            k=j
        else:k+=1
    keep=np.ones(len(seg),bool)
    for x,y in cortes:keep[x:y]=False
    cum=np.cumsum(keep)
    S.append(round(pos,3))
    for w,o,d in W[i]:
        a0=int(np.clip((o)*SR-s,0,len(seg)-1));a1=int(np.clip((o+d)*SR-s,0,len(seg)-1))
        P.append({'w':w,'s':i,'t':round(pos+cum[a0]/SR,3),'f':round(pos+cum[a1]/SR,3)})
    seg=seg[keep];n=240;seg[:n]*=np.linspace(0,1,n);seg[-n:]*=np.linspace(1,0,n)
    out+=[seg,np.zeros(int(GAP[i]*SR),np.float32)];pos+=len(seg)/SR+GAP[i]
S.append(round(pos,3));a=np.concatenate(out+[np.zeros(int(1.6*SR),np.float32)])
open('voz.f32','wb').write(a.tobytes())
flt="highpass=f=75,equalizer=f=240:t=q:w=1:g=-2.2,equalizer=f=3200:t=q:w=1.1:g=3,equalizer=f=6200:t=q:w=2:g=-1,treble=g=3:f=9000,acompressor=threshold=0.09:ratio=3.2:attack=4:release=90:makeup=2.2,deesser=i=0.35,loudnorm=I=-15:TP=-1.5:LRA=6"
subprocess.run(['ffmpeg','-v','error','-y','-f','f32le','-ar',str(SR),'-ac','1','-i','voz.f32','-af',flt,'-ar',str(SR),'voz.wav'],check=True)
json.dump({'S':S,'P':P,'fim':round(pos,2)},open('tempo.json','w'),ensure_ascii=False)
print('fim da voz',pos);
for i in range(len(R)):print(i,S[i],R[i][:60])
