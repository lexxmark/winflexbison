#!/bin/sh
# run_script_test.sh <script> <win_flex.exe>
#
# Runs one of upstream flex's shell-script tests (copied unchanged into
# scripts/) against win_flex, under MSYS2. tests/flex/CMakeLists.txt calls it
# through a login bash, so the MSYS2 tools are on PATH. Both arguments may be
# Windows paths.
set -u

script=$(cygpath -u "$1")
# The scripts take any FLEX not starting with / as relative to the current dir.
flex=$(cygpath -u "$2")

# win_flex makes its temporary files in %TMP%, and a shell started from CTest
# may not pass it a usable one. The C:/ form also means the paths the scripts
# make with mktemp reach win_flex unchanged, so its error messages name the
# same path the script looks for (header_file_error.hfe checks that).
t=$(cygpath -m /tmp)
export TMP="$t" TEMP="$t" TMPDIR="$t"

# By default MSYS2's `ln -s` makes a copy. Ask for its own symlinks, which need
# no privilege, or outfile_delete.od says win_flex removed a link that never was.
export MSYS="winsymlinks:sys"

exec sh "$script" "$flex"
