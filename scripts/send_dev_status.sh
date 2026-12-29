#!/usr/bin/env bash
set -euo pipefail

# Lightweight local CLI to send AI / IDE status JSON to Macのポケット's Unix Domain Socket (Spec §2.10).
# Usage:
#   ./scripts/send_dev_status.sh running "Claude Code" "テスト実行中" "swift build -c release" 65
#   ./scripts/send_dev_status.sh completed "Xcode" "ビルド完了" "0 errors, 0 warnings" 100
#   ./scripts/send_dev_status.sh idle

STATE="${1:-running}"
SOURCE="${2:-Claude Code}"
TITLE="${3:-ローカルビルド}"
MESSAGE="${4:-}"
PROGRESS="${5:-}"
SOCK_PATH="${MACNOPOCKET_SOCKET_PATH:-$HOME/Library/Application Support/MacNoPocket/status.sock}"

python3 - "$SOCK_PATH" "$STATE" "$SOURCE" "$TITLE" "$MESSAGE" "$PROGRESS" <<'PY'
import json, socket, sys

sock_path, state, source, title, message, progress_raw = sys.argv[1:7]
payload = {"state": state}
if source:
    payload["source"] = source
if title:
    payload["title"] = title
if message:
    payload["message"] = message
if progress_raw:
    try:
        payload["progress"] = float(progress_raw)
    except ValueError:
        pass

data = json.dumps(payload, ensure_ascii=False).encode("utf-8")
s = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
try:
    s.connect(sock_path)
    s.sendall(data)
    print(f"Sent to {sock_path}: {data.decode('utf-8')}")
finally:
    s.close()
PY
