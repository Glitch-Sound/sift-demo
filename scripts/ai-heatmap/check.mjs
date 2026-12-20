import { readFileSync } from 'node:fs';
import { pathToFileURL } from 'node:url';

const effects = ['none','burn','shock','virus','delay'];
const affinities = ['poor','neutral','favored'];

export function fromHeatmap(input) {
  if(input.trials!==120 || !Number.isInteger(input.sites) || input.sites<1 || !Array.isArray(input.results)){
    throw Error('120戦で全AIを測ったJSONを指定する');
  }
  const sites=new Map();
  for(const result of input.results.filter(r=>r.mode==='cap')){
    const {kind,id,name,affinity,builds}=result,key=kind+':'+id;
    if(!affinities.includes(affinity)||!effects.every(s=>builds[s]?.length===4&&builds[s].every(n=>Number.isInteger(n)&&n>=0&&n<=120))){
      throw Error('測定値が欠けている: '+key);
    }
    const grouped=sites.get(key)??{name,kind:kind==="required"&&id===5?"final":kind};
    if(grouped.name!==name||grouped[affinity])throw Error('重複: '+key);
    grouped[affinity]=builds;sites.set(key,grouped);
  }
  if(sites.size!==input.sites)throw Error('AIが欠けている');
  return Array.from(sites.values()).flatMap(row=>effects.map(status=>{
    if(affinities.some(a=>!row[a]))throw Error('相性が欠けている: '+row.name);
    const pct=n=>n/1.2;
    return {name:row.name,kind:row.kind,status,lowPoor:pct(row.poor[status][0]),highPoor:pct(row.poor[status][3]),
      neutral:pct(row.neutral[status][3]),favored:pct(row.favored[status][3])};
  }));
}

export function assess(rows) {
  const failures=[], ratios=[];
  for(const r of rows){
    if(r.lowPoor!==0 || r.highPoor>10)failures.push({rule:'poor',...r});
    if(r.status==='none' && ['required','optional'].includes(r.kind)){
      const [neutral,favored]=r.kind==='required'?[30,70]:[40,90];
      if(r.neutral>neutral+1e-8||r.favored>favored+1e-8)failures.push({rule:'unfused-cap',limit:{neutral,favored},...r});
    }
    if(r.favored>=25){
      const ratio=r.neutral/r.favored;
      ratios.push(ratio);
      if(ratio>0.70)failures.push({rule:'neutral-ceiling',ratio,...r});
    }
  }
  ratios.sort((a,b)=>a-b);
  const median=ratios.length?((ratios[Math.floor((ratios.length-1)/2)]+ratios[Math.ceil((ratios.length-1)/2)])/2):null;
  if(median===null||median<0.35||median>0.65)failures.push({rule:'neutral-median',ratio:median});
  return {cases:rows.length,compared:ratios.length,median,failures};
}

// 最終戦は必須AIの上限とは別枠。同じ固定シードの120戦を各レベルで比較する。
export function assessFinalTierWins(wins) {
  if(!Array.isArray(wins)||wins.length!==4||wins.some(v=>!Number.isInteger(v)||v<0||v>120)){
    throw Error('継承システムの低・中2編成・高の勝数が欠けている');
  }
  const tiers=[
    {tier:'low',pct:wins[0]/1.2,target:30},
    {tier:'middle',pct:(wins[1]+wins[2])/2.4,target:50},
    {tier:'high',pct:wins[3]/1.2,target:67.5,maximum:70},
  ];
  return {tiers,failures:tiers.filter(r=>Math.abs(r.pct-r.target)>5+1e-8 || r.pct>(r.maximum??100)+1e-8).map(r=>({rule:'final-favored-tier',...r}))};
}

if(process.argv[1]&&import.meta.url===pathToFileURL(process.argv[1]).href){
  if(process.argv.length!==3)throw Error('使い方: npm run check:ai-balance -- <ai-heatmap.json>');
  const data=JSON.parse(readFileSync(process.argv[2],'utf8'));
  const result=assess(fromHeatmap(data));
  const final=data.results.find(r=>r.mode==='cap'&&r.kind==='required'&&r.id===5&&r.affinity==='favored');
  if(final){
    const check=assessFinalTierWins(final.builds?.none);
    result.finalTiers=check.tiers;
    result.failures.push(...check.failures);
  }
  console.log(JSON.stringify(result,null,2));
  if(result.failures.length)process.exitCode=1;
}
