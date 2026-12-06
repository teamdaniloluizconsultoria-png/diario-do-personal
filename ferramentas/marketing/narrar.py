# Narração com marcação de tempo de cada palavra (voz Francisca, só português).
# Uso: SSL_CERT_FILE=/root/.ccr/ca-bundle.crt python3 narrar.py roteiro.txt PASTA_SAIDA [velocidade, ex. +8%]
# Gera PASTA_SAIDA/voz.mp3 e PASTA_SAIDA/palavras.json ([{w,t,d}] em segundos).
import asyncio, edge_tts, os, json, sys
txt = open(sys.argv[1], encoding='utf-8').read().strip().replace('\n', ' ')
out = sys.argv[2]; rate = sys.argv[3] if len(sys.argv) > 3 else '+8%'
os.makedirs(out, exist_ok=True)
async def main():
    c = edge_tts.Communicate(txt, 'pt-BR-FranciscaNeural', rate=rate, boundary='WordBoundary', proxy=os.environ.get('HTTPS_PROXY'))
    words = []
    with open(os.path.join(out, 'voz.mp3'), 'wb') as f:
        async for ch in c.stream():
            if ch['type'] == 'audio': f.write(ch['data'])
            elif ch['type'] == 'WordBoundary': words.append({'w': ch['text'], 't': round(ch['offset']/1e7, 3), 'd': round(ch['duration']/1e7, 3)})
    json.dump(words, open(os.path.join(out, 'palavras.json'), 'w'), ensure_ascii=False)
    for i, w in enumerate(words): print(i, w['t'], w['w'])
asyncio.run(main())
