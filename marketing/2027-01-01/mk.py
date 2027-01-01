import sys;sys.path.insert(0,'/home/user/diario-do-personal/ferramentas/marketing/modelos/carrossel-funcao')
from base import *
from PIL import Image
H2=Image.open('cap/m2.png').height/3
S=[]
S.append(sl(1,'d','<h1 style="top:80px;font-size:52px">Comece 2027 com<br>seus alunos no app</h1><p class="sub" style="top:204px;font-size:24px">O convite já vem escrito. É só enviar.</p>'
 '<div class="ph zap"><div class="zh"><i>P</i><b>Pedro Alves</b></div><div class="zb">Oi, Pedro! 😊<br><br>Novidade: agora nossos treinos ficam organizados no app <b>Diário do Personal</b>. Por lá você vê seus horários, avisa com antecedência quando não puder vir e remarca a reposição sozinho(a), tudo pelo celular.<br><br><b>Como entrar:</b></div></div>'))
S.append(sl(2,'',P(1,'Abra o convite')+'<p class="tx">No ☰ Menu, em Mensagens rápidas,<br>toque em <b>Convite para o app</b>.</p>'
 '<div class="cx" style="top:230px;padding:0;overflow:hidden;background:#eff0f4;border-radius:22px"><img src="cap/m1.png" style="width:484px;display:block"></div>'
 '<div class="anel" style="top:227px;height:135px"></div>'))
S.append(sl(3,'',P(2,'Escolha o aluno')+'<p class="tx">O app mostra quem falta convidar<br>e quem já entrou.</p>'
 '<div class="cx" style="top:222px;left:50px;width:440px;padding:0;overflow:hidden;background:#eff0f4;border-radius:20px">'+crop('m2',0,0,322,H2,440,'',322)+'</div>'))
S.append(sl(4,'',P(3,'Envie no WhatsApp')+'<p class="tx">A mensagem abre pronta, com o passo<br>a passo e o <b>código daquele aluno</b>.</p>'
 '<div class="wz" style="top:232px;font-size:20px;line-height:1.66;padding:24px 22px"><b>Como entrar:</b><br>1) Acesse www.diariodopersonal.com.br/login<br>2) Toque em "Primeiro acesso · Criar conta" e escolha "Sou Aluno"<br>3) Crie seu e‑mail e senha e confirme no e‑mail que vai chegar (veja também o spam)<br>4) Digite o seu código: <b>482105</b></div>'
 '<p class="nt" style="top:556px;font-size:22px">Vai junto um vídeo de 40 segundos<br>mostrando o primeiro acesso.</p>'))
S.append(sl(5,'',P(4,'O aluno digita o código')+'<p class="tx">Depois de criar a conta, é o último passo.</p>'
 '<div class="cx" style="top:204px;left:70px;width:400px;padding:0;overflow:hidden;border-radius:30px"><img src="cap/c1.png" style="width:400px;display:block"></div>'))
S.append(sl(6,'',P('✓','Pronto, ele está dentro')+'<p class="tx">Vê o horário, avisa falta, marca reposição<br>e copia a sua chave Pix.</p>'
 '<div class="tel" style="width:384px;height:520px;left:78px;top:226px"><img src="cap/a1.png" style="width:370px"></div>'))
S.append(final(7,'Aluno no app,<br>menos mensagem.','Horário, falta e reposição na mão dele.'))
grava(S,'''.zap{background:#efeae2;text-align:left}.zh{background:#f6f6f6;height:72px;display:flex;align-items:center;gap:12px;padding:8px 26px 0;color:#111318;font-size:21px}.zh i{width:42px;height:42px;border-radius:50%;background:#10B981;color:#fff;font-style:normal;font-weight:800;display:flex;align-items:center;justify-content:center}
.zb{margin:18px 14px 0 46px;background:#d9fdd3;color:#111318;border-radius:20px 20px 4px 20px;padding:16px 18px;min-height:520px;font-size:19px;line-height:1.38}
.anel{position:absolute;left:24px;width:492px;border:4px solid #10B981;border-radius:24px}''')
