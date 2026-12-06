# 提案

## Why

味方HPのしきい値を5%刻みにすると、選択時の候補が多く設定に手間がかかる。条件の一覧を短くするため、元の10%刻みに戻す。

## What Changes

- 味方HPのしきい値を10〜100%の10%刻みに戻す。

## Capabilities

### Modified Capabilities

- `protocol-combat`: 味方HPのしきい値の候補を戻す。

## Impact

初期値、しきい値未満の判定、トリガーは変えない。
