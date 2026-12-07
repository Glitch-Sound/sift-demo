## Why

探索画面から突然戦闘へ切り替わると、遭遇や交戦の結果が分かりにくい。\
短い暗転を挟み、戦闘盤面が開いたことを自然に伝える。

## What Changes

- 自動遭遇でも交戦を選んだ場合でも、暗転の間に探索から戦闘へ切り替える。
- 暗転が終わるまで、操作と自動戦闘の進行を待つ。

## Capabilities

### Added Capabilities

なし。

### Modified Capabilities

- `protocol-combat`: 戦闘開始時の画面切替。

## Impact

交戦条件、戦闘ルールと行動時間は変更しない。
