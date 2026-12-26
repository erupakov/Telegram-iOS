#!/usr/bin/env bash
# CI: загрузка dSYM в Firebase Crashlytics для testflight (stage) и release (prod).
# Окружения — как в DivoFirebaseConfig.swift: stage → divo-2-stage, prod → divodev-62848.
# upload-symbols берётся из Firebase iOS SDK 11.5.0 (та же версия, что в MODULE.bazel),
# SHA-256 проверяется. Доп. секреты не нужны: утилите достаточно GOOGLE_APP_ID из временного
# GoogleService-Info.plist; конфиг читается из DivoFirebaseConfig.swift, чтобы не дублировать
# ключи в workflow.
#
# Использование: scripts/divo/upload_crashlytics_dsyms.sh <stage|prod> <path/to/dSYM.zip>
set -euo pipefail

ENV_NAME="${1:?stage|prod}"
DSYM_PATH="${2:?path to dSYM zip}"
case "$ENV_NAME" in
  stage|prod) ;;
  *) echo "error: неизвестное окружение '$ENV_NAME' (stage|prod)" >&2; exit 2 ;;
esac
if [[ ! -f "$DSYM_PATH" ]]; then
  echo "error: dSYM-архив не найден: $DSYM_PATH" >&2
  exit 2
fi

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
CONFIG_FILE="$REPO_ROOT/submodules/DivoCore/Sources/Services/DivoFirebaseConfig.swift"

UPLOAD_SYMBOLS_URL="https://raw.githubusercontent.com/firebase/firebase-ios-sdk/11.5.0/Crashlytics/upload-symbols"
UPLOAD_SYMBOLS_SHA256="b0df971d3153453284de7736e297e525919d288f7b68281b7366895d84d20606"

TMP_DIR="$(mktemp -d "${RUNNER_TEMP:-${TMPDIR:-/tmp}}/divo-crashlytics.XXXXXX")"
trap 'rm -rf "$TMP_DIR"' EXIT
PLIST="$TMP_DIR/GoogleService-Info-$ENV_NAME.plist"
TOOL="$TMP_DIR/upload-symbols"

python3 - "$CONFIG_FILE" "$ENV_NAME" "$PLIST" <<'PY'
import plistlib
import re
import sys
from pathlib import Path

config_path, env_name, out_path = sys.argv[1:4]
text = Path(config_path).read_text(encoding="utf-8")
match = re.search(rf"private static let {env_name} = Values\((.*?)\n    \)", text, re.S)
if not match:
    sys.exit(f"error: не найден блок '{env_name}' в {config_path}")

values = dict(re.findall(r'(\w+): "([^"]*)"', match.group(1)))
required = [
    "apiKey", "bundleID", "clientID", "reversedClientID", "gcmSenderID",
    "googleAppID", "projectID", "storageBucket", "databaseURL",
]
missing = [key for key in required if not values.get(key)]
if missing:
    sys.exit("error: в DivoFirebaseConfig.swift не хватает полей: " + ", ".join(missing))

plist = {
    "API_KEY": values["apiKey"],
    "GCM_SENDER_ID": values["gcmSenderID"],
    "PLIST_VERSION": "1",
    "BUNDLE_ID": values["bundleID"],
    "PROJECT_ID": values["projectID"],
    "STORAGE_BUCKET": values["storageBucket"],
    "IS_ADS_ENABLED": False,
    "IS_ANALYTICS_ENABLED": True,
    "IS_APPINVITE_ENABLED": True,
    "IS_GCM_ENABLED": True,
    "IS_SIGNIN_ENABLED": True,
    "GOOGLE_APP_ID": values["googleAppID"],
    "DATABASE_URL": values["databaseURL"],
    "CLIENT_ID": values["clientID"],
    "REVERSED_CLIENT_ID": values["reversedClientID"],
}
Path(out_path).write_bytes(plistlib.dumps(plist))
PY

curl -fsSL --retry 3 --retry-delay 2 "$UPLOAD_SYMBOLS_URL" -o "$TOOL"
ACTUAL_SHA256="$(shasum -a 256 "$TOOL" | awk '{print $1}')"
if [[ "$ACTUAL_SHA256" != "$UPLOAD_SYMBOLS_SHA256" ]]; then
  echo "error: SHA-256 upload-symbols не совпал (ожидалось $UPLOAD_SYMBOLS_SHA256, получено $ACTUAL_SHA256)" >&2
  exit 1
fi
chmod +x "$TOOL"

echo "Загрузка dSYM в Firebase Crashlytics ($ENV_NAME): $(basename "$DSYM_PATH")"
"$TOOL" -gsp "$PLIST" -p ios "$DSYM_PATH"
