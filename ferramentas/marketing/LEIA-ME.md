# Instagram diário — @diariodopersonal.app

> **Desde 25/12/2026 (pedido do Danilo): Reels em pausa e foco na funcionalidade.** Só 1 carrossel por dia, uma função por post, com telas reais do app. Modelo em `modelos/carrossel-funcao/`: `cap.js` (telas com dados fictícios, em 3x, navegador em pt-BR para a data sair certa; `node cap.js cap`), `mk.py` (monta `carrossel.html` com `crop()` ampliando o pedaço da tela) e depois `node ../../slides.js carrossel.html sl`. **Desde 01/01/2027 usar a base pronta:** `base.js` (`abrir`, `limpar`, `some`, `sess`) e `base.py` (`crop`, `sl`, `P`, `nt`, `final`, CSS); exemplo completo em `marketing/2027-01-01/` (`cap.js` + `mk.py`; rodar numa pasta temporária com `logo.svg`, `icon.png` e as pastas `cap/` e `sl/`). As regras de Reels abaixo valem quando ele pedir a volta.

**Meta:** crescer o perfil, cair no Explorar e ganhar seguidores. Público: Personal Trainer presencial com agenda cheia.

**Fases (Danilo, 2026-12-06):**
- **Até 31/12/2026 — testar tudo:** variar formato (POV, humor, cena real, bastidor, conta/número, mensagem pronta, polêmica leve do dia a dia), duração (15–40 s), gancho e horário. Cada post é um teste com hipótese anotada em `marketing/APRENDIZADOS.md`. Toda semana, resumir lá o que ganhou e o que perdeu.
- **De janeiro em diante — ganhar dinheiro:** repetir os formatos vencedores e puxar para o teste grátis (link na bio, chamada para o app no fim). Janeiro é volta às aulas e às academias: alunos novos e agenda cheia.

**Rotina (pedido do Danilo, 2026-12-06, atualizado no mesmo dia):** todo dia **2 Reels + 1 carrossel**, **só no @diariodopersonal.app** (nunca no @_daniloluizpersonal nem em outra conta):
- **Manhã:** 1 Reels + 1 carrossel (tarefa agendada às 6h52, horário de Brasília).
- **Tarde:** 1 Reels (tarefa agendada às 17h50).

## Personagens animados (todo dia, pedido do Danilo em 08/12)
- **Por quê:** o Reels "6h48" (`DgXs4dhPH58`, animação com personagens) é o de mais views orgânicas: 172 views, 144 de alcance, 38% de pulo e 11 s vistos em média. Os vídeos só com telas do app ou com texto ficaram entre 5 e 29 de alcance.
- **Regra (Danilo, 08/12):** o **Reels da manhã é sempre animação com personagens** (é o nosso diferencial: as visualizações subiram bem acima da média). O da tarde pode ser de outro estilo, mas pode ter animação também.
- **Qualidade do personagem (excelência, nada de boneco palito ou emoji gigante):**
  - ilustração vetorial em SVG desenhada à mão no HTML, no estilo flat moderno de app/startup: rosto com sombra suave, cabelo com volume, sobrancelha e boca que mudam a expressão (preocupado, irritado, aliviado, sorrindo), roupa de academia (camiseta/regata com a cor da marca, apito ou prancheta para o Personal, celular na mão do aluno), mãos visíveis;
  - elenco fixo (reaproveitar de um dia para o outro): Personal mulher e Personal homem, aluna e aluno; tons de pele variados;
  - movimento sempre vivo: piscar a cada 2–4 s, respirar (escala leve do tronco), cabeça acompanhando a fala, boca mexendo enquanto a narração fala por ele, entrada com "squash & stretch" leve; nunca um personagem parado por mais de 1 s;
  - cenário simples e bonito (academia com espelho, halteres e janela com luz da manhã; sofá à noite), sem poluir, profundidade com 2–3 camadas;
  - balão de fala/mensagem de WhatsApp grande e legível, dentro das margens seguras.
