#!/bin/sh
set -eu

REPO_RAW_BASE="${CLIPPY_RAW_BASE:-https://raw.githubusercontent.com/0xProgress/clippy/main}"
INSTALL_DIR="${CLIPPY_INSTALL_DIR:-$HOME/.local/bin}"
DEST="$INSTALL_DIR/clippy"
BACKUP="$INSTALL_DIR/.clippy.prev"
EXPECTED_SHA256="${CLIPPY_SHA256:-}"

fail() {
    echo "clippy installer: error: $*" >&2
    exit 1
}

need_cmd() {
    command -v "$1" >/dev/null 2>&1 || fail "missing required command '$1'"
}

sha256_file() {
    if command -v sha256sum >/dev/null 2>&1; then
        sha256sum "$1" | awk '{print $1}'
    elif command -v shasum >/dev/null 2>&1; then
        shasum -a 256 "$1" | awk '{print $1}'
    else
        return 1
    fi
}

rollback() {
    if [ -e "$BACKUP" ]; then
        echo "clippy installer: rolling back to previous clippy binary..." >&2
        mv -f "$BACKUP" "$DEST" 2>/dev/null || true
    fi
}

if [ "${1:-}" = "--rollback" ]; then
    [ -e "$BACKUP" ] || fail "no backup found at $BACKUP"
    mv -f "$BACKUP" "$DEST"
    chmod 0755 "$DEST"
    echo "clippy installer: restored previous version to $DEST"
    exit 0
fi

if [ "${1:-}" = "--uninstall" ]; then
    rm -f "$DEST" "$BACKUP"
    echo "clippy installer: removed $DEST (and backup if present)"
    exit 0
fi

need_cmd curl
mkdir -p "$INSTALL_DIR"

tmp="$(mktemp "$INSTALL_DIR/.clippy.tmp.XXXXXX")"
had_existing=0
installed_new=0

cleanup() {
    rm -f "$tmp"
    if [ "$installed_new" -eq 0 ] && [ "$had_existing" -eq 1 ] && [ -e "$BACKUP" ] && [ ! -e "$DEST" ]; then
        rollback
    fi
}
trap cleanup EXIT INT TERM

echo "clippy installer: downloading clippy.sh..."
curl -fsSL --retry 2 --connect-timeout 10 "$REPO_RAW_BASE/clippy.sh" -o "$tmp" || fail "download failed"
[ -s "$tmp" ] || fail "downloaded file is empty"

if [ -n "$EXPECTED_SHA256" ]; then
    actual_sha="$(sha256_file "$tmp")" || fail "no sha256 tool available to verify CLIPPY_SHA256"
    [ "$actual_sha" = "$EXPECTED_SHA256" ] || fail "checksum mismatch (expected $EXPECTED_SHA256, got $actual_sha)"
fi

if command -v bash >/dev/null 2>&1; then
    bash -n "$tmp" || fail "downloaded script failed bash syntax check"
fi

chmod 0755 "$tmp"

if [ -e "$DEST" ]; then
    had_existing=1
    cp -p "$DEST" "$BACKUP" || fail "could not back up existing $DEST"
fi

mv -f "$tmp" "$DEST" || {
    rollback
    fail "failed to install to $DEST"
}
installed_new=1
rm -f "$BACKUP"

echo "clippy installer: installed to $DEST"