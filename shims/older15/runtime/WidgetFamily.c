// The sizes a widget has on the Lock Screen since iOS 16. An app reads the number of a case before it compares or names one: each gets
// one that no size of iOS 15 has. FamilyFilter.swift takes them out of what a widget says it supports.
#include <stdint.h>

#define FAMILY(id, name, number) __attribute__((visibility("default"))) extern const uint32_t id __asm__("_$s9WidgetKit0A6FamilyO" name "yA2CmFWC"); const uint32_t id = number;
FAMILY(encore_accessory_circular, "17accessoryCircular", 0xf0)
FAMILY(encore_accessory_rectangular, "20accessoryRectangular", 0xf1)
FAMILY(encore_accessory_inline, "15accessoryInline", 0xf2)
FAMILY(encore_accessory_corner, "15accessoryCorner", 0xf3)
