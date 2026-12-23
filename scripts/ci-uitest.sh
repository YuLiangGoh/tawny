#!/bin/bash
# Runs one group of the UI tests, so CI can run the groups at the same time (.github/workflows/uitest.yml).
#   scripts/ci-uitest.sh changes|overview|settings|rest [--list]
# "rest" is every class that isn't named below, so a new test class always runs. --list only prints the arguments.
set -euo pipefail

changes="ChangesUITests CommitDetailUITests DiffLayoutUITests SidePanelUITests UndoAndDeleteUITests"
overview="OverviewUITests PopoverUITests GroupsUITests KeyboardUITests IncomingUITests"
settings="SettingsUITests SSHSetupUITests SuggestMessageUITests PRStatusUITests"

cd "$(dirname "$0")/.."

# A renamed class would otherwise drop out of its group without a word.
for class in $changes $overview $settings; do
  if ! grep -q "class $class:" TawnyUITests/*.swift; then
    echo "error: $class is listed in scripts/ci-uitest.sh but isn't in TawnyUITests" >&2
    exit 1
  fi
done

flag="-only-testing"
case "${1:-}" in
  changes) classes=$changes ;;
  overview) classes=$overview ;;
  settings) classes=$settings ;;
  rest) flag="-skip-testing" classes="$changes $overview $settings" ;;
  *) echo "usage: $0 changes|overview|settings|rest [--list]" >&2; exit 2 ;;
esac

args=()
for class in $classes; do args+=("$flag:TawnyUITests/$class"); done

if [ "${2:-}" = "--list" ]; then
  printf '%s\n' "${args[@]}"
  exit 0
fi

# If the app stops answering a test, say what it was doing.
mkdir -p build
log="build/uitest-$1.log"
: > "$log"
(
  until grep -qE "Checking existence of .*\(retry 1\)$" "$log"; do sleep 2; done
  echo "=== Tawny isn't answering. What it's doing:"
  sudo -n sample Tawny 3 -mayDie 2>/dev/null | sed -n '/Call graph/,/Total number/p' | head -150
) &
watcher=$!
trap 'kill "$watcher" 2>/dev/null || true' EXIT

xcodebuild -project Tawny.xcodeproj -scheme Tawny -destination 'platform=macOS' -derivedDataPath build \
  -resultBundlePath "build/uitest-$1.xcresult" "${args[@]}" test 2>&1 | tee "$log"
