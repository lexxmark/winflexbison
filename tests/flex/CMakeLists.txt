# Flex test suite, adapted from upstream flex 2.7.27's tests/ and kept
# version-matched with the vendored flex under flex/src. See
# docs/specs/03-test-adoption/spec.md.
#
# Every file in cases/ is a verbatim copy of upstream/flex/tests, except our
# own regression fixtures (core_yylex_wrapper*, cxx_noyywrap_header*).
# ruleset/ holds the scanners upstream generates from cases/*.rules at
# `make check` time; we generate them once with generate.sh (MSYS2) and commit
# them, so this suite needs no m4 or sh.
#
# For each test we generate the scanner(s) with the just-built win_flex, build
# them with MSVC, and run the result under CTest. Pass == exit 0, upstream's
# own criterion (tests/testwrapper.sh). Scanners are generated with
# --wincompat, the flag winflexbison recommends for building generated
# scanners on Windows, so the suite exercises that path.

set(FLEX_CASES_DIR   "${CMAKE_CURRENT_SOURCE_DIR}/cases")
set(FLEX_RULESET_DIR "${CMAKE_CURRENT_SOURCE_DIR}/ruleset")
set(FLEX_RUNNER      "${CMAKE_CURRENT_SOURCE_DIR}/run_scanner_test.cmake")
set(FLEX_SHIM_UNISTD "${CMAKE_CURRENT_SOURCE_DIR}/shim_unistd")

# The input a test reads, found the way upstream's testwrapper.sh finds it:
# <name>.txt, or else the name without its last _suffix (alloc_extra_r ->
# alloc_extra.txt, basic_c99 -> basic.txt). Empty if neither exists.
function(wfb_flex_input out name)
    set(f "${FLEX_CASES_DIR}/${name}.txt")
    if(NOT EXISTS "${f}")
        string(REGEX REPLACE "_[a-z0-9]*$" "" base "${name}")
        set(f "${FLEX_CASES_DIR}/${base}.txt")
    endif()
    if(NOT EXISTS "${f}")
        set(f "")
    endif()
    set(${out} "${f}" PARENT_SCOPE)
endfunction()

