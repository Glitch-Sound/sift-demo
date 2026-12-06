import assert from 'node:assert/strict';
import { spawnSync } from 'node:child_process';
import { readFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
import { test } from 'node:test';
import { compareCampaign, inspectCampaign } from './campaign-balance.mjs';

const root = fileURLToPath(new URL('..', import.meta.url));
const tuning = {
  move_cost: 2,
  progression: { level_cap: 10, xp_per_win: 2, xp_by_level: [4, 5, 6, 7, 9, 13, 18, 24, 31] },
  module_drops: { one_percent: 10, two_percent: 2 },
  compute: { max_amount: 999, initial_goal: 100, facility_increment: 110, intake_cycles: 10,
    enemy_drop_percent: 50, enemy_amount: 4, chest_drop_percent: 50, chest_amount: 2 },
  items: { armour: {}, weapon: {} },
  characters: {},
  enemies: { scout: {}, patrol: {} },
};
const normal = { chance: 0.5, groups: [['scout'], ['scout', 'scout']], patrol_chance: 0.2, patrol_group: ['patrol'], drops: ['armour'], enemy_scale: 1 };
const campaign = {
  blocks: Array.from({ length: 4 }, (_, index) => ({
    origin: [[0, 0], [50, 0], [50, 50], [0, 50]][index],
    name: `ブロック ${index + 1}`,
    level_cap: 10 + index,
    routes: [[[0, 0], [1, 0]]], nodes: {},
    normal,
    released: { chance: 0.25, groups: [['scout', 'scout']], drops: ['weapon'], enemy_scale: 2,
      xp_per_win: 7, move_cost: 3, module_drops: { one_percent: 20, two_percent: 10 },
      compute: { enemy_drop_percent: 100, enemy_amount: 3, chest_drop_percent: 25 } },
    archives: { '1,1': ['armour'], '2,1': ['armour', 'weapon'] },
    released_archives: { '1,1': ['weapon'] },
  })),
  xp_after_10: [33, 36, 40],
  gates: [{ at: [50, 2], stage: 1 }],
  sites: [
    { at: [5, 5], kind: 'optional', stage: 0, min_stage: 4, min_party: 2, name: '護衛', group: ['patrol'], enemy_scale: 2, reward: ['armour'] },
    { at: [99, 99], kind: 'final', stage: 5, name: '最終AI', group: ['patrol'], enemy_scale: 3 },
  ],
};

const round = value => Math.round(value * 100) / 100;
test('通常時の遭遇、複数撃破、演算資源の期待値', () => {
  const data = inspectCampaign(tuning, campaign);
  const phase = data.blocks[0].normal;
  assert.equal(data.kind, 'configuration_estimate');
  assert.equal(phase.expectedEncounters, 60);
  assert.equal(phase.expectedPatrols, 10);
  assert.equal(phase.expectedOpponents, 85);
  assert.equal(phase.expectedBattleCompute, 170);
  assert.equal(round(phase.expectedMultiModuleRewardBattles), 0.5);
  assert.equal(round(phase.expectedBattleModules), 7.7);
  assert.equal(phase.archives.modules, 3);
});

test('解放後の調整は該当状態にだけ適用する', () => {
  const data = inspectCampaign(tuning, campaign);
  const phase = data.blocks[0].released;
  assert.equal(phase.expectedEncounters, 25);
  assert.equal(phase.expectedBattleModules, 10);
  assert.equal(phase.expectedBattleCompute, 150);
  assert.equal(phase.expectedXpFromBattles, 175);
  assert.equal(phase.movementEnergy, 300);
  assert.equal(phase.archives.expectedComputeIfAllOpened, 0.5);
  assert.equal(data.blocks[0].normal.compute.chest_drop_percent, 50);
  assert.deepEqual(data.sites[0].reward, ['armour']);
  assert.equal(data.sites[1].stage, 5);
  assert.deepEqual(data.progression.thresholds[9], { level: 11, xpFromPrevious: 33, totalXp: 150, winsFromLevelOne: 75 });
});

test('通常遭遇を無効にすると巡回も発生しない', () => {
  const config = structuredClone(campaign);
  config.blocks[0].normal.chance = 0;
  assert.equal(inspectCampaign(tuning, config).blocks[0].normal.expectedEncounters, 0);
});

test('比較は同じ歩数で状態別の差を返す', () => {
  const baseline = inspectCampaign(tuning, campaign, { steps: 40 });
  const revised = structuredClone(campaign);
  revised.blocks[0].released.chance = 0.5;
  const current = inspectCampaign(tuning, revised, { steps: 40 });
  const delta = compareCampaign(current, baseline);
  assert.equal(delta.blocks[0].normal.expectedEncounters, 0);
  assert.equal(delta.blocks[0].released.expectedEncounters, 10);
  assert.equal(delta.blocks[0].released.expectedXpFromBattles, 70);
  assert.throws(() => compareCampaign(current, inspectCampaign(tuning, campaign)), /歩数/);
});

test('不正なID、範囲、XP不足を拒否する', () => {
  const invalid = structuredClone(campaign);
  invalid.sites[0].group = ['unknown'];
  assert.throws(() => inspectCampaign(tuning, invalid), /sites\[0\]\.group\[0\]/);
  invalid.sites[0].group = ['scout'];
  invalid.blocks[3].origin = [0, 100];
  assert.throws(() => inspectCampaign(tuning, invalid), /blocks\[3\]\.origin\[1\]/);
  invalid.blocks[3].origin = [0, 50];
  invalid.xp_after_10.pop();
  assert.throws(() => inspectCampaign(tuning, invalid), /xp_after_10/);
});

test('本編の序盤XPと区画の攻撃・HP補正を集計する', () => {
  const config = structuredClone(campaign);
  config.early_progression = { xp_before_10: [4,5,6,7,9,13,25,30,36], legacy_xp_per_win: 3, module_drops: { one_percent: 5, two_percent: 1 } };
  config.blocks[1].normal = { ...config.blocks[1].normal, enemy_attack_bonus: 13, enemy_hp_bonus: 9 };
  const data = inspectCampaign(tuning, config);
  assert.equal(data.progression.thresholds[6].xpFromPrevious, 25);
  assert.equal(data.blocks[0].normal.xpPerWin, 3);
  assert.equal(data.blocks[0].normal.oneModulePercent, 5);
  assert.equal(data.blocks[0].normal.twoModulePercent, 1);
  assert.equal(data.blocks[1].normal.enemyAttackBonus, 13);
  assert.equal(data.blocks[1].normal.enemyHpBonus, 9);
  config.blocks[1].normal.enemy_hp_bonus = -1;
  assert.throws(() => inspectCampaign(tuning, config), /enemy_hp_bonus/);
});

test('実設定とCLIの既定値・比較・異常終了を確認する', () => {
  const actual = name => JSON.parse(readFileSync(new URL(`../data/${name}.json`, import.meta.url), 'utf8'));
  const report = inspectCampaign(actual('tuning'), actual('campaign'), { steps: 42 });
  assert.equal(report.blocks.length, 4);
  assert.deepEqual(report.blocks[1].normal.fieldTiers.map(row => row.percent), [15,50,30,5]);
  assert.ok(report.blocks[1].normal.expectedOpponents > report.blocks[1].normal.expectedEncounters);
  assert.equal(report.unlocks.units, 9);
  assert.deepEqual(report.unlocks.nodesByBlock, [7, 9, 8, 8]);
  assert.equal(report.unlocks.exteriorBosses.length, 9);
  const run = args => spawnSync(process.execPath, ['scripts/campaign-balance.mjs', ...args], { cwd: root, encoding: 'utf8' });
  const diff = run(['--baseline-campaign', 'data/campaign.json', '--steps', '42', '--json']);
  assert.equal(diff.status, 0, diff.stderr);
  assert.equal(JSON.parse(diff.stdout).comparison.blocks[3].released.expectedBattleModules, 0);
  const invalid = run(['--steps', '0']);
  assert.equal(invalid.status, 1);
  assert.match(invalid.stderr, /--steps/);
});
