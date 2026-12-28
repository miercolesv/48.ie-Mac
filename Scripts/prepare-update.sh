#!/bin/sh
set -eu

app=${1:?Pass the path to the exported and notarized My48 app}
tools=${2:?Pass the path to the Sparkle distribution bin directory}
plist="$app/Contents/Info.plist"
version=$(/usr/bin/plutil -extract CFBundleShortVersionString raw "$plist")
build=$(/usr/bin/plutil -extract CFBundleVersion raw "$plist")
case "$version-$build" in
    *[!0-9.-]*) echo "Expected numeric version and build numbers." >&2; exit 1 ;;
esac
root=$(cd "$(dirname "$0")/.." && pwd)
if [ -e "$app/Contents/Resources/My48AppKey.txt" ] || [ -e "$root/48.ie/LocalConfiguration.swift" ]; then
    echo "Remove the local client key from the release build before distribution." >&2
    exit 1
fi
/usr/bin/codesign --verify --deep --strict "$app"
# Hardened runtime rejects ad hoc libraries even when both signatures verify.
team_id() {
    /usr/bin/codesign -dv "$1" 2>&1 | /usr/bin/sed -n 's/^TeamIdentifier=//p'
}
team=$(team_id "$app")
sparkle_team=$(team_id "$app/Contents/Frameworks/Sparkle.framework")
if [ -z "$team" ] || [ "$team" = "not set" ] || [ "$team" != "$sparkle_team" ]; then
    echo "My48 and Sparkle need the same nonempty signing Team ID. Export with Developer ID." >&2
    exit 1
fi
if ! /usr/bin/codesign -dv "$app" 2>&1 | /usr/bin/grep -q '^Authority=Developer ID Application:'; then
    echo "Export My48 with Developer ID Application before distributing it." >&2
    exit 1
fi
/usr/sbin/spctl --assess --type execute "$app"
public=$(/usr/bin/plutil -extract SUPublicEDKey raw "$plist")
if [ "$("$tools/generate_keys" --account My48 -p)" != "$public" ]; then
    echo "The update signing key does not match the app." >&2
    exit 1
fi
tag="v$version-$build"
out="$PWD/Updates/$tag"
mkdir -p "$PWD/Updates"
mkdir "$out"
/usr/bin/ditto -c -k --keepParent "$app" "$out/My48-$build.zip"
"$tools/generate_appcast" --account My48 \
    --download-url-prefix "https://github.com/miercolesv/48.ie-Mac/releases/download/$tag/" "$out"
echo "Prepared $out for GitHub release $tag. Nothing has been published."
