# 開発

利用者向けの起動・書き出し方法は [README.md](README.md) を参照する。

### 開発に必要なもの

- Node.js 22.12 以上と npm(OpenSpec CLI と検査スクリプトに使う)
- git(コミット前のフックで全体検証を実行する)

### OpenSpec のグローバル設定

OpenSpec が生成するワークフローは、マシンごとのグローバル設定で決まる。\
生成されるファイルを全員で一致させるため、各マシンで最初に1回だけ次を実行する。

```sh
npx --no-install openspec config set profile custom
npx --no-install openspec config set workflows '["explore","ff","apply","update","verify","sync","archive"]'
npx --no-install openspec config set delivery skills
```

Windows PowerShell 5.1 では、2行目が `expected array, received string` で失敗することがある。\
その場合は `npx --no-install openspec config profile` を実行し、対話の画面で上と同じワークフローと配信方法(skills)を選ぶ。\
設定は `npx --no-install openspec config list` で確認できる。

### 開発の準備

1. READMEの手順でGodotを用意し、`npm ci` で開発時の依存を入れる。
2. 上のOpenSpecグローバル設定を行う。
3. `git config core.hooksPath .githooks` でコミット前のフックを有効にする。
4. `npm run check` で全体検証を実行する。

全体検証は、プロダクトの検査と OpenSpec の検査をまとめて実行し、コミットの前にフックで自動で実行される。\
AI ツール向けの生成されたファイル(`.github/skills/`、`.claude/skills/`、`.agents/skills/` のうち、使うツールのもの)はコミットし、手で編集しない。\
OpenSpec を更新した後は、`npx --no-install openspec update` で生成し直す。

### 参照する文書

- プロダクトの目的と範囲: [product.md](openspec/product.md)
- 開発の進め方: [AGENTS.md](AGENTS.md)
- 現行仕様の入口: [openspec/specs/README.md](openspec/specs/README.md)

### 調整データ

数値は `data/tuning.json` を正とする。現行区画のレベル上限は `progression.level_cap`、Lv1から昇格に必要な経験値は `progression.xp_by_level` で管理する。演算資源は `compute`、戦闘のモジュール候補数は `module_drops`、遭遇と報酬候補は `regions` で独立して調整する。

## 4ブロックの調整

- `data/tuning.json` は基本ルールと単独区画の基準データ。`data/campaign.json` の `battle_profiles` を本編の初期能力、成長率と命中基準の正とする。名前付きの敵は `primary` で個別の5能力を指定できる。敵には味方の能力上限100を適用しない。味方の `late_growth` を指定した場合は、`after_level` の次の昇格から `rates` を使う。
- `node scripts/campaign-balance.mjs --steps 100` でブロックと段階別の期待値を確認する。\
  `--baseline-tuning` と `--baseline-campaign` に比較元を指定すると、旧設定との差が出る。期待値は走破率ではない。
- 既存の固定10シードの試遊は、ブロック1の旧基準を測る。4ブロックの進行保証は tests/test_campaign.gd が別に扱う。
- 4ブロックの通常進行は `godot --headless --path . --script res://tests/playtest_campaign.gd` で再試行できる。\
  `-- 7419 7420 7421 7422 7423 7424 7425 7426 7427 7428` を付けるとシードを比較し、未走破も含む結果を1行ずつJSONで出す。

必須戦と初戦の警備AIは `godot --headless --path . --script res://tests/test_boss_balance.gd -- --scan` でレベルごとに120戦を比較できる。
固定シードと指定装備での勝数であり、プレイヤー全体の勝率ではない。

4ブロックの実ルール試走は既定で交戦を選ぶ。\
維持の結末を再現するには、末尾へ `-- --preserve` を付ける。
