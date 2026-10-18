#!/bin/sh
# Setting lint for the Year 104 content pass. Fails on a real-world name
# (whole-word, case-sensitive, from Resources/setting_denylist.txt) in non-test
# Swift outside comments, or a Gregorian year inside a string literal.
# Usage: scripts/setting_lint.sh [--summary]
set -e
HERE="$(cd "$(dirname "$0")" && pwd)"
exec python3 -I "$HERE/setting_lint.py" "$@"
