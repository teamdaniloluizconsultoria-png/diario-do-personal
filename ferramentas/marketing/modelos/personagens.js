/* ===================== PERSONAGENS (SVG vetorial, viewBox 400x520) ===================== */
function olho(p,lado,cx,cy,iris,cilio,fem){
  var l=lado==='L';
  return '<g id="'+p+'-e'+lado+'">'+
    '<ellipse cx="'+cx+'" cy="'+cy+'" rx="15.5" ry="12" fill="#fff"/>'+
    '<circle cx="'+(cx+1)+'" cy="'+(cy+1)+'" r="9" fill="'+iris+'"/>'+
    '<circle cx="'+(cx+1)+'" cy="'+(cy+1)+'" r="4.8" fill="#120c08"/>'+
    '<circle cx="'+(cx+4.5)+'" cy="'+(cy-2.5)+'" r="2.9" fill="#fff"/>'+
    '<circle cx="'+(cx-3)+'" cy="'+(cy+4)+'" r="1.3" fill="#fff" opacity=".8"/>'+
    '<path d="M'+(cx-16)+' '+(cy-1)+' Q'+cx+' '+(cy-15)+' '+(cx+16)+' '+(cy-1)+'" fill="none" stroke="'+cilio+'" stroke-width="'+(fem?4.2:3.2)+'" stroke-linecap="round"/>'+
    (fem?'<path d="M'+(l?cx-15:cx+15)+' '+(cy-3)+' l'+(l?-7:7)+' -5" stroke="'+cilio+'" stroke-width="3" stroke-linecap="round"/>':'')+
  '</g>';
}
function cabeca(c,p){
  var s=c.skin,sh=c.shade;
  return '<g id="'+p+'-head">'+(c.hairBack||'')+
  '<ellipse cx="122" cy="170" rx="15" ry="21" fill="'+s+'"/><ellipse cx="125" cy="170" rx="7" ry="11" fill="'+sh+'" opacity=".55"/>'+
  '<ellipse cx="278" cy="170" rx="15" ry="21" fill="'+s+'"/><ellipse cx="275" cy="170" rx="7" ry="11" fill="'+sh+'" opacity=".55"/>'+
  (c.brinco?'<circle cx="122" cy="192" r="4.5" fill="#10B981"/><circle cx="278" cy="192" r="4.5" fill="#10B981"/>':'')+
  '<path d="M200 62 C258 62 280 108 278 160 C276 214 246 254 200 256 C154 254 124 214 122 160 C120 108 142 62 200 62Z" fill="'+s+'"/>'+
  '<path d="M246 78 C270 102 280 140 278 166 C276 216 246 254 200 256 C234 238 258 206 262 160 C265 126 259 98 246 78Z" fill="'+sh+'" opacity=".38"/>'+
  '<path d="M150 92 C168 78 190 74 206 76 C182 84 166 96 158 112Z" fill="#fff" opacity=".12"/>'+
  '<ellipse cx="156" cy="198" rx="16" ry="9" fill="#ff6f6f" opacity="'+(c.blush||.16)+'"/><ellipse cx="244" cy="198" rx="16" ry="9" fill="#ff6f6f" opacity="'+(c.blush||.16)+'"/>'+
  (c.beard||'')+
  olho(p,'L',168,160,c.iris,c.cilio,c.fem)+olho(p,'R',232,160,c.iris,c.cilio,c.fem)+
  '<path id="'+p+'-bL" d="M150 134 Q168 123 187 130" stroke="'+c.brow+'" stroke-width="'+(c.fem?6:8)+'" fill="none" stroke-linecap="round"/>'+
  '<path id="'+p+'-bR" d="M213 130 Q232 123 250 134" stroke="'+c.brow+'" stroke-width="'+(c.fem?6:8)+'" fill="none" stroke-linecap="round"/>'+
  '<path d="M204 166 C201 180 195 188 198 195 C202 199 209 198 212 194" fill="none" stroke="'+sh+'" stroke-width="4.5" stroke-linecap="round" stroke-linejoin="round"/>'+
  '<g id="'+p+'-m-closed"><path d="M186 216 Q200 222 214 216" stroke="'+c.lip+'" stroke-width="5" fill="none" stroke-linecap="round"/></g>'+
  '<g id="'+p+'-m-flat"><path d="M186 218 Q200 216 214 218" stroke="'+c.lip+'" stroke-width="5" fill="none" stroke-linecap="round"/></g>'+
  '<g id="'+p+'-m-sad"><path d="M187 221 Q200 211 213 221" stroke="'+c.lip+'" stroke-width="5" fill="none" stroke-linecap="round"/></g>'+
  '<g id="'+p+'-m-open"><path d="M185 209 Q200 205 215 209 Q215 229 200 231 Q185 229 185 209Z" fill="#4a1517"/><path d="M190 225 Q200 218 210 225 Q206 231 200 231 Q194 231 190 225Z" fill="#e3646a"/><path d="M187 209.5 Q200 206.5 213 209.5 L212 213.5 Q200 211.5 188 213.5Z" fill="#fff"/></g>'+
  '<g id="'+p+'-m-smile"><path d="M176 205 Q200 238 224 205 Q200 214 176 205Z" fill="#4a1517"/><path d="M179 206.5 Q200 214 221 206.5 L219 212 Q200 218 181 212Z" fill="#fff"/><path d="M190 226 Q200 222 210 226 Q205 230 200 230 Q195 230 190 226Z" fill="#e3646a"/></g>'+
  (c.mustache||'')+(c.hairFront||'')+'</g>';
}
function personagem(c,p){
  return '<svg viewBox="0 0 400 520" width="100%" height="100%" style="overflow:visible"><g id="'+p+'-all">'+
    '<ellipse cx="200" cy="515" rx="170" ry="18" fill="#000" opacity=".25"/>'+
    '<g id="'+p+'-body">'+c.body+'</g>'+
    '<g id="'+p+'-hw">'+cabeca(c,p)+'</g>'+(c.front||'')+
  '</g></svg>';
}
/* ---- Lucas (aluno), moletom, celular na mão ---- */
var LUCAS={skin:'#C68A5E',shade:'#9C6440',iris:'#4a2c17',cilio:'#2a1a10',brow:'#24170f',lip:'#7b3d2a',blush:.2,
 hairFront:(function(){var c=[[136,112,26],[150,86,30],[176,70,31],[204,64,32],[232,70,31],[256,88,29],[268,114,25],[126,138,19],[276,140,19],[190,88,24],[220,90,24],[164,100,20],[240,104,20]],h='';
   c.forEach(function(q){h+='<circle cx="'+q[0]+'" cy="'+q[1]+'" r="'+q[2]+'" fill="#24170f"/>'});
   c.forEach(function(q){h+='<circle cx="'+(q[0]-q[2]*.3)+'" cy="'+(q[1]-q[2]*.35)+'" r="'+(q[2]*.38)+'" fill="#3d2a1d"/>'});return h})(),
 body:'<rect x="176" y="222" width="48" height="66" rx="18" fill="#9C6440"/>'+
  '<path d="M118 304 C126 252 162 238 200 248 C238 238 274 252 282 304Z" fill="#2c3852"/>'+
  '<path d="M52 520 C50 400 80 304 150 286 C172 304 228 304 250 286 C320 304 350 400 348 520Z" fill="#3b4a6b"/>'+
  '<path d="M300 300 C330 330 348 420 348 520 L300 520 C306 430 300 360 300 300Z" fill="#2c3852" opacity=".6"/>'+
  '<path d="M150 286 C166 312 234 312 250 286 C236 300 164 300 150 286Z" fill="#26314a"/>'+
  '<path d="M184 304 L180 360" stroke="#e9e9ef" stroke-width="3.5" stroke-linecap="round"/><path d="M216 304 L220 360" stroke="#e9e9ef" stroke-width="3.5" stroke-linecap="round"/>'+
  '<rect x="176" y="358" width="8" height="12" rx="3" fill="#c9ced6"/><rect x="216" y="358" width="8" height="12" rx="3" fill="#c9ced6"/>'+
  '<path d="M150 470 L250 470" stroke="#2c3852" stroke-width="4" opacity=".5"/>'+
  '<path d="M96 470 Q132 470 172 432" stroke="#2c3852" stroke-width="52" fill="none" stroke-linecap="round"/>'+
  '<path d="M96 466 Q132 466 172 428" stroke="#3b4a6b" stroke-width="44" fill="none" stroke-linecap="round"/>'+
  '<path d="M304 470 Q268 470 228 432" stroke="#2c3852" stroke-width="52" fill="none" stroke-linecap="round"/>'+
  '<path d="M304 466 Q268 466 228 428" stroke="#3b4a6b" stroke-width="44" fill="none" stroke-linecap="round"/>'+
  '<rect x="170" y="346" width="60" height="100" rx="11" fill="#14161b"/>'+
  '<rect x="175" y="352" width="50" height="86" rx="7" fill="#dcfbe9"/>'+
  '<rect x="179" y="362" width="34" height="10" rx="5" fill="#10B981"/><rect x="186" y="378" width="34" height="10" rx="5" fill="#fff"/><rect x="179" y="394" width="28" height="10" rx="5" fill="#10B981"/>'+
  '<ellipse cx="174" cy="420" rx="17" ry="22" fill="#C68A5E"/><ellipse cx="226" cy="420" rx="17" ry="22" fill="#C68A5E"/>'+
  '<ellipse cx="176" cy="402" rx="7" ry="10" fill="#b57a50"/><ellipse id="lucas-pol" cx="222" cy="400" rx="7" ry="10" fill="#b57a50"/>'
};
/* ---- Marcos (Personal 1), camiseta preta, braços cruzados, apito ---- */
var MARCOS={skin:'#7A4B2E',shade:'#56321d',iris:'#2b170b',cilio:'#140c07',brow:'#140d08',lip:'#4a2416',blush:.08,
 hairFront:'<path d="M126 150 C116 84 160 54 200 54 C242 54 286 82 274 150 C268 116 246 98 200 96 C154 98 132 116 126 150Z" fill="#16100b"/><path d="M150 72 C170 62 200 60 226 64" stroke="#2c2118" stroke-width="4" fill="none" stroke-linecap="round"/>',
 beard:'<path d="M126 176 C130 232 162 262 200 264 C238 262 270 232 274 176 C268 204 254 220 242 222 C232 244 168 244 158 222 C146 220 132 204 126 176Z" fill="#16100b" opacity=".93"/>',
 mustache:'<path d="M180 207 Q200 196 220 207 Q210 205 200 206 Q190 205 180 207Z" fill="#16100b"/>',
 body:'<rect x="174" y="222" width="52" height="66" rx="18" fill="#56321d"/>'+
  '<path d="M34 520 C30 392 64 300 150 284 C172 302 228 302 250 284 C336 300 370 392 366 520Z" fill="#17191e"/>'+
  '<path d="M150 284 C168 306 232 306 250 284 L244 282 C228 296 172 296 156 282Z" fill="#2a2d35"/>'+
  '<path d="M176 290 L200 352 L224 290" stroke="#10B981" stroke-width="3.5" fill="none"/>'+
  '<rect x="188" y="348" width="26" height="13" rx="6" fill="#d3d8df"/><circle cx="210" cy="354.5" r="3" fill="#8f97a3"/>'+
  '<circle cx="268" cy="332" r="12" fill="#10B981"/><text x="268" y="338" font-size="15" font-weight="900" text-anchor="middle" fill="#0B0D11" font-family="Arial">D</text>'+
  '<path d="M84 334 L84 444" stroke="#56321d" stroke-width="62" stroke-linecap="round"/>'+
  '<path d="M84 330 L84 440" stroke="#7A4B2E" stroke-width="56" stroke-linecap="round"/>'+
  '<path d="M316 334 L316 444" stroke="#56321d" stroke-width="62" stroke-linecap="round"/>'+
  '<path d="M316 330 L316 440" stroke="#7A4B2E" stroke-width="56" stroke-linecap="round"/>'+
  '<path d="M90 300 L86 372" stroke="#17191e" stroke-width="72" stroke-linecap="round"/>'+
  '<path d="M310 300 L314 372" stroke="#17191e" stroke-width="72" stroke-linecap="round"/>'+
  '<path d="M62 382 L112 382" stroke="#2a2d35" stroke-width="6" stroke-linecap="round"/><path d="M288 382 L338 382" stroke="#2a2d35" stroke-width="6" stroke-linecap="round"/>'+
  '<path d="M90 444 Q176 444 286 404" stroke="#56321d" stroke-width="50" fill="none" stroke-linecap="round"/>'+
  '<path d="M90 440 Q176 440 286 400" stroke="#7A4B2E" stroke-width="44" fill="none" stroke-linecap="round"/>'+
  '<ellipse cx="292" cy="398" rx="22" ry="20" fill="#7A4B2E"/><path d="M282 386 Q296 384 306 394" stroke="#56321d" stroke-width="3" fill="none"/>'+
  '<path d="M310 446 Q224 446 114 406" stroke="#56321d" stroke-width="52" fill="none" stroke-linecap="round"/>'+
  '<path d="M310 442 Q224 442 114 402" stroke="#86553a" stroke-width="44" fill="none" stroke-linecap="round"/>'+
  '<ellipse cx="108" cy="400" rx="22" ry="20" fill="#86553a"/><path d="M98 388 Q90 396 94 408" stroke="#56321d" stroke-width="3" fill="none"/>'+
  '<path d="M150 428 Q200 438 260 420" stroke="#9a6646" stroke-width="5" fill="none" stroke-linecap="round" opacity=".5"/>'
};
/* ---- Carol (Personal 2), jaqueta verde, rabo de cavalo, prancheta ---- */
var CAROL={skin:'#F1C6A3',shade:'#D49C78',iris:'#5a3a1f',cilio:'#2a160b',brow:'#5a3218',lip:'#b55a5a',blush:.26,fem:true,brinco:true,
 hairBack:'<g id="carol-pony"><path d="M248 82 C306 62 336 116 324 176 C316 222 296 250 304 292 C276 262 280 214 284 178 C290 128 276 100 246 96Z" fill="#6a3b1d"/><path d="M262 92 C300 92 316 130 306 178" stroke="#8a5230" stroke-width="6" fill="none" stroke-linecap="round" opacity=".7"/></g>'+
  '<path d="M118 178 C110 90 156 46 202 46 C252 46 294 88 284 178 C272 150 130 150 118 178Z" fill="#6a3b1d"/><circle cx="252" cy="84" r="9" fill="#10B981"/>',
 hairFront:'<path d="M124 162 C116 92 160 56 204 56 C252 56 288 92 278 152 C262 114 236 98 206 102 C188 124 158 136 134 140 C129 146 126 154 124 162Z" fill="#6a3b1d"/>'+
  '<path d="M160 76 C182 64 214 62 240 72" stroke="#94593a" stroke-width="6" fill="none" stroke-linecap="round" opacity=".8"/><path d="M206 104 C192 122 166 132 140 136" stroke="#94593a" stroke-width="4" fill="none" stroke-linecap="round" opacity=".6"/>',
 body:'<rect x="178" y="222" width="44" height="66" rx="18" fill="#D49C78"/>'+
  '<path d="M56 520 C54 400 84 304 152 288 C172 304 228 304 248 288 C316 304 346 400 344 520Z" fill="#10B981"/>'+
  '<path d="M296 300 C328 330 344 420 344 520 L300 520 C306 430 300 360 296 300Z" fill="#0c8a62" opacity=".7"/>'+
  '<path d="M168 292 L200 330 L232 292 Z" fill="#1c1f26"/>'+
  '<path d="M200 330 L200 520" stroke="#e8fff5" stroke-width="4"/><path d="M152 288 L178 330 L168 340 L144 300Z" fill="#0c8a62"/><path d="M248 288 L222 330 L232 340 L256 300Z" fill="#0c8a62"/>'+
  '<path d="M92 320 L88 518" stroke="#0c8a62" stroke-width="56" stroke-linecap="butt"/><circle cx="92" cy="320" r="28" fill="#0c8a62"/>'+
  '<path d="M308 316 L318 430" stroke="#0c8a62" stroke-width="58" stroke-linecap="round"/>'+
  '<path d="M306 312 L316 426" stroke="#10B981" stroke-width="52" stroke-linecap="round"/>'+
  '<g transform="rotate(-9 262 410)"><rect x="210" y="344" width="104" height="134" rx="10" fill="#c49a6c"/><rect x="220" y="360" width="84" height="108" rx="4" fill="#fff"/>'+
  '<rect x="244" y="338" width="36" height="16" rx="5" fill="#9aa3ae"/>'+
  '<path d="M230 384 l8 8 l14 -16" stroke="#10B981" stroke-width="5" fill="none" stroke-linecap="round" stroke-linejoin="round"/><rect x="258" y="381" width="36" height="7" rx="3" fill="#d6dbe1"/>'+
  '<path d="M230 410 l8 8 l14 -16" stroke="#10B981" stroke-width="5" fill="none" stroke-linecap="round" stroke-linejoin="round"/><rect x="258" y="407" width="36" height="7" rx="3" fill="#d6dbe1"/>'+
  '<rect x="230" y="434" width="64" height="7" rx="3" fill="#d6dbe1"/></g>'+
  '<path d="M316 432 Q300 452 268 446" stroke="#0c8a62" stroke-width="50" fill="none" stroke-linecap="round"/>'+
  '<path d="M316 428 Q300 448 268 442" stroke="#10B981" stroke-width="44" fill="none" stroke-linecap="round"/>'+
  '<ellipse cx="250" cy="438" rx="19" ry="17" fill="#F1C6A3"/><path d="M238 428 Q232 438 238 448" stroke="#D49C78" stroke-width="3" fill="none"/>'
};
