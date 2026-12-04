# winflexbison "our own" tests — port-specific behavior upstream doesn't cover.
# See docs/specs/03-test-adoption.md ("our own tests"). Windows-native (CTest),
# no POSIX layer needed.

find_program(POWERSHELL_EXE NAMES pwsh powershell)

if(POWERSHELL_EXE)
    set(RUN_PARALLEL "${CMAKE_CURRENT_SOURCE_DIR}/run_parallel.ps1")

    # Issues #86 / #100: concurrent invocations (ninja/meson) used to collide
    # on %TEMP% names -- _tempnam() hands every process the same candidate name
    # (~m4_in_2, ~0_flex_2, ...), so one run truncated another's file and it
    # died with "ERROR: end of file in string", crashed, or wrote wrong output.
    #
    # Resistance: sustained concurrent invocations must not collide on %TEMP%
    # files (per-process unique temp names + delete-on-close). The launcher
    # self-verifies correctness, real overlap, and temp cleanup. --header-file
    # makes win_flex use the header-split filter chain (mkstempFILE path).
    #
    # 4x10 rather than 8x25: these two tests were 50.8s of a 56.1s CI run, and
    # 40 invocations exercise the same code paths as 200. The launcher FAILS if
    # peak concurrency < MinConcurrency (default 2), so a setting too low to
    # overlap is a loud failure, not silent loss of coverage -- but it would be
    # a flaky one, so the values were chosen with margin. Measured over 10 runs
    # each: flex peak concurrency min 4 (was min 2 at 4x5 -- on the threshold,
    # rejected), bison min 6. Re-measure before lowering further.
    add_test(NAME winflexbison.flex_parallel
        COMMAND ${POWERSHELL_EXE} -NoProfile -ExecutionPolicy Bypass -File "${RUN_PARALLEL}"
            -Tool       $<TARGET_FILE:win_flex>
            -Grammar    "${CMAKE_CURRENT_SOURCE_DIR}/../flex/ruleset/basic_nr.l"
            -ToolArgs   "--header-file=out.h"
            -Jobs 4 -Iterations 10)

    add_test(NAME winflexbison.bison_parallel
        COMMAND ${POWERSHELL_EXE} -NoProfile -ExecutionPolicy Bypass -File "${RUN_PARALLEL}"
            -Tool    $<TARGET_FILE:win_bison>
            -Grammar "${CMAKE_CURRENT_SOURCE_DIR}/../bison/cases/calc.y"
            -Jobs 4 -Iterations 10)

    # They count the files in %TEMP% before and after, so any other test
    # running at the same time (ctest -j) can make them see a "leak".
    set_tests_properties(winflexbison.flex_parallel winflexbison.bison_parallel
        PROPERTIES LABELS "winflexbison" RUN_SERIAL TRUE)
else()
    message(STATUS "PowerShell not found; skipping winflexbison resistance tests")
endif()

# ---------------------------------------------------------------------------
# Issue #97: WinGet symlinks the executables into its Links folder, away from
# the installed payload. win_bison must follow the link to find data/ (its
# skeletons); win_flex has no runtime data -- its skeleton is compiled in --
# so it is here only to keep that true.
#
# Symlink creation is privileged on Windows unless Developer Mode is on, so
# these skip on a machine without it. A skip proves nothing: enable Developer
# Mode before treating either as verified.
foreach(tool bison flex)
    if(tool STREQUAL "bison")
        set(_exe win_bison)
        set(_fixture "${CMAKE_CURRENT_SOURCE_DIR}/../bison/cases/calc.y")
    else()
        set(_exe win_flex)
        set(_fixture "${CMAKE_CURRENT_SOURCE_DIR}/../flex/ruleset/basic_nr.l")
    endif()

    add_test(NAME winflexbison.${tool}_via_symlink
        COMMAND ${CMAKE_COMMAND}
            -DTEST_EXE=$<TARGET_FILE:${_exe}>
            "-DSCRATCH=${CMAKE_CURRENT_BINARY_DIR}/symlink_${tool}"
            "-DFIXTURE=${_fixture}"
            -DMODE=${tool}
            -P "${CMAKE_CURRENT_SOURCE_DIR}/run_symlink_test.cmake")
    set_tests_properties(winflexbison.${tool}_via_symlink PROPERTIES
        SKIP_REGULAR_EXPRESSION "SKIP:" LABELS "winflexbison")
endforeach()

# ---------------------------------------------------------------------------
# Generated output must be LF, never CRLF. This guarantee shipped in 2.5.16 and
# was silently lost by the bison 3.3.1 re-vendor for 2.5.17, then stayed lost
# through 2.5.25 -- nothing in CI could see it, because the golden-diff harness
# normalizes CRLF away and the autotest that would catch it is non-gating. This
# is the gate; see run_eol_test.cmake for the full history. It runs in every
# cell, needs nothing but CMake, and cannot skip.
foreach(tool bison flex)
    set(_crlf_arg)
    if(tool STREQUAL "bison")
        set(_exe win_bison)
        set(_fixture "${CMAKE_CURRENT_SOURCE_DIR}/../bison/cases/calc.y")
        # Second pass: a Windows-authored (CRLF) grammar must not leak CRs.
        set(_crlf_arg "-DFIXTURE_CRLF=${CMAKE_CURRENT_SOURCE_DIR}/cases/crlf_input.y")
    else()
        set(_exe win_flex)
        set(_fixture "${CMAKE_CURRENT_SOURCE_DIR}/../flex/ruleset/basic_nr.l")
    endif()

    add_test(NAME winflexbison.${tool}_output_is_lf
        COMMAND ${CMAKE_COMMAND}
            -DTEST_EXE=$<TARGET_FILE:${_exe}>
            "-DSCRATCH=${CMAKE_CURRENT_BINARY_DIR}/eol_${tool}"
            "-DFIXTURE=${_fixture}"
            ${_crlf_arg}
            -DMODE=${tool}
            -P "${CMAKE_CURRENT_SOURCE_DIR}/run_eol_test.cmake")
    set_tests_properties(winflexbison.${tool}_output_is_lf PROPERTIES
        LABELS "winflexbison")
