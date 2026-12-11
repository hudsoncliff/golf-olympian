# 進行中ゲームの保存・再開

保存先は `UserDefaults` の `activeSession` キー。アプリ起動時はホーム画面を表示し、
保存があれば「前回のゲームを再開」から入力画面に戻れる。
再開時の観戦共有には新しいルームコードを使用する。

## 保存処理の回帰テスト

macOS 14以降と Xcode Command Line Tools（Swift 5.9以降）が必要。
リポジトリのルートで次を実行する。Firebase設定や通信は不要。

```bash
bash GolfOlympicsiOSApp/Tests/run.sh
```

実際のモデル・保存処理をコンパイルし、2〜4人の復元、全入力・点数設定・現在ホールの保持、
選択解除後の保存、新規ゲームへの置き換え、削除、不正データの処理、ユーザー設定の維持、
砂イチ追加前の保存データ（砂イチなし・点数設定3pt扱い）の復元を確認する。
このテストは画面操作を検証しない。

## iOSアプリでの確認手順

1. ゲームを開始し、メダル・ダイヤモンド・竿イチ権・ニアピン・バーディ・砂イチを入力する。
   「次のホールへ」を押す前にアプリを終了し、再起動して「前回のゲームを再開」を押す。
   プレイヤー名・入力内容・合計点・現在ホールが一致すること。
2. ホールを進める／戻る、保存済みの選択を解除する、各操作の直後に終了・再起動する。
   現在ホールと最後の入力状態が復元されること。機内モードでも再開できること。
3. 点数設定を変更してゲームを開始し、再起動後も開始時の設定で集計されること。
4. 最終ホールで「結果を見る」を押し、再起動する。「前回のゲームを再開」が出ないこと。
   結果画面からスコア修正に戻った場合は、再度保存・再開でき、結果を見ると保存が削除されること。
5. ゲーム中止の確認をキャンセルすると入力を保持し、中止を確定すると保存が削除されること。
6. 保存のあるホームから新しいゲームの設定画面を開き、戻ると元のゲームを再開できること。
   新しいゲームを実際に開始すると、以前のプレイヤー・スコアが残らないこと。
   結果画面・レート計算画面の「新しいゲーム」からも保存が残らないこと。
7. 再開後、共有ボタンから新しいルームコードを確認し、観戦側にスコアが反映されること。
   観戦の参加・退出や設定画面の利用だけでは、保存中のゲームが消えないこと。

## Xcode Cloud・TestFlight の初回導入

リポジトリには Cloud 用の準備処理を追加済み。Apple 側のワークフロー作成、認証、
ビルド、TestFlight 送信は未実施。現在の変更は未コミット・未 push のため、
リモートのソースだけでは今回の機能や準備処理をビルドできない。
以下のリモート操作は、commit・push・送信の指示を受けてから進める。

### リポジトリに追加した処理

`ci_scripts/ci_post_clone.sh` がクローン後に次を順番に実行する。

1. 秘密環境変数から Release 用 `GoogleService-Info.plist` を生成する。
   plist の必須項目と `CI_BUNDLE_ID` との一致を確認する。
   設定値をログに表示せず、既存の異なる設定ファイルは上書きしない。
2. `Tests/run.sh` で保存処理の回帰テストを実行する。
   設定やテストに問題があれば、Archive に進む前にビルドを失敗させる。

現在のテストは XCTest ターゲットではないため、Cloud の Test action を追加するだけでは
実行されない。結果は post-clone のログに表示される。初回ワークフローは Release の
Archive に限定する。Debug 構成の導入には別途 Bundle ID と Firebase 設定の整理が必要。

Cloud 準備処理は、Xcode・通信・実際の Firebase 設定なしで次のコマンドから検証できる。
このテストはダミーの回帰テストを使い、Cloud フックの制御を確認する。
Swift の集計処理や実際の Cloud 環境の成功を保証するものではない。

```bash
python3 -B -m unittest discover -s GolfOlympicsiOSApp/Tests -p 'test_cloud_setup.py' -v
```

### Mac 側で用意するもの

- 今回の変更一式。現在の作業場所は `/home/kaiono/hataori/workspaces/3`、
  ブランチは `feat/ios-active-game-persistence`。Mac にコピーする場合は未追跡の
  `Tests/`・`ci_scripts/`・この文書も含め、旧 C-lord の作業場所を変更しない。
- Apple Developer Program の有効なチームと、App Store Connect・Git リポジトリへの
  設定権限。Cloud の初回接続は既存 Mac の Xcode で行う。
- 配布対象の App Store Connect アプリ登録。Release の現在の Bundle ID は
  `com.flatnorm.GolfOlympics`、Team は `46DLV572AT`。既存登録があればそれを利用し、
  未登録なら権限のある担当者が追加する。
