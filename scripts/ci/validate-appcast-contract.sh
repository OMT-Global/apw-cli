#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
DOC_PATH="$ROOT_DIR/docs/IN_APP_UPDATES.md"
TEMPLATE_PATH="$ROOT_DIR/packaging/sparkle/appcast.template.xml"
PREPARE_SCRIPT="$ROOT_DIR/scripts/prepare-sparkle-appcast.sh"
PREPARE_TEST="$ROOT_DIR/scripts/test-prepare-sparkle-appcast.sh"
PLIST_RENDERER="$ROOT_DIR/scripts/render-native-app-info-plist.sh"
PLIST_RENDERER_TEST="$ROOT_DIR/scripts/test-render-native-app-info-plist.sh"
RELEASE_WORKFLOW="$ROOT_DIR/.github/workflows/release.yml"
BROKER_CORE="$ROOT_DIR/native-app/Sources/NativeAppLib/BrokerCore.swift"
UPDATE_RUNTIME="$ROOT_DIR/native-app/Sources/NativeAppLib/InAppUpdateRuntime.swift"
NATIVE_PACKAGE="$ROOT_DIR/native-app/Package.swift"
BUILD_NATIVE_APP="$ROOT_DIR/scripts/build-native-app.sh"
FEED_URL="https://github.com/OMT-Global/apw-cli/releases/latest/download/appcast.xml"
MDM_KEY="com.omt.apw.updatesDisabled"
MDM_DOMAIN="dev.omt.apw"

require_file() {
  if [ ! -f "$1" ]; then
    echo "Missing required appcast contract file: $1" >&2
    exit 1
  fi
}

require_pattern() {
  file="$1"
  pattern="$2"
  description="$3"
  if ! grep -Eq -- "$pattern" "$file"; then
    echo "Missing appcast contract requirement in $file: $description" >&2
    exit 1
  fi
}

require_file "$DOC_PATH"
require_file "$TEMPLATE_PATH"
require_file "$PREPARE_SCRIPT"
require_file "$PREPARE_TEST"
require_file "$PLIST_RENDERER"
require_file "$PLIST_RENDERER_TEST"
require_file "$RELEASE_WORKFLOW"
require_file "$BROKER_CORE"
require_file "$UPDATE_RUNTIME"
require_file "$NATIVE_PACKAGE"
require_file "$BUILD_NATIVE_APP"

require_pattern "$DOC_PATH" "Sparkle 2" "Sparkle 2 decision"
require_pattern "$DOC_PATH" "$FEED_URL" "stable project-controlled feed URL"
require_pattern "$DOC_PATH" "SUFeedURL" "Info.plist feed key"
require_pattern "$DOC_PATH" "SUPublicEDKey" "Sparkle EdDSA public key"
require_pattern "$DOC_PATH" "SUVerifyUpdateBeforeExtraction=true" "pre-extraction update verification"
require_pattern "$DOC_PATH" "SURequireSignedFeed=true" "signed appcast enforcement"
require_pattern "$DOC_PATH" "$MDM_KEY" "managed preference to disable updates"
require_pattern "$DOC_PATH" "$MDM_DOMAIN" "managed preference domain"
require_pattern "$DOC_PATH" "codesign --deep --strict --verify APW\\.app" "codesign release gate"
require_pattern "$DOC_PATH" "spctl --assess --type execute --verbose APW\\.app" "Gatekeeper release gate"
require_pattern "$DOC_PATH" "xcrun stapler validate APW\\.app" "notarization staple release gate"
require_pattern "$DOC_PATH" "sparkle:criticalUpdate" "security update appcast marker"
require_pattern "$DOC_PATH" "prepare-sparkle-appcast\\.sh" "release appcast preparation helper"
require_pattern "$DOC_PATH" "generate_appcast" "Sparkle appcast generation tool"
require_pattern "$DOC_PATH" "SPARKLE_GENERATE_APPCAST" "release runner generate_appcast configuration"
require_pattern "$DOC_PATH" "APW_SPARKLE_PUBLIC_ED_KEY" "release runner Sparkle public key configuration"
require_pattern "$DOC_PATH" "APW_SPARKLE_PRIVATE_ED_KEY" "ephemeral runner Sparkle private key configuration"
require_pattern "$DOC_PATH" "fails before publishing" "tagged release fails without Sparkle config"
require_pattern "$DOC_PATH" "SPUStandardUpdaterController" "runtime Sparkle updater controller"
require_pattern "$DOC_PATH" "APW-Sparkle-Critical-Update-Version" "annotated-tag security update metadata"

