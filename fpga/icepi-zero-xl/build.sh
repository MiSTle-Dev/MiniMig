#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"
# Consume the optional core version and pass remaining arguments to Diamond.
menu_args=()
case ${1-} in
  --version) menu_args=(--version "${2:?Missing core version}"); shift 2 ;;
  --version=*) menu_args=("$1"); shift ;;
esac
python3 ../../tools/build_menu.py --output . "${menu_args[@]}"
cp ../../rtl/usb_hid_host/rom/usb_hid_host_rom.mem .
grc --config=diamondc.grc diamondc build.tcl "$@"
