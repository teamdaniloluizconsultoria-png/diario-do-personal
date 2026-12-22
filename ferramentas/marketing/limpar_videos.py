#!/usr/bin/env python3
"""Apaga do site, a cada 20 dias, os vídeos já postados no Instagram (pedido do Danilo, 2026-12-22).

Uso (na raiz do repositório):
  python3 ferramentas/marketing/limpar_videos.py            só mostra o que faria
  python3 ferramentas/marketing/limpar_videos.py --apagar   apaga (só se já passaram 20 dias)

Só alcança marketing/AAAA-MM-DD/*.mp4. Nunca toca em login/videos, video/, imagens ou textos.
Os vídeos dos últimos 3 dias ficam, para dar tempo de republicar se o Instagram falhar.
A data da última limpeza fica em marketing/LIMPEZA.md. O arquivo apagado continua no histórico do Git.
"""
import datetime as dt, pathlib, re, sys
CADA, GUARDAR = 20, 3
raiz = pathlib.Path(__file__).resolve().parents[2] / "marketing"
reg = raiz / "LIMPEZA.md"
hoje = (dt.datetime.now(dt.timezone.utc) - dt.timedelta(hours=3)).date()
for a in sys.argv[1:]:
    if a.startswith("--hoje="): hoje = dt.date.fromisoformat(a[7:])  # só para teste
ultima = dt.date.fromisoformat(re.findall(r"^- (\d{4}-\d\d-\d\d)", reg.read_text("utf8"), re.M)[-1])
proxima = ultima + dt.timedelta(days=CADA)
if hoje < proxima:
    print(f"NADA A FAZER: próxima limpeza em {proxima:%d/%m/%Y}"); sys.exit(0)
alvo = []
for p in sorted(raiz.iterdir()):
    if p.is_dir() and re.fullmatch(r"\d{4}-\d\d-\d\d", p.name) and (hoje - dt.date.fromisoformat(p.name)).days >= GUARDAR:
        alvo += sorted(p.glob("*.mp4"))
mb = sum(f.stat().st_size for f in alvo) / 1e6
print(f"LIMPAR: {len(alvo)} vídeos, {mb:.1f} MB"); [print(" ", f.relative_to(raiz.parent)) for f in alvo]
if "--apagar" in sys.argv:
    for f in alvo: f.unlink()
    with reg.open("a", encoding="utf8") as h: h.write(f"- {hoje} · {len(alvo)} vídeos apagados ({mb:.1f} MB)\n")
    print("APAGADOS")
