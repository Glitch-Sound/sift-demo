# 開発

## セットアップ

1. [README](README.md) の手順でGodot 4.7.2を用意する。
2. Node.js 22.12以上の環境で `npm ci` を実行する。
3. `git config core.hooksPath .githooks` で全体検証を行うコミット前フックを有効にする。
4. 初めてこのマシンでOpenSpecの生成を使う場合は、次の設定を行う。

```sh
npx --no-install openspec config set profile custom
npx --no-install openspec config set workflows '["explore","ff","apply","update","verify","sync","archive"]'
npx --no-install openspec config set delivery skills
```

PowerShell 5.1で配列引数を渡せない場合は、`npx --no-install openspec config profile` で同じ項目を選ぶ。生成するスキルは手で編集せず、OpenSpec更新後は `npx --no-install openspec update` で更新する。

## 仕様と調整

| 確認したいこと | 参照先 |
| --- | --- |
| デモの目的、範囲、用語 | [プロダクト](openspec/product.md) |
| 現在の振る舞い | [正式仕様](openspec/specs/README.md) |
| 設計方針とファイル構成 | [技術方針](openspec/tech.md)、[構成](openspec/structure.md) |
| 共通値と単独区画の基準 | [tuning.json](data/tuning.json) |
| 本編の配置、育成、モジュール、敵、報酬と進行 | [campaign.json](data/campaign.json) |
| プレイ中の操作 | [プレイガイドのソース](manual/index.html) |

本編は共通データに `campaign.json` を重ねる。共通データだけの値を本編の値として扱わない。開始地点付近の通常敵は `early_progression.opening_enemies`、その後の道中はブロックごとの HP と攻撃補正で調整する。専用戦の主敵には個別の能力を指定できる。必要経験値の序盤・中盤以降の表は続けて増やし、後半の地域・専用戦の報酬と合わせて調整する。戦闘モジュール抽選と演算資源・アーカイブは別設定。

同じ設定版、シード、操作順で再現できる。開始シードを変えるには `godot --path . -- --seed=12345` を使う。

## 検証

| 目的 | コマンド |
| --- | --- |
| ルール、画面、両系統の進行、文書とOpenSpecの全体検証 | `npm run check` |
| 本編の期待値を確認する | `node scripts/campaign-balance.mjs --steps 100` |
| 固定シードで本編を通常ルールで試走する | `godot --headless --path . --script res://tests/playtest_campaign.gd -- 7419 7420 7421 7422 7423 7424 7425 7426 7427 7428` |
| 任意・必須AIの勝率ヒートマップを再計測 | `node scripts/ai-heatmap/run.mjs /tmp/sift-ai-heatmap` |

期待値と指定ルートの結果は、プレイヤー全体の勝率ではない。試走は未走破もJSONで出すため、終了コードだけでクリアと判定しない。接続ノードで、取得したモジュールだけを使って居住認証AIに備える試走は `--fit-first-relay` を加える。通常戦のラウンド合計・戦闘不能・全滅・回復エネルギーは `field_combat_by_block` を参照する。維持を選ぶ試走は `playtest_campaign.gd` の引数に `--preserve` を加える。期待値の新旧比較には `--baseline-tuning` と `--baseline-campaign` を使う。

### 育成ペースの目安

| レベル帯 | 通常の探索・戦闘・帰還を含む目標（1レベルあたり） |
| --- | --- |
| Lv1–10 | 5〜10分 |
| Lv10–30 | 10〜15分 |
| Lv30–40 | 15〜20分 |
| Lv40–50 | 20〜25分 |

試走の `pace.levels` は推定経過秒。戦闘は標準速度の実行ステップと開幕猶予を使い、移動1.5秒／歩、報酬4秒、帰還12秒、ノード30秒、編成45秒を目安として加える。実際に人が遊んだ時間ではない。未到達レベルのタイムは出さない。`--fit-first-relay --train-to-cap` でエンディング前にLv50までの任意育成も計測できる。

## Web書き出しと公開

Godotと同じ版のシングルスレッドWebエクスポートテンプレートを用意する。

```sh
sh scripts/export-web.sh ../sift-web-build
python3 -m http.server 8000 --bind 127.0.0.1 --directory ../sift-web-build
```

[ローカル試遊版](http://127.0.0.1:8000/)で起動と画面を確認する。ゲームを動かすためにFirebaseへの接続は不要で、プレイ集計は公開URLのみで有効になる。全体検証を通過したソースをGitHubの `main` に反映する。Web版は同じ版から書き出し、配布物だけを `gh-pages` のルートに置き、`source-commit.txt` に元のコミットを記録する。配布後はPCとスマホ幅で起動、主要画面とガイドを確認する。エンジンと素材の権利表示は配布物の `licenses/` に含まれる。

集計の設定と公開時の確認は [telemetry/README.md](telemetry/README.md) を参照する。キーや認証情報はリポジトリに書かない。

## AI勝率ヒートマップ

公開版の `source-commit.txt` に記録されたソース、または検証したいチェックアウトで、Godotを導入して次を実行する。

```sh
node scripts/ai-heatmap/run.mjs /tmp/sift-ai-heatmap
```

3人編成の回復とトリガー、レベルで解放される技能を固定し、武器相性3種と状態異常5条件を同じシードで試す。\
データと、レベルや状態異常の表示を切り替えるHTMLは指定したディレクトリに書く。\
ソースの版はHTMLの「シミュレーション条件」に記載する。\
ヒートマップのためにゲームの設定やセーブを変更しない。

不利側の検証だけを行う場合は、同じコマンドに `--gate` を付ける。\
低レベルで0%、高レベルで10%以下でなければ失敗とする。\
実行を並行する件数は、メモリに合わせて `--jobs 4` のように指定できる。


勝率の合否は以前の別編成ではなく、ヒートマップに生成した同じ試行を使う。図の生成と判定を分けるので、調整途中の結果も確認できる。

```sh
npm run check:ai-balance -- /tmp/sift-ai-heatmap/ai-heatmap.json
```

通常の `npm run check` は戦闘の仕組み、進行と初回の高出力警備AIを検証する。勝率の調整と配布前は上記の勝率判定も確認する。
