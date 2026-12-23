#!/usr/bin/env bash
# clippy — copy every text file in a folder (recursively, .gitignore-aware)
# to the clipboard as one neatly styled Markdown document.

set -euo pipefail

usage() {
    cat <<'EOF'
Usage: clippy [options] [directory]

Options:
  -v, --verbose          Print skipped files and reasons (plus backend info)
      --include-ignored  Include files ignored by .gitignore / git exclude
      --stdout           Print Markdown to stdout instead of the clipboard
  -h, --help             Show this help message
EOF
}

verbose=0
include_ignored=0
to_stdout=0
target=""

while [[ $# -gt 0 ]]; do
    case "$1" in
        -v|--verbose) verbose=1 ;;
        --include-ignored) include_ignored=1 ;;
        --stdout) to_stdout=1 ;;
        -h|--help) usage; exit 0 ;;
        -*)
            echo "clippy: unknown option '$1' (try --help)" >&2
            exit 2
            ;;
        *)
            if [[ -n "$target" ]]; then
                echo "clippy: unexpected argument '$1'" >&2
                exit 2
            fi
            target="$1"
            ;;
    esac
    shift
done

target="${target:-.}"
if [[ ! -d "$target" ]]; then
    echo "clippy: '$target' is not a directory" >&2
    exit 1
fi
target="$(cd "$target" && pwd)"

copy_cmd=()
backend_name="stdout"
if (( to_stdout == 0 )); then
    if command -v wl-copy >/dev/null 2>&1 && [[ -n "${WAYLAND_DISPLAY:-}" ]]; then
        copy_cmd=(wl-copy)
        backend_name="wl-copy"
    elif command -v xclip >/dev/null 2>&1; then
        copy_cmd=(xclip -selection clipboard)
        backend_name="xclip"
    elif command -v xsel >/dev/null 2>&1; then
        copy_cmd=(xsel --clipboard --input)
        backend_name="xsel"
    else
        echo "clippy: no clipboard tool found (install xclip, xsel, or wl-copy, or use --stdout)" >&2
        exit 1
    fi
fi

is_git_repo=0
if git -C "$target" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
    is_git_repo=1
fi

list_files() {
    if (( is_git_repo == 1 )); then
        if (( include_ignored == 1 )); then
            git -C "$target" ls-files -z --cached --others
        else
            git -C "$target" ls-files -z --cached --others --exclude-standard
        fi
    else
        (
            cd "$target"
            find . -type f -not -path './.git/*' -print0 | sed -z 's|^\./||'
        )
    fi
}

fence_for_content() {
    local content="$1"
    local max_run=0 run=0 i ch
    for (( i=0; i<${#content}; i++ )); do
        ch="${content:i:1}"
        if [[ "$ch" == '`' ]]; then
            run=$((run + 1))
            if (( run > max_run )); then
                max_run=$run
            fi
        else
            run=0
        fi
    done
    local fence_len=$(( max_run >= 3 ? max_run + 1 : 3 ))
    printf '%*s' "$fence_len" '' | tr ' ' '`'
}

tmp="$(mktemp)"
trap 'rm -f "$tmp"' EXIT

count=0
skipped_binary=0
skipped_empty=0
skipped_ignored=0
toc=""
body=""

if (( include_ignored == 1 && is_git_repo == 1 )); then
    echo "clippy: warning: --include-ignored enabled; ignored files may be included" >&2
fi

while IFS= read -r -d '' rel; do
    path="$target/$rel"
    [[ -f "$path" ]] || continue
    [[ "$rel" == .git/* || "$rel" == */.git/* ]] && continue

    if [[ ! -s "$path" ]]; then
        skipped_empty=$((skipped_empty + 1))
        (( verbose == 1 )) && echo "clippy: skip empty: $rel" >&2
        continue
    fi

    if ! grep -Iq . "$path" 2>/dev/null; then
        skipped_binary=$((skipped_binary + 1))
        (( verbose == 1 )) && echo "clippy: skip binary: $rel" >&2
        continue
    fi

    content="$(cat "$path")"
    fence="$(fence_for_content "$content")"

    lang="${rel##*.}"
    [[ "$lang" == "$rel" ]] && lang=""
    anchor="$(printf '%s' "$rel" | tr '[:upper:]' '[:lower:]' | sed -E 's/[^a-z0-9]+/-/g; s/^-|-$//g')"

    toc+="- [\`${rel}\`](#${anchor})"$'\n'
    body+="---"$'\n\n'
    body+="## <a id=\"${anchor}\"></a>\`${rel}\`"$'\n\n'
    body+="${fence}${lang}"$'\n'
    body+="${content}"$'\n'
    body+="${fence}"$'\n\n'
    count=$((count + 1))
done < <(list_files)

if (( is_git_repo == 1 && include_ignored == 0 )); then
    # Count ignored files visible on disk (excluding .git) for an honest summary.
    while IFS= read -r -d '' ignored_rel; do
        [[ "$ignored_rel" == .git/* || "$ignored_rel" == */.git/* ]] && continue
        skipped_ignored=$((skipped_ignored + 1))
        (( verbose == 1 )) && echo "clippy: skip ignored: $ignored_rel" >&2
    done < <(git -C "$target" ls-files -z --others --ignored --exclude-standard)
fi

if (( count == 0 )); then
    echo "clippy: no text files found in '$target' (ignored=$skipped_ignored, binary=$skipped_binary, empty=$skipped_empty)" >&2
    exit 1
fi

{
    printf '# %s\n\n' "$(basename "$target")"
    printf '> **%d** file(s) · copied %s · from `%s`\n\n' \
        "$count" "$(date '+%Y-%m-%d %H:%M')" "$target"
    printf '## Contents\n\n%s\n' "$toc"
    printf '%s' "$body"
} > "$tmp"

if (( to_stdout == 1 )); then
    cat "$tmp"
else
    "${copy_cmd[@]}" < "$tmp"
fi

summary="clippy: copied $count file(s) from '$target'"
if (( to_stdout == 0 )); then
    summary="$summary to clipboard ($backend_name)"
fi
if (( skipped_ignored + skipped_binary + skipped_empty > 0 )); then
    summary="$summary · skipped: ignored=$skipped_ignored, binary=$skipped_binary, empty=$skipped_empty"
fi
echo "$summary."