# wfb_add_flex_test(<name>
#     SCANNERS <file> ...    .l -> C; .ll -> C++ (win_flex -+); .lll -> C output
#                            compiled as C++. Relative to cases/ unless absolute.
#     [SRC <file> ...]       hand-written sources, relative to cases/
#     [EXTRA_SRC <file> ...] other sources, absolute (e.g. a bison parser)
#     [SCANNER_DEPENDS ...]  files the scanners need first (a parser header)
#     [FLEXFLAGS ...]        extra win_flex flags
#     [FLEXENV VAR=value ...] environment for win_flex
#     [INPUT <file>]         fed on stdin; by default found by wfb_flex_input
#     [NO_INPUT]             no stdin input at all
#     [ARGS <arg> ...]       up to three command-line arguments
#     [WORKDIR <dir>]        where the test runs; default: its build dir
#     [DEFINES ...] [COMPILE_OPTIONS ...] [INCLUDES ...] [LABELS ...])
#
# Each test gets its own build dir, ${CMAKE_CURRENT_BINARY_DIR}/<name>. win_flex
# runs there, so a header the scanner names (%option header=...) or a tables
# file (tables-file=...) lands next to the generated code, which is where the
# test's main #includes or opens it. The test runs there too, as upstream's
# do in their build dir.
function(wfb_add_flex_test name)
    cmake_parse_arguments(T "NO_INPUT" "INPUT;WORKDIR"
        "SCANNERS;SRC;EXTRA_SRC;SCANNER_DEPENDS;FLEXFLAGS;FLEXENV;ARGS;DEFINES;COMPILE_OPTIONS;INCLUDES;LABELS"
        ${ARGN})

    set(dir "${CMAKE_CURRENT_BINARY_DIR}/${name}")
    file(MAKE_DIRECTORY "${dir}")

    set(env "")
    if(T_FLEXENV)
        set(env ${CMAKE_COMMAND} -E env ${T_FLEXENV})
    endif()

    set(srcs "")
    set(tables FALSE)
    foreach(l ${T_SCANNERS})
        if(NOT IS_ABSOLUTE "${l}")
            set(l "${FLEX_CASES_DIR}/${l}")
        endif()
        get_filename_component(fname "${l}" NAME)
        string(REGEX MATCH "\\.(l|ll|lll)$" ext "${fname}")
        string(REGEX REPLACE "\\.(l|ll|lll)$" "" stem "${fname}")
        set(cxxflag "")
        if(ext STREQUAL ".l")
            set(out "${dir}/${stem}.c")
        else()
            set(out "${dir}/${stem}.cc")
            if(ext STREQUAL ".ll")
                set(cxxflag "-+")
            endif()
        endif()

        # A header the scanner writes is an output too, so CMake knows to
        # generate it before compiling the main that #includes it.
        set(outputs "${out}")
        file(READ "${l}" text)
        if(text MATCHES "tables-file")
            set(tables TRUE)
        endif()
        string(REGEX MATCHALL "header(-file)?=\"[^\"]+\"" hdrs "${text}")
        foreach(h ${hdrs})
            string(REGEX REPLACE "^header(-file)?=\"([^\"]+)\"$" "\\2" h "${h}")
            list(APPEND outputs "${dir}/${h}")
        endforeach()

        get_filename_component(outname "${out}" NAME)
        add_custom_command(
            OUTPUT  ${outputs}
            COMMAND ${env} $<TARGET_FILE:win_flex> ${cxxflag} --wincompat ${T_FLEXFLAGS}
                    -o "${outname}" "${l}"
            DEPENDS win_flex "${l}" ${T_SCANNER_DEPENDS}
            WORKING_DIRECTORY "${dir}"
            COMMENT "flex: generating ${name}/${outname}"
            VERBATIM)
        list(APPEND srcs "${out}")
    endforeach()
    foreach(s ${T_SRC})
        list(APPEND srcs "${FLEX_CASES_DIR}/${s}")
    endforeach()
    list(APPEND srcs ${T_EXTRA_SRC})

    add_executable(flextest_${name} ${srcs})
    # flex/src gives <FlexLexer.h> and the "config.h" upstream's tests
    # include; cases/ gives the shared helpers (scan_length.h, tables_bad.h).
    target_include_directories(flextest_${name} PRIVATE
        "${dir}" ${T_INCLUDES} "${FLEX_CASES_DIR}" "${CMAKE_SOURCE_DIR}/flex/src")
    if(tables)
        # A scanner that reads its tables from a file #includes <netinet/in.h>
        # for ntohl()/ntohs(), which MSVC lacks; see shim/netinet/in.h.
        target_include_directories(flextest_${name} PRIVATE "${CMAKE_CURRENT_SOURCE_DIR}/shim")
    endif()
    if(T_DEFINES)
        target_compile_definitions(flextest_${name} PRIVATE ${T_DEFINES})
    endif()
    if(T_COMPILE_OPTIONS)
        target_compile_options(flextest_${name} PRIVATE ${T_COMPILE_OPTIONS})
    endif()

    if(T_NO_INPUT)
        set(input "")
    elseif(T_INPUT)
        set(input "${T_INPUT}")
        if(NOT IS_ABSOLUTE "${input}")
            set(input "${FLEX_CASES_DIR}/${input}")
        endif()
    else()
        wfb_flex_input(input "${name}")
    endif()

    set(argdefs "")
    set(i 1)
    foreach(a ${T_ARGS})
        list(APPEND argdefs "-DARG${i}=${a}")
        math(EXPR i "${i} + 1")
    endforeach()

    set(workdir "${dir}")
    if(T_WORKDIR)
        set(workdir "${T_WORKDIR}")
    endif()

    add_test(NAME flex.${name}
        COMMAND ${CMAKE_COMMAND}
            -DTEST_EXE=$<TARGET_FILE:flextest_${name}>
            "-DINPUT=${input}"
            ${argdefs}
            "-DWORKDIR=${workdir}"
            -P "${FLEX_RUNNER}")
    set_tests_properties(flex.${name} PROPERTIES
        SKIP_RETURN_CODE 77
        LABELS "flex;${T_LABELS}")
endfunction()

# Warning options for a test that prints pointers as (long), which cuts off the
# top 32 bits on x64 (C4311). It is only the test's own debug output, so we
# turn the warning off and keep the file identical to upstream. clang-cl does
# not map /wd4311 onto its own warning, so it needs it spelled its own way, or
# /WX turns the same casts into -Wvoid-pointer-to-int-cast errors (that broke
# the GitHub Actions build once). See docs/build-warnings-plan.md, Phase 5.
set(FLEX_PTR_TO_LONG_OPTIONS "")
if(MSVC)
    set(FLEX_PTR_TO_LONG_OPTIONS /wd4311)
    if(CMAKE_C_COMPILER_ID STREQUAL "Clang")
        list(APPEND FLEX_PTR_TO_LONG_OPTIONS -Wno-void-pointer-to-int-cast)
    endif()