endforeach()

# ---------------------------------------------------------------------------
# --update/--fixit rewrites the user's own grammar, not generated output, so it
# must keep that file's line endings: CRLF stays CRLF, LF stays LF. Without
# this, the binary-mode writes above turned a CRLF grammar entirely LF.
add_test(NAME winflexbison.update_keeps_line_endings
    COMMAND ${CMAKE_COMMAND}
        -DTEST_EXE=$<TARGET_FILE:win_bison>
        "-DSCRATCH=${CMAKE_CURRENT_BINARY_DIR}/update_eol"
        "-DFIXTURE_LF=${CMAKE_CURRENT_SOURCE_DIR}/../bison/cases/update_deprecated.y"
        "-DFIXTURE_CRLF=${CMAKE_CURRENT_SOURCE_DIR}/cases/update_crlf.y"
        -P "${CMAKE_CURRENT_SOURCE_DIR}/run_update_eol_test.cmake")
set_tests_properties(winflexbison.update_keeps_line_endings PROPERTIES
    LABELS "winflexbison")

# ---------------------------------------------------------------------------
# A grammar is untrusted input. Two backported bison CVE fixes:
#   CVE-2026-56390 -- %output/%header cannot write outside the output dir.
#   CVE-2026-56389 -- %define tool.xsltproc cannot steer the --html tool.
# Both failed before the fix (the traversal wrote ../pwned_*, the tool ran).
#
# The --html step runs a fake xsltproc (put first on PATH by the script), so the
# spawn always really happens. That once crashed win_bison (Release) or hung it
# on an assert dialog (Debug) -- only on machines that had a real xsltproc.
add_executable(fake_xsltproc fake_xsltproc.c)
# Its own folder: that folder goes on PATH, so nothing else may be in it. The
# _DEBUG/_RELEASE ones must be set too, or the shared tests/bin that
# tests/CMakeLists.txt sets for those configs wins.
set_target_properties(fake_xsltproc PROPERTIES OUTPUT_NAME xsltproc)
foreach(_cfg "" _DEBUG _RELEASE)
    set_target_properties(fake_xsltproc PROPERTIES
        RUNTIME_OUTPUT_DIRECTORY${_cfg} "${CMAKE_CURRENT_BINARY_DIR}/fake_xsltproc$<0:>")
endforeach()
add_test(NAME winflexbison.grammar_security
    COMMAND ${CMAKE_COMMAND}
        -DTEST_EXE=$<TARGET_FILE:win_bison>
        -DFAKE_XSLTPROC_DIR=$<TARGET_FILE_DIR:fake_xsltproc>
        "-DSCRATCH=${CMAKE_CURRENT_BINARY_DIR}/grammar_security"
        "-DUNSAFE_FIXTURE=${CMAKE_CURRENT_SOURCE_DIR}/cases/unsafe_output.y"
        "-DXSLT_FIXTURE=${CMAKE_CURRENT_SOURCE_DIR}/cases/html_tool.y"
        "-DSAFE_FIXTURE=${CMAKE_CURRENT_SOURCE_DIR}/../bison/cases/calc.y"
        -P "${CMAKE_CURRENT_SOURCE_DIR}/run_grammar_security_test.cmake")
set_tests_properties(winflexbison.grammar_security PROPERTIES
    LABELS "winflexbison")

# ---------------------------------------------------------------------------
# Issue #39: a CMake build with USE_STATIC_RUNTIME=ON must not pull in the
# dynamic-CRT DLL (vcruntime140.dll) the way a plain /MD build does. Only
# meaningful (and only registered) when that option is actually on, mirroring
# the WFB_MSYS2_AUTOTEST opt-in-test precedent above.
if(USE_STATIC_RUNTIME)
    find_program(DUMPBIN_EXE dumpbin)
    if(NOT DUMPBIN_EXE)
        # dumpbin isn't on PATH outside a VS Developer Prompt; it lives next
        # to the compiler in every VS layout, so fall back to that.
        get_filename_component(_cl_dir "${CMAKE_C_COMPILER}" DIRECTORY)
        find_program(DUMPBIN_EXE dumpbin PATHS "${_cl_dir}" NO_DEFAULT_PATH)
    endif()

    if(DUMPBIN_EXE)
        add_test(NAME winflexbison.static_runtime_no_vcruntime
            COMMAND ${CMAKE_COMMAND}
                -DDUMPBIN_EXE=${DUMPBIN_EXE}
                -DEXE1=$<TARGET_FILE:win_bison>
                -DEXE2=$<TARGET_FILE:win_flex>
                -P "${CMAKE_CURRENT_SOURCE_DIR}/run_no_vcruntime_check.cmake")
        set_tests_properties(winflexbison.static_runtime_no_vcruntime
            PROPERTIES LABELS "winflexbison")
    else()
        message(WARNING "USE_STATIC_RUNTIME=ON but dumpbin not found; skipping winflexbison.static_runtime_no_vcruntime")
    endif()
endif()
