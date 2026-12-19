# 提案

## Why

味方の情報と盤面の記号を上下位置で結び付け、現在の配置を戦闘中に見分けやすくする。

## What Changes

- 味方情報は、味方の盤面で占有する範囲の高さに合わせる。

## Capabilities

### New Capabilities

- なし

### Modified Capabilities

- `protocol-combat`: 味方情報の縦位置を配置に合わせる。

## Impact

- 味方情報欄だけを変更する。盤面と行動順、敵情報とログの表示は維持する。

## 未決事項

- なし