endif()

# ---------------------------------------------------------------------------
# Ruleset tests: one scanner per *.rules file and back end (nr = default C,
# r = reentrant C, c99 = --emit=c99), plus the tableopts matrix: every table
# option x back end x opt (tables built in) / ser (tables written to a file
# and loaded at run time) / ver (the same, plus --tables-verify). The list is
# the files generate.sh wrote, which follows upstream's ruleset.sh.
file(GLOB FLEX_RULESET_FILES RELATIVE "${FLEX_RULESET_DIR}" "${FLEX_RULESET_DIR}/*.l")
foreach(f ${FLEX_RULESET_FILES})
    string(REGEX REPLACE "\\.l$" "" name "${f}")
    set(extra "")
    if(name MATCHES "^tableopts_")
        list(APPEND extra INPUT tableopts.txt)
        if(name MATCHES "\\.(ser|ver)$")
            # argv[1] is the tables file the scanner wrote next to itself.
            list(APPEND extra ARGS "${CMAKE_CURRENT_BINARY_DIR}/${name}/${name}.tables")
        endif()
    endif()
    if(name STREQUAL "posixlycorrect_nr")
        list(APPEND extra FLEXENV POSIXLY_CORRECT=1)
    endif()
    set(labels ruleset)
    if(name MATCHES "_c99([.-]|$)")
        list(APPEND labels c99)
    endif()
    wfb_add_flex_test(${name} SCANNERS "${FLEX_RULESET_DIR}/${f}" ${extra} LABELS ${labels})
endforeach()

# ---------------------------------------------------------------------------
# Single-file C tests (upstream's SPORADIC_TESTS that are one .l each).
set(FLEX_C_TESTS
    alloc_extra_r
    alloc_extra_c99
    at_bol_member
    at_bol_fast
    declared_yyinput
    declared_yyinput_r
    declared_yyunput
    noyyread
    noyyread_r
    yyterminate
    yyterminate_c99
    noyypanic
    noyypanic_reentrant
    restart_null
    restart_null_r
    restart_null_c99
    restart_empty_string
    restart_empty_string_c99
    restart_string_reject
    restart_string_reject_c99
    realloc_failure
    realloc_failure_c99
    buffer_size
    buffer_size_r
    buffer_size_c99
    yyinput_eof
    yyinput_eof_r
    yyinput_eof_c99
    bufsize_const_c99
    start_stack_top
    start_stack_top_c99
    start_stack_top_reentrant
    buf_size_section1
    fatal_error_name
    user_yy_functions
    yy_break
    full_8bit
    eof_continued
    fast_nul
    fast_nul_tables
    batch_nul
    batch_nul_c99
    yyinput_buffer
    yyinput_buffer_c99
    yytext_input
    yytext_input_c99
    unput_input
    input_yyless
    input_yyless_c99
    legacy_hooks
    buffer_typedef_legacy
    echo_override_r
    legacy_defines_nr
    line_directives
    long_call_c99
    no_input_unput_r
    prefix_nr
    prefix_r
    prefix_c99
    quotes
    start_stack_underflow
    start_stack_underflow_c99
    string_nr
    string_r
    string_c99
    tables_fload_bad
    tables_verify_bad
    user_input_r
    yyextra_nr
    yyextra_c99
    yyextra_value_r
    yyextra_value_c99
    yyreject_implicit_nr
    yyreject_implicit_r
    yyreject_implicit_c99)

foreach(name ${FLEX_C_TESTS})
    set(labels "")
    if(name MATCHES "_c99$")
        set(labels c99)
    endif()
    wfb_add_flex_test(${name} SCANNERS ${name}.l LABELS ${labels})
endforeach()

foreach(name mem_nr mem_r mem_c99)
    wfb_add_flex_test(${name} SCANNERS ${name}.l COMPILE_OPTIONS ${FLEX_PTR_TO_LONG_OPTIONS})
endforeach()

# scan_length.h wants <unistd.h> for its mmap() check; see shim_unistd/unistd.h.
wfb_add_flex_test(scan_length_c99 SCANNERS scan_length_c99.l
    INCLUDES "${FLEX_SHIM_UNISTD}" LABELS c99)

