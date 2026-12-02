#!/usr/bin/env bash
set -euo pipefail

config_home="${XDG_CONFIG_HOME:-$HOME/.config}"
data_home="${XDG_DATA_HOME:-$HOME/.local/share}"
plugin_dir="${data_home}/niri-quickshell/plugins"

export XDG_CONFIG_HOME="$config_home"
export QML_IMPORT_PATH="${plugin_dir}${QML_IMPORT_PATH:+:$QML_IMPORT_PATH}"

exec qs --no-duplicate -c niri-quickshell "$@"
