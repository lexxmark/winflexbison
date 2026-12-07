/* config.h for win_flex: written by hand for MSVC, in place of the one
   autoconf makes from config.h.in. Only what flex's sources test is here. */

#ifndef WIN_FLEX_CONFIG_H
#define WIN_FLEX_CONFIG_H

#define PACKAGE "flex"
#define PACKAGE_NAME "the fast lexical analyser generator"
#define PACKAGE_TARNAME "flex"
#define PACKAGE_VERSION "2.7.17"
#define PACKAGE_STRING "the fast lexical analyser generator 2.7.17"
#define PACKAGE_BUGREPORT "flex-help@lists.sourceforge.net"
#define VERSION "2.7.17"

#define HAVE_DECL___FUNC__ 1
#define HAVE_LIMITS_H 1
#define HAVE_LOCALE_H 1
#define HAVE_STDBOOL_H 1

/* MSVC has no <strings.h>; its strcasecmp() is _stricmp(). */
#define strcasecmp _stricmp

#endif /* WIN_FLEX_CONFIG_H */
