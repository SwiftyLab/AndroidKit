#!/usr/bin/env bash
# Runs on the host. Writes the theme UIKit reads at launch from THEME, a theme's name, or THEME_FILE, a JSON file
# (docs/uikit/themes-and-controls.md, "Themes", has the format). With neither it writes nothing.
# Usage: theme-asset.sh [out.json]   Without an output it only checks THEME and THEME_FILE.
set -euo pipefail
out=${1:-/dev/null}
theme=${THEME:-}
file=${THEME_FILE:-}
# make passes a leading ~ on as it is.
file=${file/#\~\//$HOME/}
if [ -n "$theme" ] && [ -n "$file" ]; then
  echo "Set THEME or THEME_FILE, not both: a theme file names its own base theme" >&2
  exit 1
fi
if [ -n "$theme" ]; then
  python3 -c 'import json, sys; print(json.dumps({"base": sys.argv[1]}))' "$theme" > "$out"
elif [ -n "$file" ]; then
  [ -f "$file" ] || { echo "THEME_FILE: there's no file $file" >&2; exit 1; }
  python3 -c '
import json, sys
def no_constant(name): raise ValueError(name + " isn\x27t JSON")
try:
    with open(sys.argv[1], encoding="utf-8") as f: theme = json.load(f, parse_constant=no_constant)
except (ValueError, RecursionError) as error: sys.exit(f"THEME_FILE: {sys.argv[1]} isn\x27t valid JSON: {error}")
if not isinstance(theme, dict): sys.exit(f"THEME_FILE: {sys.argv[1]} must hold a JSON object")
' "$file"
  cat "$file" > "$out"
fi
