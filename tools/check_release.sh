#!/bin/bash
# Fails if a built .love contains development-only code (src/dev/: the F1 dev chat).
# Called by every build script right after the .love is zipped. Usage: tools/check_release.sh FILE.love
set -e
LOVE="$1"
if [ ! -f "$LOVE" ]; then echo "check_release: no such file $LOVE"; exit 1; fi
if unzip -Z1 "$LOVE" | grep -E '(^|/)src/dev/|devchat|devnotes' >/dev/null; then
  echo "check_release: FAILED, development-only files in $LOVE:"
  unzip -Z1 "$LOVE" | grep -E '(^|/)src/dev/|devchat|devnotes'
  exit 1
fi
echo "check_release: $(basename "$LOVE") has no development-only files"
