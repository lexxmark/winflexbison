



m4_ifdef(M4_TEST_ENABLEDEBUG, define(`M4_TEST_INITHOOK', `flex_debug = 1;')) 






%{
#include "config.h"
#include <stdio.h>
%}
%option tables-verify tables-file="tableopts_ver_c99-CaexF.ver.tables"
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
 /* The simple grammar used as a test of table-compression options */

%option 8bit
%option nounput nomain noyywrap noinput
%option warn yylineno
%%

foo|bar         ;
[[:digit:]]+    ;
[[:blank:]]+    ;
.|\n            ;
%%
int main (int argc, char **argv)
{
    FILE *fp;
    yyin = stdin;
    yyout = stdout;
    if((fp  = fopen(argv[1],"rb"))== NULL)
        yypanic("could not open tables file for reading");

    if(yytables_fload(fp) < 0)
        yypanic("yytables_fload returned < 0");
    exit(0);
    
    while( yylex() != YY_NULL )
    {
    }
    yytables_destroy();
    printf("TEST RETURNING OK.\n");
    return 0;
}
