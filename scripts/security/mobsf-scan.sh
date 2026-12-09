#!/usr/bin/env bash
# MobSF static scan of a Release .ipa, run locally in Docker. Pre-release check;
# see "MobSF static scan" in docs/SECURITY_CHECKLIST.md for when to run it and
# the triage of known findings.
#
#   scripts/security/mobsf-scan.sh                 # build an unsigned Release .ipa, then scan
#   scripts/security/mobsf-scan.sh path/to/App.ipa # scan an existing .ipa
#
# Env: MOBSF_OUT (report dir, default ~/mobsf-reports/<timestamp>),
#      MOBSF_IMAGE (default: the digest pinned below), MOBSF_PORT (default 8000).
#
# Reports stay outside the repo: an archived build embeds Release.xcconfig values,
# and the report quotes the binary's strings. Never commit or upload them.
set -euo pipefail

ROOT=$(git -C "$(dirname "$0")" rev-parse --show-toplevel)
PROJ_DIR="$ROOT/TheRecruitingCompass"
IMAGE="${MOBSF_IMAGE:-opensecurity/mobile-security-framework-mobsf@sha256:1d26aa05cf94010cbf860ea907b3e97950cb082e011365c5f4c820ed88132e77}"
PORT="${MOBSF_PORT:-8000}"
OUT="${MOBSF_OUT:-$HOME/mobsf-reports/$(date +%Y%m%d-%H%M%S)}"
WORK=$(mktemp -d)
NAME="mobsf-scan-$$"
GENERATED=(
  TheRecruitingCompass/TheRecruitingCompass/Core/Services/SupabaseConfig.generated.swift
  TheRecruitingCompass/TheRecruitingCompass/Core/Services/PostHogConfigEmbedded.swift
  TheRecruitingCompass/TheRecruitingCompass/Core/Services/TurnstileConfig.generated.swift
)

cleanup() {
  local rc=$?
  if [ "$rc" -ne 0 ] && docker inspect "$NAME" >/dev/null 2>&1; then
    echo "MobSF container log (last 40 lines):" >&2
    docker logs --tail 40 "$NAME" >&2 2>&1 || true
  fi
  docker rm -f "$NAME" >/dev/null 2>&1 || true
  # The build's "Generate config" phase writes real values into these tracked files.
  git -C "$ROOT" checkout -- "${GENERATED[@]}" 2>/dev/null || true
  rm -rf "$WORK"
}
trap cleanup EXIT

command -v docker >/dev/null || { echo "docker is required" >&2; exit 1; }
docker info >/dev/null 2>&1 || { echo "Docker isn't running" >&2; exit 1; }

if [ $# -ge 1 ]; then
  IPA=$(cd "$(dirname "$1")" && pwd)/$(basename "$1")
else
  [ -f "$PROJ_DIR/Release.xcconfig" ] || { echo "TheRecruitingCompass/Release.xcconfig is missing (docs/CONFIGURATION.md)" >&2; exit 1; }
  # archive, not build: an archive strips symbols like the App Store build does. An unstripped
  # binary is ~5x larger and gets MobSF's worker OOM-killed in Docker's default memory.
  echo "Archiving unsigned Release for generic iOS..."
  xcodebuild archive -project "$PROJ_DIR/TheRecruitingCompass.xcodeproj" -scheme TheRecruitingCompass \
    -configuration Release -destination 'generic/platform=iOS' \
    -archivePath "$WORK/app.xcarchive" -derivedDataPath "$WORK/dd" CODE_SIGNING_ALLOWED=NO -quiet
  APP=$(find "$WORK/app.xcarchive/Products/Applications" -maxdepth 1 -name '*.app' | head -1)
  [ -n "$APP" ] || { echo "No .app in the archive" >&2; exit 1; }
  mkdir -p "$WORK/Payload"
  cp -R "$APP" "$WORK/Payload/"
  (cd "$WORK" && zip -qry app.ipa Payload)
  IPA="$WORK/app.ipa"
fi

KEY=$(openssl rand -hex 32)
echo "Starting MobSF ($IMAGE) on 127.0.0.1:$PORT..."
docker run -d --name "$NAME" -p "127.0.0.1:$PORT:8000" \
  -e MOBSF_API_KEY="$KEY" -e MOBSF_API_ONLY=1 -e MOBSF_RATELIMIT=100/m \
  "$IMAGE" >/dev/null

api() { # endpoint, then curl args
  local ep=$1; shift
  curl -sS --fail-with-body --max-time 900 -H "Authorization: $KEY" "http://127.0.0.1:$PORT/api/v1/$ep" "$@"
}

deadline=$((SECONDS + 180))
until api scans >/dev/null 2>&1; do
  [ $SECONDS -lt $deadline ] || { echo "MobSF didn't come up in 180s" >&2; docker logs --tail 30 "$NAME" >&2; exit 1; }
  sleep 3
done

echo "Uploading $(basename "$IPA")..."
HASH=$(api upload -F "file=@$IPA" | python3 -I -c 'import json,sys; print(json.load(sys.stdin)["hash"])')
echo "Scanning (hash $HASH)..."
api scan --data "hash=$HASH" >/dev/null

mkdir -p "$OUT"
api report_json --data "hash=$HASH" >"$OUT/report.json"
api scorecard --data "hash=$HASH" >"$OUT/scorecard.json"
api download_pdf --data "hash=$HASH" -o "$OUT/report.pdf"

python3 -I - "$OUT/scorecard.json" <<'PY'
import json, sys
s = json.load(open(sys.argv[1]))
print(f"\nSecurity score: {s.get('security_score')}/100")
for level in ("high", "warning", "info", "secure", "hotspot"):
    items = s.get(level) or []
    print(f"\n{level.upper()} ({len(items)})")
    for item in items:
        print(f"  - {item.get('title')} [{item.get('section')}]")
PY
echo
echo "Reports: $OUT (report.json, scorecard.json, report.pdf). Keep them out of the repo."