require_pattern "$TEMPLATE_PATH" "xmlns:sparkle=\"http://www\\.andymatuschak\\.org/xml-namespaces/sparkle\"" "Sparkle namespace"
require_pattern "$TEMPLATE_PATH" "<title>APW [0-9]+\\.[0-9]+\\.[0-9]+ Security Update</title>" "security update title"
require_pattern "$TEMPLATE_PATH" "<sparkle:version>[0-9]+\\.[0-9]+\\.[0-9]+</sparkle:version>" "machine version"
require_pattern "$TEMPLATE_PATH" "sparkle:releaseNotesLink sparkle:edSignature=" "signed release notes link"
require_pattern "$TEMPLATE_PATH" "<sparkle:criticalUpdate" "critical update marker"
python3 - "$TEMPLATE_PATH" <<'PY'
import re
import sys
import xml.etree.ElementTree as ET

sparkle = "{http://www.andymatuschak.org/xml-namespaces/sparkle}"
template = sys.argv[1]
root = ET.parse(template).getroot()
enclosure = root.find("./channel/item/enclosure")
if enclosure is None:
    raise SystemExit(f"Missing appcast contract requirement in {template}: archive enclosure")

url = enclosure.get("url", "")
if not re.fullmatch(
    r"https://github\.com/OMT-Global/apw-cli/releases/download/v[0-9]+\.[0-9]+\.[0-9]+/APW\.app\.zip",
    url,
):
    raise SystemExit(f"Missing appcast contract requirement in {template}: release archive URL")

if not enclosure.get(f"{sparkle}edSignature"):
    raise SystemExit(f"Missing appcast contract requirement in {template}: signed archive enclosure")

length = enclosure.get("length", "")
if not re.fullmatch(r"[0-9]+", length):
    raise SystemExit(f"Missing appcast contract requirement in {template}: archive length")
PY

require_pattern "$PREPARE_SCRIPT" "generate_appcast" "Sparkle appcast generation invocation"
require_pattern "$PREPARE_SCRIPT" "sparkle:edSignature=" "signed appcast output enforcement"
require_pattern "$PREPARE_SCRIPT" "critical-update-version" "critical update generator metadata"
require_pattern "$PREPARE_SCRIPT" "download-url-prefix" "published archive URL generator metadata"
require_pattern "$PREPARE_SCRIPT" "release-url" "release link generator metadata"
require_pattern "$PREPARE_SCRIPT" "Do not pass private keys" "private key handling guardrail"
require_pattern "$PREPARE_SCRIPT" "APW_SPARKLE_PRIVATE_ED_KEY" "ephemeral runner private key input"
require_pattern "$PREPARE_SCRIPT" "--ed-key-file -" "Sparkle private key standard input"
require_pattern "$PREPARE_TEST" "Sparkle appcast preparation test passed" "helper regression test"
require_pattern "$PLIST_RENDERER" "SUFeedURL" "native app Sparkle feed plist key"
require_pattern "$PLIST_RENDERER" "SUPublicEDKey" "native app Sparkle public key plist key"
require_pattern "$PLIST_RENDERER" "SUVerifyUpdateBeforeExtraction" "native app pre-extraction verification plist key"
require_pattern "$PLIST_RENDERER" "SURequireSignedFeed" "native app signed feed plist key"
require_pattern "$PLIST_RENDERER" "APW_SPARKLE_PUBLIC_ED_KEY" "native app public key environment guard"
require_pattern "$PLIST_RENDERER_TEST" "Native app Info.plist renderer test passed" "Info.plist renderer regression test"
require_pattern "$BROKER_CORE" "$MDM_DOMAIN" "native app managed preference domain"
require_pattern "$BROKER_CORE" "$MDM_KEY" "native app managed disable key"
require_pattern "$BROKER_CORE" "managedUpdatesDisabled" "native app managed update policy helper"
require_pattern "$BROKER_CORE" "inAppUpdates" "native app update policy status payload"
require_pattern "$BROKER_CORE" "startUpdateRuntimeStatus" "native app Sparkle startup status"
require_pattern "$UPDATE_RUNTIME" "SPUStandardUpdaterController" "native app Sparkle controller startup"
require_pattern "$UPDATE_RUNTIME" "managedUpdatesDisabled" "native app Sparkle managed policy guard"
require_pattern "$NATIVE_PACKAGE" "https://github\\.com/sparkle-project/Sparkle" "Sparkle SwiftPM dependency"
require_pattern "$NATIVE_PACKAGE" "product\\(name: \"Sparkle\"" "Sparkle target product"
require_pattern "$BUILD_NATIVE_APP" "Sparkle\\.framework" "native app Sparkle framework embedding"
require_pattern "$BUILD_NATIVE_APP" "@loader_path/\\.\\./Frameworks" "native app Sparkle runtime search path"
require_pattern "$RELEASE_WORKFLOW" "prepare-sparkle-appcast\\.sh" "release appcast preparation step"
require_pattern "$RELEASE_WORKFLOW" "SPARKLE_GENERATE_APPCAST" "release appcast generator variable"
require_pattern "$RELEASE_WORKFLOW" "APW_SPARKLE_PUBLIC_ED_KEY" "release Sparkle public key variable"
require_pattern "$RELEASE_WORKFLOW" "APW_SPARKLE_PRIVATE_ED_KEY" "release Sparkle private key secret"
# Pin the reviewed installer, including checksum and code-signature checks.
python3 - "$RELEASE_WORKFLOW" <<'PY'
import hashlib
import pathlib
import re
import sys