- **Revisão (obrigatória antes de publicar):** prancha de contato + pelo menos 6 quadros grandes olhando só os personagens: proporção, rosto não deformado, mãos no lugar, nada cortado pela borda, expressão combinando com a fala. Se algum quadro parecer amador, refazer antes de publicar.
- **Elenco pronto:** `modelos/personagens.js` (Lucas, aluno; Marcos, Personal de braços cruzados; Carol, Personal com prancheta; `personagem(CONFIG,'prefixo')` devolve o SVG) e o Reels modelo `modelos/reels-personagens.html` (`anima()` faz piscar, respirar, inclinar a cabeça, mexer a boca nas palavras com `falando()`, sobrancelha e entrada com squash). Novos personagens (aluna, Personal homem jovem etc.) seguem o mesmo molde e ficam no mesmo arquivo.
- Não usar ElevenLabs. A voz é a do `narrar.py`, e o Reels vai com `is_ai_generated: true`.

**Estudo do algoritmo:** ler `marketing/ESTUDO-EXPLORAR.md` (envios por alcance, retenção, série com personagens, palavras-chave) e aplicar o plano de ação em todo post. Atualizar o estudo toda semana.

**Antes de tudo, ler `marketing/PAUTA.md`:** pedido do Danilo para o dia tem prioridade sobre a escolha livre de tema.

**Escolha do tema: `marketing/TEMAS.md` (Danilo, 21/12).** De 07 a 21/12, ~10 de 14 Reels foram variações de falta/reposição e o Danilo apontou que os temas perderam qualidade. Escolher pela categoria (dinheiro, tempo, janeiro, imagem profissional, vida de quem trabalha por hora, falta/reposição no máximo 2×/semana, bastidores), nunca a mesma categoria em 2 posts seguidos, e alternar o formato.

**Antes de criar, analisar os números** (alcance, views, pulo em 3 s, tempo médio, compartilhamentos, salvamentos) e ler/atualizar `marketing/APRENDIZADOS.md`. Não ficar engessado: mudar de estilo conforme o que os números mostram.
O Danilo **não revisa antes**: quem revisa é o Claude, quadro a quadro e slide a slide.

## Reels campeão → patrocínio (Danilo, 2026-12-06)
Na análise diária, comparar cada Reels com 48 h ou mais de vida com a média do perfil. É **campeão** quando, ao mesmo tempo:
- alcance **pelo menos 3×** a média dos Reels do perfil;
- **pulo em 3 s abaixo de 40%** e tempo médio de pelo menos metade da duração;
- algum **compartilhamento ou salvamento**.
Quando aparecer um, avisar o Danilo na notificação ("🏆 Reels campeão — vale patrocinar"), com o link, os números e a sugestão de público: Personal Trainer no Brasil, 22–45 anos, interesses em educação física / personal trainer / academia, R$ 10–20 por dia por 5–30 dias. O Danilo é quem patrocina; o Claude não gasta dinheiro.

## Padrão de exigência: elevadíssimo
- **Nunca publicar sem revisar.** Se algo não estiver perfeito e não der para corrigir, **não publica** e avisa o motivo.
- **Não repetir.** Antes de criar, ler `marketing/HISTORICO.md` e escolher tema, gancho e formato diferentes dos últimos 14 dias. Depois de publicar, registrar lá.
- **Pesquisar antes de criar:** tendências de Reels e carrossel da semana (WebSearch), formatos que estão bombando no nicho fitness e de pequenos negócios no Brasil, e adaptar ao Diário do Personal.
- **O que pesa no algoritmo:** tempo assistido (gancho nos 1–3 primeiros segundos), envios por DM, salvamentos e comentários. Todo post precisa de um motivo claro para **salvar** (lista, mensagem pronta, conta, checklist) ou **mandar para um colega**.
- **Conteúdo:** dores reais do Personal (falta sem aviso, reposição, aluno atrasado no pagamento, agenda bagunçada, horário vago, WhatsApp lotado, cobrança constrangedora, férias e feriados, preço da hora). O app aparece como solução no fim, nunca como anúncio do começo ao fim.
- **Nunca prometer treino** (o app não monta treino). Só o que o app faz de verdade (ver CLAUDE.md, seção 5).
- **Dados fictícios** em tudo (nomes, telefones, Pix de exemplo como `carol@pix.com`). Nunca dados reais de Personais ou alunos.
- Oferta pública: **30 dias grátis, sem cartão, link na bio** (desde 2026-12-19 o teste normal é de 30 dias; antes era 7).
- Assinatura em todo post: *Quem trabalha por hora, não tem tempo pra perder!*