# Upstream builds these two with -Werror=unused-variable and -Werror=overflow:
# the test is that the generated code has neither. These are the MSVC
# warnings for the same things.
set(no_backing_up_options "")
set(large_tables_options "")
if(MSVC)
    set(no_backing_up_options /we4101 /we4189)
    set(large_tables_options /we4305 /we4309)
    if(CMAKE_C_COMPILER_ID STREQUAL "Clang")
        list(APPEND no_backing_up_options -Werror=unused-variable)
    endif()
endif()
wfb_add_flex_test(no_backing_up SCANNERS no_backing_up.l COMPILE_OPTIONS ${no_backing_up_options})
wfb_add_flex_test(large_tables  SCANNERS large_tables.l  COMPILE_OPTIONS ${large_tables_options})

# lineno_generated.l is made from lineno_generated.l.in by putting each
# line's own number in place of @LINE@ (upstream does it with grep + sed). The
# test checks the #line directives win_flex writes, so it runs without -L.
set(lineno_in  "${FLEX_CASES_DIR}/lineno_generated.l.in")
set(lineno_out "${CMAKE_CURRENT_BINARY_DIR}/lineno_generated.l")
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS "${lineno_in}")
file(READ "${lineno_in}" text)
set(result "")
set(n 0)
while(NOT text STREQUAL "")
    string(FIND "${text}" "\n" nl)
    if(nl EQUAL -1)
        set(line "${text}")
        set(text "")
    else()
        math(EXPR next "${nl} + 1")
        string(SUBSTRING "${text}" 0 ${next} line)
        string(SUBSTRING "${text}" ${next} -1 text)
    endif()
    math(EXPR n "${n} + 1")
    string(REPLACE "@LINE@" "${n}" line "${line}")
    string(APPEND result "${line}")
endwhile()
file(WRITE "${lineno_out}" "${result}")
wfb_add_flex_test(lineno_generated SCANNERS "${lineno_out}")

# ---------------------------------------------------------------------------
# C++ tests: .ll is a real C++ scanner (yyFlexLexer); .lll is C output built as
# C++. Most carry their own main() in section 3.
foreach(name
        cxx_yyunput_member cxx_yydecl_yyclass cxx_nodefault cxx_yy_input
        noyyread_cxx yyterminate_cxx noyypanic_cxx buffer_size_cxx
        cxx_yyinput_eof start_stack_top_cxx cxx_basic
        cxx_buffer_stack cxx_buffer_typedef_legacy cxx_legacy_members
        cxx_reject cxx_restart)
    wfb_add_flex_test(${name} SCANNERS ${name}.ll)
endforeach()
foreach(name c_cxx_nr c_cxx_r)
    wfb_add_flex_test(${name} SCANNERS ${name}.lll)
endforeach()
# It #includes <unistd.h> for nothing in particular; see shim_unistd/unistd.h.
wfb_add_flex_test(c_cxx_buffer_typedef_legacy SCANNERS c_cxx_buffer_typedef_legacy.lll
    INCLUDES "${FLEX_SHIM_UNISTD}")

# ---------------------------------------------------------------------------
# Multi-file tests: one or more scanners plus a hand-written main.
wfb_add_flex_test(header_nr SCANNERS header_nr_scanner.l SRC header_nr_main.c)
wfb_add_flex_test(header_r  SCANNERS header_r_scanner.l  SRC header_r_main.c)
wfb_add_flex_test(top       SCANNERS top.l               SRC top_main.c)
wfb_add_flex_test(flex_debug_nr
    SCANNERS flex_debug_nr_scanner.l SRC flex_debug_nr_main.c)
wfb_add_flex_test(flex_debug_prefix_nr
    SCANNERS flex_debug_prefix_nr_scanner.l SRC flex_debug_prefix_nr_main.c)
wfb_add_flex_test(multiple_scanners_nr
    SCANNERS multiple_scanners_nr_1.l multiple_scanners_nr_2.l
    SRC      multiple_scanners_nr_main.c)
wfb_add_flex_test(multiple_scanners_r
    SCANNERS multiple_scanners_r_1.l multiple_scanners_r_2.l
    SRC      multiple_scanners_r_main.c)
wfb_add_flex_test(cxx_multiple_scanners
    SCANNERS cxx_multiple_scanners_1.ll cxx_multiple_scanners_2.ll
    SRC      cxx_multiple_scanners_main.cc)
