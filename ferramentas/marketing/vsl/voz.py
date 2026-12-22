# narra trecho a trecho (24 kHz, 96 kbps), junta com pausas curtas e guarda o tempo de cada palavra
import asyncio,edge_tts,json,os,sys,subprocess,inspect
import edge_tts.communicate as C
voz,rate,out=sys.argv[1:4]; os.makedirs(out,exist_ok=True)
src=inspect.getsource(C)
if '48kbitrate' in src:
    import types; m=types.ModuleType('edge_tts.communicate'); m.__package__='edge_tts'; m.__file__=C.__file__
    sys.modules['edge_tts.communicate']=m; exec(compile(src.replace('audio-24khz-48kbitrate-mono-mp3','audio-24khz-96kbitrate-mono-mp3').replace('BYTES_PER_SECOND = 48','BYTES_PER_SECOND = 96'),C.__file__,'exec'),m.__dict__); Comm=m.Communicate
else: Comm=C.Communicate
R=json.load(open('roteiro.json'))
async def um(i,t):
    for k in range(4):
        try:
            c=Comm(t,voz,rate=rate,boundary='WordBoundary',proxy=os.environ.get('HTTPS_PROXY'));w=[];b=b''
            async for ch in c.stream():
                if ch['type']=='audio':b+=ch['data']
                elif ch['type']=='WordBoundary':w.append([ch['text'],ch['offset']/1e7,ch['duration']/1e7])
            open(f'{out}/{i:02d}.mp3','wb').write(b);return w
        except Exception as e: err=e;await asyncio.sleep(1.5)
    raise err
async def main():
    W=[]
    for k in range(0,len(R),5): W+=await asyncio.gather(*[um(i,R[i]) for i in range(k,min(k+5,len(R)))])
    json.dump(W,open(f'{out}/w.json','w'),ensure_ascii=False)
asyncio.run(main())
print(voz,rate,subprocess.run(f"for f in {out}/[0-9]*.mp3; do ffprobe -v error -show_entries format=duration,bit_rate -of csv=p=0 $f; done | awk -F, '{{s+=$1;b=$2}}END{{print s,b}}'",shell=True,capture_output=True,text=True).stdout)
