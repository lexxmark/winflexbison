/* A stand-in "xsltproc" for winflexbison.grammar_security. win_bison --html
   runs "xsltproc -o OUT.html XSL IN.xml"; this one just writes OUT.html with
   a fixed marker, so the test can see that the spawn really happened and
   does not depend on whether the machine has a real xsltproc. */
#include <stdio.h>
#include <string.h>

int main(int argc, char **argv)
{
    int i;
    for (i = 1; i + 1 < argc; ++i)
    {
        if (strcmp(argv[i], "-o") == 0)
        {
            FILE *f = fopen(argv[i + 1], "w");
            if (!f)
                return 2;
            fputs("FAKE_XSLTPROC_RAN\n", f);
            fclose(f);
            return 0;
        }
    }
    return 3; /* no -o: not the command line win_bison builds */
}
