import test from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';

const read = path => JSON.parse(readFileSync(new URL('../'+path,import.meta.url),'utf8'));
const campaign = read('data/campaign.json');
const single = read('data/tuning.json');
const en = read('data/english_content.json');
const series = {
  burn: ['残華','延焼','Zanka','Burn'],
  shock: ['紫紋','感電','Shimon','Shock'],
  virus: ['蝕痕','感染','Shokkon','Infection'],
  delay: ['琥珀','遅延','Kohaku','Delay'],
};
const models = {standard:['',''], wild:['狂','Kyo'], hunger:['喰','Kui']};
const japanese = /[ぁ-ゖァ-ヺ一-龯]/u;
const tuning = campaign.weapon_capacity_basis;
const hpCost = (family,v) => {
  const perHit = Math.max(0,v.attack+tuning.attack_margin), rate=(v.rate??family.rate)/100;
  const targets=family.pattern?tuning.strip_targets:1;
  return tuning.base+Math.ceil(perHit*family.hits*rate*targets/tuning.damage_per_capacity)+(v.effect?tuning.effect+(tuning.effect_surcharges?.[v.effect]??0):0)+(family.pattern?tuning.strip_surcharge:0);
};

// REQ-061-S04: 効果の強みは攻撃時ではなく採用時の容量と釣り合わせる。
test('延焼・感電・遅延だけの基礎容量に1を上乗せする', () => {
  assert.equal(tuning.effect,1);
  assert.deepEqual(tuning.effect_surcharges,{burn:1,shock:1,virus:0,delay:1});
});

// REQ-061-S04: 比較対象の効果と分類を固定し、明示されたトレードオフを検証する。
test('全80組に標準、成功率を犠牲にする狂、容量を払う喰を用意する', () => {
  const fs=Object.values(campaign.weapon_families);
  assert.equal(fs.length,16);
  let groups=0;
  for(const f of fs) {
    assert.equal(f.variants.length,15,f.label);
    for(const effect of ['',...Object.keys(series)]) {
      const group=f.variants.filter(v=>v.effect===effect);
      assert.equal(group.length,3,f.label+effect);
      const [b,w,h] = ['standard','wild','hunger'].map(model=>group.find(v=>v.model===model));
      assert.ok(b && w && h,f.label+effect);
      const rate=v=>v.rate??f.rate;
      assert.ok(w.attack>b.attack && rate(w)<rate(b),w.name);
      assert.equal(hpCost(f,w),hpCost(f,b),w.name);
      assert.ok(h.attack>b.attack && hpCost(f,h)>hpCost(f,b),h.name);
      assert.equal(rate(h),rate(b),h.name);
      groups++;
    }
  }
  assert.equal(groups,80);
});

// REQ-061-S01: 名前の解釈と日英の説明を検証する。
test('基本名3〜4文字と状態・モデルの名前を揃え、具体的な武器の役割を日英で説明する', () => {
  const names=new Set(), translations=new Set(), descriptions=new Set();
  for (const f of Object.values(campaign.weapon_families)) {
    assert.match(f.label,/^[一-龯]{3,4}$/u);
    for (const v of f.variants) {
      const tail=[series[v.effect]?.[0],models[v.model][0]].filter(Boolean).join('・');
      assert.equal(v.name,tail ? `${f.label} - ${tail} -` : f.label);
      assert.ok(!names.has(v.name),v.name); names.add(v.name);
      assert.ok(en[v.name]&&!japanese.test(en[v.name])&&!translations.has(en[v.name]),v.name); translations.add(en[v.name]);
      assert.ok(en[v.description]&&!japanese.test(en[v.description])&&!descriptions.has(v.description),v.description); descriptions.add(v.description);
      assert.ok(v.description.includes(f.pattern==='row'?'横一列':f.pattern==='column'?'縦一列':'敵1体'),v.description);
      if(f.hits>1) assert.ok(v.description.includes(`${f.hits}連`),v.description);
      if(v.effect) {
        assert.ok(v.description.includes(`確率で${series[v.effect][1]}`),v.description);
        assert.ok(en[v.name].includes(series[v.effect][2])&&en[v.description].includes(series[v.effect][3]),en[v.name]);
      } else assert.ok(!v.description.includes('確率で'),v.description);
    }
  }
  assert.equal(names.size,240);
});

test('確定した残華表記と単独区画の武器名を維持する', () => {
  const items=Object.values(campaign.weapon_families).flatMap(f=>f.variants);
  const blade=items.find(v=>v.key==='blade_2');
  assert.equal(blade.name,'絶断刀 - 残華 -');
  assert.equal(en[blade.name],'Zanka');
  assert.equal(items.find(v=>v.key==='blade_wild_burn').description,'精度を落とし、敵1体を斬り、確率で延焼を付与する');
  assert.equal(items.find(v=>v.key==='blade_7').description,'容量を増やし、敵1体を斬り、確率で延焼を付与する');
  for (const [key,v] of Object.entries(single.items)) if(v.weapon) {
    assert.equal(v.name,items.find(item=>item.key===key).name);
    assert.ok(en[v.description],v.description);
  }
});

// REQ-061-S04: 単体武器の換算式に加え、列攻撃とATK強化に追加容量を課す。
test('横列・縦列の武器と恒常・一時のATK強化は容量を上乗せする', () => {
  assert.equal(tuning.strip_surcharge,2);
  assert.deepEqual([single.items.force.cost,single.items.flux_core.cost,
    campaign.new_items.attack_uplink.cost,campaign.new_items.attack_uplink_hunger.cost],[5,7,5,7]);
});
