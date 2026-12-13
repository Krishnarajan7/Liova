#!/usr/bin/env bash
# Installs the exact SwiftFormat and SwiftLint versions the code is formatted with.
#
# GitHub's macOS images come with their own SwiftFormat, and `brew install` keeps it: when
# the image moved to a newer one, CI flagged formatting in files nobody had touched. Pinned
# here (and checked against their checksums), a runner update can't change the rules.
# To move to a newer version, update it on your Mac too, run `make format`, and change
# the version and checksum below in the same pull request.
set -euo pipefail

SWIFTFORMAT_VERSION=0.64.0
SWIFTFORMAT_SHA256=95ea62625d0b898a7af870293311ae6f09e4a3147ecd900593687e4b9ab2fd98
SWIFTLINT_VERSION=0.65.1
SWIFTLINT_SHA256=c1e429b0599cf1b516f369a2d9ec04eaf0e436f3c12b637df8851fa52ff694d0

bin="${RUNNER_TEMP:-$(mktemp -d)}/lint-tools"
mkdir -p "$bin"

fetch() { # url sha256 zip-member
    local zip="$bin/$(basename "$1")"
    curl -fsSL --retry 3 -o "$zip" "$1"
    echo "$2  $zip" | shasum -a 256 -c - > /dev/null
    unzip -oq "$zip" "$3" -d "$bin"
    rm "$zip"
}

fetch "https://github.com/nicklockwood/SwiftFormat/releases/download/$SWIFTFORMAT_VERSION/swiftformat.zip" \
    "$SWIFTFORMAT_SHA256" swiftformat
fetch "https://github.com/realm/SwiftLint/releases/download/$SWIFTLINT_VERSION/portable_swiftlint.zip" \
    "$SWIFTLINT_SHA256" swiftlint
chmod +x "$bin/swiftformat" "$bin/swiftlint"

# Ahead of the image's own copies for every later step.
if [ -n "${GITHUB_PATH:-}" ]; then
    echo "$bin" >> "$GITHUB_PATH"
fi
echo "SwiftFormat $("$bin/swiftformat" --version), SwiftLint $("$bin/swiftlint" version)"