wfb_add_flex_test(cxx_c_buffer_state
    SCANNERS cxx_c_buffer_state_c.lll cxx_c_buffer_state_cpp.ll
    SRC      cxx_c_buffer_state_main.cc cxx_c_buffer_state_flex_first.cc)

# ---------------------------------------------------------------------------
# "Direct" tests run from cases/ with their input as a bare file name in
# argv[1], because the scanner opens more files (_2, _3) by relative name
# (upstream's testwrapper-direct.sh).
foreach(name
        include_by_buffer.direct include_by_push.direct include_by_reentrant.direct
        rescan_nr.direct rescan_r.direct state_buf_push.direct)
    wfb_add_flex_test(${name} SCANNERS ${name}.l
        NO_INPUT ARGS ${name}.txt WORKDIR "${FLEX_CASES_DIR}")
endforeach()
foreach(name state_buf.direct state_buf_multiple.direct)
    wfb_add_flex_test(${name} SCANNERS ${name}.lll
        NO_INPUT ARGS ${name}.txt WORKDIR "${FLEX_CASES_DIR}")
endforeach()
wfb_add_flex_test(scan_length.direct SCANNERS scan_length.direct.l
    INCLUDES "${FLEX_SHIM_UNISTD}"
    NO_INPUT ARGS scan_length.direct.txt WORKDIR "${FLEX_CASES_DIR}")

# "i3" tests take the same input file three times on the command line, to
# check that yywrap() moves on from one file to the next.
set(i3_input "${FLEX_CASES_DIR}/cxx_yywrap.txt")
wfb_add_flex_test(cxx_yywrap.i3 SCANNERS cxx_yywrap.ll
    NO_INPUT ARGS "${i3_input}" "${i3_input}" "${i3_input}")
wfb_add_flex_test(yywrap_r.i3 SCANNERS yywrap_r.i3.l
    NO_INPUT ARGS "${i3_input}" "${i3_input}" "${i3_input}")

# ---------------------------------------------------------------------------
# Bison tests: a win_bison parser, a win_flex scanner and a hand-written main,
# so they need the win_bison target.
function(wfb_add_flex_bison_test name)
    cmake_parse_arguments(T "" "" "BISON_OPTIONS;COMPILE_OPTIONS" ${ARGN})
    set(dir "${CMAKE_CURRENT_BINARY_DIR}/${name}")
    file(MAKE_DIRECTORY "${dir}")
    add_custom_command(
        OUTPUT  "${dir}/${name}_parser.c" "${dir}/${name}_parser.h"
        COMMAND $<TARGET_FILE:win_bison> ${T_BISON_OPTIONS} -d -p test
                -o "${name}_parser.c" "${FLEX_CASES_DIR}/${name}_parser.y"
        DEPENDS win_bison "${FLEX_CASES_DIR}/${name}_parser.y" ${WFB_BISON_SKELETONS}
        WORKING_DIRECTORY "${dir}"
        COMMENT "bison: generating ${name}/${name}_parser.c"
        VERBATIM)
    wfb_add_flex_test(${name}
        SCANNERS        ${name}_scanner.l
        SRC             ${name}_main.c
        EXTRA_SRC       "${dir}/${name}_parser.c"
        SCANNER_DEPENDS "${dir}/${name}_parser.h"
        COMPILE_OPTIONS ${T_COMPILE_OPTIONS}
        LABELS          bison)
endfunction()

if(TARGET win_bison)
    # These three .y files are copies of upstream/flex/tests/ and still use the
    # old `%pure-parser`, so win_bison warns twice for each: -Wdeprecated and
    # the -Wother "rerun with --update" note. We do not run --update, because
    # then the files would differ from upstream. Turn both warnings off here.
    # Our own core_yylex_wrapper_parser.y was changed to `%define api.pure`
    # instead. See docs/build-warnings-plan.md, Phase 5.
    set(WFB_UPSTREAM_GRAMMAR_OPTIONS -Wno-deprecated -Wno-other)
    wfb_add_flex_bison_test(bison_nr     BISON_OPTIONS ${WFB_UPSTREAM_GRAMMAR_OPTIONS})
    wfb_add_flex_bison_test(bison_yylloc BISON_OPTIONS ${WFB_UPSTREAM_GRAMMAR_OPTIONS})
    wfb_add_flex_bison_test(bison_yylval BISON_OPTIONS ${WFB_UPSTREAM_GRAMMAR_OPTIONS})

    # Issue #8: size_t->int narrowing in yyuserAction()/yyfill() (C4267), and
    # yylex macro redefinition under an intermediate wrapper layer (C4005).
    # Only meaningful under MSVC (the warning numbers are MSVC-specific).
    if(MSVC)
        wfb_add_flex_bison_test(core_yylex_wrapper COMPILE_OPTIONS /we4267 /we4005)
    else()
        wfb_add_flex_bison_test(core_yylex_wrapper)
    endif()
