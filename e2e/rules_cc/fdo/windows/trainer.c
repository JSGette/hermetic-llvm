#include <stdio.h>
#include <string.h>
#include <windows.h>

static int read_asset(const char *dir, const char *relative) {
    char path[4096];
    if (snprintf(path, sizeof(path), "%s\\%s", dir, relative) >= sizeof(path))
        return 0;
    FILE *f = fopen(path, "rb");
    if (!f)
        return 0;
    int value = fgetc(f);
    fclose(f);
    return value == '4';
}

int main(void) {
    char dir[4096];
    DWORD size = GetModuleFileNameA(NULL, dir, sizeof(dir));
    if (!size || size >= sizeof(dir))
        return 1;
    char *slash = strrchr(dir, '\\');
    if (!slash)
        return 2;
    *slash = '\0';
    if (!read_asset(dir, "..\\assets\\asset.txt") ||
        !read_asset(dir, "..\\mapped\\symlink.txt") ||
        !read_asset(dir, "..\\mapped\\root.txt"))
        return 3;

    char dll[4096];
    if (snprintf(dll, sizeof(dll), "%s\\runtime.dll", dir) >= sizeof(dll))
        return 4;
    HMODULE module = LoadLibraryA(dll);
    if (!module)
        return 5;
    typedef int (*probe_fn)(int);
    probe_fn probe = (probe_fn)GetProcAddress(module, "runtime_probe");
    int result = probe && probe(41) == 42 ? 0 : 6;
    FreeLibrary(module);
    return result;
}
