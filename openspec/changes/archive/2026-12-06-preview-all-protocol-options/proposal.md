# 提案

## Why

通常時は取得したプロトコルだけを表示して編成を簡潔にする。管理者は条件を取得するまで待たずに全条件の組み合わせを試せるようにする。

## What Changes

- 通常時の図鑑と編成で未取得の条件を隠す。
- 全件表示で未取得条件の設定を許可する。

## Capabilities

### Modified Capabilities

- `protocol-combat`: 取得条件と管理者用の設定
- `expeditions`: 収集図鑑の表示
- `window-presentation`: 管理者モードの全件表示

## Impact

取得履歴とモジュールの制限、戦闘バランスは変更しない。
