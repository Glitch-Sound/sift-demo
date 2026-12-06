# 提案

## Why

編成で対象分類を探す際に、敵と味方の項目が交互に出ると探しにくい。

## What Changes

- 図鑑と同じ順序で、敵の分類を先に、味方の分類を後にまとめる。

## Capabilities

### Modified Capabilities

- `protocol-combat`: 対象分類の表示順を固定する。

## Impact

一覧の表示順のみを変更し、条件の取得順や戦闘の判定は変えない。
