#!/usr/bin/env node
// 設定から探索の期待値を比較する。勝敗、経路選択、実測値は扱わない。
import { readFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const ROOT = fileURLToPath(new URL('..', import.meta.url));
const PHASES = ['normal', 'released'];
const BLOCK_SIZE = 25;
const WORLD_SIZE = BLOCK_SIZE * 2;
const BLOCK_ORIGINS = [[0, 0], [BLOCK_SIZE, 0], [BLOCK_SIZE, BLOCK_SIZE], [0, BLOCK_SIZE]];
const BASELINE_KEYS = ['baseline-tuning', 'baseline-campaign'];
const PATH_KEYS = ['tuning', 'campaign', ...BASELINE_KEYS];
const USAGE = `使い方: node scripts/campaign-balance.mjs [オプション]
  --tuning PATH             共通調整データ (既定: data/tuning.json)
  --campaign PATH           4ブロック調整データ (既定: data/campaign.json)
  --baseline-tuning PATH    比較元の共通調整データ
  --baseline-campaign PATH  比較元の4ブロック調整データ
  --steps N                 推計に使う遭遇抽選対象マスへの移動数 (既定: 100)
  --json                    JSON で出力
  --help                    この説明を表示
比較元を一方だけ指定した場合、もう一方は現在のファイルを使う。
期待値は全遭遇で全敵を撃破した場合。プレイの実測値ではない。`;

function fail(path, description) {
  throw new Error(`${path}: ${description}`);
}

function object(value, path) {
  if (typeof value !== 'object' || value === null || Array.isArray(value)) fail(path, 'オブジェクトが必要');
  return value;
}

function list(value, path, minimum = 0) {
  if (!Array.isArray(value) || value.length < minimum) fail(path, `${minimum}件以上の配列が必要`);
  return value;
}

function number(value, path, min, max = Infinity, integer = false) {
  if (!Number.isFinite(value) || value < min || value > max || (integer && !Number.isInteger(value))) {
    fail(path, `${min}～${max === Infinity ? '上限なし' : max} の${integer ? '整数' : '数値'}が必要`);
  }
  return value;
}

function name(value, path) {
  if (typeof value !== 'string' || value.trim() === '') fail(path, '空でない名前が必要');
  return value;
}

function point(value, path) {
  if (!Array.isArray(value) || value.length !== 2) fail(path, '[x,y] が必要');
  return value.map((coordinate, axis) => number(coordinate, `${path}[${axis}]`, 0, WORLD_SIZE - 1, true));
}

function coordinateKey(value, path) {
  if (!/^(0|[1-9][0-9]*),(0|[1-9][0-9]*)$/.test(value)) fail(path, '座標キーは x,y 形式');
  return point(value.split(',').map(Number), path);
}

function refs(values, records, path, minimum = 0) {
  return list(values, path, minimum).map((value, index) => {
    if (typeof value !== 'string' || !Object.hasOwn(records, value)) fail(`${path}[${index}]`, `存在しないID ${JSON.stringify(value)}`);
    return value;
  });
}

function argsOf(args) {
  const options = { tuning: resolve(ROOT, 'data/tuning.json'), campaign: resolve(ROOT, 'data/campaign.json'), steps: 100, json: false };
  const seen = new Set();
  for (let index = 0; index < args.length; index += 1) {
    const argument = args[index];
    const key = argument.slice(2);
    if (!argument.startsWith('--') || ![...PATH_KEYS, 'steps', 'json', 'help'].includes(key)) fail(argument, '不明なオプション');
    if (seen.has(key)) fail(argument, '重複したオプション');
    seen.add(key);
    if (['json', 'help'].includes(key)) {
      options[key] = true;
      continue;
    }
    const value = args[++index];
    if (!value || value.startsWith('--')) fail(argument, '値が必要');
    options[key] = key === 'steps' ? number(Number(value), argument, 1, 1_000_000, true) : resolve(value);
  }
  return options;
}

function tuningOf(tuning) {
  const data = object(tuning, 'tuning');
  const progression = object(data.progression, 'tuning.progression');
  const cap = number(progression.level_cap, 'tuning.progression.level_cap', 1, 99, true);
  const win = number(progression.xp_per_win, 'tuning.progression.xp_per_win', 1, Infinity, true);
  const thresholds = progression.xp_by_level ?? Array.from({ length: cap - 1 }, (_, index) =>
    number(progression.xp_first, 'tuning.progression.xp_first', 1, Infinity, true)
      + index * number(progression.xp_increment, 'tuning.progression.xp_increment', 0, Infinity, true));
  list(thresholds, 'tuning.progression.xp_by_level', cap - 1);
  if (thresholds.length !== cap - 1) fail('tuning.progression.xp_by_level', `Lv${cap}までの ${cap - 1} 件が必要`);
  thresholds.forEach((value, index) => number(value, `tuning.progression.xp_by_level[${index}]`, 1, Infinity, true));
  const { one, two } = moduleOdds(data.module_drops, 'tuning.module_drops');
  const compute = object(data.compute, 'tuning.compute');
  for (const key of ['max_amount', 'initial_goal', 'intake_cycles', 'enemy_amount', 'chest_amount']) {
    number(compute[key], `tuning.compute.${key}`, 1, Infinity, true);
  }
  number(compute.facility_increment, 'tuning.compute.facility_increment', 0, Infinity, true);
  for (const key of ['enemy_drop_percent', 'chest_drop_percent']) {
    number(compute[key], `tuning.compute.${key}`, 0, 100, true);
  }
  return {
    thresholds, cap, win, one, two, compute,
    moveCost: number(data.move_cost, 'tuning.move_cost', 1, Infinity, true),
    legacyArchives: Object.fromEntries(Object.entries(data.chests ?? {}).filter(([key]) => Number(key.split(",")[0]) < BLOCK_SIZE - 1)),
    legacyNodes: data.facilities ?? {},
    items: object(data.items, 'tuning.items'),
    enemies: object(data.enemies, 'tuning.enemies'),
    characters: object(data.characters, 'tuning.characters'),
  };
}

function moduleOdds(value, path) {
  const drops = object(value, path);
  const one = number(drops.one_percent, `${path}.one_percent`, 0, 100, true);
  const two = number(drops.two_percent, `${path}.two_percent`, 0, 100, true);
  if (one + two > 100) fail(path, '合計100%以下が必要');
  return { one: one / 100, two: two / 100 };
}

function phaseCompute(value, common, path) {
  const override = value === undefined ? {} : object(value, path);
  const compute = {};
  for (const key of Object.keys(override)) {
    if (!['enemy_drop_percent', 'chest_drop_percent', 'enemy_amount', 'chest_amount'].includes(key)) fail(`${path}.${key}`, '取得率と取得量のみ設定可能');
  }
  for (const key of ['enemy', 'chest']) {
    const percent = key + '_drop_percent';
    const amount = key + '_amount';
    compute[percent] = number(override[percent] ?? common[percent], `${path}.${percent}`, 0, 100, true);
    compute[amount] = number(override[amount] ?? common[amount], `${path}.${amount}`, 0, common.max_amount, true);
  }
  return compute;
}

function recordStats(values) {
  return {
    count: values.length,
    modules: values.reduce((sum, value) => sum + value.length, 0),
    multiModuleArchives: values.filter(value => value.length > 1).length,
  };
}

function archiveStats(value, items, path, expectedComputePerArchive) {
  const archives = object(value, path);
  const locationContents = {};
  for (const [key, contents] of Object.entries(archives)) {
    coordinateKey(key, `${path}.${key}`);
    locationContents[key] = refs(contents, items, `${path}.${key}`, 1);
  }
  const totals = recordStats(Object.values(locationContents));
  return {
    ...totals,
    expectedComputeIfAllOpened: totals.count * expectedComputePerArchive,
    distinctModules: [...new Set(Object.values(locationContents).flat())].sort(),
    locationContents,
  };
}

function average(groups, test) {
  return groups.length === 0 ? 0 : groups.reduce((sum, group) => sum + test(group), 0) / groups.length;
}

function fieldMix(value) {
  if (value === undefined) return null;
  const field = object(value, 'campaign.field_encounters');
  const bands = ['weak', 'middle', 'strong', 'extreme'];
  const weights = list(field.weights, 'campaign.field_encounters.weights', bands.length);
  if (weights.length !== 4 || weights.reduce((sum, weight) => sum + number(weight, 'field weight', 1, 100, true), 0) !== 100) {
    fail('campaign.field_encounters.weights', '4分類で合計100%にする');
  }
  const patterns = object(field.patterns, 'campaign.field_encounters.patterns');
  const tiers = bands.map((band, index) => {
    const groups = list(patterns[band], `field group ${band}`, 1);
    for (const group of groups) {
      if (!Array.isArray(group) || !group.includes(band) || group.length > (band === 'extreme' ? 1 : 2)
          || group.some(slot => !bands.includes(slot) || bands.indexOf(slot) > index)) fail(`field group ${band}`, '強さに合う組み方が必要');
    }
    const percent = weights[index];
    return { band, percent, avgGroup: average(groups, group => group.length), multi: average(groups, group => Number(group.length > 1)) };
  });
  return { tiers, avgGroup: tiers.reduce((sum, row) => sum + row.avgGroup * row.percent / 100, 0),
    multi: tiers.reduce((sum, row) => sum + row.multi * row.percent / 100, 0) };
}

function phaseStats(source, archives, tuning, steps, path) {
  const phase = object(source, path);
  const normalChance = number(phase.chance, `${path}.chance`, 0, 1);
  const patrolChance = number(phase.patrol_chance ?? 0, `${path}.patrol_chance`, 0, 1);
  const enemyScale = number(phase.enemy_scale ?? 1, `${path}.enemy_scale`, Number.MIN_VALUE);
  const enemyAttackBonus = number(phase.enemy_attack_bonus ?? 0, `${path}.enemy_attack_bonus`, 0, 10000, true);
  const enemyHpBonus = number(phase.enemy_hp_bonus ?? 0, `${path}.enemy_hp_bonus`, 0, 10000, true);
  const groups = list(phase.groups, `${path}.groups`, normalChance > 0 ? 1 : 0)
    .map((group, index) => refs(group, tuning.enemies, `${path}.groups[${index}]`, 1));
  const patrolGroup = refs(phase.patrol_group ?? [], tuning.enemies, `${path}.patrol_group`, patrolChance > 0 ? 1 : 0);
  const dropPool = refs(phase.drops, tuning.items, `${path}.drops`, normalChance > 0 ? 1 : 0);
  const patrolPerStep = normalChance > 0 ? (1 - normalChance) * patrolChance : 0;
  const encounterPerStep = normalChance + patrolPerStep;
  const multiEnemyEncounterPerStep = tuning.fieldMix ? encounterPerStep * tuning.fieldMix.multi
    : normalChance * average(groups, group => Number(group.length >= 2))
    + patrolPerStep * Number(patrolGroup.length >= 2);
  const opponentsPerStep = tuning.fieldMix ? encounterPerStep * tuning.fieldMix.avgGroup
    : normalChance * average(groups, group => group.length) + patrolPerStep * patrolGroup.length;
  const xpPerWin = number(phase.xp_per_win ?? tuning.win, `${path}.xp_per_win`, 1, Infinity, true);
  const moveCost = number(phase.move_cost ?? tuning.moveCost, `${path}.move_cost`, 1, Infinity, true);
  const chances = phase.module_drops === undefined ? tuning : moduleOdds(phase.module_drops, `${path}.module_drops`);
  const compute = phaseCompute(phase.compute, tuning.compute, `${path}.compute`);
  const computePerDefeated = compute.enemy_amount * compute.enemy_drop_percent / 100;
  return {
    enemyScale, enemyAttackBonus, enemyHpBonus, normalChance, patrolChanceAfterMiss: patrolChance, patrolPerStep, encounterPerStep,
    regularGroups: groups,
    fieldTiers: tuning.fieldMix?.tiers ?? null,
    patrolGroup,
    dropPool,
    moveCost, xpPerWin, compute, oneModulePercent: Math.round(chances.one * 100), twoModulePercent: Math.round(chances.two * 100),
    multiEnemyEncounterPerStep,
    expectedEncounters: steps * encounterPerStep,
    expectedPatrols: steps * patrolPerStep,
    expectedOpponents: steps * opponentsPerStep,
    expectedModuleRewardBattles: steps * encounterPerStep * (chances.one + chances.two),
    expectedMultiModuleRewardBattles: steps * multiEnemyEncounterPerStep * chances.two,
    expectedBattleModules: steps * (encounterPerStep * (chances.one + chances.two) + multiEnemyEncounterPerStep * chances.two),
    movementEnergy: steps * moveCost,
    expectedXpFromBattles: steps * encounterPerStep * xpPerWin,
    expectedBattleCompute: steps * opponentsPerStep * computePerDefeated,
    archives: archiveStats(archives, tuning.items, `${path}.archives`, compute.chest_amount * compute.chest_drop_percent / 100),
  };
}

function thresholdsOf(extension, tuning, cap) {
  const extensionLength = cap - tuning.cap;
  const afterTen = list(extension, 'campaign.xp_after_10', extensionLength);
  if (afterTen.length !== extensionLength) fail('campaign.xp_after_10', `初期上限からLv${cap}までの ${extensionLength} 件が必要`);
  afterTen.forEach((xp, index) => number(xp, `campaign.xp_after_10[${index}]`, 1, Infinity, true));
  const thresholds = tuning.thresholds.concat(afterTen);
  let accrued = 0;
  return thresholds.slice(0, cap - 1).map((xp, index) => {
    accrued += xp;
    return { level: index + 2, xpFromPrevious: xp, totalXp: accrued, winsFromLevelOne: Math.ceil(accrued / tuning.win) };
  });
}

/** 調整データを検証して、指定歩数あたりの期待値と区画ごとの供給量を返す。 */
export function inspectCampaign(tuning, campaign, { steps = 100 } = {}) {
  number(steps, 'steps', 1, 1_000_000, true);
  const config = object(campaign, 'campaign');
  const settings = tuningOf({
    ...tuning,
    characters: { ...object(tuning.characters, 'tuning.characters'), ...object(config.new_units ?? {}, 'campaign.new_units') },
    items: { ...object(tuning.items, 'tuning.items'), ...object(config.new_items ?? {}, 'campaign.new_items') },
  });
  if (config.early_progression !== undefined) {
    const early = object(config.early_progression, 'campaign.early_progression');
    const levels = list(early.xp_before_10, 'campaign.early_progression.xp_before_10', settings.cap - 1);
    if (levels.length !== settings.cap - 1) fail('campaign.early_progression.xp_before_10', '序盤のレベル数と一致させる');
    settings.thresholds = levels.map((value, index) =>
      number(value, `campaign.early_progression.xp_before_10[${index}]`, 1, 10000, true));
    settings.win = number(early.legacy_xp_per_win, 'campaign.early_progression.legacy_xp_per_win', 1, 10000, true);
    if (early.module_drops !== undefined) {
      Object.assign(settings, moduleOdds(early.module_drops, 'campaign.early_progression.module_drops'));
    }
  }
  settings.fieldMix = fieldMix(config.field_encounters);
  const entries = list(config.blocks, 'campaign.blocks', 4);
  if (entries.length !== 4) fail('campaign.blocks', '4件が必要');
  let previousCap = settings.cap;
  const blocks = entries.map((source, index) => {
    const path = `campaign.blocks[${index}]`;
    const block = object(source, path);
    const label = name(block.name, `${path}.name`);
    const origin = point(block.origin, `${path}.origin`);
    const cap = number(block.level_cap, `${path}.level_cap`, previousCap, index === 0 ? settings.cap : 99, true);
    previousCap = cap;
    if (origin.some((value, axis) => value !== BLOCK_ORIGINS[index][axis])) fail(`${path}.origin`, `原点は ${BLOCK_ORIGINS[index].join(",")} とする`);
    const routes = list(block.routes, `${path}.routes`, 1).map((route, routeIndex) => {
      const routePath = `${path}.routes[${routeIndex}]`;
      const points = list(route, routePath, 2).map((part, partIndex) => point(part, `${routePath}[${partIndex}]`));
      for (let step = 1; step < points.length; step += 1) {
        if (points[step].every((value, axis) => value !== points[step - 1][axis])) fail(`${routePath}[${step}]`, '経路は上下左右で接続する');
      }
      return points;
    });
    const nodes = Object.entries(object(block.nodes, `${path}.nodes`)).map(([key, record]) => {
      const nodePath = `${path}.nodes.${key}`;
      const at = coordinateKey(key, nodePath);
      const node = object(record, nodePath);
      const recruit = node.recruit;
      if (recruit !== '') refs([recruit], settings.characters, `${nodePath}.recruit`);
      return { at, name: name(node.name, `${nodePath}.name`), connectionCost: number(node.connection_cost, `${nodePath}.connection_cost`, 1, Infinity, true), recruit };
    });
    const normal = phaseStats(block.normal, block.archives, settings, steps, `${path}.normal`);
    const released = phaseStats(block.released, block.released_archives, settings, steps, `${path}.released`);
    return { block: index + 1, name: label, origin, levelCap: cap, routes: routes.length,
      routeWaypoints: routes.reduce((count, route) => count + route.length, 0), nodes, normal, released };
  });
  const thresholds = thresholdsOf(config.xp_after_10, settings, Math.max(...blocks.map(block => block.levelCap)));
  const gates = list(config.gates, 'campaign.gates').map((source, index) => {
    const path = `campaign.gates[${index}]`;
    const gate = object(source, path);
    return { at: point(gate.at, `${path}.at`), stage: number(gate.stage, `${path}.stage`, 1, 4, true) };
  });
  const sites = list(config.sites, 'campaign.sites').map((source, index) => {
    const path = `campaign.sites[${index}]`;
    const site = object(source, path);
    if (!['relay', 'probe', 'final', 'optional'].includes(site.kind)) fail(`${path}.kind`, 'relay / probe / final / optional のどれかが必要');
    return {
      at: point(site.at, `${path}.at`), name: name(site.name, `${path}.name`),
      kind: site.kind, stage: number(site.stage, `${path}.stage`, 0, 5, true),
      minStage: number(site.min_stage ?? 0, `${path}.min_stage`, 0, 4, true),
      minParty: site.min_party === undefined ? null : number(site.min_party, `${path}.min_party`, 1, 3, true),
      reward: refs(site.reward ?? [], settings.items, `${path}.reward`),
      enemyScale: number(site.enemy_scale ?? 1, `${path}.enemy_scale`, Number.MIN_VALUE),
      xpBonus: number(site.xp_bonus ?? 0, `${path}.xp_bonus`, 0, 1000, true),
      group: refs(site.group, settings.enemies, `${path}.group`, 1),
    };
  });
  const rules = settings.compute;
  const retiredNodes = new Set(list(config.retired_legacy_nodes ?? [], "campaign.retired_legacy_nodes"));
  const remainingLegacyNodes = Object.keys(settings.legacyNodes).filter(key => !retiredNodes.has(key)).length;
  return {
    kind: 'configuration_estimate',
    eligibleSteps: steps,
    assumptions: [
      '遭遇抽選が実行される移動だけを数え、遭遇した全敵を撃破する',
      '通常の敵グループは等確率、巡回機の抽選は通常遭遇が外れた後に行う',
      '第1ブロックの既存区画は通常時に別の遭遇設定を使うため、通常の期待値には含めない',
      '各状態の追加アーカイブ供給だけを集計し、既存区画の供給と再取得を含めない',
      '演算資源の上限、未達損失、道順、撤退、戦闘と育成の結果は推計しない',
    ],
    blocks, gates, sites,
    rematches: list(config.rematches ?? [], "campaign.rematches").map(site => ({ name: site.name, enemyScale: site.enemy_scale, xpBonus: site.xp_bonus, primary: site.primary })),
    legacyArea: {
      nodes: Object.keys(object(settings.legacyNodes, 'tuning.facilities')).length,
      archives: archiveStats(settings.legacyArchives, settings.items, 'tuning.chests', rules.chest_amount * rules.chest_drop_percent / 100),
    },
    unlocks: {
      units: Object.keys(settings.characters).length,
      nodesByBlock: blocks.map((block, index) => block.nodes.length + (index === 0 ? remainingLegacyNodes : 0)),
      damagedArchives: Object.keys(config.damaged_archives ?? {}).length,
      exteriorBosses: (config.exterior ?? []).map(({ boss }) => ({ at: boss.at, name: boss.name, unit: boss.unit, enemyScale: boss.enemy_scale })),
    },
    progression: { xpPerWin: settings.win, thresholds },
    modules: { onePercent: settings.one * 100, twoPercent: settings.two * 100 },
    compute: {
      enemyDropPercent: rules.enemy_drop_percent, enemyAmount: rules.enemy_amount,
      archiveDropPercent: rules.chest_drop_percent, archiveAmount: rules.chest_amount,
      intakeCycles: rules.intake_cycles, maxAmount: rules.max_amount, initialGoal: rules.initial_goal,
      additionalNodeGoal: rules.facility_increment,
    },
  };
}

const METRICS = [
  'enemyScale', 'encounterPerStep', 'patrolPerStep', 'expectedEncounters',
  'expectedPatrols', 'expectedOpponents', 'expectedModuleRewardBattles',
  'expectedMultiModuleRewardBattles', 'expectedBattleModules', 'expectedBattleCompute',
  'movementEnergy', 'expectedXpFromBattles',
];
function deltaOf(current, baseline, keys) {
  return Object.fromEntries(keys.map(key => [key, current[key] - baseline[key]]));
}

/** 基準と現行をブロック順、状態別に比較する。 */
export function compareCampaign(current, baseline) {
  if (current.eligibleSteps !== baseline.eligibleSteps) fail('comparison', '推計する歩数を揃えて比較する');
  return {
    blocks: current.blocks.map((block, index) => {
      const old = baseline.blocks[index];
      const phases = Object.fromEntries(PHASES.map(phase => [phase, {
        ...deltaOf(block[phase], old[phase], METRICS),
        archives: deltaOf(block[phase].archives, old[phase].archives, ['count', 'modules', 'multiModuleArchives', 'expectedComputeIfAllOpened']),
      }]));
      return { block: block.block, name: block.name, baselineName: old.name, levelCap: block.levelCap - old.levelCap,
        nodes: block.nodes.length - old.nodes.length, ...phases };
    }),
    thresholds: current.progression.thresholds.map(level => {
      const original = baseline.progression.thresholds.find(entry => entry.level === level.level);
      return { level: level.level, winsFromLevelOne: original ? level.winsFromLevelOne - original.winsFromLevelOne : null,
        totalXp: original ? level.totalXp - original.totalXp : null };
    }),
  };
}

const display = number => Number(number.toFixed(2)).toString();
const signed = number => number > 0 ? `+${display(number)}` : display(number);

function formatReport(report) {
  const { current, comparison } = report;
  const lines = [
    `# キャンペーン調整の推計（遭遇抽選 ${current.eligibleSteps} 歩・全敵撃破）`,
    `共通の戦闘モジュール抽選: 1個 ${display(current.modules.onePercent)}% / 2個 ${display(current.modules.twoPercent)}%（撃破数まで）`,
    `共通の演算資源: 敵 ${current.compute.enemyDropPercent}%×${current.compute.enemyAmount} / アーカイブ ${current.compute.archiveDropPercent}%×${current.compute.archiveAmount} / ${current.compute.intakeCycles}周期ごとに目標${current.compute.initialGoal}（接続追加+${current.compute.additionalNodeGoal}、保有上限 ${current.compute.maxAmount}）`,
    `既存区画（別枠）: ノード ${current.legacyArea.nodes} / アーカイブ ${current.legacyArea.archives.count} 箇所・計 ${current.legacyArea.archives.modules} 個`,
    '',
    '| 区画 | 状態 | 上限Lv | 追加ノード | 敵倍率 | 遭遇 | うち巡回 | 敵の数 | 移動エネルギー | 戦闘XP | 戦闘モジュール | 戦闘演算資源 | 追加アーカイブ箇所 / 個数 / 複数入り |',
    '| --- | --- | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: | ---: |',
  ];
  for (const [index, block] of current.blocks.entries()) {
    for (const [phase, label] of [['normal', '通常'], ['released', '解放後']]) {
      const stats = block[phase];
      const diff = comparison?.blocks[index]?.[phase];
      const cell = (key, archive = false) => {
        const value = archive ? stats.archives[key] : stats[key];
        const delta = archive ? diff?.archives[key] : diff?.[key];
        return delta !== undefined && Math.abs(delta) >= 0.005 ? `${display(value)} (${signed(delta)})` : display(value);
      };
      lines.push(`| ${block.block}. ${block.name.replaceAll('|', '\\|')} | ${label} | ${block.levelCap} | ${block.nodes.length} | ${cell('enemyScale')} | ${cell('expectedEncounters')} | ${cell('expectedPatrols')} | ${cell('expectedOpponents')} | ${cell('movementEnergy')} | ${cell('expectedXpFromBattles')} | ${cell('expectedBattleModules')} | ${cell('expectedBattleCompute')} | ${cell('count', true)} / ${cell('modules', true)} / ${cell('multiModuleArchives', true)} |`);
    }
  }
  const adjustments = [];
  for (const block of current.blocks) {
    for (const [phase, label] of [['normal', '通常'], ['released', '解放後']]) {
      const stats = block[phase];
      const header = `${block.name} / ${label}`;
      const effects = [];
      if (stats.xpPerWin !== current.progression.xpPerWin) effects.push(`勝利XP ${stats.xpPerWin}`);
      if (stats.oneModulePercent !== current.modules.onePercent || stats.twoModulePercent !== current.modules.twoPercent) {
        effects.push(`モジュール ${stats.oneModulePercent}% / ${stats.twoModulePercent}%`);
      }
      const rules = stats.compute;
      if (rules.enemy_drop_percent !== current.compute.enemyDropPercent || rules.enemy_amount !== current.compute.enemyAmount) {
        effects.push(`敵の演算資源 ${rules.enemy_drop_percent}%×${rules.enemy_amount}`);
      }
      if (rules.chest_drop_percent !== current.compute.archiveDropPercent || rules.chest_amount !== current.compute.archiveAmount) {
        effects.push(`アーカイブの演算資源 ${rules.chest_drop_percent}%×${rules.chest_amount}`);
      }
      if (effects.length) adjustments.push(`- ${header}: ${effects.join(' / ')}`);
    }
  }
  if (adjustments.length) lines.push('', '## 共通値からの変更点', ...adjustments);
  lines.push('', `## 経験値（勝利ごとに共通設定の ${current.progression.xpPerWin} XP だけを得た場合）`,
    '| 到達Lv | 前のLvから必要なXP | 累計XP | Lv1からの最少勝利数 |',
    '| ---: | ---: | ---: | ---: |');
  for (const [index, entry] of current.progression.thresholds.entries()) {
    const diff = comparison?.thresholds[index];
    const delta = (key) => diff?.[key] ? ` (${signed(diff[key])})` : '';
    lines.push(`| ${entry.level} | ${entry.xpFromPrevious} | ${entry.totalXp}${delta('totalXp')} | ${entry.winsFromLevelOne}${delta('winsFromLevelOne')} |`);
  }
  if (current.sites.length) {
    lines.push('', '## 固定戦闘', ...current.sites.map(site =>
      `- [段階 ${site.stage}] ${site.name} (${site.kind}) / ${site.at.join(',')} / 敵倍率 ${display(site.enemyScale)} / ${site.group.join(', ')}${site.reward.length ? ` / 報酬 ${site.reward.join(', ')}` : ''}`));
  }
  if (current.rematches.length) {
    lines.push("", "## 解除後の再戦", ...current.rematches.map(site => `- ${site.name} / 倍率 ${site.enemyScale} / 勝利XP加算 ${site.xpBonus}`));
  }
  if (current.unlocks.exteriorBosses.length) {
    lines.push('', '## 追加の探索先',
      `ユニット ${current.unlocks.units} 種 / ノード ${current.unlocks.nodesByBlock.join(' / ')} / 破損アーカイブ ${current.unlocks.damagedArchives} 箇所`,
      ...current.unlocks.exteriorBosses.map(boss => `- ${boss.name} / ${boss.at.join(',')} / 敵倍率 ${display(boss.enemyScale)} / 最終パッシブ ${boss.unit}`));
  }
  if (comparison) lines.push('', '括弧内は比較元との差。区画の並び順で比較する。');
  lines.push('', '前提:', ...current.assumptions.map(value => `- ${value}`), '- 戦闘の勝率や実際のクリア周期はプレイテストで確認する。');
  return lines.join('\n');
}

function read(path) {
  try {
    return JSON.parse(readFileSync(path, 'utf8'));
  } catch (error) {
    fail(path, error instanceof SyntaxError ? `JSONの構文が不正: ${error.message}` : '読み込めない');
  }
}

function run(args) {
  const options = argsOf(args);
  if (options.help) return USAGE;
  const tuning = read(options.tuning);
  const campaign = read(options.campaign);
  const current = inspectCampaign(tuning, campaign, options);
  const output = { current };
  if (BASELINE_KEYS.some(key => options[key])) {
    output.baseline = inspectCampaign(
      options['baseline-tuning'] ? read(options['baseline-tuning']) : tuning,
      options['baseline-campaign'] ? read(options['baseline-campaign']) : campaign,
      options,
    );
    output.comparison = compareCampaign(current, output.baseline);
  }
  return options.json ? JSON.stringify(output, null, 2) : formatReport(output);
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  try {
    console.log(run(process.argv.slice(2)));
  } catch (error) {
    console.error(`キャンペーン調整データのエラー: ${error.message}`);
    process.exitCode = 1;
  }
}
