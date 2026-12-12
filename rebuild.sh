#!/usr/bin/env bash
#
# Recreate project_1 from rebuild.tcl.  The project is the base design only:
# tools/vivado/build_ap040.tcl adds the CPU core, DDR3, IP and the CPU/DDR3
# constraints when it builds (doc/building.md).
#
# Vivado 2023.2 is taken from $VIVADO, else from PATH, else from
# /opt/Xilinx/Vivado/2023.2.  It needs libtinfo.so.5: when the system has
# none, a shim directory (a libtinfo.so.5 symlink to libtinfo.so.6) goes on
# LD_LIBRARY_PATH for this run only -- $HOME/lib/tinfo5 if it exists, else a
# temporary one.

set -u
cd "$(dirname "$(realpath "$0")")" || exit 1

PROJ_DIR=./project_1

die() {
    echo "##############################################################"
    for l in "$@"; do echo "$l"; done
    echo "##############################################################"
    exit 1
}

# Vivado: the binary itself, never a shell alias (some add -stack, which
# crashes the 2023.2 router).
VIV_PATH=${VIVADO:-$(type -P vivado)}
[[ -z "$VIV_PATH" && -x /opt/Xilinx/Vivado/2023.2/bin/vivado ]] &&
    VIV_PATH=/opt/Xilinx/Vivado/2023.2/bin/vivado
[[ -x "$VIV_PATH" ]] ||
    die "Vivado not found." \
        "Source settings64.sh of the Vivado 2023.2 install, or set VIVADO=<path to bin/vivado>."
echo "Vivado is found at: ${VIV_PATH}"

if [[ -e ${PROJ_DIR} ]]; then
    die "${PROJ_DIR} already exists, exiting now." \
        "Move it aside (e.g. mv project_1 project_1.old) to recreate it."
fi

# libtinfo.so.5 shim.
if ! ldconfig -p 2>/dev/null | grep -q 'libtinfo\.so\.5 '; then
    if [[ -e $HOME/lib/tinfo5/libtinfo.so.5 ]]; then
        SHIM=$HOME/lib/tinfo5
    else
        TINFO6=$(ldconfig -p 2>/dev/null | awk '/libtinfo\.so\.6 .*x86-64/ {print $NF; exit}')
        [[ -n "$TINFO6" ]] ||
            die "Neither libtinfo.so.5 nor libtinfo.so.6 found; install libtinfo (ncurses)."
        SHIM=$(mktemp -d) || exit 1
        trap 'rm -rf "$SHIM"' EXIT
        ln -s "$TINFO6" "$SHIM/libtinfo.so.5"
    fi
    echo "libtinfo.so.5 shim: ${SHIM}"
    export LD_LIBRARY_PATH=${SHIM}${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}
fi

LC_ALL=C LANG=C "$VIV_PATH" -mode batch -nolog -nojournal -source rebuild.tcl ||
    die "rebuild.tcl failed (Vivado exit status $?); see the output above."
[[ -f ${PROJ_DIR}/project_1.xpr ]] ||
    die "Vivado finished but ${PROJ_DIR}/project_1.xpr was not written."

echo "############################################################"
echo "Project rebuild done, the project can now be opened in Vivado."
echo "Path: $(realpath ${PROJ_DIR})"
echo "############################################################"
