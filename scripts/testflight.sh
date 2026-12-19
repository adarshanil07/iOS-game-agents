#!/usr/bin/env bash
# Owner: release-manager (T-056). Internal TestFlight build: check | archive | upload <full-commit-hash>
#   check    read-only: tools, secrets present, App Store Connect GET requests (app, builds, beta groups).
#   archive  clean tree -> Release archive -> local .ipa -> verification. Uploads nothing.
#   upload   needs the full 40-character hash of HEAD, which must be the commit that was archived. Uploads that .ipa only.
# The key, key id, issuer id and Team ID live in the main folder's git-ignored secrets/ and are masked in all output.
# Env: SECRETS_DIR (default <main checkout>/secrets), SCHEME (LondonDrive).
set -euo pipefail
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
cd "$(dirname "$0")/.."
ROOT="$PWD"
SCHEME="${SCHEME:-LondonDrive}"
BUNDLE_ID="com.adarshanil.londondrive"
OUT="$ROOT/build/testflight"
STATE="$OUT/latest.env"
GITCOMMON="$(git rev-parse --path-format=absolute --git-common-dir)"
SECRETS_DIR="${SECRETS_DIR:-$(dirname "$GITCOMMON")/secrets}"

die()  { echo "TESTFLIGHT FAIL: $*" >&2; exit 1; }
info() { echo "testflight: $*"; }
warn() { echo "testflight WARN: $*" >&2; }

# ---- secrets (never printed) ----
KEYID=""; ISSUER=""; TEAM=""; KEYFILE=""
load_secrets() {
  [[ -f "$SECRETS_DIR/asc-api.txt" ]] || die "secrets/asc-api.txt not found (looked in the main folder's secrets/). Copy it by hand; it is git-ignored."
  KEYID=$(sed -n 1p "$SECRETS_DIR/asc-api.txt" | tr -d '[:space:]')
  ISSUER=$(sed -n 2p "$SECRETS_DIR/asc-api.txt" | tr -d '[:space:]')
  [[ -f "$SECRETS_DIR/apple-team-id.txt" ]] || die "secrets/apple-team-id.txt not found"
  TEAM=$(tr -d '[:space:]' < "$SECRETS_DIR/apple-team-id.txt")
  [[ -n "$KEYID" && -n "$ISSUER" && -n "$TEAM" ]] || die "secrets files are incomplete (key id, issuer id, team id)"
  KEYFILE="$SECRETS_DIR/AuthKey_${KEYID}.p8"
  [[ -f "$KEYFILE" ]] || die "API key file AuthKey_<keyid>.p8 not found in secrets/"
  [[ -f "$SECRETS_DIR/banned-names.txt" ]] || die "secrets/banned-names.txt missing: the name audit cannot run"
}
# Mask secrets in anything we print.
mask() { sed -e "s/$KEYID/<KEYID>/g" -e "s/$ISSUER/<ISSUER>/g" -e "s/$TEAM/<TEAM>/g"; }

