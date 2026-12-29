// GOT-rebinding MSHookFunction for TrollStore injection.
// EncoreApps16 finds MSHookFunction via dlsym(RTLD_DEFAULT). Inline
// patching dyld-cache code is blocked in a TrollStore app process
// (verified 2026-12-29), so instead rebind every loaded image's
// __got / __la_symbol_ptr slots that point at the target.
typedef unsigned long size_t;
typedef unsigned long uintptr_t;
typedef unsigned int uint32_t;
typedef unsigned long long uint64_t;
#define NULL ((void *)0)

extern unsigned int _dyld_image_count(void);
extern const void *_dyld_get_image_header(unsigned int);
extern long _dyld_get_image_vmaddr_slide(unsigned int);
extern const char *_dyld_get_image_name(unsigned int);
extern int mprotect(void *, unsigned long, int);
extern void *fopen(const char *, const char *);
extern int fprintf(void *, const char *, ...);
extern int fclose(void *);
extern char *getenv(const char *);
extern int snprintf(char *, unsigned long, const char *, ...);

struct mach_header_64 {
    uint32_t magic, cputype, cpusubtype, filetype, ncmds, sizeofcmds, flags, reserved;
};
struct load_command { uint32_t cmd, cmdsize; };
struct segment_command_64 {
    uint32_t cmd, cmdsize; char segname[16];
    uint64_t vmaddr, vmsize, fileoff, filesize;
    int maxprot, initprot; uint32_t nsects, flags;
};
struct section_64 {
    char sectname[16], segname[16];
    uint64_t addr, size; uint32_t offset, align, reloff, nreloc, flags;
    uint32_t reserved1, reserved2, reserved3;
};

static uintptr_t strip_pac(uintptr_t p) {
    // arm64e PAC lives in the high bits; user addresses fit in 47 bits.
    return p & 0x00007fffffffffffULL;
}

static int name_eq(const char *a, const char *b) {
    while (*a && *a == *b) { a++; b++; }
    return *a == *b;
}

static void *logf;
static void log_line(const char *fmt, long a, long b) {
    if (!logf) {
        char path[1024];
        const char *home = getenv("HOME");
        snprintf(path, sizeof path, "%s/Documents/encore-gothook.txt",
                 home ? home : "/tmp");
        logf = fopen(path, "a");
    }
    if (logf) { fprintf(logf, fmt, a, b); fprintf(logf, "\n"); fclose(logf); logf = NULL; }
}

void MSHookFunction(void *target, void *replacement, void **original) {
    if (original) *original = target;
    uintptr_t want = strip_pac((uintptr_t)target);
    long patched = 0, images = 0;
    unsigned int count = _dyld_image_count();
    for (unsigned int i = 0; i < count; i++) {
        const char *name = _dyld_get_image_name(i);
        int in_app = 0;
        if (name) for (const char *p = name; *p; p++)
            if (p[0]=='.' && p[1]=='a' && p[2]=='p' && p[3]=='p' && p[4]=='/') in_app = 1;
        if (!in_app) continue;  // cache images: section addrs already slid
        const struct mach_header_64 *mh = _dyld_get_image_header(i);
        if (!mh || mh->magic != 0xfeedfacf) continue;
        long slide = _dyld_get_image_vmaddr_slide(i);
        const char *cmd = (const char *)(mh + 1);
        for (uint32_t c = 0; c < mh->ncmds; c++) {
            const struct load_command *lc = (const struct load_command *)cmd;
            if (lc->cmd == 0x19) {  // LC_SEGMENT_64
                const struct segment_command_64 *seg =
                    (const struct segment_command_64 *)cmd;
                const struct section_64 *sect =
                    (const struct section_64 *)(seg + 1);
                for (uint32_t s = 0; s < seg->nsects; s++, sect++) {
                    uint32_t type = sect->flags & 0xff;
                    // S_LAZY_SYMBOL_POINTERS=7, S_NON_LAZY_SYMBOL_POINTERS=6
                    if (type != 6 && type != 7) continue;
                    uintptr_t *slots =
                        (uintptr_t *)(sect->addr + (uintptr_t)slide);
                    size_t n = sect->size / sizeof(uintptr_t);
                    int made_writable = 0;
                    for (size_t k = 0; k < n; k++) {
                        if (strip_pac(slots[k]) != want) continue;
                        if (!made_writable) {
                            uintptr_t page = (uintptr_t)slots & ~0x3fffULL;
                            mprotect((void *)page,
                                     ((sect->size + 0x3fff) & ~0x3fffULL) + 0x4000,
                                     1 | 2);  // RW; __DATA_CONST is RO after fixup
                            made_writable = 1;
                        }
                        slots[k] = (uintptr_t)replacement;
                        patched++;
                    }
                }
            }
            cmd += lc->cmdsize;
        }
        images++;
    }
    log_line("MSHookFunction target=%p patched=%ld", (long)target, patched);
    (void)images;
}

__attribute__((constructor)) static void gothook_init(void) {
    log_line("libEncoreGOTHook loaded, MSHookFunction ready %ld %ld", 0, 0);
}
