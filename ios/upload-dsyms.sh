#!/bin/bash
# Uploads dSYM DWARF files to Upwatch so crash stack traces show function, file and line.
#
# As an Xcode "Run Script" build phase (after "Embed Frameworks"):
#
#     export UPWATCH_DSN="https://<key>@ingest.example.com/<project-id>"   # same DSN as the app
#     # UPWATCH_AUTH_TOKEN (upload token uwt_…) comes from the CI environment; never commit it.
#     "${SRCROOT}/scripts/upload-dsyms.sh"
#
#   The script is released in upwatch-dist as ios/upload-dsyms.sh: save it in the app's project
#   (here scripts/upload-dsyms.sh) and make it executable.
#
#   Add "${DWARF_DSYM_FOLDER_PATH}/${DWARF_DSYM_FILE_NAME}/Contents/Resources/DWARF/${EXECUTABLE_NAME}"
#   to the phase's Input Files, so Xcode runs it after the dSYM exists. Needs
#   DEBUG_INFORMATION_FORMAT = dwarf-with-dsym (the default for Release).
#
# From the command line (e.g. for an archive):
#
#     UPWATCH_DSN=… UPWATCH_AUTH_TOKEN=… upload-dsyms.sh [--release <release>] <path>…
#
#   <path> is a .dSYM bundle, a folder containing .dSYM bundles (e.g. MyApp.xcarchive/dSYMs),
#   or a DWARF file.
#
# Environment:
#   UPWATCH_DSN            required
#   UPWATCH_AUTH_TOKEN     required (upload token with dsyms:write)
#   UPWATCH_RELEASE        optional; in Xcode it defaults to {bundle id}@{version}+{build}
#   UPWATCH_FAIL_ON_ERROR  1 = fail the build when an upload fails (default: warn only)
#   UPWATCH_SKIP           1 = do nothing
#
# Universal files are split per architecture. Each architecture is uploaded once per debug ID; files
# the server already has are skipped.

set -o pipefail

VERSION="0.2.2"
SDK_HEADER="upwatch.xcode/${VERSION}"

log() { echo "upwatch: $*"; }

FAILED=0
fail() {
    if [ -n "${XCODE_VERSION_ACTUAL:-}" ]; then
        if [ "${UPWATCH_FAIL_ON_ERROR:-0}" = "1" ]; then echo "error: upwatch: $*"; else echo "warning: upwatch: $*"; fi
    else
        echo "upwatch: error: $*" >&2
    fi
    FAILED=1
}

finish() {
    if [ "$FAILED" = "1" ] && { [ "${UPWATCH_FAIL_ON_ERROR:-0}" = "1" ] || [ -z "${XCODE_VERSION_ACTUAL:-}" ]; }; then
        exit 1
    fi
    exit 0
}

if [ "${UPWATCH_SKIP:-0}" = "1" ]; then log "UPWATCH_SKIP=1, skipping"; exit 0; fi

RELEASE="${UPWATCH_RELEASE:-}"
PATHS=()
while [ $# -gt 0 ]; do
    case "$1" in
        --release) RELEASE="${2:-}"; shift 2 ;;
        -h|--help) sed -n '2,32p' "$0" | sed 's/^# \{0,1\}//'; exit 0 ;;
        *) PATHS+=("$1"); shift ;;
    esac
done

