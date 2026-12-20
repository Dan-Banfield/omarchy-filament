#!/usr/bin/env bash
# Optional terminal command for a plugin installed with omarchy plugin add.
set -euo pipefail
cd "$(dirname "$0")"
target="$HOME/.local/bin/filament"
if [[ -e $target && $(readlink -f "$target") != "$PWD/bin/filament" ]]; then
  echo "Another program owns $target" >&2
  exit 1
fi
install -d "$HOME/.local/bin"
ln -sfn "$PWD/bin/filament" "$target"
echo "Linked $target"