endif()

# ---------------------------------------------------------------------------
# %option yydecl, one per back end: win_flex must put the declaration it is
# given into the scanner (upstream's test-yydecl-gen.sh).
foreach(backend nr r c99)
    set(dir "${CMAKE_CURRENT_BINARY_DIR}/yydecl_${backend}")
    set(emit "")
    if(backend STREQUAL "r")
        set(emit " reentrant")
    elseif(backend STREQUAL "c99")
        set(emit " emit=\"c99\"")
    endif()
    file(WRITE "${dir}/yydecl.l" "%option yydecl=\"int foobar(void)\"${emit}\n%%\n%%\n")
    add_custom_command(
        OUTPUT  "${dir}/yydecl.c"
        COMMAND $<TARGET_FILE:win_flex> -o yydecl.c yydecl.l
        DEPENDS win_flex "${dir}/yydecl.l"
        WORKING_DIRECTORY "${dir}"
        COMMENT "flex: generating yydecl_${backend}/yydecl.c"
        VERBATIM)
    add_custom_target(flex_yydecl_${backend}_gen ALL DEPENDS "${dir}/yydecl.c")
    add_test(NAME flex.yydecl_${backend}
        COMMAND ${CMAKE_COMMAND}
            -DFILE=${dir}/yydecl.c
            "-DPATTERN=int foobar\\(void\\)"
            -DEXPECT_MATCH=TRUE
            -P "${WFB_CONTENT_CHECK}")
    set_tests_properties(flex.yydecl_${backend} PROPERTIES LABELS "flex")
endforeach()

# ---------------------------------------------------------------------------
# Upstream's shell-script tests: each runs win_flex on small inputs and checks
# its output or its error messages. They need sh, so they run under MSYS2, and
# only when its bash is found (AppVeyor's and GitHub's Windows images both
# have it). Upstream's other script tests are left out: fallthrough.ft,
# bufsiz.bs, flexlexer_header.hdr, prefix_odr.odr, names_compat.nc,
# line_filename.lf and yywrap_declaration.ywd check what gcc or clang make of
# the generated code, with gcc-style flags. (line_filename.lf also needs file
# names with quotes and newlines in them, which Windows does not allow.)
option(WFB_FLEX_SCRIPT_TESTS "Run upstream flex's shell-script tests under MSYS2 when found" ON)
if(WFB_FLEX_SCRIPT_TESTS)
    find_program(WFB_MSYS2_BASH_FOR_FLEX bash
        HINTS "C:/msys64/usr/bin" "$ENV{MSYS2_ROOT}/usr/bin"
        NO_DEFAULT_PATH)
endif()
if(WFB_FLEX_SCRIPT_TESTS AND WFB_MSYS2_BASH_FOR_FLEX)
    foreach(script
            options.cn skel_option.skel m4_injection.inj header_file_error.hfe
            quoted_nul.nul line_placement.lp define_option.def call_arguments.ca
            option_value.ov outfile_delete.od recursive_definition.rd
            repeat_count_overflow.rco)
        string(REPLACE "." "_" name "${script}")
        set(dir "${CMAKE_CURRENT_BINARY_DIR}/script_${name}")
        file(MAKE_DIRECTORY "${dir}")
        # A login shell puts the MSYS2 tools on PATH; CHERE_INVOKING keeps it
        # in the test's own dir (skel_option.skel writes its files there).
        add_test(NAME flex.script.${name}
            COMMAND ${WFB_MSYS2_BASH_FOR_FLEX} -l
                "${CMAKE_CURRENT_SOURCE_DIR}/run_script_test.sh"
                "${CMAKE_CURRENT_SOURCE_DIR}/scripts/${script}"
                $<TARGET_FILE:win_flex>
            WORKING_DIRECTORY "${dir}")
        set_tests_properties(flex.script.${name} PROPERTIES
            SKIP_RETURN_CODE 77
            LABELS "flex;msys2"
            ENVIRONMENT "MSYSTEM=MSYS;CHERE_INVOKING=1")
    endforeach()
