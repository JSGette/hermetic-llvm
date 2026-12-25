// A small SDK-layout probe, not a replacement for Clang. Both copies of this
// executable accept the same arguments; only the complete install/ can succeed.
#include <stdio.h>
#include <string.h>
#include <windows.h>

int main(void) {
    char path[4096];
    DWORD size = GetModuleFileNameA(NULL, path, sizeof(path));
    if (!size || size >= sizeof(path))
        return 1;
    char *slash = strrchr(path, '\\');
    if (!slash || (size_t)(slash - path) + sizeof("\\..\\x86_64-w64-mingw32\\include\\stdio.h") > sizeof(path))
        return 2;
    strcpy(slash, "\\..\\x86_64-w64-mingw32\\include\\stdio.h");
    FILE *header = fopen(path, "rb");
    if (!header) {
        fprintf(stderr, "incomplete compiler SDK: %s\n", path);
        return 3;
    }
    fclose(header);
    return 0;
}
