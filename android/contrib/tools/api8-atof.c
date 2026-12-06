/* NDK r10e's API 8 libc stub omits atof although strtod is present. */
#include <stdlib.h>

double atof(const char *text)
{
    return strtod(text, 0);
}
