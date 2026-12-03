#!/usr/bin/env bash
set -euo pipefail

if [[ "${CI_XCODE_CLOUD:-}" != "TRUE" ]]; then
    echo "このスクリプトは Xcode Cloud 用です。ローカルの設定は変更しません。" >&2
    exit 1
fi

: "${CI_PRIMARY_REPOSITORY_PATH:?Xcode Cloud のリポジトリパスが必要です}"
script_dir="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
project_dir="$CI_PRIMARY_REPOSITORY_PATH/GolfOlympicsiOSApp"

# Firebase 設定はリポジトリに含めず、ワークフローの秘密環境変数から復元する。
python3 "$script_dir/prepare_firebase.py"

# 現在の回帰テストは XCTest ターゲットではないため、ここで直接実行する。
# 失敗した場合はアプリのビルド・Archive に進まない。
bash "$project_dir/Tests/run.sh"
