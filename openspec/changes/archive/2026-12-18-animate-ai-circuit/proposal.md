# 提案

## Why

AIが処理を続けているように見せ、継承システムと通常のAIの規模の違いを伝える。

## What Changes

- 戦闘盤面のAIの既存の背景回路に、線に沿ってゆっくり動く細い光を加える。
- 継承システムは敵側の盤面全体、他のAIは各自の枠内で完結させる。

## Capabilities

### New Capabilities

- なし

### Modified Capabilities

- `loadout`: AIの盤面識別記号の回路を動かす。

## Impact

- 戦闘盤面の描画のみを変更し、戦闘計算、保存、名前と中央の記号は変えない。

## 未決事項

- なし
