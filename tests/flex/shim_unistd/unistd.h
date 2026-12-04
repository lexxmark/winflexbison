/* Test-only stand-in for <unistd.h>, for scan_length_c99 alone.
 *
 * Upstream's tests/scan_length.h (kept unchanged in cases/) includes
 * <unistd.h> to look for mmap(). MSVC has neither, so the header takes its
 * no-mmap path and skips the 4 GiB string check. This directory is on the
 * include path of that one test only, so it cannot hide a missing
 * --wincompat anywhere else. */
#ifndef WFB_TEST_SHIM_UNISTD_H
#define WFB_TEST_SHIM_UNISTD_H
#include <io.h>
#endif