# ---- App Store Connect (GET only) ----
jwt() {
  KEYFILE="$KEYFILE" KEYID="$KEYID" ISSUER="$ISSUER" python3 -I - <<'PY'
import base64, json, os, subprocess, time
b = lambda d: base64.urlsafe_b64encode(d).rstrip(b"=").decode()
h = b(json.dumps({"alg": "ES256", "kid": os.environ["KEYID"], "typ": "JWT"}).encode())
now = int(time.time())
p = b(json.dumps({"iss": os.environ["ISSUER"], "iat": now, "exp": now + 600, "aud": "appstoreconnect-v1"}).encode())
der = subprocess.run(["openssl", "dgst", "-sha256", "-sign", os.environ["KEYFILE"]], input=(h + "." + p).encode(),
                     capture_output=True, check=True).stdout
i = 2 + (der[1] - 0x80 if der[1] & 0x80 else 0)
rl = der[i + 1]; r = der[i + 2:i + 2 + rl]; j = i + 2 + rl
sl = der[j + 1]; s = der[j + 2:j + 2 + sl]
fix = lambda x: x.lstrip(b"\0").rjust(32, b"\0")
print(h + "." + p + "." + b(fix(r) + fix(s)))
PY
}
asc_get() { # path -> JSON on stdout; HTTP errors become a JSON {"http":code,...}
  local tok body code
  tok=$(jwt) || die "could not sign the App Store Connect token"
  body=$(curl -sS --max-time 30 -w '\n%{http_code}' -H "Authorization: Bearer $tok" -X GET "https://api.appstoreconnect.apple.com$1") || die "App Store Connect not reachable"
  code=${body##*$'\n'}; body=${body%$'\n'*}
  if [[ "$code" != 2* ]]; then
    echo "$body" | jq -c --arg c "$code" '{http:$c, errors:[.errors[]? | {status,code,title,detail}]}' 2>/dev/null || echo "{\"http\":\"$code\"}"
    return 22
  fi
  echo "$body"
}
APP_ID=""; MAX_BUILD=0
asc_summary() { # prints findings; sets APP_ID, MAX_BUILD. Returns 1 if ASC could not be read.
  local r
  if ! r=$(asc_get "/v1/apps?filter%5BbundleId%5D=$BUNDLE_ID&fields%5Bapps%5D=name,bundleId,sku"); then
    warn "App Store Connect refused the app lookup: $r"; return 1; fi
  local n; n=$(echo "$r" | jq '.data|length')
  if [[ "$n" != 1 ]]; then warn "no app record for $BUNDLE_ID in App Store Connect (found $n)"; return 1; fi
  APP_ID=$(echo "$r" | jq -r '.data[0].id')
  info "app record exists: $BUNDLE_ID (name: $(echo "$r" | jq -r '.data[0].attributes.name'))"
  if r=$(asc_get "/v1/apps/$APP_ID/builds?limit=200&fields%5Bbuilds%5D=version,processingState,expired,uploadedDate"); then
    local c; c=$(echo "$r" | jq '.data|length'); info "builds on record: $c"
    echo "$r" | jq -r '.data[]|"  build \(.attributes.version) state=\(.attributes.processingState) expired=\(.attributes.expired) uploaded=\(.attributes.uploadedDate)"' | head -20
    MAX_BUILD=$(echo "$r" | jq '[.data[].attributes.version|tonumber? // 0]|max // 0')
    info "highest existing build number: $MAX_BUILD"
  else warn "builds lookup refused: $r"; fi
  if r=$(asc_get "/v1/apps/$APP_ID/betaGroups?limit=50&fields%5BbetaGroups%5D=name,isInternalGroup,hasAccessToAllBuilds,publicLinkEnabled"); then
    info "beta groups: $(echo "$r" | jq '.data|length')"
    echo "$r" | jq -r '.data[]|"  group \"\(.attributes.name)\" internal=\(.attributes.isInternalGroup) automatic-builds=\(.attributes.hasAccessToAllBuilds) public-link=\(.attributes.publicLinkEnabled)"'
  else warn "beta groups lookup refused: $r"; fi
  return 0
}

# ---- build helpers ----
xc_auth=()
set_auth() { xc_auth=(-allowProvisioningUpdates -authenticationKeyPath "$KEYFILE" -authenticationKeyID "$KEYID" -authenticationKeyIssuerID "$ISSUER"); }
need_clean_tree() { [[ -z "$(git status --porcelain)" ]] || die "working tree is not clean: commit or stash first (archives must come from a commit)"; }
plist() { plutil -extract "$2" raw -o - "$1" 2>/dev/null || echo "<missing>"; }

verify_app() { # $1 = .app path, $2 = expected build
  local app="$1" build="$2" bin fails=0 v
  local version; version=$(sed -n 's/^MARKETING_VERSION *= *//p' Config/App.xcconfig | tr -d '[:space:]')
  local ip="$app/Info.plist"
  ok()  { info "  ok    $*"; }
  bad() { echo "testflight CHECK FAILED: $*" >&2; fails=$((fails+1)); }
  [[ "$(plist "$ip" CFBundleIdentifier)" == "$BUNDLE_ID" ]] && ok "bundle id $BUNDLE_ID" || bad "bundle id is $(plist "$ip" CFBundleIdentifier)"
  [[ "$(plist "$ip" CFBundleShortVersionString)" == "$version" ]] && ok "version $version" || bad "version is $(plist "$ip" CFBundleShortVersionString), expected $version"
  [[ "$(plist "$ip" CFBundleVersion)" == "$build" ]] && ok "build $build" || bad "build is $(plist "$ip" CFBundleVersion), expected $build"
  [[ "$(plist "$ip" ITSAppUsesNonExemptEncryption)" == "false" ]] && ok "ITSAppUsesNonExemptEncryption false" || bad "ITSAppUsesNonExemptEncryption is not false"
  [[ "$(plist "$ip" CFBundleIcons.CFBundlePrimaryIcon.CFBundleIconName)" == "AppIcon" && -f "$app/Assets.car" ]] && ok "app icon (AppIcon in Assets.car)" || bad "app icon missing from the bundle"
  [[ -f "$app/PrivacyInfo.xcprivacy" ]] && ok "privacy manifest present" || bad "PrivacyInfo.xcprivacy missing from the app"
  bin="$app/$(plist "$ip" CFBundleExecutable)"
  local hits=""
  for f in "$bin" "$app"/Frameworks/*/*; do
    [[ -f "$f" ]] || continue
    v=$(strings -a "$f" 2>/dev/null | grep -Eic 'autopilot|worldDrive|worldPreview|worldFullscreen|DriveDebugView|debugStats' || true)
    [[ "$v" == 0 ]] || hits="$hits $(basename "$f")"
  done
  [[ -z "$hits" ]] && ok "no DEBUG label or autopilot strings in the binaries" || bad "DEBUG/autopilot strings found in:$hits"
  local routes; routes=$(find "$app/routes" -name '*.route.json' 2>/dev/null | wc -l | tr -d ' ')
  [[ "$routes" -ge 1 ]] && ok "route files included ($routes)" || bad "no routes/*.route.json in the app"
  grep -rIl "OpenStreetMap" "$app/routes" >/dev/null 2>&1 && ok "OpenStreetMap attribution present (the credits screen reads it from the route files)" || bad "OpenStreetMap attribution missing from route files"
  if codesign -d --entitlements - "$app" 2>&1 | grep -A1 "get-task-allow" | grep -q "true"; then bad "get-task-allow is true (debug signing)"; else ok "no debug entitlement (get-task-allow)"; fi
  # name audit on the built app, banned list by path (prints entry numbers only)
  local audit="$ROOT/build/map-pipeline/release/map-pipeline"
  if [[ ! -x "$audit" ]]; then
    swift build -c release --package-path tools/MapPipeline --scratch-path "$ROOT/build/map-pipeline" >"$OUT/map-pipeline-build.log" 2>&1 || die "could not build the name audit tool (see build/testflight/map-pipeline-build.log)"
  fi
  local arc=0; "$audit" audit --banned "$SECRETS_DIR/banned-names.txt" "$app" >"$OUT/name-audit.log" 2>&1 || arc=$?
  if [[ $arc -eq 0 ]]; then ok "name audit clean on the .app"
  elif [[ $arc -ne 1 ]]; then bad "name audit could not run (exit $arc); see build/testflight/name-audit.log"
  else
    # Accepted false positives, by list entry NUMBER and file (never names): short or ordinary-word entries matching
    # compressed image/asset bytes or a Swift type name. Any other hit fails. Keep in step with security-compliance.
    local unexpected
    unexpected=$(grep '^BANNED NAME' "$OUT/name-audit.log" | grep -vE '^BANNED NAME entry #(11) in .*(\.png|/Assets\.car|/LondonDrive)$|^BANNED NAME entry #(10) in .*/LondonDrive$' || true)
    if [[ -z "$unexpected" ]]; then ok "name audit: only the accepted binary-noise hits (entries 10 and 11), see build/testflight/name-audit.log"
    else bad "name audit hits beyond the accepted ones: $(echo "$unexpected" | sed -E 's#^BANNED NAME (entry \#[0-9]+) in .*/([^/]+)$#\1 in \2#' | tr '\n' ';')"; fi
  fi
  [[ $fails -eq 0 ]] || die "$fails verification check(s) failed"
}

# ---- modes ----
mode_check() {
  info "mode check (read-only)"
  command -v jq >/dev/null && command -v python3 >/dev/null && command -v openssl >/dev/null || die "need jq, python3 and openssl"
  [[ -x "$DEVELOPER_DIR/usr/bin/xcodebuild" ]] || die "Xcode not found at DEVELOPER_DIR"
  load_secrets
  info "secrets present (key, key id, issuer, team id, banned list); values not printed"
  info "HEAD $(git rev-parse --short HEAD), tree $([[ -z "$(git status --porcelain)" ]] && echo clean || echo DIRTY)"
  asc_summary || exit 1
  if [[ -f "$STATE" ]]; then info "last archive: $(sed -n 's/^COMMIT=\(.\{10\}\).*/\1/p' "$STATE") build $(sed -n 's/^BUILD=//p' "$STATE")"; fi
}

mode_archive() {
  info "mode archive (nothing is uploaded)"
  load_secrets; set_auth
  need_clean_tree
  local commit build dir archive export
  commit=$(git rev-parse HEAD)
  build=$(( ( $(date -u +%s) - $(date -u -j -f %Y-%m-%d 2026-01-01 +%s 2>/dev/null || echo 1767225600) ) / 60 ))  # minutes since 2026-01-01 UTC: only goes up
  (( build > 0 )) || die "clock looks wrong (build number $build)"
  if asc_summary; then (( build > MAX_BUILD )) || die "build number $build is not above the highest uploaded ($MAX_BUILD)"; else warn "could not compare with App Store Connect builds; build number is a clock value and only goes up"; fi
  dir="$OUT/${commit:0:10}-$build"; archive="$dir/LondonDrive.xcarchive"; export="$dir/export"
  rm -rf "$dir"; mkdir -p "$dir"
  cat > "$dir/ExportOptions.plist" <<PL
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>method</key><string>app-store-connect</string>
<key>destination</key><string>export</string>
<key>signingStyle</key><string>automatic</string>
<key>teamID</key><string>$TEAM</string>
<key>uploadSymbols</key><true/>
<key>manageAppVersionAndBuildNumber</key><false/>
</dict></plist>
PL
  info "archiving commit ${commit:0:10}, build $build (Release)"
  set +e
  xcodebuild archive -project LondonDrive.xcodeproj -scheme "$SCHEME" -configuration Release \
    -destination 'generic/platform=iOS' -archivePath "$archive" -derivedDataPath "$ROOT/build/DerivedData-release" \
    DEVELOPMENT_TEAM="$TEAM" CURRENT_PROJECT_VERSION="$build" "${xc_auth[@]}" >"$dir/archive.log" 2>&1
  local rc=$?; set -e
  if [[ $rc -ne 0 ]]; then grep -E "error:|warning:|\*\* " "$dir/archive.log" | mask | head -20 >&2; die "archive failed (log: ${dir#$ROOT/}/archive.log)"; fi
  info "exporting ipa"
  set +e
  xcodebuild -exportArchive -archivePath "$archive" -exportPath "$export" -exportOptionsPlist "$dir/ExportOptions.plist" \
    "${xc_auth[@]}" >"$dir/export.log" 2>&1
  rc=$?; set -e
  if [[ $rc -ne 0 ]]; then grep -E "error:|\*\* " "$dir/export.log" | mask | head -20 >&2; die "export failed (log: ${dir#$ROOT/}/export.log)"; fi
  local ipa; ipa=$(find "$export" -name '*.ipa' | head -1); [[ -n "$ipa" ]] || die "export produced no .ipa"
  info "verifying the archive and the exported .ipa"
  verify_app "$archive/Products/Applications/LondonDrive.app" "$build"
  local x="$dir/ipa-unzipped"; mkdir -p "$x"; unzip -q "$ipa" -d "$x"
  verify_app "$(find "$x/Payload" -maxdepth 1 -name '*.app' | head -1)" "$build"
  local sha; sha=$(shasum -a 256 "$ipa" | cut -d' ' -f1)
  { echo "COMMIT=$commit"; echo "BUILD=$build"; echo "IPA=$ipa"; echo "SHA256=$sha"; echo "VERIFIED=yes"; } > "$STATE"
  info "DONE: archive verified. commit $commit build $build"
  info "ipa: ${ipa#$ROOT/} (sha256 ${sha:0:16}...)"
  info "to upload (only after the producer and user say go): scripts/testflight.sh upload $commit"
}

mode_upload() {
  local want="${1:-}"
  [[ "$want" =~ ^[0-9a-f]{40}$ ]] || die "upload needs the full 40-character commit hash: scripts/testflight.sh upload <hash>"
  load_secrets
  need_clean_tree
  local head; head=$(git rev-parse HEAD)
  [[ "$want" == "$head" ]] || die "given hash does not match HEAD"
  [[ -f "$STATE" ]] || die "no archive recorded: run 'archive' first"
  # shellcheck disable=SC1090
  source "$STATE"
  [[ "$COMMIT" == "$want" ]] || die "the archived build is from another commit (${COMMIT:0:10}); archive again"
  [[ "$VERIFIED" == yes && -f "$IPA" ]] || die "archived .ipa missing or not verified"
  [[ "$(shasum -a 256 "$IPA" | cut -d' ' -f1)" == "$SHA256" ]] || die ".ipa changed since it was verified; archive again"
  if asc_summary; then (( BUILD > MAX_BUILD )) || die "build $BUILD is not above the highest uploaded ($MAX_BUILD)"; fi
  info "UPLOADING build $BUILD of ${COMMIT:0:10} to App Store Connect (internal TestFlight)"
  API_PRIVATE_KEYS_DIR="$SECRETS_DIR" xcrun altool --upload-app -f "$IPA" -t ios --apiKey "$KEYID" --apiIssuer "$ISSUER" 2>&1 | mask
  [[ ${PIPESTATUS[0]} -eq 0 ]] || die "upload failed (see messages above)"
  info "uploaded. Apple now processes it (usually 5-30 minutes); you get an email when it is ready."
}

case "${1:-}" in
  check)   mode_check ;;
  archive) mode_archive ;;
  upload)  mode_upload "${2:-}" ;;
  *) echo "usage: scripts/testflight.sh check | archive | upload <full-commit-hash>" >&2; exit 2 ;;
esac
