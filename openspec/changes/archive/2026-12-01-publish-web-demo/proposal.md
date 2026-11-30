# SIFTのWeb試遊版

## Why

パソコンからブラウザでSIFTを試遊できるようにし、最新ソースとWeb版を書き出す手順を指定リポジトリから参照できるようにする。\
現在のMacの試遊と開発記録を保持する。

## What Changes

- Godot 4.7.2のシングルスレッドWeb出力を用意する。
- 日本語フォントとSVGのインポート、権利表示をWeb版に同梱する。
- 指定リポジトリでソースとGitHub Pages配信を管理する。

## Capabilities

### New Capabilities

- `web-distribution`: パソコンのブラウザ向けの書き出しと公開。

### Modified Capabilities

なし。

## Impact

書き出し、SVGの読み込み、日本語フォント、配布用の権利表示と検証。