endif()

# ===========================================================================
# Our own regression tests (not from upstream).

# ---------------------------------------------------------------------------
# Issue #4: `win_flex --header-file=<h> -o <c> <l>` stopped generating the
# header file in one release, though it worked in an earlier one. Not
# attached to any add_executable (no compile needed, just file existence), so
# it needs its own ALL-dependent custom target to actually run at build time.
set(FLEX_FILES_EXIST_RUNNER "${CMAKE_CURRENT_SOURCE_DIR}/run_files_exist.cmake")
add_custom_command(
    OUTPUT  "${CMAKE_CURRENT_BINARY_DIR}/header_file_flag.c" "${CMAKE_CURRENT_BINARY_DIR}/header_file_flag.h"
    COMMAND $<TARGET_FILE:win_flex>
            --header-file=header_file_flag.h -o header_file_flag.c
            "${FLEX_RULESET_DIR}/basic_nr.l"
    DEPENDS win_flex "${FLEX_RULESET_DIR}/basic_nr.l"
    WORKING_DIRECTORY "${CMAKE_CURRENT_BINARY_DIR}"
    COMMENT "flex: generating header_file_flag.c/.h (--header-file)"
    VERBATIM)
add_custom_target(flex_header_file_flag_gen ALL
    DEPENDS "${CMAKE_CURRENT_BINARY_DIR}/header_file_flag.c" "${CMAKE_CURRENT_BINARY_DIR}/header_file_flag.h")
add_test(NAME flex.header_file_flag
    COMMAND ${CMAKE_COMMAND}
        -DFILE1=${CMAKE_CURRENT_BINARY_DIR}/header_file_flag.c
        -DFILE2=${CMAKE_CURRENT_BINARY_DIR}/header_file_flag.h
        -P "${FLEX_FILES_EXIST_RUNNER}")
set_tests_properties(flex.header_file_flag PROPERTIES LABELS "flex")

# ---------------------------------------------------------------------------
# Issue #29: the generated FLEXINT_H preamble checked __STDC_VERSION__ to
# decide whether to use <inttypes.h>; MSVC doesn't set that macro but does
# have <stdint.h> available, so the fallback branch redefined INT8_MIN etc.
# against the SDK's own <stdint.h> (C4005). Recompile the already-generated
# basic_nr.c a second time with that specific warning promoted to an error
# -- the assertion IS the compile step succeeding.
#
# Note this C scanner never includes <stdint.h>, so nothing here can collide
# and the test passes on its own. flex.flexint_h_stdint_cxx below is the one
# that actually catches the bug.
add_executable(flextest_flexint_h_stdint "${CMAKE_CURRENT_BINARY_DIR}/basic_nr/basic_nr.c")
target_include_directories(flextest_flexint_h_stdint PRIVATE "${CMAKE_SOURCE_DIR}/flex/src")
if(MSVC)
    target_compile_options(flextest_flexint_h_stdint PRIVATE /we4005)
endif()
add_test(NAME flex.flexint_h_stdint
    COMMAND ${CMAKE_COMMAND}
        -DTEST_EXE=$<TARGET_FILE:flextest_flexint_h_stdint>
        "-DINPUT=${FLEX_CASES_DIR}/basic.txt"
        -P "${FLEX_RUNNER}")
set_tests_properties(flex.flexint_h_stdint PROPERTIES SKIP_RETURN_CODE 77 LABELS "flex")

# ---------------------------------------------------------------------------
# Issue #3: the generated scanner used to emit the C++11-deprecated `register`
# keyword (e.g. on yy_size_t locals), which strict C++11+ compilers warn or
# error on. Check the content of an already-generated C++ scanner rather than
# adding a new fixture: cxx_basic.cc (from the C++ tests above) is built
# with --wincompat like every other scanner in this suite.
add_test(NAME flex.cxx_no_register_keyword
    COMMAND ${CMAKE_COMMAND}
        -DFILE=${CMAKE_CURRENT_BINARY_DIR}/cxx_basic/cxx_basic.cc
        "-DPATTERN=[^A-Za-z0-9_]register[^A-Za-z0-9_]"
        -DEXPECT_MATCH=FALSE
        -P "${WFB_CONTENT_CHECK}")
set_tests_properties(flex.cxx_no_register_keyword PROPERTIES LABELS "flex")

