#!/bin/bash
# Points the Homebrew cask at a published release: its version and the checksum of its disk image.
#
#   scripts/update-homebrew-tap.sh <version> <Tawny.dmg> <cask file>
#
# Only edits the file. .github/workflows/homebrew.yml downloads the disk image, commits and pushes.
set -euo pipefail

if [ $# -ne 3 ]; then
  echo "usage: $0 <version> <Tawny.dmg> <cask file>" >&2
  exit 64
fi
version=$1 dmg=$2 cask=$3

if ! [[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  echo "error: \"$version\" isn't a version like 1.2.3" >&2
  exit 1
fi
[ -s "$dmg" ] || { echo "error: no disk image at $dmg" >&2; exit 1; }
sha=$(shasum -a 256 "$dmg" | cut -d' ' -f1)

edited=$(mktemp)
trap 'rm -f "$edited"' EXIT
sed -E -e "s/^  version \"[^\"]*\"$/  version \"$version\"/" -e "s/^  sha256 \"[^\"]*\"$/  sha256 \"$sha\"/" "$cask" > "$edited"

# The cask was reformatted if these lines aren't there: stop rather than push something half done.
for line in "  version \"$version\"" "  sha256 \"$sha\""; do
  if [ "$(grep -cxF -- "$line" "$edited")" != 1 ]; then
    echo "error: couldn't set this line in $cask: $line" >&2
    exit 1
  fi
done
cat "$edited" > "$cask"
echo "tawny $version, sha256 $sha"
