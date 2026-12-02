#!/usr/bin/env python3
"""Monta o vídeo final 1080x1920: fundo da marca + título + tela do app + legenda + narração + encerramento."""
import json, subprocess, sys, os
from PIL import Image, ImageDraw, ImageFont, ImageFilter

BASE = os.path.dirname(os.path.abspath(__file__))
REPO = '/home/user/diario-do-personal'
W, H = 1080, 1920
LEAD = 1.0
SX, SY, SW, SH = 228, 268, 624, 1350          # posição/tamanho da tela do app
FONT_B = '/usr/share/fonts/opentype/inter/InterDisplay-Bold.otf'
FONT_SB = '/usr/share/fonts/opentype/inter/Inter-SemiBold.otf'
FONT_M = '/usr/share/fonts/opentype/inter/Inter-Medium.otf'


def fundo():
    img = Image.new('RGB', (W, H), '#0B0D11')
    glow = Image.new('RGB', (W, H), '#0B0D11')
    d = ImageDraw.Draw(glow)
    d.ellipse((W * 0.35, -300, W * 1.5, 700), fill='#0F5D45')
    d.ellipse((-500, H - 700, 500, H + 300), fill='#0C3A2C')
    glow = glow.filter(ImageFilter.GaussianBlur(220))
    return Image.blend(img, glow, 0.85)


def fonte(p, s):
    return ImageFont.truetype(p, s)


def quadro(titulo, n, total):
    img = fundo().convert('RGBA')
    d = ImageDraw.Draw(img)
    # marca (centralizada)
    fm = fonte(FONT_SB, 26)
    marca = ('DIÁRIO DO PERSONAL  ·  PARA O ALUNO  ·  %d DE %d' if PARA_ALUNO else 'DIÁRIO DO PERSONAL  ·  TUTORIAL %d DE %d') % (n, total)
    if total <= 0:   # total 0 = sem "DE N" (vídeo novo sem regravar os anteriores)
        marca = ('DIÁRIO DO PERSONAL  ·  PARA O ALUNO  ·  %d' if PARA_ALUNO else 'DIÁRIO DO PERSONAL  ·  TUTORIAL %d') % n
    wm = d.textlength(marca, font=fm) + 28
    x0 = (W - wm) / 2
    d.ellipse((x0, 94, x0 + 14, 108), fill='#10B981')
    d.text((x0 + 28, 84), marca, font=fm, fill='#34D399')
    # título centralizado; a letra diminui até caber na largura
    tam = 60
    while d.textlength(titulo, font=fonte(FONT_B, tam)) > W - 120 and tam > 36:
        tam -= 2
    ft = fonte(FONT_B, tam)
    wt = d.textlength(titulo, font=ft)
    d.text(((W - wt) / 2, 132 + (60 - tam) / 2), titulo, font=ft, fill='#FFFFFF')
    # moldura do celular
    pad = 16
    d.rounded_rectangle((SX - pad, SY - pad, SX + SW + pad, SY + SH + pad), radius=64, fill='#111318', outline='#2A2F38', width=3)
    return img


def mascara():
    m = Image.new('L', (SW, SH), 0)
    ImageDraw.Draw(m).rounded_rectangle((0, 0, SW - 1, SH - 1), radius=48, fill=255)
    return m