## Cara de empresa de tecnologia fitness bem-sucedida (Danilo, 2026-12-06)
Objetivo: o Personal olhar o perfil e querer **fazer parte** (comunidade de Personais organizados que crescem), não só "baixar um app".
- **Visual premium e consistente:** fundo escuro do app (`#0B0D11`), verde `#10B981` como marca, logo no fim de todo vídeo, mesma fonte e mesmo estilo de legenda. Telas reais do app em celular bem acabado. Pouco texto por tela, muito espaço.
- **Prova de movimento:** "Personais de todo o Brasil já organizam a agenda no Diário do Personal", novidades do app ("chegou: aulas em dupla", "novo: lembrete automático no celular do aluno"), bastidores de produto ("o que mudamos esta semana a pedido dos Personais"). **Sem números inventados**: só citar quantidade de usuários, cidades ou resultados se forem reais e o Danilo autorizar.
- **Linguagem de time e comunidade:** "Personal que trabalha por hora", "a gente constrói junto", pedir sugestões nos comentários e mostrar quando uma sugestão vira função.
- **Profissional, não anúncio:** mistura de dor real do dia a dia (POV, cena com horário) + conteúdo de gestão que dá status ao Personal (preço da hora, política de faltas, organização) + novidade do produto. App no fim, nunca prometer treino.
- Continua valendo: dados fictícios, oferta pública de 30 dias.

## Conferência de corpo e gestos (Danilo, 2026-12-12)
Erros que já passaram e não podem se repetir: mão de 1 "dedo" só (bolinha), dedo esticado no meio da mão (parecia o dedo do meio) e mão espelhada (indicador para o lado de fora da cabeça). Antes de entregar ou publicar qualquer vídeo com personagem:
1. Ampliar (recorte 4×) **cada mão** em todos os momentos em que ela aparece: parada, no meio do movimento e no fim do gesto.
2. Conferir a anatomia: 5 dedos legíveis (dobrados ou não), polegar do lado certo, e o indicador colado no polegar.
3. Conferir o lado: a mão direita da personagem fica à esquerda de quem assiste; ao apontar para cima com a mão levantada ao lado da cabeça, o indicador fica do lado da cabeça e os dedos dobrados do lado de fora.
4. Perguntar: "algum gesto pode ser lido como ofensivo ou estranho?" (dedo do meio, figa, chifre etc.). Na dúvida, refazer.
5. Mesma lupa para rosto (olhos, boca), braços saindo do corpo no lugar certo e objetos na mão (celular, prancheta).
6. **Datas na tela (12/12):** conferir o dia da semana de cada data com `date -d AAAA-MM-DD +%A` (o Reels da manhã de 12/12 saiu com "segunda, 15/12", que é terça) e as regras do app nas telas (12 h de antecedência, prazo de 15 dias).

## Final do vídeo: nada de "30 dias grátis, sem cartão" seco (Danilo, 2026-12-11)
O final é um convite, não uma etiqueta. Últimos ~4–5 s, em cena própria:
1. **Benefício ligado ao tema do vídeo**, em uma frase curta (narrada e escrita). Ex.: cobrança → "A cobrança sai pronta. Você só confere quem pagou."; reposição → "O aluno remarca sozinho. Você só dá a aula."
2. **O app em tela**: logo + celular com a tela do tema (não a do personagem sozinho).
3. **Oferta como convite**: título "Teste grátis por 30 dias" e linha menor "Sem cartão · sem compromisso". Pode citar o preço com transparência ("depois, R$ 19,90 por mês"), nunca inventar desconto.
4. **Chamada clara do que fazer**: "Crie sua conta pelo link na bio 👆".
5. Bordão (cartão final, como hoje).
- Narração do final (modelo): "Quer isso com os seus alunos? Teste grátis por trinta dias, sem cartão. Crie sua conta pelo link na bio."
- A legenda do post segue a mesma ideia (benefício + teste grátis + o que fazer), não só "30 dias grátis, sem cartão".