- この Bundle ID に対応する通常版の Firebase plist。Debug 用ではない。
  観戦 DB の URL は `FirebaseSync.swift` で固定されているため、対応する Firebase
  プロジェクトの設定を使う。plist の変更だけでは観戦 DB は切り替わらない。
- 現設定の最低対応 OS は iOS 26.5。Cloud の Xcode/SDK と実機 OS が対応することを確認する。
  必要な SDK が Cloud の選択肢にない場合は、その点を解消してから実行する。

共有 Scheme・Archive 対象・自動署名は設定済み。Mac で `Tests/run.sh` と Release の
ビルドを先に確認する。Cloud の署名は自動管理を利用し、既存 Mac の署名設定と合わせる。

### 初回ワークフローの設定値

| 項目 | 初回の値 |
|---|---|
| 名前 | `iOS Validation` |
| Project | `GolfOlympicsiOSApp/GolfOlympics.xcodeproj` |
| Scheme / Configuration | `GolfOlympics` / `Release` |
| Environment | 必要な iOS SDK を含む Xcode と対応 macOS。選択したバージョンを固定する |
| Start Conditions | 手動開始。自動開始条件が必要なら、実際には使わないブランチ名に限定する |
| Action | Archive / iOS |
| Deployment Preparation | 最初の検証では `None` |
| Post-actions | 最初の検証では TestFlight 配布を追加しない |
| Secret environment variable | `FIREBASE_PLIST_BASE64` |

Mac でプロジェクトを開き、Report navigator → Cloud → Get Started から製品・Team を選び、
Git リポジトリへのアクセスを許可する。既定の main/PR の自動実行条件を確認し、上の設定にする。
Cloud から参照するブランチには、許可後に今回の変更を commit・push しておく必要がある。
このリポジトリでは main への push で Web の公開処理も動くため、検証に作業ブランチを使う。

Mac のリポジトリルートで、通常版の Firebase 設定をクリップボードへ Base64 形式でコピーする。

```bash
base64 -i GolfOlympicsiOSApp/GolfOlympics/GoogleService-Info.plist | tr -d '\n' | pbcopy
```

ワークフローの Environment に `FIREBASE_PLIST_BASE64` を追加し、Secret として登録する。
値を Git やチャットに貼り付けない。`CI_BUNDLE_ID`・`CI_PRIMARY_REPOSITORY_PATH`・
`CI_XCODE_CLOUD` は Apple が設定するため、手動で上書きしない。
Secret 登録後、対象ブランチを選び手動で開始する。
初回ログで Firebase 設定の復元、`Active session persistence tests passed`、
Archive の成功を順に確認する。現在の Cloud 用処理では AdMob の本番設定を復元せず、
`Config.xcconfig` の公式テスト ID を使用する。

### TestFlight で実機へ配布する段階

1. 上記の検証成功後、送信の許可を受けてから配布用ワークフローを追加または複製する。
   名前は `iOS Internal Beta` とし、手動開始・Release Archive を維持する。
2. App Store Connect → 対象アプリ → TestFlight → Internal Testing で内部テストグループを作る。
   最初は本人と必要なメンバーに限定する。内部テスターには対象アプリへのアクセスがある
   App Store Connect ユーザーを指定する。
3. Archive の Deployment Preparation を `TestFlight (Internal Testing Only)` に変更し、
   内部テスター向け TestFlight の post-action を設定する。
   ビルド番号は Cloud が管理する。現在のバージョンは `1.1` なので、同じバージョンの
   既存ビルドがある場合は番号の重複を確認する。
4. 手動実行後、App Store Connect の処理完了と配布状態を確認する。
   グループにビルドが紐付いていなければ TestFlight の Add Builds で追加する。
   テスト情報・輸出コンプライアンスなどの入力が求められた場合は実際の内容で回答する。
5. iPhone の TestFlight からインストールし、この文書の「iOSアプリでの確認手順」を実施する。
   この経路で入れるアプリに Developer Mode は不要。
6. 内部テストが安定してから、自動開始条件や外部テスターへの配布を検討する。
   外部配布には別の準備と Beta App Review が必要になる。

初回設定の参考:
[Xcode Cloud の導入](https://developer.apple.com/documentation/xcode/configuring-your-first-xcode-cloud-workflow)、
[CI スクリプト](https://developer.apple.com/documentation/xcode/writing-custom-build-scripts)、
[環境変数](https://developer.apple.com/documentation/xcode/environment-variable-reference)、
[Archive の配布設定](https://developer.apple.com/documentation/xcode/configuring-your-xcode-cloud-workflow-s-actions)、
[TestFlight 配布](https://developer.apple.com/documentation/xcode/distributing-your-xcode-cloud-builds-through-testflight)、
[内部テスター](https://developer.apple.com/help/app-store-connect/test-a-beta-version/add-internal-testers)。
