import {readFileSync, existsSync} from 'node:fs';
import assert from 'node:assert/strict';
import test from 'node:test';

const root = new URL('../',import.meta.url);
const home = new URL('manual/index.html',root);
const html = readFileSync(home,'utf8');
const markup = [...html.matchAll(/(?:id)="([^"]+)"/g)].map(match=>match[1]);
const targets = [...html.matchAll(/(?:href|src)="([^"]+)"/g)].map(match=>match[1]);

// REQ-064-S01
test('chapter anchors, images, and relative Pages links resolve',()=>{
  assert.equal(new Set(markup).size,markup.length);
  for(const expected of ['explore','node','combat','save']) {
    assert(markup.includes(expected));
    assert(targets.includes('#'+expected));
  }
  for(const to of targets) {
    if(to.startsWith('#')) assert(markup.includes(to.slice(1)),to);
    else if(to.startsWith('../licenses/lucide/')) assert(existsSync(new URL(to.replace('../licenses/','../assets/'),home)),to);
    else assert(existsSync(new URL(to,home)),to);
  }
  assert(!targets.includes('../'), 'guide cannot start a new game');
  assert.doesNotMatch(html,/ゲームを開く|SIFTのデモを遊ぶ/);
  assert.match(html, /id="close-guide"/);
  assert(targets.includes('guide.js'));
  assert.match(html,/<html lang="ja">/);
  assert.match(readFileSync(new URL('scripts/export-web.sh',root),'utf8'),/cp -R "\$project\/manual\/media" "\$output\/manual\/"/);
});

// REQ-046-S01
test('web loading has a local vector logo and keeps its progress indicator',()=>{
  const asset = readFileSync(new URL('assets/branding/sift-startup.svg',root),'utf8');
  const original = readFileSync(new URL('assets/branding/sift-sunburst.svg',root),'utf8')
    .replace(/^<svg[^>]+>/,'').replace(/<\/svg>\s*$/,'');
  const exporter = readFileSync(new URL('scripts/export-web.sh',root),'utf8');
  const options = readFileSync(new URL('export_presets.cfg',root),'utf8');
  assert.match(asset,/viewBox="0 0 1600 900"/);
  assert(asset.includes(original));
  assert.match(exporter,/<img id="status-splash" src="sift-startup.svg"/);
  assert.match(options,/object-fit: contain/);
  assert(options.includes('#36383a') && options.includes('#202224'));
});

// REQ-001-S06, REQ-068-S02
test('manual explains energy allocation and the separate free readings',()=>{
  const html = readFileSync(new URL('../manual/index.html',import.meta.url),'utf8');
  const freeReading = '空きは用途ごとの整数で、エネルギー未充填は上限と残量の差。';
  assert.match(html,/出発前にエネルギー配分を増やし/);
  assert.match(html,/中周は4用途への配分/);
  assert.match(html,/エネルギーは残量の割合を示す/);
  assert(html.includes(freeReading));
  assert.doesNotMatch(html.replace(freeReading,''),/蓄電器|HWとSW|未充填|空きリソース/);
});

// REQ-027-S01
test('manual allocation values, accessible label and proportions follow the opening budget',()=>{
  const tuning = JSON.parse(readFileSync(new URL('data/tuning.json',root),'utf8'));
  const labels = ['エネルギー','モジュール','ストレージ','ネットワーク'];
  const values = ['maintenance','modules','storage','facility'].map(key=>tuning.initial_budgets[key]);
  const figure = html.match(/<div class="capacity" role="img" aria-label="([^"]+)">([^<]*(?:<span>\d+<\/span>)*)<\/div>/);
  assert(figure);
  assert.equal(figure[1],`初期配分。総容量${tuning.capacity}を${labels.map((label,index)=>label+values[index]).join('、')}に配分`);
  assert.deepEqual([...figure[2].matchAll(/<span>(\d+)<\/span>/g)].map(match=>Number(match[1])),values);
  const css = readFileSync(new URL('manual/guide.css',root),'utf8');
  const defaultFlex = Number(css.match(/\.capacity span\{[^}]*?flex:(\d+)/)?.[1]);
  const proportions = values.map((_,index)=>{
    const overrides = css.match(new RegExp(`\\.capacity span:nth-child\\(${index+1}\\)\\{[^}]*?flex:(\\d+)`));
    return overrides ? Number(overrides[1]) : defaultFlex;
  });
  const sum = proportions.reduce((total,value)=>total+value,0);
  assert.deepEqual(proportions.map(value=>value/sum),values.map(value=>value/tuning.capacity));
});