## Regras fixas de vídeo (Danilo, 2026-12-07)
- **Todo Reels tem narração** (voz + legenda), mesmo no formato "só música" das referências.
- **Margens de corte:** em celular comprido o Instagram corta as laterais. Na página 540×960: nada importante a menos de **70 px da esquerda e da direita**, nem acima de **84 px** (relógio e barra do topo), nem abaixo de **768 px** (legenda e botões).
- **Horário:** o Reels da tarde só é publicado pela tarefa das 17h50. Se o Danilo mandar um modelo para a tarde, preparar, mandar o arquivo para ele e deixar para publicar às 17h50.

## Reels (9:16, 1080x1920, 20–40 s)
1. Roteiro falado: gancho de dor em 1 frase → virada → demonstração com telas reais → oferta → bordão. Escrever números por extenso quando a voz precisar ("trinta dias").
2. `SSL_CERT_FILE=/root/.ccr/ca-bundle.crt python3 narrar.py roteiro.txt SAIDA` (voz `pt-BR-FranciscaNeural`; o host `speech.platform.bing.com` está liberado no ambiente). **Nunca** usar a voz multilíngue (troca de idioma no meio).
3. Telas do app: `node capturas.js PASTA` (app real com dados fictícios do `ferramentas/videos/mock.js`; gera agenda, pagamentos, fluxo de reposição do aluno e `pos.json` com os pontos de toque). Para telas novas, acrescentar passos no script.
4. Animação: copiar `modelos/reels.html`, trocar cenas, textos e o texto de legenda (`TXT` precisa ter **o mesmo número de palavras** da narração), colocar `palavras.json` no lugar de `__PALAVRAS__` e a duração em `__TOTAL__`. Cada cena e cada toque são presos ao instante da palavra (`T(i)`).
5. `node quadros.js pagina.html DURACAO QUADROS`, depois:
   `ffmpeg -framerate 25 -i QUADROS/f%05d.jpg -i voz.mp3 -i trilha-animada.mp3 -filter_complex "[1:a]aresample=48000,volume=1.6,adelay=150|150,apad[v];[2:a]aresample=48000,volume=0.12,afade=t=in:d=0.3,afade=t=out:st=FIM-1.2:d=1.2[m];[v][m]amix=inputs=2:duration=first:normalize=0,alimiter=limit=0.9[a]" -map 0:v -map "[a]" -t DURACAO -c:v libx264 -preset slow -crf 20 -pix_fmt yuv420p -r 25 -c:a aac -b:a 160k -ar 48000 -movflags +faststart reels.mp4`
6. **Revisão obrigatória:**
   - Folha de quadros a cada 0,4 s (`fps=2.5,tile`): conferir legenda × voz, telas certas no momento certo, nada cortado.
   - Zona segura: nada importante a menos de 70 px da direita (botões do Instagram) nem nos 20% de baixo.
   - O primeiro quadro precisa ter o gancho visível.
   - Volume: `volumedetect` com média entre −16 e −12 dB (já saiu mudo uma vez com `loudnorm`).
   - Nenhum dia sem horário livre na demonstração.

## Tema tem que ser dor da maioria (Danilo, 2026-12-15)
O carrossel "Aula em dupla: e quando um falta?" (15/12) foi chamado de **péssimo** pelo Danilo. Por quê: o nosso público é o Personal **presencial de agenda cheia, que atende 1 aluno por horário** (é o padrão do app). Dupla é exceção, e "a vaga do aluno da dupla fica vazia" não dói em quase ninguém. Foi um tema escolhido para **mostrar uma função** ("Aulas em dupla ou grupo" ainda não tinha post), e não por ser uma dor.
- **Antes de escolher o tema, perguntar:** "a maioria dos Personais de agenda cheia vive isso toda semana?". Se a resposta for "só alguns", não usar.
- Nunca escolher o tema para mostrar uma função que ainda não apareceu. A ordem é: dor comum primeiro, a função que resolve vem depois.
- Funções de nicho (dupla/grupo, crédito manual, pausa) só entram como **detalhe** dentro de uma dor comum, nunca como o assunto principal.

