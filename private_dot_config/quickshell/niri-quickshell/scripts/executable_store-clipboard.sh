#!/usr/bin/env bash
set -euo pipefail

# Fail-closed: if clipboard MIME types cannot be queried (e.g. one-shot secret
# offer already cleared or compositor error), skip persisting stdin to history.
types="$(wl-paste --list-types 2>/dev/null)" || exit 0
[[ -n "$types" ]] || exit 0
if [[ "${types,,}" == *"x-kde-passwordmanagerhint"* ]]; then
  exit 0
fi

exec cliphist store