# Inside an Xcode build phase.
if [ ${#PATHS[@]} -eq 0 ] && [ -n "${DWARF_DSYM_FOLDER_PATH:-}" ]; then
    if [ "${DEBUG_INFORMATION_FORMAT:-}" != "dwarf-with-dsym" ]; then
        log "DEBUG_INFORMATION_FORMAT is not dwarf-with-dsym; no dSYM to upload"
        exit 0
    fi
    PATHS=("${DWARF_DSYM_FOLDER_PATH}")
    if [ -z "$RELEASE" ] && [ -n "${PRODUCT_BUNDLE_IDENTIFIER:-}" ] && [ -n "${MARKETING_VERSION:-}" ]; then
        RELEASE="${PRODUCT_BUNDLE_IDENTIFIER}@${MARKETING_VERSION}"
        if [ -n "${CURRENT_PROJECT_VERSION:-}" ]; then RELEASE="${RELEASE}+${CURRENT_PROJECT_VERSION}"; fi
    fi
fi

if [ ${#PATHS[@]} -eq 0 ]; then fail "no dSYM path given"; finish; fi
if [ -z "${UPWATCH_DSN:-}" ]; then fail "UPWATCH_DSN is not set"; finish; fi
if [ -z "${UPWATCH_AUTH_TOKEN:-}" ]; then fail "UPWATCH_AUTH_TOKEN is not set"; finish; fi

# https://{key}@{host}[:port][/prefix]/{project_id}
if [[ ! "$UPWATCH_DSN" =~ ^(https?)://[0-9a-f]{32}@([^/]+)(/.*)?/([0-9a-f-]{36})/?$ ]]; then
    fail "UPWATCH_DSN is not a valid DSN"
    finish
fi
BASE_URL="${BASH_REMATCH[1]}://${BASH_REMATCH[2]}${BASH_REMATCH[3]}"
PROJECT_ID="${BASH_REMATCH[4]}"
# The upload token is a secret: https only, or plain http to this machine (the mock server).
if [ "${BASH_REMATCH[1]}" = "http" ] && [[ ! "${BASH_REMATCH[2]}" =~ ^(localhost|127\.[0-9.]+|\[::1\])(:[0-9]+)?$ ]] \
    && [ "${UPWATCH_ALLOW_INSECURE_UPLOAD:-}" != "1" ]; then
    fail "UPWATCH_DSN must use https: the upload token would be sent unencrypted (set UPWATCH_ALLOW_INSECURE_UPLOAD=1 to override)"
    finish
fi
# The token goes into a curl config file: no quotes, backslashes or line breaks.
if [[ ! "$UPWATCH_AUTH_TOKEN" =~ ^[A-Za-z0-9._~+/=-]+$ ]]; then
    fail "UPWATCH_AUTH_TOKEN has invalid characters"
    finish
fi
ENDPOINT="${BASE_URL}/ingest/v1/projects/${PROJECT_ID}/dsyms"

TMP=$(mktemp -d "${TMPDIR:-/tmp}/upwatch-dsym.XXXXXX") || { fail "cannot create a temporary directory"; finish; }
trap 'rm -rf "$TMP"' EXIT

# Writes the auth header to a curl config file, so the token is not visible in `ps`.
CURL_CONFIG="$TMP/curl.conf"
printf 'header = "Authorization: Bearer %s"\n' "$UPWATCH_AUTH_TOKEN" > "$CURL_CONFIG"
chmod 600 "$CURL_CONFIG"

UPLOADED=0
SKIPPED=0

upload_one() { # <single-arch DWARF file> <debug id> <arch> <code file>
    local file="$1" debug_id="$2" arch="$3" code_file="$4"
    local status
    status=$(curl -sS -o /dev/null -w '%{http_code}' --max-time 30 -K "$CURL_CONFIG" \
        -H "X-Upwatch-Sdk: ${SDK_HEADER}" "${ENDPOINT}/${debug_id}") || status="000"
    if [ "$status" = "200" ]; then
        SKIPPED=$((SKIPPED + 1))
        return
    fi
    local sha
    sha=$(shasum -a 256 "$file" | cut -d' ' -f1)
    gzip -c "$file" > "$TMP/body.gz" || { fail "gzip failed for $code_file ($arch)"; return; }
    local headers=(-H "Content-Type: application/octet-stream" -H "Content-Encoding: gzip"
        -H "X-Upwatch-Sdk: ${SDK_HEADER}" -H "X-Upwatch-Dsym-Sha256: ${sha}"
        -H "X-Upwatch-Code-File: ${code_file}" -H "X-Upwatch-Arch: ${arch}")
    if [ -n "$RELEASE" ]; then headers+=(-H "X-Upwatch-Release: ${RELEASE}"); fi
    status=$(curl -sS -o "$TMP/response" -w '%{http_code}' --max-time 600 -X PUT -K "$CURL_CONFIG" \
        "${headers[@]}" --data-binary @"$TMP/body.gz" "${ENDPOINT}/${debug_id}") || status="000"
    case "$status" in
        200|201)
            UPLOADED=$((UPLOADED + 1))
            log "uploaded $code_file ($arch) $debug_id" ;;
        409) fail "$code_file ($arch) $debug_id: the server has a different file for this debug ID" ;;
        *) fail "$code_file ($arch) $debug_id: HTTP $status $(head -c 300 "$TMP/response" 2>/dev/null | LC_ALL=C tr -cd '[:print:]')" ;;
    esac
}

# Is the file a universal binary? Also true with a single architecture: Flutter's App.framework.dSYM.
is_universal() { # <file>
    case "$(head -c 4 "$1" | od -An -tx1 | tr -d ' \n')" in
        cafebabe|cafebabf) return 0 ;;
        *) return 1 ;;
    esac
}

upload_dwarf() { # <DWARF file>
    local dwarf="$1"
    local code_file
    code_file=$(basename "$dwarf")
    local lines
    lines=$(dwarfdump --uuid "$dwarf" 2>/dev/null) || { fail "not a DWARF file: $dwarf"; return; }
    local universal=0
    if is_universal "$dwarf"; then universal=1; fi
    while read -r _ uuid arch _; do
        [ -n "$uuid" ] || continue
        arch="${arch#(}"; arch="${arch%)}"
        local debug_id
        debug_id=$(echo "$uuid" | tr 'A-F' 'a-f')
        local file="$dwarf"
        if [ "$universal" = "1" ]; then
            file="$TMP/$code_file.$arch"
            lipo -thin "$arch" "$dwarf" -output "$file" 2>/dev/null || { fail "lipo failed for $code_file ($arch)"; continue; }
        fi
        upload_one "$file" "$debug_id" "$arch" "$code_file"
        if [ "$file" != "$dwarf" ]; then rm -f "$file"; fi
    done < <(printf '%s\n' "$lines" | grep '^UUID:')
}

for path in "${PATHS[@]}"; do
    if [ -f "$path" ]; then
        upload_dwarf "$path"
    elif [ -d "$path" ]; then
        found=0
        while IFS= read -r -d '' dwarf; do
            found=1
            upload_dwarf "$dwarf"
        done < <(find "$path" -path '*.dSYM/Contents/Resources/DWARF/*' -type f -print0)
        if [ "$found" = "0" ]; then log "no dSYM found in $path"; fi
    else
        fail "not found: $path"
    fi
done

log "$UPLOADED uploaded, $SKIPPED already on the server"
finish
