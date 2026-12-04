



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

/* Test that yylineno counts newlines matched by the default rule.
 * Only words have a rule of their own, so every digit, space,
 * punctuation mark and newline in the input is matched by the
 * default rule. The input has six newlines, so yylineno is 7 at EOF.
 * See https://github.com/westes/flex/issues/397.
 */
%option 8bit
%option nounput nomain noyywrap noinput yylineno
%option warn

WORD [[:alpha:]]+

%%
{WORD}
<<EOF>>  {if (!(yylineno == 7)) {fprintf(stderr,"ASSERT FAILED: %d:\"%s\"\n", yylineno, yytext); exit(1);} yyterminate();}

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
