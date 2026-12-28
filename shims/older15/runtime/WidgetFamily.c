// WidgetFamily accessory cases were added in iOS 16. WidgetKit callers load these enum case
// words directly, so weak-linking them to NULL crashes when an iOS 16 app touches them.
// Map them onto two distinct native iOS 15.6 families.
#include <dlfcn.h>
#include <stdint.h>

__attribute__((visibility("default"))) uint32_t encore_accessory_circular
    __asm__("_$s9WidgetKit0A6FamilyO17accessoryCircularyA2CmFWC") = 0;
__attribute__((visibility("default"))) uint32_t encore_accessory_rectangular
    __asm__("_$s9WidgetKit0A6FamilyO20accessoryRectangularyA2CmFWC") = 0;

__attribute__((constructor)) static void encoreWidgetFamilyFallback(void) {
    void *kit = dlopen("/System/Library/Frameworks/WidgetKit.framework/WidgetKit", RTLD_LAZY);
    const uint32_t *small = (const uint32_t *)dlsym(kit ? kit : RTLD_DEFAULT,
        "$s9WidgetKit0A6FamilyO11systemSmallyA2CmFWC");
    const uint32_t *medium = (const uint32_t *)dlsym(kit ? kit : RTLD_DEFAULT,
        "$s9WidgetKit0A6FamilyO12systemMediumyA2CmFWC");
    if (small) encore_accessory_circular = *small;
    if (medium) encore_accessory_rectangular = *medium;
}