## Sem carrossel de conta (Danilo, 2026-12-07)
**Não fazer carrossel (nem Reels) que peça para o Personal fazer conta** ("hora real", "quanto você perde", fórmulas para preencher). As pessoas evitam conta; elas querem saber **se funciona**. Afirmar o benefício de forma direta e simples ("você para de remarcar aula no WhatsApp", "a cobrança sai pronta"), sem mostrar a conta por trás. Só afirmar o que o app faz de verdade e sem números inventados. Preferir: antes × depois visual, situação do dia a dia, mostrar o app resolvendo, prova (o que muda na rotina), mensagens prontas para copiar, checklists curtos sem números para calcular.

## Conta matemática: só publicar se fechar (Danilo, 2026-12-07)
Em 07/12 saiu um carrossel com contagem dobrada (reposição contada como hora extra de aula **e** o deslocamento dela somado de novo). Antes de publicar qualquer conta:
- Listar cada parcela e perguntar "isso já está contado em outra linha?".
- Reposição não é aula a mais: o custo é o **horário fixo que ficou vazio**. Deslocamento conta por aula **dada**.
- Refazer a conta do zero, em outra ordem, e conferir o total e a divisão. Se depender de suposição, dizer no slide ("uns 30 minutos", "exemplo com valores fictícios").

## Carrossel (4:5, 1080x1350, até 10 slides)
- Slide 1 = gancho (menos de 8 palavras de título, legível em miniatura, número ou promessa concreta, fundo escuro).
- Uma ideia por slide, numeração "N/10" e "Arrasta →".
- Um slide "SALVE ESTE SLIDE" com algo para copiar.
- Último slide: app + 30 dias grátis + "Salva · Manda para um colega Personal".
- Modelo: `modelos/carrossel.html` (slides `#c1`…`#c10`). Exportar com `node slides.js carrossel.html PASTA`.
- **Revisão obrigatória:** ver todos os slides lado a lado; conferir ortografia, quebra de linha (valores como "R$ 1.540" com `white-space:nowrap`), texto encavalado, contraste, coerência das contas e das regras com o app.

## Publicar (Windsor, conector `instagram`, conta `17841466712068683`)
- O Instagram busca a mídia por link público:
  1. Salvar em `marketing/AAAA-MM-DD/` (JPG dos slides, `reels.mp4`).
  2. Commit + push no branch de trabalho.
  3. Usar `https://raw.githubusercontent.com/teamdaniloluizconsultoria-png/diario-do-personal/<SHA do commit>/marketing/AAAA-MM-DD/<arquivo>`.
- Reels: `create_video_post` com `share_to_feed: true`, `thumb_offset` (ms) no quadro mais forte e `is_ai_generated: true` (a narração é voz sintética; o Instagram exige o aviso).
- Carrossel: `create_carousel_post` com `items` (`image_url` + `alt_text` de cada slide).
- Legenda: gancho na 1ª linha, valor resumido, pedido de comentário (pergunta), "manda para um colega", "salva", oferta, bordão e **5 hashtags** do nicho.
- Depois: registrar em `marketing/HISTORICO.md` (data, tema, gancho, formato, media id) e avisar o Danilo.

## Limpeza dos vídeos a cada 20 dias (Danilo, 2026-12-22)
Toda manhã, **depois de publicar**, rodar `python3 ferramentas/marketing/limpar_videos.py`:
- "NADA A FAZER": seguir normalmente.
- "LIMPAR": conferir no `marketing/HISTORICO.md` que os Reels da lista foram publicados (se algum não foi, avisar o Danilo e não apagar nada), rodar de novo com `--apagar`, commit, push, PR e merge na `main` (só assim sai do site), conferir o e-mail noreply do commit e avisar o Danilo quantos vídeos saíram.
- Só entram os `.mp4` de `marketing/AAAA-MM-DD/`. Vídeos do app e do site (`login/videos/`, `video/`) nunca são apagados.
