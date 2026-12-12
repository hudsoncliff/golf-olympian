#!/bin/bash
# testflight-poll — 数分おきに launchd から呼ばれ、GitHub に新しい release-* タグがあれば
# testflight-upload.sh を1回だけ実行する。Mac から外へ出る接続（GitHub を読む）だけを使う。
set -euo pipefail
export PATH="/usr/bin:/bin:/usr/sbin:/sbin:/opt/homebrew/bin:/usr/local/bin"
export GIT_TERMINAL_PROMPT=0

REPO_URL="https://github.com/hudsoncliff/golf-olympian.git"
CONF_DIR="$HOME/.hataori-release"
UPLOAD="$HOME/bin/testflight-upload.sh"
DONE="$CONF_DIR/done-tags"
mkdir -p "$CONF_DIR/logs"
touch "$DONE"

notify() { /usr/bin/osascript -e "display notification \"$1\" with title \"TestFlight\"" >/dev/null 2>&1 || true; }

# 見つかったタグを、名前順に並べる（release-... だけ）
tags="$(git ls-remote --tags --refs "$REPO_URL" 'refs/tags/release-*' 2>/dev/null | sed 's#.*refs/tags/##' | sort -V || true)"
[[ -n "$tags" ]] || exit 0

# まだ処理していないタグを集める
pending=()
while IFS= read -r t; do
  [[ -n "$t" ]] || continue
  grep -qxF -- "$t" "$DONE" || pending+=("$t")
done <<< "$tags"
[[ ${#pending[@]} -gt 0 ]] || exit 0

# いちばん新しいタグだけ処理する。古い未処理のタグは「見送り」として記録する
latest="${pending[${#pending[@]}-1]}"
for t in "${pending[@]}"; do
  [[ "$t" == "$latest" ]] || echo "$t" >> "$DONE"
done

# 失敗しても自動では再試行しない（ループ防止）。先に「処理済み」に入れる
echo "$latest" >> "$DONE"
log="$CONF_DIR/logs/poll-$(date +%Y%m%d-%H%M%S)-${latest}.log"
echo "$(date '+%F %T') 開始: ${latest}" | tee -a "$log"
if bash "$UPLOAD" "$latest" >>"$log" 2>&1; then
  echo "$(date '+%F %T') 成功: ${latest}" >> "$log"
  notify "アップロード完了: ${latest}"
else
  echo "$(date '+%F %T') 失敗: ${latest}" >> "$log"
  notify "失敗: ${latest}（ログ: $log）"
  exit 1
fi
