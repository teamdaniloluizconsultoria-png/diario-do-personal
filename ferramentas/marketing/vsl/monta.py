import json
h=open('vsl.html').read()
for k,f in (('__TEMPO__','tempo.json'),('__ROT__','roteiro.json'),('__POS__','cap/pos.json')):h=h.replace(k,open(f).read())
open('pag.html','w').write(h)
