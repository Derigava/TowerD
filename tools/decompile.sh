#!/usr/bin/env bash
#
# decompile.sh - reproducible decompilation / asset export for Onslaught 2 (AS2).
#
# Pins JPEXS Free Flash Decompiler 26.6.0 into tools/.cache/ffdec (downloaded
# on first use) and exports the SWF into reference/:
#
#   reference/as2                     ActionScript 2 source (auto-deobfuscated)
#   reference/assets/sprites_gif      animated sprites (sprite:gif)
#   reference/assets/sprites_png      sprites (sprite:png, cropped frames)
#   reference/assets/shapes_svg       vector shapes (shape:svg)
#   reference/assets/sounds           sounds (sounds:mp3_wav)
#   reference/assets/fonts            embedded fonts (font:ttf)
#   reference/assets/images           bitmaps (image:png_gif_jpeg)
#   reference/assets/frames_png       main timeline frames (frame:png)
#   reference/assets/buttons_png      buttons (button:png)
#   reference/assets/symbols.csv      SymbolClass / linkage names
#
# Usage:
#   ./tools/decompile.sh                 # export scripts if missing + all assets
#   ./tools/decompile.sh --scripts-only  # regenerate reference/as2 only
#   ./tools/decompile.sh --assets-only   # (re)export assets only
#   ./tools/decompile.sh --force         # delete and regenerate everything
#
# Existing non-empty output directories are skipped unless --force is given.
# reference/as2 is never deleted unless script regeneration is requested
# (--scripts-only or --force), because it is expensive and tracked as a
# reference artefact.
#
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
SWF="${ROOT}/Onslaught2.1_playr.swf"
CACHE_DIR="${ROOT}/tools/.cache"
FFDEC_DIR="${CACHE_DIR}/ffdec"
FFDEC_JAR="${FFDEC_DIR}/ffdec-cli.jar"
FFDEC_VERSION="26.6.0"
FFDEC_ZIP="ffdec_${FFDEC_VERSION}.zip"
FFDEC_URL="https://github.com/jindrapetrik/jpexs-decompiler/releases/download/version${FFDEC_VERSION}/${FFDEC_ZIP}"

REF_DIR="${ROOT}/reference"
AS2_DIR="${REF_DIR}/as2"
ASSETS_DIR="${REF_DIR}/assets"

SCRIPTS_ONLY=0
ASSETS_ONLY=0
FORCE=0

log() { printf '[decompile] %s\n' "$*"; }
die() { printf '[decompile] error: %s\n' "$*" >&2; exit 1; }

usage() {
    awk 'NR > 1 { if ($0 !~ /^#/) exit; sub(/^# ?/, ""); print }' "${BASH_SOURCE[0]}"
}

for arg in "$@"; do
    case "$arg" in
        --scripts-only) SCRIPTS_ONLY=1 ;;
        --assets-only)  ASSETS_ONLY=1 ;;
        --force|-f)     FORCE=1 ;;
        -h|--help)      usage; exit 0 ;;
        *) die "unknown argument: $arg (try --help)" ;;
    esac
done

if [[ $SCRIPTS_ONLY -eq 1 && $ASSETS_ONLY -eq 1 ]]; then
    die "--scripts-only and --assets-only are mutually exclusive"
fi

[[ -f "$SWF" ]] || die "SWF not found: $SWF"
command -v java >/dev/null 2>&1 || die "java not found (Java 21 required for FFDec)"

# ---------------------------------------------------------------------------
# Ensure pinned FFDec
# ---------------------------------------------------------------------------
download_ffdec() {
    mkdir -p "$CACHE_DIR"
    local tmp
    tmp="$(mktemp -d "${CACHE_DIR}/ffdec-download.XXXXXX")"
    log "downloading FFDec ${FFDEC_VERSION} from ${FFDEC_URL}"
    if command -v curl >/dev/null 2>&1; then
        curl -fL --retry 3 --connect-timeout 30 -o "${tmp}/${FFDEC_ZIP}" "$FFDEC_URL"
    elif command -v wget >/dev/null 2>&1; then
        wget -O "${tmp}/${FFDEC_ZIP}" "$FFDEC_URL"
    else
        die "neither curl nor wget is available to download FFDec"
    fi
    log "extracting ${FFDEC_ZIP}"
    command -v unzip >/dev/null 2>&1 || die "unzip not found (required to install FFDec)"
    unzip -q "${tmp}/${FFDEC_ZIP}" -d "$tmp/extract"
    local jar
    jar="$(find "$tmp/extract" -name ffdec-cli.jar -print -quit)"
    [[ -n "$jar" ]] || die "ffdec-cli.jar not found in downloaded archive"
    rm -rf "$FFDEC_DIR"
    mkdir -p "$FFDEC_DIR"
    # Copy the contents of the directory containing ffdec-cli.jar.
    cp -a "$(dirname "$jar")/." "$FFDEC_DIR/"
    rm -rf "$tmp"
    [[ -f "$FFDEC_JAR" ]] || die "failed to install FFDec into ${FFDEC_DIR}"
}

