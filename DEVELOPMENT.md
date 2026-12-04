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