# ---------------------------------------------------------------------------
# Issue #29, the C++ half. In C++ mode MSVC never defines __STDC_VERSION__, so
# the generated scanner's FLEXINT_H block always took the non-C99 branch and
# defined INT8_MIN and eight more limit macros. <iostream>, included a few
# lines further down, pulls in the SDK's <stdint.h>, which defines them again
# -- 9 x C4005 in every C++ scanner MSVC compiles. Fixed by moving the
# typedefs into flex/src/flexint_shared.h and having the skeleton include that
# instead of flexint.h, so generated scanners carry no limit macros at all.
#
# flex.flexint_h_stdint above pins the same warning on a C scanner, where no
# <stdint.h> ever follows, so it passes trivially and never covered this path.
# Compile the already-generated cxx_basic.cc a second time with C4005 promoted
# to an error -- the assertion IS the compile step succeeding.
add_executable(flextest_flexint_h_stdint_cxx "${CMAKE_CURRENT_BINARY_DIR}/cxx_basic/cxx_basic.cc")
target_include_directories(flextest_flexint_h_stdint_cxx PRIVATE "${CMAKE_SOURCE_DIR}/flex/src")
if(MSVC)
    target_compile_options(flextest_flexint_h_stdint_cxx PRIVATE /we4005)
endif()
add_test(NAME flex.flexint_h_stdint_cxx
    COMMAND ${CMAKE_COMMAND}
        -DTEST_EXE=$<TARGET_FILE:flextest_flexint_h_stdint_cxx>
        "-DINPUT=${FLEX_CASES_DIR}/cxx_basic.txt"
        -P "${FLEX_RUNNER}")
set_tests_properties(flex.flexint_h_stdint_cxx PROPERTIES SKIP_RETURN_CODE 77 LABELS "flex")

# ---------------------------------------------------------------------------
# Issue #73: yyFlexLexer::LexerInput ended with `return yyin.gcount();`, and
# gcount() is a std::streamsize -- 64-bit under MSVC x64 -- so returning it as
# int warns C4244 (at the project's own /W3) in every C++ scanner. The read is
# bounded by max_size, an int, so the value always fits; upstream flex fixed it
# with an explicit cast (b198864a, 2021-06-22) and this port carries the same
# one-line change.
#
# The gcount() return only exists in the non-interactive branch of LexerInput,
# and flex generates interactive scanners by default -- so cxx_basic.cc from
# the tests above never compiles the affected line. Regenerate the same grammar
# with -B (batch) and compile that with C4244 promoted to an error; the
# assertion IS the compile step succeeding.
set(batch_options "")
if(MSVC)
    set(batch_options /we4244)
endif()
wfb_add_flex_test(cxx_batch_lexer_input SCANNERS cxx_basic.ll FLEXFLAGS -B
    INPUT cxx_basic.txt COMPILE_OPTIONS ${batch_options})

# ---------------------------------------------------------------------------
# Issue #70: `%option c++ noyywrap header=...` produced a scanner that could
# not be linked. flex writes its prolog once per OUTPUT STREAM, so the
# `int yyFlexLexer::yywrap() { return 1; }` it emits when noyywrap is set went
# into both the .cc and the generated header. Including that header from a
# second translation unit gave the linker two definitions of the same symbol:
#
#   ScannerX.obj : error LNK2005: "public: virtual int __cdecl
#                  yyFlexLexer::yywrap(void)" already defined in main.obj
#
# Since flex 2.7.12 a C++ scanner's header is FlexLexer.h's own content and no
# longer carries that definition (westes/flex#483), so the port's old `inline`
# workaround is gone; see the port-change catalog, 6i. This test still guards
# the link.
#
# It takes all three options together, which is why no other case covers it:
# cxx_basic.ll has c++ and noyywrap but no header and keeps its main in the
# same file, and the header_* cases are C, where no yyFlexLexer exists. The
# assertion IS the link step succeeding -- a regression here fails the build,
# not the test run. Running the binary afterwards only confirms it is sane.
wfb_add_flex_test(cxx_noyywrap_header
    SCANNERS cxx_noyywrap_header.ll SRC cxx_noyywrap_header_main.cc)

# ---------------------------------------------------------------------------
# Not adopted (documented in spec 03):
#   pthread.pthread — needs a POSIX pthreads library.
#   fallthrough.ft, bufsiz.bs, flexlexer_header.hdr, prefix_odr.odr,
#   names_compat.nc, line_filename.lf, yywrap_declaration.ywd — see the script tests above.
