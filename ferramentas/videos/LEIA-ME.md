# Tutoriais em vídeo — como regenerar

Os vídeos de `/login/videos/` (vertical 1080×1920) são a tela real do app gravada com um Supabase
**simulado** (`mock.js`, dados fictícios), narração da ElevenLabs (voz "Ruth", `eleven_multilingual_v2`)
e legenda simples.

1. Narração (vídeos `v1`…`v7` do Personal e `a1`…`a3` do aluno): um áudio por vídeo com o texto de `roteiros.json`, frases separadas por `<break time="1.0s" />`.
   Salvar como `v1.mp3` … `v7.mp3` nesta pasta.
2. Tempos das frases: `silencedetect` (pausas ≥ 0,9 s) → `tempos.json` (`ini`/`fim` de cada frase).
3. Servir o repositório: `python3 -m http.server 8765` na raiz.
4. Gravar: `node rec.js v1 "<ini em JSON>" <duração> out/v1` (ações de cada frase em `ROTEIRO`).
5. Montar: `python3 compose.py v1 1 7 final/01-cadastrar-aluno.mp4`.
6. Copiar o `.mp4` e gerar a capa: `ffmpeg -ss 4 -i X.mp4 -frames:v 1 -vf scale=540:-1 X.jpg`.

Se uma tela do app mudar, regrave só o vídeo afetado (o áudio pode ser reaproveitado).

**Vídeo 08 (conceder crédito de aula):** narração com `eleven_turbo_v2_5` (mesma voz Ruth; custa metade dos créditos
do `eleven_multilingual_v2`). Montado com `python3 compose.py v8 8 0 final/08-conceder-credito.mp4` — total `0`
mostra só "TUTORIAL 8" (os vídeos 1–7 dizem "DE 7"). Os cartões dos três motivos vêm de `destaques` em
`roteiros.json` (`titulo`, `titulo_t`, `fim_t` e `itens[].t` em segundos do áudio).
