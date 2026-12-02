#!/usr/bin/env bash
set -euo pipefail

config_home="${XDG_CONFIG_HOME:-$HOME/.config}"
data_home="${XDG_DATA_HOME:-$HOME/.local/share}"
cache_home="${XDG_CACHE_HOME:-$HOME/.cache}"

resolve_source_dir() {
  local candidate=""
  if [[ -n "${NIRI_QUICKSHELL_FZY_SOURCE_DIR:-}" && -f "${NIRI_QUICKSHELL_FZY_SOURCE_DIR}/CMakeLists.txt" ]]; then
    printf '%s\n' "$NIRI_QUICKSHELL_FZY_SOURCE_DIR"
    return 0
  fi

  if command -v chezmoi >/dev/null 2>&1; then
    candidate="$(chezmoi source-path "${config_home}/quickshell/niri-quickshell/native/fzy-matcher" 2>/dev/null || true)"
    if [[ -n "$candidate" && -f "${candidate}/CMakeLists.txt" ]]; then
      printf '%s\n' "$candidate"
      return 0
    fi

    candidate="$(chezmoi source-path 2>/dev/null || true)"
    if [[ -n "$candidate" && -f "${candidate}/private_dot_config/quickshell/niri-quickshell/native/fzy-matcher/CMakeLists.txt" ]]; then
      printf '%s\n' "${candidate}/private_dot_config/quickshell/niri-quickshell/native/fzy-matcher"
      return 0
    fi
  fi

  candidate="${HOME}/.local/share/chezmoi/private_dot_config/quickshell/niri-quickshell/native/fzy-matcher"
  if [[ -f "${candidate}/CMakeLists.txt" ]]; then
    printf '%s\n' "$candidate"
    return 0
  fi

  return 1
}

source_dir="$(resolve_source_dir)" || {
  echo "build-fzy-matcher: could not locate native/fzy-matcher source directory" >&2
  exit 1
}

for tool in cmake pkg-config; do
  if ! command -v "$tool" >/dev/null 2>&1; then
    echo "build-fzy-matcher: required tool not found: $tool" >&2
    exit 1
  fi
done

qt_version="$(pkg-config --modversion Qt6Core)"
build_root="${cache_home}/niri-quickshell/fzy-matcher-build"
build_dir="${build_root}/qt-${qt_version}"
install_dir="${data_home}/niri-quickshell/plugins"
lock_file="${cache_home}/niri-quickshell/fzy-matcher-build.lock"

mkdir -p "$build_root" "$install_dir"

if command -v flock >/dev/null 2>&1; then
  exec 9>"$lock_file"
  flock 9
fi

cmake -S "$source_dir" -B "$build_dir" \
  -DCMAKE_BUILD_TYPE=Release
cmake --build "$build_dir" --parallel
cmake --install "$build_dir" --prefix "$install_dir"

# Prune stale build directories left over from older Qt6 versions.
for dir in "$build_root"/qt-*; do
  [[ -d "$dir" ]] || continue
  if [[ "$dir" != "$build_dir" ]]; then
    rm -rf -- "$dir"
  fi
done
