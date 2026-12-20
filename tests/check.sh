#!/bin/sh
# 実行時エラーや途中終了も検出し、すべての検査が完走した場合だけ成功を返す。
set -eu

project_dir=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
test_dir=$(mktemp -d "${TMPDIR:-/tmp}/sift-check.XXXXXX")
trap 'rm -f "$test_dir/import.log" "$test_dir/rules.log" "$test_dir/playthrough.log" "$test_dir/campaign.log" "$test_dir/campaign_ui.log" "$test_dir/guard_onboarding.log" "$test_dir/save_slot.log" "$test_dir/demo_settings.log" "$test_dir/demo_metrics.log" "$test_dir/controller.log" "$test_dir/expedition_progress.log" "$test_dir/protocol_analysis.log" "$test_dir/clusters.log"; rmdir "$test_dir"' EXIT

run_case() {
    test_name=$1
    completion=$2
    frame_limit=$3
    test_log="$test_dir/$test_name.log"
    test_status=0
    godot --headless --path "$project_dir" --log-file "$test_log" --quit-after "$frame_limit" \
        --script "res://tests/test_$test_name.gd" || test_status=$?
    if [ "$test_status" -ne 0 ] || grep -q 'SCRIPT ERROR:' "$test_log"; then
        return 1
    fi
    grep -q "$completion" "$test_log"
}

godot --headless --path "$project_dir" --editor --import --log-file "$test_dir/import.log"
if grep -q 'SCRIPT ERROR:' "$test_dir/import.log"; then
    exit 1
fi

run_case rules 'ルール検証: .*失敗 0 件' 1800
run_case campaign '4ブロック検証: 成功' 1800
run_case campaign_ui '4ブロック画面: 成功' 1800
run_case clusters 'クラスタ: 0 件失敗' 1200
run_case save_slot 'セーブ検証: .*失敗 0 件' 1000
run_case demo_settings 'デモ設定: 成功' 1600
run_case demo_metrics 'プレイ集計: 成功' 1600
run_case controller 'コントローラー: 成功' 1600
run_case protocol_analysis '戦闘ログ解析: 成功' 1600
run_case expedition_progress '探索の達成率: 成功' 1600
run_case guard_onboarding '初回警備検証: 成功' 1800
# 最終AI戦と取込結果の各分岐を操作したあとも、残りの画面検証を完走できるようにする。
run_case playthrough '起動画面から走破: 成功' 4200