ensure_ffdec() {
    if [[ -f "$FFDEC_JAR" ]]; then
        log "using cached FFDec at ${FFDEC_DIR}"
        return
    fi
    download_ffdec
}

# ---------------------------------------------------------------------------
# Export helpers
# ---------------------------------------------------------------------------
FFDEC_BASE_ARGS=(
    java -jar "$FFDEC_JAR"
    -config "autoDeobfuscate=true,autoDeobfuscateIdentifiers=true"
    -onerror ignore
)

count_files() {
    local dir="$1"
    [[ -d "$dir" ]] || { echo 0; return; }
    find "$dir" -type f | wc -l | tr -d ' '
}

dir_has_files() {
    local dir="$1"
    [[ -d "$dir" ]] && [[ -n "$(find "$dir" -type f -print -quit 2>/dev/null)" ]]
}

# export_items <itemtypes> <outdir> [format]
export_items() {
    local items="$1"
    local out="$2"
    local format="${3:-}"
    local label
    label="$(basename "$out")"

    if dir_has_files "$out"; then
        if [[ $FORCE -eq 0 ]]; then
            log "skip ${label}: already populated ($(count_files "$out") files)"
            return 0
        fi
        log "removing ${label} (--force)"
        rm -rf "$out"
    fi
    mkdir -p "$out"

    local args=("${FFDEC_BASE_ARGS[@]}")
    if [[ -n "$format" ]]; then
        args+=(-format "$format")
    fi
    args+=(-export "$items" "$out" "$SWF")

    local start=$SECONDS
    log "exporting ${items} -> ${out#"$ROOT"/}"
    "${args[@]}"
    log "exported ${label}: $(count_files "$out") files in $((SECONDS - start))s"
}

export_scripts() {
    if dir_has_files "$AS2_DIR"; then
        if [[ $FORCE -eq 0 && $SCRIPTS_ONLY -eq 0 ]]; then
            log "skip as2: already populated ($(count_files "$AS2_DIR") files)"
            return 0
        fi
        log "regenerating reference/as2"
        rm -rf "$AS2_DIR"
    fi
    mkdir -p "$AS2_DIR"
    local start=$SECONDS
    log "exporting script -> reference/as2"
    "${FFDEC_BASE_ARGS[@]}" -export script "$AS2_DIR" "$SWF"
    # FFDec CLI always writes scripts into an extra "scripts/" subfolder,
    # whereas the established reference layout is flat. Flatten it.
    if [[ -d "$AS2_DIR/scripts" ]]; then
        log "flattening FFDec scripts/ subfolder"
        find "$AS2_DIR/scripts" -mindepth 1 -maxdepth 1 \
            -exec mv -t "$AS2_DIR" -- {} +
        rmdir "$AS2_DIR/scripts"
    fi
    log "exported as2: $(count_files "$AS2_DIR") files in $((SECONDS - start))s"
}

export_assets() {
    mkdir -p "$ASSETS_DIR"
    export_items sprite       "${ASSETS_DIR}/sprites_gif" "sprite:gif"
    export_items sprite       "${ASSETS_DIR}/sprites_png" "sprite:png"
    export_items shape        "${ASSETS_DIR}/shapes_svg"  "shape:svg"
    export_items sound        "${ASSETS_DIR}/sounds"      "sound:mp3_wav"
    export_items font         "${ASSETS_DIR}/fonts"       "font:ttf"
    export_items image        "${ASSETS_DIR}/images"      "image:png_gif_jpeg"
    export_items frame        "${ASSETS_DIR}/frames_png"  "frame:png"
    export_items button       "${ASSETS_DIR}/buttons_png" "button:png"

    # SymbolClass CSV goes directly into reference/assets/symbols.csv.
    local csv="${ASSETS_DIR}/symbols.csv"
    if [[ -f "$csv" && $FORCE -eq 0 ]]; then
        log "skip symbols.csv: already exists"
    else
        rm -f "$csv"
        log "exporting symbolClass -> reference/assets/symbols.csv"
        "${FFDEC_BASE_ARGS[@]}" -export symbolClass "$ASSETS_DIR" "$SWF"
        [[ -f "$csv" ]] || die "symbols.csv was not produced"
        log "exported symbols.csv: $(wc -l < "$csv" | tr -d ' ') entries"
    fi
}

# ---------------------------------------------------------------------------
# Main
# ---------------------------------------------------------------------------
ensure_ffdec

if [[ $ASSETS_ONLY -eq 0 ]]; then
    export_scripts
fi
if [[ $SCRIPTS_ONLY -eq 0 ]]; then
    export_assets
fi

log "done"
