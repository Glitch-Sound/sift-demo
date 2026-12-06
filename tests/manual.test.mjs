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
