#!/bin/bash
# testflight-upload — TestFlight アップロード専用スクリプト（testflight-poll.sh から呼ばれる）。
# 使い方: testflight-upload.sh <main | release-...>
# 受け付けるのは main と、main にマージ済みの commit を指す release-* タグだけ。
set -euo pipefail
umask 077
export PATH="/usr/bin:/bin:/usr/sbin:/sbin:/opt/homebrew/bin:/usr/local/bin"
export GIT_TERMINAL_PROMPT=0

REPO_URL="https://github.com/hudsoncliff/golf-olympian.git"
PROJECT="GolfOlympicsiOSApp/GolfOlympics.xcodeproj"
SCHEME="GolfOlympics"
TEAM_ID="46DLV572AT"
CONF_DIR="$HOME/.hataori-release"

# --- 1. 受け付ける対象を固定する ---
REF="${1:-}"
if [[ "${REF}" != "main" && ! "${REF}" =~ ^release-[A-Za-z0-9._-]+$ ]]; then
  echo "拒否: 指定できるのは main か release-... のタグだけです。" >&2
  exit 64
fi

# --- 2. 設定（App Store Connect API キーなど。Hataori には見せない） ---
# $CONF_DIR/env に ASC_KEY_ID / ASC_ISSUER_ID / ASC_KEY_PATH を書く
# shellcheck disable=SC1091
source "$CONF_DIR/env"
: "${ASC_KEY_ID:?env に ASC_KEY_ID がありません}"
: "${ASC_ISSUER_ID:?env に ASC_ISSUER_ID がありません}"
: "${ASC_KEY_PATH:?env に ASC_KEY_PATH がありません}"
[[ -f "$ASC_KEY_PATH" ]] || { echo "API キーのファイルがありません" >&2; exit 65; }
[[ -f "$CONF_DIR/GoogleService-Info.plist" ]] || { echo "GoogleService-Info.plist が $CONF_DIR にありません" >&2; exit 65; }

# --- 3. 同時に2回動かさない ---
mkdir -p "$CONF_DIR/logs"
if ! mkdir "$CONF_DIR/lock" 2>/dev/null; then
  echo "別のアップロードが実行中です。" >&2
  exit 75
fi
work=""
cleanup() { [[ -n "$work" ]] && rm -rf "$work"; rmdir "$CONF_DIR/lock" 2>/dev/null || true; }
trap cleanup EXIT
work="$(mktemp -d "${TMPDIR:-/tmp}/hataori-release.XXXXXX")"
log="$CONF_DIR/logs/$(date +%Y%m%d-%H%M%S).log"
fail() { echo "失敗: $1（ログ: ${log}）" >&2; tail -n 30 "$log" >&2 || true; exit 1; }

# --- 4. 指定の版を、手元とは別の場所に新しく clone する ---
git clone --quiet --filter=blob:none "$REPO_URL" "$work/repo" >>"$log" 2>&1 || fail "clone"
repo="$work/repo"
if [[ "${REF}" == "main" ]]; then
  commit="$(git -C "$repo" rev-parse origin/main)"
else
  git -C "$repo" fetch --quiet --tags origin >>"$log" 2>&1 || fail "タグの取得"
  commit="$(git -C "$repo" rev-parse "refs/tags/${REF}^{commit}" 2>>"$log")" || fail "タグが見つかりません"
  # main にマージ済み（リポジトリの持ち主が確認したコード）の commit だけをビルドする
  git -C "$repo" merge-base --is-ancestor "$commit" origin/main || fail "このタグの commit は main に入っていません"
fi
git -C "$repo" checkout --quiet --detach "$commit" >>"$log" 2>&1 || fail "checkout"
sha="$(git -C "$repo" rev-parse --short HEAD)"
echo "対象: ${REF} @ ${sha}"

# --- 5. 秘密のファイルを置く（リポジトリには入っていない） ---
cp "$CONF_DIR/GoogleService-Info.plist" "$repo/GolfOlympicsiOSApp/GolfOlympics/GoogleService-Info.plist"
if [[ -f "$CONF_DIR/Secrets.xcconfig" ]]; then
  cp "$CONF_DIR/Secrets.xcconfig" "$repo/GolfOlympicsiOSApp/Secrets.xcconfig"
  echo "広告ID: 本番（Secrets.xcconfig）"
else
  echo "広告ID: テスト用（Secrets.xcconfig なし）。広告には触れないでください。"
fi

# --- 6. 回帰テスト（失敗したら Archive しない） ---
( cd "$repo" && bash GolfOlympicsiOSApp/Tests/run.sh ) >>"$log" 2>&1 || fail "回帰テスト"
echo "回帰テスト: 通過"

# --- 7. Archive（ビルド番号は日時。前回より必ず大きくなる） ---
build_number="$(date +%Y%m%d%H%M)"
auth=( -allowProvisioningUpdates
       -authenticationKeyPath "$ASC_KEY_PATH"
       -authenticationKeyID "$ASC_KEY_ID"
       -authenticationKeyIssuerID "$ASC_ISSUER_ID" )
( cd "$repo" && xcodebuild archive \
    -project "$PROJECT" -scheme "$SCHEME" -configuration Release \
    -destination 'generic/platform=iOS' \
    -archivePath "$work/app.xcarchive" \
    CURRENT_PROJECT_VERSION="$build_number" \
    "${auth[@]}" ) >>"$log" 2>&1 || fail "Archive"
echo "Archive: 完了（build ${build_number}）"

# --- 8. App Store Connect（TestFlight）へアップロード ---
cat >"$work/ExportOptions.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
  <key>method</key><string>app-store-connect</string>
  <key>destination</key><string>upload</string>
  <key>teamID</key><string>$TEAM_ID</string>
  <key>signingStyle</key><string>automatic</string>
  <key>uploadSymbols</key><true/>
</dict></plist>
PLIST
xcodebuild -exportArchive -archivePath "$work/app.xcarchive" \
  -exportOptionsPlist "$work/ExportOptions.plist" -exportPath "$work/export" \
  "${auth[@]}" >>"$log" 2>&1 || fail "アップロード"

echo "アップロード完了: ${REF} @ ${sha} / build ${build_number}"
echo "App Store Connect の TestFlight で、ビルドの処理が終わるまで数分〜数十分待ってください。"
