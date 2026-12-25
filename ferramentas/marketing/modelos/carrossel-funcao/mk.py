# telas em cap/ (3x). crop(img,x,y,w,h em px css da tela, largura no slide)
def crop(img,x,y,w,h,W,extra=''):
    k=W/w
    return f'<div class="cr" style="width:{W}px;height:{h*k:.1f}px;{extra}"><img src="cap/{img}.png" style="width:{390*k:.1f}px;left:{-x*k:.1f}px;top:{-y*k:.1f}px"></div>'
def tel(img,W,H,extra=''):
    return f'<div class="tel" style="width:{W}px;height:{H}px;{extra}"><img src="cap/{img}.png" style="width:{W-14}px"></div>'
top='<div class="br"><img src="logo.svg"><b>Diário do Personal</b></div>'
def sl(n,cls,body): return f'<section id="c{n}" class="s {cls}">{top}{body}</section>'
P=lambda n,t:f'<div class="pas"><i>{n}</i><h2>{t}</h2></div>'
S=[]
S.append(sl(1,'d','<h1 style="top:84px">Vai folgar no<br>Ano Novo?</h1><p class="sub" style="top:206px">Feche a agenda em 1 minuto.</p>'+tel('f2',318,520,'left:111px;top:262px')+''))
S.append(sl(2,'',P(1,'Escolha os dias')+'<p class="tx">Na Agenda, toque em <b>Fechar agenda</b> e marque o primeiro e o último dia.</p>'
 +'<div class="cx" style="top:232px">'+crop('f2',31,206,328,76,444)+crop('f2',31,360,328,130,444,'margin-top:16px')+'</div>'
 +'<p class="nt" style="top:592px">O app mostra na hora quem tem aula nesses dias.</p>'))
S.append(sl(3,'',P(2,'Escreva o motivo')+'<p class="tx">Você escreve uma vez. Quem usa o app já vê o aviso ao abrir.</p>'
 +'<div class="lb" style="top:226px">VOCÊ ESCREVE</div><div class="cx" style="top:252px">'+crop('f2',31,283,328,71,444)+'</div>'
 +'<div class="lb g" style="top:404px">O ALUNO VÊ</div><div class="cx" style="top:430px;padding:0;background:none;box-shadow:none">'+'<div class="cr" style="width:484px;height:180px;border-radius:24px;box-shadow:0 12px 34px rgba(17,19,24,.13)"><img src="cap/a4.png" style="width:488px;left:-2px;top:-1px"></div></div>'))
S.append(sl(4,'',P(3,'Vai repor ou não?')+'<p class="tx">Você decide. O app faz o resto.</p>'
 +'<div class="cx" style="top:200px">'+crop('f2',31,498,328,178,444)+'</div>'
 +'<div class="op" style="top:496px"><b>Vou repor</b><span>Cada aula vira um crédito com prazo, de 15 a 90 dias.</span></div>'
 +'<div class="op" style="top:582px"><b>Não vou repor</b><span>As aulas só saem da agenda, sem crédito.</span></div>'))
S.append(sl(5,'',P('✓','Agenda fechada')+'<p class="tx">Ninguém marca reposição nesses dias e a mensalidade não muda.</p>'
 +'<div class="cx" style="top:232px;padding:0;overflow:hidden">'+crop('f5',0,88,390,228,484)+'</div>'
 +'<p class="nt" style="top:544px">Mudou de ideia? Toque em <b>Reabrir este dia</b><br>e as aulas voltam para a agenda.</p>'))
S.append(sl(6,'',P('↻','O aluno remarca sozinho')+'<p class="tx">Ele escolhe entre os horários que você liberou.</p>'
 +'<div class="cx" style="top:200px;padding:0;overflow:hidden"><img src="cap/a3.png" style="width:484px;display:block"></div>'
 +'<p class="nt" style="top:NTpx">Sem trocar mensagem para achar horário.</p>'))