workflow = pathlib.Path(sys.argv[1]).read_text()
jobs = re.split(r"^  release:\s*$", workflow, flags=re.M)
if len(jobs) != 2:
    sys.exit("Expected one release job")
workflow = re.split(r"^  [^ \n]", jobs[1], maxsplit=1, flags=re.M)[0]
if re.findall(r"^    runs-on: (.+)$", workflow, re.M) != ["macos-15"]:
    sys.exit("Expected the hosted macOS 15 release runner")
steps = re.split(r"^      - ", workflow, flags=re.M)[1:]
installers = [step for step in steps if "id: hosted_sparkle" in step]
if len(installers) != 1:
    sys.exit("Expected exactly one hosted Sparkle installer")
installer = installers[0]
name, _, body = installer.partition("\n")
if name != "name: Install pinned Sparkle tools" or hashlib.sha256(body.encode()).hexdigest() != "929fdf8b1db73e48f54d807c3a0c0914cedfae557dfdcc259e259eecd44134cb":
    sys.exit("Hosted Sparkle installation changed; review its integrity checks before repinning")
for name in ("Validate tagged Sparkle release configuration", "Prepare signed Sparkle appcast"):
    matches = [step for step in steps if step.startswith("name: " + name + "\n")]
    if len(matches) != 1 or steps.index(matches[0]) <= steps.index(installer):
        sys.exit(f"Expected {name} after Sparkle installation")
    paths = re.findall(r"^          SPARKLE_GENERATE_APPCAST: (.+)$", matches[0], re.M)
    if paths != ["${{ steps.hosted_sparkle.outputs.appcast }}"]:
        sys.exit(f"{name} must use the hosted Sparkle generator")
PY
require_pattern "$RELEASE_WORKFLOW" "APW-Sparkle-Critical-Update-Version" "annotated-tag security update metadata"
require_pattern "$RELEASE_WORKFLOW" "objecttype" "annotated critical-update tag validation"
require_pattern "$RELEASE_WORKFLOW" "Critical Sparkle updates require annotated release tags" "annotated critical-update tag failure"
require_pattern "$RELEASE_WORKFLOW" "--critical-update-version" "Sparkle critical update generator invocation"
require_pattern "$RELEASE_WORKFLOW" "--download-url-prefix" "Sparkle archive download URL generator invocation"
require_pattern "$RELEASE_WORKFLOW" "--release-url" "Sparkle release link generator invocation"
require_pattern "$RELEASE_WORKFLOW" "Sparkle release configuration is incomplete" "tagged release Sparkle config fail-closed gate"
require_pattern "$RELEASE_WORKFLOW" "dist/appcast\\.xml" "release appcast asset upload"
require_pattern "$RELEASE_WORKFLOW" "APW\\.app-\\$\\{\\{ github\\.ref_name \\}\\}\\.zip" "release Sparkle app archive upload"

if command -v xmllint >/dev/null 2>&1; then
  xmllint --noout "$TEMPLATE_PATH"
fi

echo "Appcast contract validation passed."
