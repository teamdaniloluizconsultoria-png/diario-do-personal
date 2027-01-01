# Base dos slides de função: from base import *  (S=[] com sl(...), depois grava(S)). Exemplo de uso: ver marketing/2027-01-01/
def crop(img,x,y,w,h,W,extra='',IW=390):
    "recorte ampliado de cap/<img>.png: x,y,w,h em px da tela; W = largura no slide; IW = largura da imagem em px da tela"
    k=W/w
    return f'<div class="cr" style="width:{W}px;height:{h*k:.1f}px;{extra}"><img src="cap/{img}.png" style="width:{IW*k:.1f}px;left:{-x*k:.1f}px;top:{-y*k:.1f}px"></div>'
top='<div class="br"><img src="logo.svg"><b>Diário do Personal</b></div>'
def sl(n,cls,body): return f'<section id="c{n}" class="s {cls}">{top}{body}</section>'
def P(n,t): return f'<div class="pas"><i>{n}</i><h2>{t}</h2></div>'
def nt(q,t,c,extra=''):
    "notificação do celular (icon.png = login/icon-192.png)"
    return f'<div class="nf" style="{extra}"><img src="icon.png"><div><div class="nh"><b>{t}</b><span>{q}</span></div><p>{c}</p></div></div>'
def final(n,h1,sub):
    return sl(n,'d',f'<h1 style="top:92px;font-size:48px">{h1}</h1><p class="sub" style="top:212px;font-size:22px">{sub}</p>'
      '<div class="of"><b>Teste grátis por 30 dias</b><span>Sem cartão · sem compromisso</span><em>Crie sua conta pelo link na bio 👆</em></div>'
      '<p class="bd">Quem trabalha por hora,<br>não tem tempo pra perder!</p>')
CSS='''.ph{position:absolute;left:42px;width:456px;top:256px;height:560px;border:9px solid #0b0d11;border-bottom:0;border-radius:52px 52px 0 0;overflow:hidden;background:#eef0f4;box-shadow:0 24px 60px rgba(0,0,0,.5)}.seta{position:absolute;left:0;right:0;top:386px;text-align:center;font-size:26px;font-weight:800;color:#047857;line-height:1.1}.nf{display:flex;gap:14px;background:#fff;border-radius:24px;padding:18px;box-shadow:0 12px 34px rgba(17,19,24,.14);color:#111318;text-align:left}.nf>img{width:46px;height:46px;border-radius:11px;flex:none}.nf>div{flex:1;min-width:0}.nh{display:flex;justify-content:space-between;align-items:baseline;gap:8px}.nh b{font-size:20px;font-weight:800;letter-spacing:-.02em}.nh span{font-size:15px;color:#6E6E73;flex:none}.nf p{font-size:19px;line-height:1.36;color:#24272f;margin-top:4px}
.lk{position:absolute;left:34px;right:34px;top:254px;height:560px;border:8px solid #0b0d11;border-radius:52px;background:linear-gradient(165deg,#1f7a5c,#0d2f3a 60%,#101827);padding:34px 14px;text-align:center;box-shadow:0 24px 60px rgba(0,0,0,.5)}.ld{font-size:19px;font-weight:600;opacity:.9}.lh{font-size:84px;line-height:1.05;font-weight:700;letter-spacing:-.03em;margin-bottom:18px}
.wz{position:absolute;left:28px;right:28px;background:#d9fdd3;border-radius:20px 20px 4px 20px;padding:20px 24px;font-size:24px;line-height:1.4;color:#111318;box-shadow:0 6px 18px rgba(17,19,24,.09)}*{box-sizing:border-box;margin:0;padding:0}body{font-family:Inter,sans-serif;background:#888;-webkit-font-smoothing:antialiased}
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
def grava(S,extra=''): open('carrossel.html','w').write('<!DOCTYPE html><meta charset="utf-8"><style>'+CSS+extra+'</style>'+''.join(S))