S.append(sl(7,'d','<h1 style="top:92px;font-size:50px">Feche a agenda<br>e descanse.</h1><p class="sub" style="top:216px;font-size:22px">Feriado, folga ou viagem.</p>'
 +'<div class="of"><b>Teste grátis por 30 dias</b><span>Sem cartão · sem compromisso</span><em>Crie sua conta pelo link na bio 👆</em></div>'
 +'<p class="bd">Quem trabalha por hora,<br>não tem tempo pra perder!</p>'))
css='''*{box-sizing:border-box;margin:0;padding:0}body{font-family:Inter,sans-serif;background:#888;-webkit-font-smoothing:antialiased}
.s{position:relative;width:540px;height:675px;overflow:hidden;background:#EEF0F4;color:#111318;margin-bottom:10px}
.d{background:radial-gradient(circle at 80% 0,#0f6b4d 0,#0a3d2f 48%,#071c17 100%);color:#fff}
.br{position:absolute;left:28px;top:26px;display:flex;align-items:center;gap:9px;font-size:15px}.br img{width:30px;height:30px}.br b{font-weight:700}
h1{position:absolute;left:28px;right:28px;text-align:center;font-size:54px;line-height:1.06;letter-spacing:-.035em;font-weight:800}
.sub{position:absolute;left:28px;right:28px;text-align:center;font-size:26px;font-weight:600;color:#5eead4}
.pas{position:absolute;left:28px;right:20px;top:80px;display:flex;align-items:center;gap:14px}.pas i{flex:none;width:50px;height:50px;border-radius:50%;background:#10B981;color:#fff;font-style:normal;font-weight:800;font-size:28px;display:flex;align-items:center;justify-content:center}
h2{font-size:37px;letter-spacing:-.035em;font-weight:800;white-space:nowrap}
.tx{position:absolute;left:28px;right:28px;top:146px;font-size:21px;line-height:1.38;color:#3b3f49}.tx b,.nt b{color:#111318}
.cx{position:absolute;left:28px;width:484px;padding:20px;background:#fff;border-radius:24px;box-shadow:0 12px 34px rgba(17,19,24,.13)}
.cr{position:relative;overflow:hidden}.cr img{position:absolute;display:block}
.nt{position:absolute;left:28px;right:28px;text-align:center;font-size:20px;line-height:1.4;font-weight:600;color:#047857}
.lb{position:absolute;left:32px;font-size:14px;font-weight:800;letter-spacing:.08em;color:#6E6E73}.lb.g{color:#047857}
.op{position:absolute;left:28px;right:28px;height:76px;background:#fff;border-radius:18px;padding:13px 20px;box-shadow:0 6px 18px rgba(17,19,24,.07)}.op b{display:block;font-size:20px;font-weight:800}.op span{font-size:17px;color:#3b3f49}
.tel{position:absolute;border:7px solid #0b0d11;border-radius:44px;overflow:hidden;background:#fff;box-shadow:0 24px 60px rgba(0,0,0,.5)}.tel img{display:block}
.of{position:absolute;left:28px;right:28px;top:286px;background:#fff;color:#111318;border-radius:26px;padding:28px 20px 26px;text-align:center}.of b{display:block;font-size:36px;letter-spacing:-.03em;font-weight:800;color:#047857}.of span{display:block;font-size:20px;color:#3b3f49;margin:6px 0 20px;font-weight:600}.of em{display:inline-block;font-style:normal;font-weight:800;font-size:22px;background:#111318;color:#fff;border-radius:999px;padding:15px 26px}
.bd{position:absolute;left:0;right:0;bottom:44px;text-align:center;font-size:21px;line-height:1.35;font-weight:700}'''
import struct
w,h=struct.unpack('>II',open('cap/a3.png','rb').read()[16:24]); alt=484*h/w
html='<!DOCTYPE html><meta charset="utf-8"><style>'+css+'</style>'+''.join(S).replace('NTpx',f'{200+alt+22:.0f}px')
open('carrossel.html','w').write(html); print('alt a3',alt)
