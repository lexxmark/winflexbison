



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
 * Test character-class matching
 */

%option 8bit
%option nounput nomain noyywrap noinput
%option warn
%%

^"^alpha:"[[:^alpha:]]+@alpha@\n                          {yyecho();}
^"^digit:"[[:^digit:]]+@digit@\n                          {yyecho();}
^"^alnum:"[[:^alnum:]]+@alnum@\n                          {yyecho();}
^"^upper:"[[:^upper:]]+@upper@\n                          {yyecho();}
^"^lower:"[[:^lower:]]+@lower@\n                          {yyecho();}
^"^space:"[[:^space:]]+@space@\n                          {yyecho();}
^"^blank:"[[:^blank:]]+@blank@\n                          {yyecho();}
^"^punct:"[[:^punct:]]+@punct@\n                          {yyecho();}
^"^cntrl:"[[:^cntrl:]]+@cntrl@\n                          {yyecho();}
^"^xdigit:"[[:^xdigit:]]+@xdigit@\n                       {yyecho();}

^"a-d:"[[:alpha:]]{-}[[:digit:]]+@a-d@\n                  {yyecho();}
^"l-xyz:"([[:lower:]]{-}[xyz])+@l-xyz@\n                  {yyecho();}
^"abcd-bc:"([abcd]{-}[bc])+@abcd-bc@\n                    {yyecho();}
^"abcde-b-c:"([abcde]{-}[b]{-}[c])+@abcde-b-c@\n          {yyecho();}
^"^XY-^XYZ:"([^XY]{-}[^XYZ])+@^XY-^XYZ@\n                 {yyecho();}

^"a+d:"([[:alpha:]]{+}[[:digit:]])+"@a+d@"\n              {yyecho();}
^"a-u+Q:"([[:alpha:]]{-}[[:upper:]]{+}[Q])+"@a-u+Q@"\n    {yyecho();}

^"ia:"(?i:a)+@ia@\n                                       {yyecho();}
^"iabc:"(?i:abc)+@iabc@\n                                 {yyecho();}
^"ia-c:"(?i:[a-c]+)@ia-c@\n                               {yyecho();}

    /* We don't want this one to match. */
^"check-a:"(?i:(?-i:A))@\n                                {fprintf(stderr,"TEST FAILED: %d:\"%s\".\n", yylineno, yytext); exit(1);}
^"check-a:"(?i:(?-i:(?i:A)))@\n                           {yyecho();}

    /* We don't want this one to match. */
^"dot-all-1:"(?-s:XXX.*)@dot-all-1@\n                     {fprintf(stderr,"TEST FAILED: %d:\"%s\".\n", yylineno, yytext); exit(1);} 
^"dot-all-1:"(?s:XXX.*)@dot-all-1@\n                      {yyecho();}

^"x1:"(?x:   a | b  )+@x1@\n                              {yyecho();}
^"x2:"(?x:   a |
        (?# Comment )
    b
    )+@x2@\n                                              {yyecho();}


.|\n                                                      {fprintf(stderr,"TEST FAILED: %d:\"%s\".\n", yylineno, yytext); exit(1);}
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
