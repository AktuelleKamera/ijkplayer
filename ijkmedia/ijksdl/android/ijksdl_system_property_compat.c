/* Weak fallback for 64-bit NDK r10e stubs without the private property symbol. */
#include <sys/system_properties.h>

__attribute__((weak))
int __system_property_get(const char *name, char *value)
{
    (void) name;
    if (value) value[0] = '\0';
    return 0;
}