def encerramento():
    img = fundo().convert('RGBA')
    d = ImageDraw.Draw(img)
    logo = Image.open(os.path.join(REPO, 'login/icon-512.png')).convert('RGBA').resize((260, 260))
    img.alpha_composite(logo, ((W - 260) // 2, 640))
    def centro(t, f, y, cor):
        w = d.textlength(t, font=f)
        d.text(((W - w) / 2, y), t, font=f, fill=cor)
    centro('Diário do Personal', fonte(FONT_B, 76), 950, '#FFFFFF')
    centro('Quem trabalha por hora, não tem tempo pra perder!', fonte(FONT_M, 36), 1060, '#C9F2E2')
    centro('diariodopersonal.com.br', fonte(FONT_SB, 40), 1180, '#34D399')
    return img


# ---------- destaques (cartões que aparecem sobre a tela, ex.: os motivos do crédito de aula) ----------
DEST_X, DEST_W, DEST_H, DEST_GAP, DEST_BASE = 110, 860, 116, 18, 1588   # DEST_BASE = borda de baixo da pilha


def cartao_destaque(n, texto):
    pad = 30
    img = Image.new('RGBA', (DEST_W + 2 * pad, DEST_H + 2 * pad), (0, 0, 0, 0))
    sombra = Image.new('RGBA', img.size, (0, 0, 0, 0))
    ImageDraw.Draw(sombra).rounded_rectangle((pad, pad + 10, pad + DEST_W, pad + DEST_H + 10), radius=34, fill=(0, 0, 0, 120))
    img = Image.alpha_composite(img, sombra.filter(ImageFilter.GaussianBlur(14)))
    d = ImageDraw.Draw(img)
    d.rounded_rectangle((pad, pad, pad + DEST_W, pad + DEST_H), radius=34, fill='#111318', outline='#10B981', width=4)
    cx, cy, r = pad + 66, pad + DEST_H / 2, 34
    d.ellipse((cx - r, cy - r, cx + r, cy + r), fill='#10B981')
    fn = fonte(FONT_B, 40)
    wn = d.textlength(str(n), font=fn)
    d.text((cx - wn / 2, cy - 25), str(n), font=fn, fill='#051B11')
    tam = 44
    while d.textlength(texto, font=fonte(FONT_B, tam)) > DEST_W - 150 and tam > 30:
        tam -= 2
    d.text((pad + 124, cy - tam * 0.62), texto, font=fonte(FONT_B, tam), fill='#FFFFFF')
    return img


def selo_destaque(texto):
    f = fonte(FONT_SB, 30)
    w = int(ImageDraw.Draw(Image.new('RGBA', (1, 1))).textlength(texto, font=f)) + 56
    img = Image.new('RGBA', (w, 60), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    d.rounded_rectangle((0, 0, w - 1, 59), radius=30, fill='#10B981')
    d.text((28, 11), texto, font=f, fill='#051B11')
    return img


def preparar_destaques(R, out):
    """Gera os PNGs e devolve [(arquivo, x, y, ini, fim)] em segundos do vídeo."""
    D = R.get('destaques')
    if not D:
        return []
    itens = D['itens']
    fim = LEAD + D['fim_t']
    lista = []
    topo = DEST_BASE - len(itens) * (DEST_H + DEST_GAP) + DEST_GAP
    for i, it in enumerate(itens):
        arq = os.path.join(out, 'destaque%d.png' % (i + 1))
        cartao_destaque(i + 1, it['texto']).save(arq)
        lista.append((arq, DEST_X - 30, topo + i * (DEST_H + DEST_GAP) - 30, LEAD + it['t'], fim))
    if D.get('titulo'):
        arq = os.path.join(out, 'destaque_titulo.png')
        selo = selo_destaque(D['titulo'])
        selo.save(arq)
        lista.insert(0, (arq, (W - selo.width) // 2, topo - 60 - 22, LEAD + D.get('titulo_t', itens[0]['t'] - 0.6), fim))
    return lista


def ass_time(t):
    t = max(0, t)
    h = int(t // 3600); m = int(t % 3600 // 60); s = t % 60
    return '%d:%02d:%05.2f' % (h, m, s)


def legenda(falas, tempos, caminho):
    cab = """[Script Info]
ScriptType: v4.00+
PlayResX: 1080
PlayResY: 1920
WrapStyle: 0

[V4+ Styles]
Format: Name, Fontname, Fontsize, PrimaryColour, SecondaryColour, OutlineColour, BackColour, Bold, Italic, Underline, StrikeOut, ScaleX, ScaleY, Spacing, Angle, BorderStyle, Outline, Shadow, Alignment, MarginL, MarginR, MarginV, Encoding
Style: L,Inter Medium,42,&H00FFFFFF,&H00FFFFFF,&H00000000,&H64000000,0,0,0,0,100,100,0,0,4,18,0,2,90,90,58,1

[Events]
Format: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text
"""
    linhas = []
    ini, fim = tempos['ini'], tempos['fim']
    for i, f in enumerate(falas):
        a = LEAD + ini[i]
        b = LEAD + fim[i] + 0.35
        if i + 1 < len(falas):
            b = min(b, LEAD + ini[i + 1] - 0.05)
        linhas.append('Dialogue: 0,%s,%s,L,,0,0,0,,%s' % (ass_time(a), ass_time(b), f))
    open(caminho, 'w', encoding='utf-8').write(cab + '\n'.join(linhas) + '\n')


def run(cmd):
    r = subprocess.run(cmd, capture_output=True, text=True)
    if r.returncode != 0:
        print(r.stderr[-3000:]); sys.exit(1)


PARA_ALUNO = False


def main(vid, n, total, nome_saida):
    global PARA_ALUNO
    PARA_ALUNO = vid.startswith('a')
    R = json.load(open(os.path.join(BASE, 'roteiros.json')))[vid]
    T = json.load(open(os.path.join(BASE, 'tempos.json')))[vid]
    out = os.path.join(BASE, 'out', vid)
    quadro(R['titulo'], n, total).convert('RGB').save(os.path.join(out, 'fundo.png'))
    mascara().save(os.path.join(out, 'mascara.png'))
    encerramento().convert('RGB').save(os.path.join(BASE, 'out', 'fim.png'))
    legenda(R['falas'], T, os.path.join(out, 'legenda.ass'))
    # 1) tela do app em vídeo constante
    run(['ffmpeg', '-y', '-f', 'concat', '-safe', '0', '-i', os.path.join(out, 'quadros.txt'),
         '-vf', 'fps=30,scale=%d:%d:flags=lanczos,format=yuv420p' % (SW, SH), '-c:v', 'libx264', '-crf', '16', '-preset', 'medium',
         os.path.join(out, 'tela.mp4')])
    dur = float(subprocess.check_output(['ffprobe', '-v', 'error', '-show_entries', 'format=duration', '-of', 'csv=p=0', os.path.join(out, 'tela.mp4')]))
    # 2) composição + destaques + legenda + narração
    dest = preparar_destaques(R, out)
    filtro = ('[1:v]format=rgba[t];[2:v]format=gray[m];[t][m]alphamerge[tm];'
              '[0:v][tm]overlay=%d:%d:shortest=1[b0];') % (SX, SY)
    entradas_dest = []
    for k, (arq, x, y, a, b) in enumerate(dest):
        entradas_dest += ['-loop', '1', '-framerate', '30', '-i', arq]
        filtro += ("[%d:v]format=rgba,fade=t=in:st=%.3f:d=0.35:alpha=1,fade=t=out:st=%.3f:d=0.4:alpha=1[d%d];"
                   "[b%d][d%d]overlay=x=%d:y='%d+40*max(0,1-(t-%.3f)/0.35)':enable='between(t,%.3f,%.3f)'[b%d];") % (
            4 + k, a, b, k, k, k, x, y, a, a, b + 0.45, k + 1)
    filtro += ('[b%d]subtitles=%s,format=yuv420p[v];'
               '[3:a]adelay=%d|%d,apad,atrim=0:%.3f[a]') % (len(dest), os.path.join(out, 'legenda.ass'), int(LEAD * 1000), int(LEAD * 1000), dur)
    run(['ffmpeg', '-y', '-loop', '1', '-framerate', '30', '-i', os.path.join(out, 'fundo.png'),
         '-i', os.path.join(out, 'tela.mp4'),
         '-loop', '1', '-framerate', '30', '-i', os.path.join(out, 'mascara.png'),
         '-i', os.path.join(BASE, vid + '.mp3')] + entradas_dest + [
         '-filter_complex', filtro, '-map', '[v]', '-map', '[a]', '-t', '%.3f' % dur,
         '-c:v', 'libx264', '-crf', '19', '-preset', 'medium', '-r', '30', '-c:a', 'aac', '-b:a', '160k', '-ar', '44100', '-ac', '2',
         os.path.join(out, 'corpo.mp4')])
    # 3) encerramento (2,6 s) com transição suave
    run(['ffmpeg', '-y', '-loop', '1', '-framerate', '30', '-t', '2.6', '-i', os.path.join(BASE, 'out', 'fim.png'),
         '-f', 'lavfi', '-t', '2.6', '-i', 'anullsrc=r=44100:cl=stereo',
         '-c:v', 'libx264', '-crf', '19', '-pix_fmt', 'yuv420p', '-r', '30', '-c:a', 'aac', '-b:a', '160k', '-shortest',
         os.path.join(out, 'fim.mp4')])
    off = dur - 0.5
    run(['ffmpeg', '-y', '-i', os.path.join(out, 'corpo.mp4'), '-i', os.path.join(out, 'fim.mp4'),
         '-filter_complex', '[0:v][1:v]xfade=transition=fade:duration=0.5:offset=%.3f,format=yuv420p[v];[0:a][1:a]acrossfade=d=0.5[a]' % off,
         '-map', '[v]', '-map', '[a]', '-c:v', 'libx264', '-crf', '19', '-preset', 'medium', '-c:a', 'aac', '-b:a', '160k',
         '-movflags', '+faststart', nome_saida])
    print('ok', nome_saida)


if __name__ == '__main__':
    main(sys.argv[1], int(sys.argv[2]), int(sys.argv[3]), sys.argv[4])
