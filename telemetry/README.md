# SIFT デモの集計

Firestore の `sift_demo_events` を種別 `event` ごとに数える。種別は `launch` と `block_1_clear` ～ `block_4_clear`。期間の集計には `recorded_at` を使う。回数であり人数ではない。

- 既存のPHASEのFirebaseプロジェクト、匿名認証、App Checkを共用する。集計ドキュメントにIDを保存せず、匿名認証もブラウザに残さない。FirebaseのWeb設定は既存の公開設定から取得する。
- `sift_firestore.rules` は既存ルールの `/databases/{database}/documents` 内に追加する断片。PHASEのルールを上書きしない。クライアントの読み取り、上書き、削除は禁止のままにする。
- 公開する前に既存のPHASEルールとの差分が追加のみであることと、App Checkが強制されていることを確認する。Pagesの実際の開始で1件記録され、OFFでは増えないことを確認する。
