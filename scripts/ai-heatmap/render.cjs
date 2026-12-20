const fs=require('node:fs'),path=require('node:path');
const data=JSON.parse(fs.readFileSync(process.argv[2],'utf8'));
const outDir=process.argv[3];
const aff=['poor','neutral','favored'], affLabel=['不利','等倍','有利'];
const conditions=['none','burn','shock','virus','delay'], option=['なし','延焼','感電','感染','遅延'];
const names=['居住','生産','配給','中枢'];
const groups=new Map();
for(const r of data.results){
 const key=[r.mode,r.kind,r.id].join(':');
 const row=groups.get(key)??{...r,values:Object.fromEntries(conditions.map(x=>[x,{}]))};
 for(const c of conditions){
  if(!r.builds[c]||row.values[c][r.affinity])throw Error('unmatched or duplicate report cell: '+key);
  row.values[c][r.affinity]=r.builds[c];
 }
 groups.set(key,row);
}
const all=[...groups.values()];
for(const row of all)for(const status of conditions)for(const affinity of aff)if(!row.values[status][affinity])throw Error('missing affinity '+row.name);
const x=s=>String(s).replaceAll('&','&amp;').replaceAll('<','&lt;').replaceAll('"','&quot;');
const light=[244,248,250],dark=[18,87,107];
function shade(v){
 const z=light.map((n,i)=>Math.round(n+(dark[i]-n)*(v/100)**.83));
 const r=z.map(n=>n/255).map(n=>n<=.04045?n/12.92:((n+.055)/1.055)**2.4);
 const l=.2126*r[0]+.7152*r[1]+.0722*r[2];
 return 'background:rgb('+z.join(',')+');color:'+(l>.22?'#102832':'#fff');
}
function rate(arr,i){return i===0?arr[0]/1.2:i===1?(arr[1]+arr[2])/2.4:arr[3]/1.2;}
const legend='<aside class="legend" aria-label="勝率の凡例">'+[0,25,50,75,100].map(v=>'<span style="'+shade(v)+'">'+v+'%</span>').join('')+'</aside>';
function card(data,cap,i){
 const heading='<caption>'+['低レベル','中レベル','高レベル'][i]+' <small>（平均Lv'+[cap-5,cap-2.5,cap][i]+'）</small></caption>';
 const rows=data.map(r=>'<tr class="'+r.kind+'"><th scope="row"><small>'+(r.kind==='required'?'必須':'任意')+'</small><span>'+x(r.name)+'</span></th>'+aff.map(k=>'<td data-aff="'+k+'">'+conditions.map(c=>{const p=rate(r.values[c][k],i);return '<span class="rate '+c+'" data-effect="'+c+'" style="'+shade(p)+'">'+p.toFixed(1)+'%</span>'}).join('')+'</td>').join('')+'</tr>').join('');
 return '<div class="card"><table>'+heading+'<thead><tr><th scope="col">AI</th>'+affLabel.map(k=>'<th scope="col">'+k+'</th>').join('')+'</tr></thead><tbody>'+rows+'</tbody></table></div>'
}
function panel(mode){
 const group=all.filter(r=>r.mode===mode||(mode==='fixed'&&r.block===1));
 if(group.length!==data.sites)throw Error('bad mode '+mode);
 return '<div class="panel '+mode+'"><nav aria-label="ブロックへ移動">'+names.map((n,j)=>'<a href="#'+mode+'-b'+(j+1)+'">'+(j+1)+' '+n+'</a>').join('')+'</nav>'+names.map((n,j)=>{
  const b=j+1, rs=group.filter(r=>r.block===b).sort((a,b)=>a.kind===b.kind?a.id-b.id:a.kind==='required'?-1:1), cap=rs[0].cap;
  return '<section class="block" id="'+mode+'-b'+b+'"><header><div><div class="eyebrow">BLOCK '+String(b).padStart(2,'0')+'</div><h2>'+n+'ブロック</h2><p>中段は Lv'+(cap-3)+'・'+(cap-3)+'・'+(cap-2)+' と Lv'+(cap-2)+'・'+(cap-2)+'・'+(cap-3)+' の平均</p></div>'+legend+'</header><div class="matrix">'+[0,1,2].map(i=>card(rs,cap,i)).join('')+'</div></section>'
 }).join('')+'</div>';
}
const blurb='<details class="method"><summary>シミュレーション条件</summary><ul><li>検証元: '+x(data.revision)+'</li><li>GLITCH・TRIAGE・BURSTの3人。前衛のGLITCHが攻撃、TRIAGEが通常回復とHP50%を割ったときの回復トリガー。BURSTは弱点を突ける敵に武器、いなければ固有スキル「過負荷」を使用。誘導符・隠蔽符による操作なし。</li><li>Lv20のパッシブを適用。継承システム戦のみ、管理者キー取得後に3人の隠し区画を攻略済みと仮定。</li><li>状態異常はGLITCHの武器の追加効果。選んでも常に付与されるわけではない。防具・配置・行動設定・武器の威力／命中／容量は固定。</li><li>編成ごとに同じ120シード。初回警備AI、再戦、隠し区画の守護AIは対象外。</li></ul></details>';
const css=`
*{box-sizing:border-box}html{scroll-behavior:smooth}body{margin:0;background:#edf4f6;color:#102832;font-family:"Noto Sans CJK JP","Hiragino Sans","Yu Gothic",system-ui,sans-serif}main{max-width:1460px;margin:auto;padding:24px}h1,h2,p{margin:0}
.hero{padding:23px 28px;border-radius:16px;background:#102832;color:#f9ffff;margin-bottom:12px}.hero h1{margin:5px 0;font-size:clamp(26px,5vw,38px)}.hero p{font-size:14px;color:#d1e7ec}.eyebrow{font-weight:800;font-size:11px;letter-spacing:.13em;color:#356d84}.hero .eyebrow{color:#89d2db}
.radio{position:absolute;opacity:0;width:1px;height:1px}.panel,.rate{display:none}.card{min-width:0;overflow:hidden;border:1px solid #d4e4eb;border-radius:10px}
.controls{position:sticky;top:0;z-index:3;border:1px solid #cddfe5;background:#f8fcfd;padding:9px 12px 10px;border-radius:12px;margin-bottom:12px;box-shadow:0 5px 14px #10283212}
.field{display:flex;flex-wrap:wrap;align-items:center;gap:5px 7px}.field+.field{margin-top:7px}.field-title{font-size:12px;font-weight:750;color:#385967;margin-right:4px}
.controls label{cursor:pointer;font-size:12px;color:#244d5c;background:#edf5f7;border:1px solid #c7dce3;padding:5px 10px;border-radius:7px;white-space:nowrap;font-weight:650}
#mode-cap:checked~.controls label[for=mode-cap],#mode-fixed:checked~.controls label[for=mode-fixed],${conditions.map(k=>'#effect-'+k+':checked~.controls label[for=effect-'+k+']').join(',')}{background:#155d72;color:white;border-color:#155d72}
${['mode-cap','mode-fixed',...conditions.map(k=>'effect-'+k)].map(k=>'#'+k+':focus-visible~.controls label[for='+k+']').join(',')}{outline:2px solid #0d5868;outline-offset:2px}
#mode-cap:checked~.cap,#mode-fixed:checked~.fixed{display:block}
${conditions.map(k=>'#effect-'+k+':checked~.panel .rate.'+k).join(',')}{display:block}
nav{display:flex;gap:7px;flex-wrap:wrap;margin:0 0 12px}nav a{color:#fff;background:#205665;text-decoration:none;padding:5px 11px;font-size:12px;border-radius:7px}
.block{scroll-margin-top:125px;background:#fff;border:1px solid #d5e4e9;border-radius:14px;padding:20px;margin-bottom:17px}.block>header{display:flex;flex-wrap:wrap;align-items:end;justify-content:space-between;gap:9px;margin-bottom:12px}.block h2{font-size:24px;margin:3px 0}.block header p{font-size:12px;color:#536e7b}
.matrix{display:grid;grid-template-columns:repeat(3,minmax(0,1fr));gap:11px}.legend{display:flex;border-radius:6px;border:1px solid #d4e4eb;overflow:hidden}.legend span{font-size:11px;padding:4px 9px}
table{width:100%;table-layout:fixed;border-spacing:0}caption{text-align:left;background:#e5f0f4;padding:7px 10px;font-size:16px;font-weight:750}
caption small{font-size:12px;font-weight:600;color:#426678}thead th{background:#f0f6f8;color:#395a67;padding:5px;font-size:11px}thead th:first-child{text-align:left;width:43%;padding-left:9px}
tbody th{font-size:11px;background:#fbfdfd;text-align:left;padding:6px 7px;line-height:1.37}tbody th small{display:block;color:#527080;font-size:9px}.required th{background:#e7f1f5}
td{font-variant-numeric:tabular-nums;text-align:center;font-size:12px;white-space:nowrap;font-weight:750;padding:0;border-left:1px solid #fff9;border-bottom:1px solid #fff9}td .rate{padding:8px 1px}tbody th{border-bottom:1px solid #fff9}
.method{background:#f7fbfc;border:1px solid #d4e4eb;border-radius:10px;margin-top:14px;padding:10px 12px;color:#355461;font-size:12px}.method summary{cursor:pointer;font-weight:700}.method ul{padding-left:17px;line-height:1.65;margin-bottom:0}
@media(max-width:970px){.matrix{grid-template-columns:1fr}}
@media(max-width:500px){main{padding:12px 9px}.hero{padding:16px 13px}.block{padding:12px}.controls{padding:7px}.field-title{width:100%;font-size:11px}.controls label{font-size:11px;padding:5px 7px}.block{scroll-margin-top:155px}.block h2{font-size:21px}}
@media print{*{print-color-adjust:exact;-webkit-print-color-adjust:exact}.controls{position:static}nav{display:none}}
`;
const radios=['cap','fixed'].map(k=>'<input type="radio" name="mode" class="radio" id="mode-'+k+'"'+(k==='cap'?' checked':'')+'>').join('')+conditions.map((k,i)=>'<input type="radio" name="effect" class="radio" id="effect-'+k+'" title="'+option[i]+'"'+(i===0?' checked':'')+'>').join('');
const controls='<div class="controls"><div class="field" role="group" aria-label="レベル基準"><span class="field-title">レベル基準</span><label for="mode-cap">各ブロックの上限基準</label><label for="mode-fixed">全ブロック Lv5／7.5／10</label></div><div class="field" role="group" aria-label="武器の追加効果"><span class="field-title">武器の追加効果</span>'+conditions.map((k,i)=>'<label for="effect-'+k+'">'+option[i]+'</label>').join('')+'</div></div>';
const out=path.join(outDir,'SIFT_AI勝率_状態切替.html');
fs.writeFileSync(out,'<!doctype html><html lang="ja"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><title>SIFT｜AI勝率ヒートマップ</title><style>'+css+'</style><main>'+radios+'<div class="hero"><div class="eyebrow">SIFT / BATTLE BALANCE</div><h1>AI勝率ヒートマップ</h1><p>状態異常を切り替えて、同じ3列で比べる。濃いセルほど高勝率。</p></div>'+controls+panel('cap')+panel('fixed')+blurb+'</main></html>');
