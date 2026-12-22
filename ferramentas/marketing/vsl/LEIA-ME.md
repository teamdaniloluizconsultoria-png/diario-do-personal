# Vídeo de vendas horizontal (VSL) da página inicial

Resultado: `/login/videos/apresentacao.mp4` (1920x1080, 1min24) e a capa `apresentacao.jpg`.

Regras do Danilo: horizontal, no máximo 2 minutos, tudo acelerado, áudio nítido, um gancho novo o tempo todo, conta tudo o que o site contava e **sem fotos de pessoas** (só mensagens, relógio, texto grande e telas reais do app). Dados sempre fictícios.

Copie esta pasta para uma pasta de trabalho e rode nela (Python com numpy, edge-tts, ffmpeg e Playwright):

1. `roteiro.json`: as falas. `voz.py` gera a narração (uma por fala, com o tempo de cada palavra).
2. `mixvoz.py`: tira os silêncios, limpa e nivela a voz -> `voz.wav` e `tempo.json`.
3. `cap.js`: fotografa as telas do app com o simulador (`ferramentas/videos/mock.js`) -> `cap/`. Confira os caminhos no começo do arquivo.
4. `vsl.html`: as cenas, presas às palavras da narração. `monta.py` junta tudo em `pag.html`, com `render(t)`.
5. `som.py`: efeitos sintetizados + trilhas (`tensao.mp3`, `animada.mp3`) + voz -> `audio.wav`. Precisa de `sx.json`: a lista `SX` da página, em `[nome, segundo, volume]`.
6. `quadros.js <início> <passo> <total>`: fotografa os quadros a 30 por segundo. Rode 4 em paralelo (0 4 N, 1 4 N, 2 4 N, 3 4 N).
7. Junte: `ffmpeg -framerate 30 -i fr/%05d.jpg -i audio.wav -c:v libx264 -crf 25 -maxrate 1500k -bufsize 3000k -pix_fmt yuv420p -c:a aac -b:a 160k -movflags +faststart -shortest vsl.mp4`.
8. Capa: `capa.html` fotografada em 1280x720.

Antes de publicar, veja uma folha com 1 quadro a cada segundo: texto cortado, datas com o dia da semana certo e legenda legível em 360 px de largura.

## Anúncio vertical (`anuncio/`)

Mesmo processo em 1080x1920, com o texto importante entre 285 e 1330 px (os botões do Instagram cobrem o resto). A versão do feed é o mesmo vídeo cortado: `-vf crop=1080:1350:0:215`. A imagem é `img.html` em 1080x1350. Usa os arquivos `voz.py`, `mixvoz.py`, `monta.py`, as trilhas e a pasta `cap/` do vídeo do site. Resultados em `/marketing/anuncios/`. Link do anúncio: `https://www.diariodopersonal.com.br/?o=ads`.
