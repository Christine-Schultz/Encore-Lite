// Inline MSHookFunction: overwrite target prologue with absolute jump to
// replacement; original = trampoline (copied prologue + jump back).
// Requires the process to be allowed to modify dyld-cache code pages
// (dynamic-codesigning entitlement experiment, 2026-12-29).
typedef unsigned long size_t;
typedef unsigned long uintptr_t;
typedef unsigned int uint32_t;
#define NULL ((void *)0)
extern int mprotect(void *, unsigned long, int);
extern void *mmap(void *, unsigned long, int, int, int, long);
extern void *fopen(const char *, const char *);
extern int fprintf(void *, const char *, ...);
extern int fclose(void *);
extern char *getenv(const char *);
extern int snprintf(char *, unsigned long, const char *, ...);
extern void __clear_cache(void *, void *);

static void log_line(const char *fmt, long a, long b) {
    char path[1024];
    const char *home = getenv("HOME");
    snprintf(path, sizeof path, "%s/Documents/encore-inlinehook.txt",
             home ? home : "/tmp");
    void *f = fopen(path, "a");
    if (f) { fprintf(f, fmt, a, b); fprintf(f, "\n"); fclose(f); }
}

// ldr x16, #8 ; br x16 ; .quad addr   (16 bytes)
static void write_jump(uint32_t *at, void *dest) {
    at[0] = 0x58000050;  // ldr x16, 8
    at[1] = 0xd61f0200;  // br x16
    *(void **)(at + 2) = dest;
}

void MSHookFunction(void *target, void *replacement, void **original) {
    uintptr_t page = (uintptr_t)target & ~0x3fffULL;
    int rc = mprotect((void *)page, 0x8000, 1 | 2);  // RW
    log_line("inline target=%p mprotect=%ld", (long)target, rc);
    if (rc != 0) { if (original) *original = target; return; }
    if (original) {
        // trampoline: 4 copied insns + jump back to target+16
        uint32_t *tr = mmap(NULL, 0x4000, 1 | 2 | 4, 0x1002, -1, 0);
        if (tr == (void *)-1) { *original = target; }
        else {
            for (int i = 0; i < 4; i++) tr[i] = ((uint32_t *)target)[i];
            write_jump(tr + 4, (char *)target + 16);
            __clear_cache(tr, tr + 8);
            *original = tr;
        }
    }
    write_jump((uint32_t *)target, replacement);
    __clear_cache(target, (char *)target + 16);
    mprotect((void *)page, 0x8000, 1 | 4);  // RX
}

__attribute__((constructor)) static void inlinehook_init(void) {
    log_line("libEncoreInlineHook loaded %ld %ld", 0, 0);
}
