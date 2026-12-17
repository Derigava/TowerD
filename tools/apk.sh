#!/usr/bin/env bash
# Portable Android export with project-local tools. The private key stays outside
# the checkout, including its caches, so updates use the original signer.
set -euo pipefail
cd "$(dirname "$0")/.."
cache="$PWD/tools/.cache/android"
sdk="${ANDROID_HOME:-$cache/sdk}"
if [[ ! -d "$sdk/build-tools" ]]; then sdk="$cache/sdk"; fi
bt="$(find "$sdk/build-tools" -mindepth 1 -maxdepth 1 -type d | sort -V | tail -1)"
export JAVA_HOME="${JAVA_HOME:-$(dirname "$(dirname "$(readlink -f "$(command -v javac)")")")}"
keydir="${YGG_SIGN_DIR:-$HOME/.local/share/towerd/android-signing}"
mkdir -p "$cache" dist
work="$(mktemp -d "$cache/export.XXXXXXXX")"
export XDG_DATA_HOME="$work/data" XDG_CONFIG_HOME="$work/config" XDG_CACHE_HOME="$work/cache"
mkdir -p "$XDG_CONFIG_HOME/godot" "$XDG_DATA_HOME/godot/export_templates/4.8.stable"
for mode in debug release; do
    t="$PWD/tools/.cache/templates/android_$mode.apk"
    test -s "$t" || { echo "Missing $t" >&2; exit 1; }
    ln -s "$t" "$XDG_DATA_HOME/godot/export_templates/4.8.stable/"
done
cat >"$XDG_CONFIG_HOME/godot/editor_settings-4.8.tres" <<SETTINGS
[gd_resource type="EditorSettings" format=3]
[resource]
export/android/android_sdk_path = "$sdk"
export/android/java_sdk_path = "$JAVA_HOME"
SETTINGS
echo "Export log in $work"
tools/run.sh --yggdrasil --headless --import >"$work/import.log" 2>&1
if grep -E '(SCRIPT )?ERROR:' "$work/import.log"; then exit 1; fi
tools/run.sh --yggdrasil --headless --export-release Android "$work/game.apk" >"$work/android.log" 2>&1 || { tail -30 "$work/android.log"; exit 1; }
if grep -E '(SCRIPT )?ERROR:' "$work/android.log"; then exit 1; fi
"$bt/zipalign" -P 16 -f 4 "$work/game.apk" "$work/aligned.apk"
(
    umask 077
    mkdir -p "$keydir"
    if [[ ! -f "$keydir/game.p12" && ! -f "$keydir/pass" ]]; then
        openssl rand -hex 30 >"$keydir/pass"
        "$JAVA_HOME/bin/keytool" -genkeypair -keystore "$keydir/game.p12" -alias yggdrasil -storetype PKCS12 -keyalg RSA -keysize 3072 -validity 10000 -dname "CN=Yggdrasil, O=TowerD" -storepass:file "$keydir/pass"
    fi
)
"$bt/apksigner" sign --ks "$keydir/game.p12" --ks-key-alias yggdrasil --ks-pass "file:$keydir/pass" --out "$work/signed.apk" "$work/aligned.apk"
"$bt/apksigner" verify --verbose "$work/signed.apk"
"$bt/zipalign" -P 16 -c 4 "$work/signed.apk"
"$bt/aapt" dump badging "$work/signed.apk" >"$work/manifest.txt"
grep -E '^(package:|sdkVersion:|targetSdkVersion:|native-code:|launchable-activity:)' "$work/manifest.txt"
grep -q "org.towerd.yggdrasil" "$work/manifest.txt"
unzip -Z1 "$work/signed.apk" >"$work/contents.txt"
for asset in factions.png canopy.ogg warden.ogg ash_seal.svg scars.png strike_tentacles.wav skill_roots.wav choir_fiy.wav choir_brrgb.wav world_roots.wav; do
    grep -Fq "/$asset-" "$work/contents.txt" || { echo "Missing asset $asset" >&2; exit 1; }
done
python3 tools/check_apk_assets.py "$work/signed.apk"
mv "$work/signed.apk" dist/Yggdrasil-Android.apk
rm -f "$work/game.apk" "$work/aligned.apk" "$work/signed.apk.idsig"
(cd dist && sha256sum Yggdrasil-Android.apk > Yggdrasil-Android.apk.sha256 && sha256sum -c Yggdrasil-Android.apk.sha256)
