



m4_ifdef(M4_TEST_ENABLEDEBUG, define(`M4_TEST_INITHOOK', `yyset_debug (yyget_debug(lexer), lexer);')) 






%{
#include "config.h"
#include <stdio.h>
%}
%option emit="c99"
/*
 * This file is part of flex.
 *
 * Redistribution and use in source and binary forms, with or without
 * modification, are permitted provided that the following conditions
 * are met:
 *
 * 1. Redistributions of source code must retain the above copyright
 *    notice, this list of conditions and the following disclaimer.
 * 2. Redistributions in binary form must reproduce the above copyright
 *    notice, this list of conditions and the following disclaimer in the
 *    documentation and/or other materials provided with the distribution.
 *
 * Neither the name of the University nor the names of its contributors
 * may be used to endorse or promote products derived from this software
 * without specific prior written permission.
 *
 * THIS SOFTWARE IS PROVIDED `AS IS' AND WITHOUT ANY EXPRESS OR
 * IMPLIED WARRANTIES, INCLUDING, WITHOUT LIMITATION, THE IMPLIED
 * WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR
 * PURPOSE.
 */
 /*
  * Test yymore() with %array when it is called after the scanner switches
  * to another buffer.  The saved text is not in the new buffer, so, as when
  * yymore() is called before the switch, it ends at the switch.  The scanner
  * used to point yytext_ptr before the start of the new buffer, and yyless()
  * then read and wrote outside it.
  * What should happen is:
  * 1. "aaaa" is matched, the scanner switches to a buffer that holds
  *    "bbbbbb", and yymore() is called.
  * 2. "bbbbbb" is matched with token length 6, not 10.  yyless(2) keeps
  *    "bb".
  * 3. The other four "b" characters go back to the input and are matched
  *    one at a time.
  */

%array
%option nounput noyywrap yylineno warn nodefault noinput
%{
#include <string.h>
static int singles;
%}
%%
a{4}	{yy_switch_to_buffer(yy_scan_string("bbbbbb", yyscanner), yyscanner); yymore();}
b{6}	{if (yyleng != 6 || strcmp(yytext, "bbbbbb") != 0) {fprintf(stderr,"ASSERT FAILED: yymore() after a switch.\n"); exit(1);} yyless(2); if (yyleng != 2 || strcmp(yytext, "bb") != 0) {fprintf(stderr,"ASSERT FAILED: yyless(2).\n"); exit(1);}}
b	{++singles; if (singles > 4) {fprintf(stderr,"TEST FAILED: %d:\"%s\".\n", yylineno, yytext); exit(1);}}
\n	;
.	{fprintf(stderr,"TEST FAILED: %d:\"%s\".\n", yylineno, yytext); exit(1);}
%%
int main (int argc, char **argv)
{
    yyscan_t  lexer;
    yylex_init( &lexer );
    yyset_out ( stdout,lexer);
    yyset_in  ( stdin, lexer);
    
    while( yylex(lexer) != YY_NULL )
    {
    }
    yylex_destroy( lexer );
    printf("TEST RETURNING OK.\n");
    return 0;
}
