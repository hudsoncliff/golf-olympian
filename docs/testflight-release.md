# iOS アプリを TestFlight に出す手順（Mac での自動化）

2026-12-12 に整えた手順の記録。Hataori（Linux）は Xcode と App Store Connect を使えないため、
ビルドと配布は Mac 側のスクリプトが行い、Hataori は **`release-…` のタグを push するだけ**にする。

- スクリプトの控え: [`testflight-scripts/`](testflight-scripts/)（参考用。Mac が実行するのは `~/bin/` に置いた写しで、リポジトリの中身は実行されない）
- 途中保存の回帰テストと実機での確認手順: [`GolfOlympicsiOSApp/TESTING.md`](../GolfOlympicsiOSApp/TESTING.md)

## 全体の流れ

1. 変更をブランチで作り、差分を確認して `main` にマージする（リポジトリの持ち主が確認する）。
2. 出したいバージョンなら `MARKETING_VERSION` を上げて `main` に入れる（同じ版は、承認済みの版と同じ番号では出せない）。
3. `main` の commit に `release-<番号>` のタグを付けて push する。
4. Mac が5分おきに GitHub を見て、新しいタグを見つけたら Archive → TestFlight にアップロードする。
5. App Store Connect の TestFlight で、ビルドの処理が終わるのを待ち、内部テストに割り当てる。実機で確認する。

## 安全のための決まり

- Mac がビルドするのは、**`main` にマージ済みの commit に付いたタグだけ**。確認していないコードは Mac で動かない。
- 同じタグは1回だけ処理する。失敗しても自動では再試行しない（やり直すときは新しいタグ名にする）。
- 秘密のもの（API キー、本番の `GoogleService-Info.plist`、本番の広告 ID）はリポジトリに入れない。Mac の `~/.hataori-release/` だけに置く。
- Hataori には Mac への入口を作らない。Mac から GitHub を見に行く向きだけを使う。

## Mac 側の準備（最初に1回）

- Xcode と、チームの Apple Distribution 証明書（Xcode → Settings → Accounts → Manage Certificates）。
- App Store Connect の API キー（ユーザとアクセス → 統合）。**配布の署名（クラウド署名・プロファイル更新）には Admin 以上の役割が必要だった**（App Manager では `Cloud signing permission error`）。`.p8` は1回しかダウンロードできない。
- `~/.hataori-release/` に次を置く（権限 `700`、中のファイルは `600`）。
  - `env`: `ASC_KEY_ID`、`ASC_ISSUER_ID`、`ASC_KEY_PATH`（`.p8` の絶対パス。`~` は使わず `$HOME` か絶対パス）
  - `AuthKey_<KEYID>.p8`
  - `GoogleService-Info.plist`（本番用）
  - `Secrets.xcconfig`（任意。無いと AdMob のテスト ID で出る）
- `testflight-scripts/testflight-upload.sh` と `testflight-scripts/testflight-poll.sh` を `~/bin/` に置き、`chmod 700` する。
- `testflight-scripts/jp.hataori.testflight-poll.plist.template` の `__HOME__` を自分のホームに置き換え、`~/Library/LaunchAgents/jp.hataori.testflight-poll.plist` として保存し、`launchctl bootstrap gui/$(id -u) <plist>` で有効にする。止めるときは `launchctl bootout gui/$(id -u)/jp.hataori.testflight-poll`。

## 手動での確認

    bash ~/bin/testflight-upload.sh main            # main の最新を出す
    bash ~/bin/testflight-upload.sh release-1.2.1   # タグを指定して出す

「アップロード完了」と出れば成功。失敗したときは `~/.hataori-release/logs/` のログと、画面に出る最後の30行を見る。

## つまずいた点（2026-12-12 の実例）

- **bash の全角文字**: macOS 付属の bash 3.2 は、変数名の直後の全角文字（`$name）`）を変数名の一部と読み、`unbound variable` で止まる。変数の直後に日本語を置くときは `${name}` と書く。
- **`Cloud signing permission error` / `No signing certificate "iOS Distribution" found`**: API キーの役割が足りない（Admin が必要）。あわせて、Mac に Apple Distribution 証明書が必要。
- **`Provisioning profile … doesn't include signing certificate`**: プロファイルが新しい証明書を含んでいない。Admin のキーで `-allowProvisioningUpdates` を付けると作り直される。
- **`Invalid Pre-Release Train. The train version '1.1' is closed`**: 承認済みの版と同じ番号では出せない。`MARKETING_VERSION`（`project.pbxproj` の Debug / Release の2か所）を上げて `main` に入れる。ビルド番号はスクリプトが日時で自動採番する。
- **dSYM の警告**（`GoogleMobileAds.framework` など）: 広告 SDK のシンボル情報が無いという通知で、アップロードの成否には関係しない。
- **本番の広告 ID**: `Secrets.xcconfig` があると本番 ID で出る。TestFlight で試すときは広告をタップしない。

## やってみて、やめた案

Hataori から Tailscale 経由で Mac に SSH し、`authorized_keys` の `command=` で1コマンドに絞って呼ぶ案を試した。
Hataori のマシンから Mac の22番ポートが時間切れになり（ping は通った。Tailscale の ACL は全許可。共有ノードの向きの制限が疑わしいが未確認）、
Mac を外から開ける必要がない、今回のタグ方式に切り替えた。

## 未確認のこと

- launchd 経由で署名（キーチェーン）が通るか。初回に許可のダイアログが出たら「常に許可」を選ぶ。
- 5分おきの自動実行（タグ検出）。手動実行は通っている。
