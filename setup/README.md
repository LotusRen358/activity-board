# サイネージPC 自動運転セットアップ

サイネージPC（Windows 11）で、営業時間に合わせて次を自動で行います。

- 営業時間の開始時刻に、Chromeを全画面（キオスク）で2枚起動（左＝#signage-a、右＝#signage-b）
- 5分ごとに見張り、片方でも消えていれば自動で起動し直す
- 営業時間の終了時刻（20:00）に、サイネージを閉じて、モニターを真っ黒な画面にする（初期設定。PCは動いたまま）。config.json に `"screenOff": true` を足すと、モニターの電源信号を切る方式に変わる
- 画面の中身は、活動ボード側が時刻で切り替える：8:30〜17:30は利用者名を出す通常表示、それ以外（8:00〜8:30・17:30〜20:00）は名前を出さず、2面全体の広告（テロップ・紹介動画・リョコリハ紹介）を繰り返す
- PCの再起動や停電復帰のあとも、サインイン後に自動で復帰する

## 入れ方（サイネージPCのPowerShellで1回だけ）

```
irm https://lotusren358.github.io/activity-board/setup/install.ps1 | iex
```

## 設定（C:\signage\config.json）

| 項目 | 意味 | 初期値 |
|---|---|---|
| days | 表示する曜日（Mon〜Sun） | 月〜土 |
| on / off | 開始・終了時刻（24時間表記） | 08:00 / 20:00 |
| leftIsA | true：左モニターにA、false：右にA | true |
| urlA / urlB | 左右に出すページ | 活動ボード#signage-a / b |

変更したら、次の5分ごとの見張りから反映されます。

## 補足

- ログは `C:\signage\signage.log` に残ります。
- 解除：`Unregister-ScheduledTask -TaskName ActivityBoardSignage -Confirm:$false`
- 個人情報や認証情報は含みません（公開リポジトリのため）。
