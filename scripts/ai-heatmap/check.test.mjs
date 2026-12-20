import test from 'node:test';
import assert from 'node:assert/strict';
import {assess,fromHeatmap,assessFinalTierWins} from './check.mjs';

// REQ-051-S02, REQ-051-S15, REQ-051-S16
test('不利の両端と、等倍の約半分という基準を別々に確認する',()=>{
  const result={name:'任意AI',status:'none',lowPoor:0,highPoor:10,neutral:45,favored:90};
  assert.deepEqual(assess([result]).failures,[]);
  assert.deepEqual(assess([{...result,lowPoor:1}]).failures.map(r=>r.rule),['poor']);
  assert.deepEqual(assess([{...result,highPoor:11}]).failures.map(r=>r.rule),['poor']);
  assert.deepEqual(assess([{...result,neutral:78}]).failures.map(r=>r.rule),['neutral-ceiling','neutral-median']);
  assert.deepEqual(assess([{...result,neutral:9}]).failures.map(r=>r.rule),['neutral-median']);
});
test('最新ヒートマップと同じJSONの三属性・五状態を必須にする',()=>{
  const builds=Object.fromEntries(['none','burn','shock','virus','delay'].map(s=>[s,[0,0,0,0]]));
  const data={trials:120,sites:1,results:['poor','neutral','favored'].map(a=>({mode:'cap',kind:'optional',id:0,name:'AI',affinity:a,builds}))};
  assert.equal(fromHeatmap(data).length,5);
  assert.throws(()=>fromHeatmap({...data,results:data.results.slice(0,2)}),/相性が欠けている/);
  assert.throws(()=>fromHeatmap({...data,sites:2}),/AIが欠けている/);
});

test('合成なし・効果なしの上限は個体別で、継承システムは対象外',()=>{
  const base={name:'専用AI',status:'none',lowPoor:0,highPoor:0};
  const rows=[{...base,kind:'required',neutral:30,favored:70},{...base,kind:'optional',neutral:40,favored:90},{...base,kind:'final',neutral:0,favored:100}];
  assert.equal(assess(rows).failures.filter(x=>x.rule==='unfused-cap').length,0);
  assert.equal(assess([{...rows[0],favored:70.8},{...rows[1],neutral:40.8}]).failures.filter(x=>x.rule==='unfused-cap').length,2);
});

// REQ-051-S19
test('継承システムは追加効果なしの有利装備で低30・中50・高65～70を目安とする',()=>{
  assert.deepEqual(assessFinalTierWins([36,58,62,81]).tiers.map(x=>x.pct),[30,50,67.5]);
  assert.deepEqual(assessFinalTierWins([36,58,62,81]).failures,[]);
  assert.deepEqual(assessFinalTierWins([15,48,50,120]).failures.map(x=>x.tier),['low','middle','high']);
  assert.deepEqual(assessFinalTierWins([36,58,62,85]).failures.map(x=>x.tier),['high']);
  assert.throws(()=>assessFinalTierWins([36,60,81]),/勝数が欠けている/);
});
