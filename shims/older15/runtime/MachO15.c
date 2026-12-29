// <mach-o/utils.h> (iOS 16), for iOS 15: crash reporters ask it about the program.
#include <errno.h>
#include <mach/machine.h>
#include <mach-o/loader.h>

__attribute__((visibility("default"))) const char *encoreArchName(cpu_type_t type, cpu_subtype_t subtype) __asm__("_macho_arch_name_for_cpu_type");
const char *encoreArchName(cpu_type_t type, cpu_subtype_t subtype) {
    if (type == CPU_TYPE_ARM64) return (subtype & ~CPU_SUBTYPE_MASK) == CPU_SUBTYPE_ARM64E ? "arm64e" : "arm64";
    if (type == CPU_TYPE_X86_64) return "x86_64";
    if (type == CPU_TYPE_ARM64_32) return "arm64_32";
    if (type == CPU_TYPE_ARM) return "armv7";
    return 0;
}
extern const struct mach_header *_dyld_get_image_header(uint32_t);
__attribute__((visibility("default"))) const char *encoreHeaderName(const struct mach_header *header) __asm__("_macho_arch_name_for_mach_header");
const char *encoreHeaderName(const struct mach_header *header) {
    if (!header) header = _dyld_get_image_header(0);
    return header ? encoreArchName(header->cputype, header->cpusubtype) : 0;
}
__attribute__((visibility("default"))) int encoreEachSlice(const char *path, void (^block)(const struct mach_header *, uint64_t, uint64_t, _Bool *)) __asm__("_macho_for_each_slice");
int encoreEachSlice(const char *path, void (^block)(const struct mach_header *, uint64_t, uint64_t, _Bool *)) { return ENOTSUP; }
