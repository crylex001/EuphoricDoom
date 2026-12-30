#!/bin/sh
# Translate Euphoria DOOM to C and compile a native binary (needs OpenEuphoria 4.1 + gcc).
# Modern glibc dropped two symbols the 2015 Euphoria runtime still uses, so we link a tiny shim,
# and the runtime library isn't position-independent, hence -no-pie.
set -e
cd "$(dirname "$0")"
mkdir -p build
gcc -O2 -c build/glibc_compat.c -o build/glibc_compat.o
euc -con -build-dir build/c -extra-cflags "-O2" -extra-lflags "-no-pie $(pwd)/build/glibc_compat.o" -o "$(pwd)/eudoom" doom.ex
echo "Built ./eudoom"
