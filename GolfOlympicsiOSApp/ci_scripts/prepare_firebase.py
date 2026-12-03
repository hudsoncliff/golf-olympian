#!/usr/bin/env python3
"""Release 用 Firebase 設定を Xcode Cloud の環境変数から復元する。"""

import base64
import binascii
import os
from pathlib import Path
import plistlib
import sys
from xml.parsers.expat import ExpatError


class SetupError(Exception):
    pass


def prepare():
    if os.environ.get("CI_XCODE_CLOUD") != "TRUE":
        raise SetupError("Xcode Cloud 以外では設定ファイルを生成しません。")

    required = ("CI_PRIMARY_REPOSITORY_PATH", "CI_BUNDLE_ID", "FIREBASE_PLIST_BASE64")
    for key in required:
        if not os.environ.get(key, "").strip():
            raise SetupError(f"環境変数 {key} が未設定です。")

    try:
        encoded = "".join(os.environ["FIREBASE_PLIST_BASE64"].split())
        data = base64.b64decode(encoded, validate=True)
        config = plistlib.loads(data)
    except (binascii.Error, ValueError, TypeError, OverflowError, plistlib.InvalidFileException, ExpatError):
        # 元の入力や解析例外には設定値が含まれる可能性があるため表示しない。
        raise SetupError("FIREBASE_PLIST_BASE64 が有効な Base64 の plist ではありません。") from None

    keys = ("BUNDLE_ID", "GOOGLE_APP_ID", "API_KEY", "GCM_SENDER_ID", "PROJECT_ID")
    if not isinstance(config, dict) or any(
        not isinstance(config.get(key), str) or not config[key].strip() for key in keys
    ):
        raise SetupError("Firebase 設定に必要な文字列項目がありません。")
    if config["BUNDLE_ID"] != os.environ["CI_BUNDLE_ID"]:
        raise SetupError("Firebase 設定の BUNDLE_ID が Xcode Cloud の製品と一致しません。")

    destination = (
        Path(os.environ["CI_PRIMARY_REPOSITORY_PATH"])
        / "GolfOlympicsiOSApp/GolfOlympics/GoogleService-Info.plist"
    )
    if not destination.parent.is_dir():
        raise SetupError("Firebase 設定の配置先にアプリのソースがありません。")

    if destination.exists():
        if destination.read_bytes() != data:
            raise SetupError("既存の Firebase 設定を上書きしません。配置先を確認してください。")
        return

    descriptor = os.open(destination, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
    with os.fdopen(descriptor, "wb") as output:
        output.write(data)


def main():
    try:
        prepare()
    except SetupError as error:
        print(f"Firebase 設定エラー: {error}", file=sys.stderr)
        return 1
    except OSError:
        print("Firebase 設定ファイルを読み書きできません。", file=sys.stderr)
        return 1
    print("Release 用 Firebase 設定を確認・復元しました。")
    return 0


if __name__ == "__main__":
    sys.exit(main())
