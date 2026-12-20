#!/usr/bin/env bash
# Owner: release-manager (T-056). Internal TestFlight build: check | archive | upload <full-commit-hash>
#   check    read-only: tools, secrets present, App Store Connect GET requests (app, builds, beta groups).
#   archive  clean tree -> Release archive -> local .ipa -> verification. Uploads nothing.
#   upload   needs the full 40-character hash of HEAD, which must be the commit that was archived. Uploads that .ipa only.
# The key, key id, issuer id and Team ID live in the main folder's git-ignored secrets/ and are masked in all output.
#   verify-app <path-to.app> <build>   read-only: run the app checks on any .app.
# Signing: this script never passes -allowProvisioningUpdates (it could create or change certificates, profiles and App IDs).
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

need_tools() { local t miss=""; for t in "$@"; do command -v "$t" >/dev/null 2>&1 || miss="$miss $t"; done; [[ -z "$miss" ]] || die "missing tool(s):$miss"; }
BASE_TOOLS=(git jq python3 openssl curl sed tr shasum unzip date find grep awk)

# ---- App Store Connect (GET only) ----
ASC_HOST="https://api.appstoreconnect.apple.com"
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
# GET <path or full api URL> -> JSON on stdout. On HTTP errors prints only {"http":code,"codes":[...]} (no Apple text), returns 22.
asc_get() {
  local url="$1" tok body code
  [[ "$url" == /* ]] && url="$ASC_HOST$url"
  [[ "$url" == "$ASC_HOST/"* ]] || return 1
  tok=$(jwt) || { echo "could not sign the App Store Connect token"; return 1; }
  # The bearer token goes through curl's config on stdin, never on its command line.
  body=$(printf 'header = "Authorization: Bearer %s"\n' "$tok" | curl -sS --max-time 30 -w '\n%{http_code}' -K - -X GET "$url" 2>/dev/null) || { echo "App Store Connect not reachable"; return 1; }
  code=${body##*$'\n'}; body=${body%$'\n'*}
  if [[ "$code" != 2* ]]; then
    { echo "$body" | jq -c --arg c "$code" '{http:$c, codes:[.errors[]?.code]}' 2>/dev/null || echo "{\"http\":\"$code\"}"; } | mask
    return 22
  fi
  echo "$body"
}
APP_ID=""; MAX_BUILD=""
# Reads the app record and ALL builds (follows paging). Returns non-zero, with a warning, on any problem: callers must
# treat that as "stop". Sets APP_ID and MAX_BUILD (numeric). Every step is explicit because set -e is off inside "||".
asc_summary() {
  local r n url next v pages=0 versions="" max=0 nonnum=0
  r=$(asc_get "/v1/apps?filter%5BbundleId%5D=$BUNDLE_ID&fields%5Bapps%5D=name,bundleId,sku") || { warn "App Store Connect refused the app lookup: $r"; return 1; }
  n=$(echo "$r" | jq -e '.data|length') || { warn "app lookup returned something unreadable"; return 1; }
  [[ "$n" == 1 ]] || { warn "no single app record for $BUNDLE_ID in App Store Connect (found $n)"; return 1; }
  APP_ID=$(echo "$r" | jq -er '.data[0].id') || { warn "app record has no id"; return 1; }
  [[ "$APP_ID" =~ ^[0-9]+$ ]] || { warn "app record id is not numeric"; return 1; }
  info "app record exists: $BUNDLE_ID (name: $(echo "$r" | jq -r '.data[0].attributes.name // "?"'))"
  url="/v1/apps/$APP_ID/builds?limit=200&fields%5Bbuilds%5D=version,processingState,expired,uploadedDate"
  while [[ -n "$url" ]]; do
    pages=$((pages+1)); (( pages <= 50 )) || { warn "builds lookup has too many pages"; return 1; }
    r=$(asc_get "$url") || { warn "builds lookup refused: $r"; return 1; }
    echo "$r" | jq -e '.data|type=="array"' >/dev/null || { warn "builds lookup returned something unreadable"; return 1; }
    v=$(echo "$r" | jq -r '.data[]|.attributes.version // ""') || { warn "builds lookup unreadable"; return 1; }
    versions="$versions"$'\n'"$v"
    next=$(echo "$r" | jq -r '.links.next // ""') || { warn "builds paging unreadable"; return 1; }
    [[ -z "$next" || "$next" == "$ASC_HOST/"* ]] || { warn "builds paging points somewhere unexpected"; return 1; }
    url="$next"
  done
  local count=0
  while IFS= read -r v; do
    [[ -n "$v" ]] || continue
    count=$((count+1))
    if [[ "$v" =~ ^[0-9]{1,12}$ ]]; then (( 10#$v > max )) && max=$((10#$v)); else nonnum=$((nonnum+1)); fi
  done <<< "$versions"
  MAX_BUILD="$max"
  [[ "$MAX_BUILD" =~ ^[0-9]+$ ]] || { warn "highest build number is not numeric"; return 1; }
  info "builds on record: $count (non-numeric versions ignored: $nonnum); highest existing build number: $MAX_BUILD"
  r=$(asc_get "/v1/apps/$APP_ID/betaGroups?limit=50&fields%5BbetaGroups%5D=name,isInternalGroup,hasAccessToAllBuilds,publicLinkEnabled") || { warn "beta groups lookup refused: $r"; return 0; }
  info "beta groups: $(echo "$r" | jq '.data|length' 2>/dev/null || echo '?')"
  echo "$r" | jq -r '.data[]?|"  group \"\(.attributes.name)\" internal=\(.attributes.isInternalGroup) automatic-builds=\(.attributes.hasAccessToAllBuilds) public-link=\(.attributes.publicLinkEnabled)"' 2>/dev/null || true
  return 0
}

# ---- build helpers ----
need_clean_tree() { [[ -z "$(git status --porcelain)" ]] || die "working tree is not clean: commit or stash first (archives must come from a commit)"; }
plist() { plutil -extract "$2" raw -o - "$1" 2>/dev/null || echo "<missing>"; }
NAME_AUDIT_BUILT=""
build_audit_tool() { # always rebuilt from the current commit (once per run)
  [[ -z "$NAME_AUDIT_BUILT" ]] || return 0
  mkdir -p "$OUT"
  swift build -c release --package-path tools/MapPipeline --scratch-path "$ROOT/build/map-pipeline" >"$OUT/map-pipeline-build.log" 2>&1 || die "could not build the name audit tool (see build/testflight/map-pipeline-build.log)"
  [[ -x "$ROOT/build/map-pipeline/release/map-pipeline" ]] || die "name audit tool missing after build"
  NAME_AUDIT_BUILT=yes
}

# $1 = .app. Distribution signing with an embedded App Store profile (checked on the exported .ipa's app).
check_signing() {
  local app="$1" t pl out rc auth tid
  t=$(mktemp -d); pl="$t/profile.plist"
  [[ -f "$app/embedded.mobileprovision" ]] || { echo "testflight CHECK FAILED: no embedded provisioning profile in the .ipa" >&2; rm -rf "$t"; return 1; }
  if ! security cms -D -i "$app/embedded.mobileprovision" >"$pl" 2>/dev/null || [[ ! -s "$pl" ]] || ! plutil -lint "$pl" >/dev/null 2>&1; then
    echo "testflight CHECK FAILED: the embedded provisioning profile cannot be read" >&2; rm -rf "$t"; return 1; fi
  if plutil -extract ProvisionedDevices raw -o - "$pl" >/dev/null 2>&1; then echo "testflight CHECK FAILED: profile lists devices (development or ad hoc, not App Store)" >&2; rm -rf "$t"; return 1; fi
  [[ "$(plutil -extract ProvisionsAllDevices raw -o - "$pl" 2>/dev/null || echo false)" == "false" ]] || { echo "testflight CHECK FAILED: enterprise profile" >&2; rm -rf "$t"; return 1; }
  [[ "$(plutil -extract Entitlements.get-task-allow raw -o - "$pl" 2>/dev/null || echo missing)" == "false" ]] || { echo "testflight CHECK FAILED: profile allows debugging (get-task-allow)" >&2; rm -rf "$t"; return 1; }
  [[ "$(plutil -extract Entitlements.application-identifier raw -o - "$pl" 2>/dev/null || echo missing)" == "$TEAM.$BUNDLE_ID" ]] || { echo "testflight CHECK FAILED: profile is for another team or app id" >&2; rm -rf "$t"; return 1; }
  out=$(codesign -dvv "$app" 2>&1); rc=$?
  [[ $rc -eq 0 && -n "$out" ]] || { echo "testflight CHECK FAILED: codesign could not read the signature" >&2; rm -rf "$t"; return 1; }
  auth=$(echo "$out" | grep -E '^Authority=' | head -1 || true)
  [[ "$auth" == "Authority=Apple Distribution:"* || "$auth" == "Authority=iPhone Distribution:"* ]] || { echo "testflight CHECK FAILED: not signed with a distribution certificate" >&2; rm -rf "$t"; return 1; }
  tid=$(echo "$out" | sed -n 's/^TeamIdentifier=//p' | head -1)
  [[ "$tid" == "$TEAM" ]] || { echo "testflight CHECK FAILED: signed by another team" >&2; rm -rf "$t"; return 1; }
  codesign --verify --strict --deep "$app" >/dev/null 2>&1 || { echo "testflight CHECK FAILED: signature does not verify" >&2; rm -rf "$t"; return 1; }
  rm -rf "$t"
  info "  ok    signed for distribution, App Store profile embedded"
}

# $1 = archived .app. Stop unless the entitlements are only the defaults (fail closed: unreadable = stop).
check_entitlements() {
  local app="$1" ent js rc=0 extra kag
  ent=$(mktemp)
  codesign -d --entitlements :- "$app" >"$ent" 2>/dev/null || rc=$?
  if [[ $rc -ne 0 || ! -s "$ent" ]] || ! plutil -lint "$ent" >/dev/null 2>&1; then rm -f "$ent"; echo "testflight CHECK FAILED: the archived app's entitlements cannot be read" >&2; return 1; fi
  js=$(plutil -convert json -o - "$ent" 2>/dev/null) || { rm -f "$ent"; echo "testflight CHECK FAILED: the archived app's entitlements cannot be read" >&2; return 1; }
  rm -f "$ent"
  extra=$(echo "$js" | jq -r 'keys[] | select(. != "application-identifier" and . != "com.apple.developer.team-identifier" and . != "get-task-allow" and . != "keychain-access-groups")' 2>/dev/null) \
    || { echo "testflight CHECK FAILED: the archived app's entitlements cannot be read" >&2; return 1; }
  if [[ -n "$extra" ]]; then
    echo "testflight CHECK FAILED: entitlements beyond the defaults (not exported):" >&2; echo "$extra" | sed 's/^/  /' >&2; return 1; fi
  kag=$(echo "$js" | jq -r --arg own "$TEAM.$BUNDLE_ID" '(."keychain-access-groups" // []) | if type=="array" then map(select(. != $own)) | length else 1 end' 2>/dev/null) \
    || { echo "testflight CHECK FAILED: the archived app's entitlements cannot be read" >&2; return 1; }
  [[ "$kag" == 0 ]] || { echo "testflight CHECK FAILED: keychain-access-groups lists something other than the app's own id" >&2; return 1; }
  info "  ok    entitlements are only the defaults"
}

verify_app() { # $1 = .app path, $2 = expected build
  local app="$1" build="$2" bin fails=0 v
  local version; version=$(sed -n 's/^MARKETING_VERSION *= *//p' Config/App.xcconfig | tr -d '[:space:]')
  local ip="$app/Info.plist"
  ok()  { info "  ok    $*"; }
  bad() { echo "testflight CHECK FAILED: $*" >&2; fails=$((fails+1)); }
  [[ "$(plist "$ip" CFBundleIdentifier)" == "$BUNDLE_ID" ]] && ok "bundle id $BUNDLE_ID" || bad "bundle id is $(plist "$ip" CFBundleIdentifier)"
  [[ -n "$version" && "$(plist "$ip" CFBundleShortVersionString)" == "$version" ]] && ok "version $version" || bad "version is $(plist "$ip" CFBundleShortVersionString), expected '$version'"
  [[ "$(plist "$ip" CFBundleVersion)" == "$build" ]] && ok "build $build" || bad "build is $(plist "$ip" CFBundleVersion), expected $build"
  [[ "$(plist "$ip" ITSAppUsesNonExemptEncryption)" == "false" ]] && ok "ITSAppUsesNonExemptEncryption false" || bad "ITSAppUsesNonExemptEncryption is not false"
  [[ "$(plist "$ip" CFBundleIcons.CFBundlePrimaryIcon.CFBundleIconName)" == "AppIcon" && -f "$app/Assets.car" ]] && ok "app icon (AppIcon in Assets.car)" || bad "app icon missing from the bundle"
  [[ -f "$app/PrivacyInfo.xcprivacy" ]] && ok "privacy manifest present" || bad "PrivacyInfo.xcprivacy missing from the app"
  local exe; exe=$(plist "$ip" CFBundleExecutable)
  bin="$app/$exe"
  # Fail closed: the main binary must exist, strings must succeed on every file, grep may only answer "found" or "not found".
  local hits="" scanerr="" f sout rc pat='autopilot|worldDrive|worldPreview|worldFullscreen|DriveDebugView|debugStats|uiFreshSave|uiScenario|DebugLaunch'
  sout=$(mktemp)
  if [[ "$exe" == "<missing>" || ! -f "$bin" ]]; then scanerr="main binary not found"; fi
  if [[ -z "$scanerr" ]]; then
    while IFS= read -r f; do
      if ! strings -a "$f" >"$sout" 2>/dev/null; then scanerr="strings failed on $(basename "$f")"; break; fi
      rc=0; grep -Eiq "$pat" "$sout" || rc=$?
      if [[ $rc -eq 0 ]]; then hits="$hits $(basename "$f")"; elif [[ $rc -ne 1 ]]; then scanerr="grep failed on $(basename "$f")"; break; fi
    done < <({ echo "$bin"; find "$app/Frameworks" -mindepth 2 -maxdepth 2 -type f 2>/dev/null; } )
  fi
  rm -f "$sout"
  if [[ -n "$scanerr" ]]; then bad "DEBUG string scan could not run: $scanerr"
  elif [[ -z "$hits" ]]; then ok "no DEBUG label or autopilot strings in the binaries"
  else bad "DEBUG/autopilot strings found in:$hits"; fi
  local routes; routes=$(find "$app/routes" -name '*.route.json' 2>/dev/null | wc -l | tr -d ' ')
  [[ "$routes" -ge 1 ]] && ok "route files included ($routes)" || bad "no routes/*.route.json in the app"
  grep -rIl "OpenStreetMap" "$app/routes" >/dev/null 2>&1 && ok "OpenStreetMap attribution present (the credits screen reads it from the route files)" || bad "OpenStreetMap attribution missing from route files"
  # get-task-allow: codesign must succeed and print an entitlements plist; only then is "absent or false" a pass.
  local ent erc; ent=$(mktemp)
  erc=0; codesign -d --entitlements :- "$app" >"$ent" 2>/dev/null || erc=$?
  if [[ $erc -ne 0 || ! -s "$ent" ]]; then bad "could not read the entitlements (codesign exit $erc)"
  elif ! plutil -lint "$ent" >/dev/null 2>&1; then bad "entitlements are unreadable"
  else
    local gta; gta=$(plutil -extract get-task-allow raw -o - "$ent" 2>/dev/null || echo absent)
    if [[ "$gta" == "true" ]]; then bad "get-task-allow is true (debug signing)"; else ok "no debug entitlement (get-task-allow)"; fi
  fi
  rm -f "$ent"
  # Name audit on the built app, banned list by path (prints entry numbers only).
  build_audit_tool
  local audit="$ROOT/build/map-pipeline/release/map-pipeline"
  local arc=0; "$audit" audit --banned "$SECRETS_DIR/banned-names.txt" "$app" >"$OUT/name-audit.log" 2>&1 || arc=$?
  if [[ $arc -eq 0 ]]; then ok "name audit clean on the .app"
  elif [[ $arc -ne 1 ]]; then bad "name audit could not run (exit $arc); see build/testflight/name-audit.log"
  else
    # Accepted false positives, anchored to exact app paths, by list entry NUMBER (never names):
    #   entry 10: only in the main executable.  entry 11: the main executable, Assets.car, and .png files inside the app.
    # Any other line (including an unknown log line, or a summary that does not match) fails.
    local line n p unexpected="" hitlines=0 summary=""
    while IFS= read -r line; do
      if [[ "$line" =~ ^BANNED\ NAME\ entry\ \#([0-9]+)\ in\ (.*)$ ]]; then
        n="${BASH_REMATCH[1]}"; p="${BASH_REMATCH[2]}"; hitlines=$((hitlines+1))
        if   [[ "$n" == 10 && "$p" == "$bin" ]]; then :
        elif [[ "$n" == 11 && ( "$p" == "$bin" || "$p" == "$app/Assets.car" || ( "$p" == "$app/"* && "$p" == *.png && "$p" != *..* ) ) ]]; then :
        else unexpected="$unexpected entry#$n in ${p#"$app"/};"; fi
      elif [[ "$line" =~ ^audit:\ [0-9]+\ files\ scanned\ against\ [0-9]+\ names,\ ([0-9]+)\ hits$ ]]; then summary="${BASH_REMATCH[1]}"
      else unexpected="$unexpected unrecognised log line;"; fi
    done < "$OUT/name-audit.log"
    [[ "$summary" == "$hitlines" ]] || unexpected="$unexpected summary does not match the hit lines;"
    if [[ -z "$unexpected" ]]; then ok "name audit: only the accepted binary-noise hits (entries 10 and 11 in the anchored files), see build/testflight/name-audit.log"
    else bad "name audit hits beyond the accepted ones:$unexpected"; fi
  fi
  [[ $fails -eq 0 ]] || die "$fails verification check(s) failed"
}

# ---- modes ----
mode_check() {
  info "mode check (read-only)"
  need_tools "${BASE_TOOLS[@]}"
  [[ -x "$DEVELOPER_DIR/usr/bin/xcodebuild" ]] || die "Xcode not found at DEVELOPER_DIR"
  load_secrets
  info "secrets present (key, key id, issuer, team id, banned list); values not printed"
  info "HEAD $(git rev-parse --short HEAD), tree $([[ -z "$(git status --porcelain)" ]] && echo clean || echo DIRTY)"
  asc_summary || exit 1
  if [[ -f "$STATE" ]]; then info "last archive: $(state_get COMMIT | cut -c1-10) build $(state_get BUILD)"; fi
}

state_get() { # parse, never source
  [[ -f "$STATE" ]] || return 0
  grep -E "^$1=" "$STATE" | head -1 | cut -d= -f2- || true
}

signing_hint() { # $1 = step
  cat >&2 <<MSG
testflight: $1 could not sign with what already exists on this Mac. This script does NOT pass -allowProvisioningUpdates,
because with the API key that flag lets Xcode create or change certificates, provisioning profiles and App IDs in the
developer account. For an App Store build Xcode needs an Apple Distribution certificate and an App Store profile for the
bundle id. Either create them yourself in Xcode (Settings, Accounts, Manage Certificates; then a normal Product > Archive and
Distribute once) or tell the producer to decide whether to allow that flag for one run.
MSG
}

mode_archive() {
  info "mode archive (nothing is uploaded)"
  need_tools "${BASE_TOOLS[@]}" strings codesign plutil security swift xcrun
  [[ -x "$DEVELOPER_DIR/usr/bin/xcodebuild" ]] || die "Xcode not found at DEVELOPER_DIR"
  load_secrets
  need_clean_tree
  local commit build dir archive export
  commit=$(git rev-parse HEAD)
  build=$(( ( $(date -u +%s) - 1767225600 ) / 60 ))  # minutes since 2026-01-01 UTC: only goes up
  (( build > 0 && build <= 2100000 )) || die "clock looks wrong (build number $build, allowed 1 to 2100000)"
  asc_summary || die "could not read the builds from App Store Connect, so the build number cannot be checked"
  [[ "$MAX_BUILD" =~ ^[0-9]+$ ]] || die "highest build number is not numeric"
  (( build > MAX_BUILD )) || die "build number $build is not above the highest uploaded ($MAX_BUILD)"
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
  local rc=0
  xcodebuild archive -project LondonDrive.xcodeproj -scheme "$SCHEME" -configuration Release \
    -destination 'generic/platform=iOS' -archivePath "$archive" -derivedDataPath "$ROOT/build/DerivedData-release" \
    DEVELOPMENT_TEAM="$TEAM" CURRENT_PROJECT_VERSION="$build" >"$dir/archive.log" 2>&1 || rc=$?
  if [[ $rc -ne 0 ]]; then
    { grep -E "error:|warning:|\*\* " "$dir/archive.log" || true; } | mask | head -20 >&2
    if grep -Eqi "provisioning|signing|certificate|code ?sign|No Accounts" "$dir/archive.log"; then signing_hint "the archive step"; fi
    die "archive failed (log: ${dir#$ROOT/}/archive.log)"
  fi
  check_entitlements "$archive/Products/Applications/LondonDrive.app" || die "stopping before the export: entitlements are not the defaults"
  info "exporting ipa"
  rc=0
  xcodebuild -exportArchive -archivePath "$archive" -exportPath "$export" -exportOptionsPlist "$dir/ExportOptions.plist" \
    >"$dir/export.log" 2>&1 || rc=$?
  if [[ $rc -ne 0 ]]; then
    { grep -E "error:|\*\* " "$dir/export.log" || true; } | mask | head -20 >&2
    signing_hint "the export step"
    die "export failed (log: ${dir#$ROOT/}/export.log)"
  fi
  local ipa; ipa=$(find "$export" -name '*.ipa' | head -1); [[ -n "$ipa" ]] || die "export produced no .ipa"
  info "verifying the archive and the exported .ipa"
  verify_app "$archive/Products/Applications/LondonDrive.app" "$build"
  local x="$dir/ipa-unzipped" xapp; mkdir -p "$x"; unzip -q "$ipa" -d "$x" || die "could not unzip the .ipa"
  xapp=$(find "$x/Payload" -maxdepth 1 -name '*.app' | head -1); [[ -n "$xapp" ]] || die "no .app inside the .ipa"
  verify_app "$xapp" "$build"
  check_signing "$xapp" || die "the .ipa is not signed for App Store distribution"
  local sha; sha=$(shasum -a 256 "$ipa" | cut -d' ' -f1)
  [[ "$sha" =~ ^[0-9a-f]{64}$ ]] || die "could not hash the .ipa"
  # The commit must still be the archived one, and the tree clean, right before the record is written.
  [[ "$(git rev-parse HEAD)" == "$commit" ]] || die "HEAD moved during the archive; run archive again"
  need_clean_tree
  printf 'COMMIT=%s\nBUILD=%s\nIPA=%s\nSHA256=%s\nVERIFIED=yes\n' "$commit" "$build" "$ipa" "$sha" > "$STATE.tmp" && mv "$STATE.tmp" "$STATE"
  info "DONE: archive verified. commit $commit build $build"
  info "ipa: ${ipa#$ROOT/} (sha256 ${sha:0:16}...)"
  info "to upload (only after the producer and user say go): scripts/testflight.sh upload $commit"
}

mode_upload() {
  local want="${1:-}"
  [[ "$want" =~ ^[0-9a-f]{40}$ ]] || die "upload needs the full 40-character commit hash: scripts/testflight.sh upload <hash>"
  need_tools "${BASE_TOOLS[@]}" strings codesign plutil security xcrun
  xcrun --find altool >/dev/null 2>&1 || die "altool not found (xcrun --find altool)"
  load_secrets
  need_clean_tree
  local head; head=$(git rev-parse HEAD)
  [[ "$want" == "$head" ]] || die "given hash does not match HEAD"
  [[ -f "$STATE" ]] || die "no archive recorded: run 'archive' first"
  local COMMIT BUILD IPA SHA256 VERIFIED
  COMMIT=$(state_get COMMIT); BUILD=$(state_get BUILD); IPA=$(state_get IPA); SHA256=$(state_get SHA256); VERIFIED=$(state_get VERIFIED)
  [[ "$COMMIT" =~ ^[0-9a-f]{40}$ && "$BUILD" =~ ^[0-9]{1,7}$ && "$SHA256" =~ ^[0-9a-f]{64}$ ]] || die "the archive record is damaged; archive again"
  [[ "$COMMIT" == "$want" ]] || die "the archived build is from another commit (${COMMIT:0:10}); archive again"
  [[ "$VERIFIED" == yes && "$IPA" == "$OUT/"*.ipa && -f "$IPA" ]] || die "archived .ipa missing or not verified"
  [[ "$(shasum -a 256 "$IPA" | cut -d' ' -f1)" == "$SHA256" ]] || die ".ipa changed since it was verified; archive again"
  # What is in the .ipa itself must match the record.
  local t names n ipabuild ipabid xapp
  t=$(mktemp -d)
  names=$(unzip -Z1 "$IPA" 2>/dev/null | grep -E '^Payload/[^/]+\.app/Info\.plist$' || true)
  n=$(printf '%s\n' "$names" | grep -c . || true)
  [[ "$n" == 1 ]] || { rm -rf "$t"; die "the .ipa does not contain exactly one app Info.plist"; }
  unzip -p "$IPA" "$names" > "$t/Info.plist" 2>/dev/null || { rm -rf "$t"; die "could not read Info.plist from the .ipa"; }
  ipabuild=$(plist "$t/Info.plist" CFBundleVersion); ipabid=$(plist "$t/Info.plist" CFBundleIdentifier)
  [[ "$ipabid" == "$BUNDLE_ID" ]] || { rm -rf "$t"; die "the .ipa has bundle id '$ipabid', expected $BUNDLE_ID"; }
  [[ "$ipabuild" == "$BUILD" ]] || { rm -rf "$t"; die "the .ipa has build '$ipabuild' but the record says $BUILD"; }
  unzip -q "$IPA" -d "$t/x" || { rm -rf "$t"; die "could not unzip the .ipa"; }
  xapp=$(find "$t/x/Payload" -maxdepth 1 -name '*.app' | head -1)
  check_signing "$xapp" || { rm -rf "$t"; die "the .ipa is not signed for App Store distribution"; }
  rm -rf "$t"
  # A successful, numeric lookup is required; any failure stops the upload.
  asc_summary || die "could not read the builds from App Store Connect; not uploading"
  [[ "$MAX_BUILD" =~ ^[0-9]+$ ]] || die "highest build number is not numeric; not uploading"
  (( BUILD > MAX_BUILD )) || die "build $BUILD is not above the highest uploaded ($MAX_BUILD)"
  info "UPLOADING build $BUILD of ${COMMIT:0:10} to App Store Connect (internal TestFlight)"
  local log rc=0; log=$(mktemp)
  API_PRIVATE_KEYS_DIR="$SECRETS_DIR" xcrun altool --upload-app -f "$IPA" -t ios --apiKey "$KEYID" --apiIssuer "$ISSUER" >"$log" 2>&1 || rc=$?
  mask < "$log" | tail -30
  rm -f "$log"
  [[ $rc -eq 0 ]] || die "upload failed (see messages above)"
  info "uploaded. Apple now processes it (usually 5-30 minutes); you get an email when it is ready."
}

case "${1:-}" in
  check)   mode_check ;;
  archive) mode_archive ;;
  upload)  mode_upload "${2:-}" ;;
  verify-app) [[ -d "${2:-}" && -n "${3:-}" ]] || die "usage: verify-app <path-to.app> <build>"; need_tools "${BASE_TOOLS[@]}" strings codesign plutil swift; load_secrets; mkdir -p "$OUT"; verify_app "$2" "$3" ;;
  *) echo "usage: scripts/testflight.sh check | archive | upload <full-commit-hash> | verify-app <app> <build>" >&2; exit 2 ;;
esac
