# 提案

## Why

味方HPのしきい値を10%刻みでしか指定できず、回復を優先する境界を編成に合わせて詰めにくい。従来の設定を残しつつ、間の割合も選べるようにする。

## What Changes

- 味方HPの割合を5〜100%の範囲で5%刻みにする。

## Capabilities

### Modified Capabilities

- `protocol-combat`: 味方HPのしきい値の候補を増やす。

## Impact

初期値、収集条件数、トリガーの設定、しきい値未満という判定は変えない。
