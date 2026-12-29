// iOS 16's Layout on iOS 15's own layout engine.
//
// iOS 15 already lays out its containers through SwiftUI._Layout, but that protocol is not exported, so no type outside SwiftUI
// can conform to it. What the engine calls, though, is a class: LayoutComputer.EngineDelegate<_LayoutEngine<L>>, one per layout
// type, through its method table. _CircleLayout is a layout of SwiftUI that nothing uses and that holds one number. The table of
// its delegate is redirected to the functions here, in the app's own memory; no code is changed. The number says which of our
// layouts it stands for (Layout15.swift). The engine itself, with its children, transitions and animations, stays SwiftUI's.
#include <dlfcn.h>
#include <math.h>
#include <stdbool.h>
#include <stdint.h>
#include <string.h>

#define SWIFT __attribute__((swiftcall))
#define SELF __attribute__((swift_context)) void *self

typedef struct { double width, height; } Size;
typedef struct { uint64_t bits; uint8_t none; } OptionalLength;
typedef struct { OptionalLength width, height; } Proposal;      // passed by its address

// The places in the class's table, in words (the descriptor of LayoutComputer.Delegate: nine methods from word 10).
enum { kPriority = 10, kSpacing = 13, kSize = 15, kGeometries = 16, kAlignment = 17, kEngineOffset = 21 };

static inline void **table(void *object) { return (void **)(*(uintptr_t *)object & 0x0000000ffffffff8ull); }
static inline uint64_t bitsOf(double v) { uint64_t b; memcpy(&b, &v, 8); return b; }
static inline double lengthOf(OptionalLength l) { double v; memcpy(&v, &l.bits, 8); return l.none & 1 ? NAN : v; }
static inline OptionalLength optional(double v) { return (OptionalLength){isnan(v) ? 0 : bitsOf(v), isnan(v)}; }

// ---- What a child answers. A length that is not given is NaN on this side. ---------------------------------------------------
void encore15_child_size(void *child, double width, double height, double *out) {
    typedef Size (*Call)(const Proposal *, SELF) SWIFT;
    const Proposal proposal = {optional(width), optional(height)};
    const Size s = ((Call)table(child)[kSize])(&proposal, child);
    out[0] = s.width, out[1] = s.height;
}
double encore15_child_priority(void *child) {
    typedef double (*Call)(SELF) SWIFT;
    return ((Call)table(child)[kPriority])(child);
}
void *encore15_child_spacing(void *child) {
    typedef void *(*Call)(SELF) SWIFT;
    return ((Call)table(child)[kSpacing])(child);
}

// The value of a child's attribute, {seed, delegate}, read the way the engine does: as an input of the rule being computed.
void *encore15_child_delegate(uint32_t rule, uint32_t attribute, const void *type) {
    typedef struct { const void *value; uint64_t flags; } Value;
    static Value (*input)(uint32_t, uint32_t, uint32_t, const void *);
    if (!input) input = (Value(*)(uint32_t, uint32_t, uint32_t, const void *))dlsym(RTLD_DEFAULT, "AGGraphGetInputValue");
    if (!input || attribute == 2 || !attribute) return NULL;       // 2: no attribute
    const void *const *value = input(rule, attribute, 0, type).value;
    return value ? (void *)value[1] : NULL;
}

// ---- What the engine asks us --------------------------------------------------------------------------------------------------
void *encore15_engine(void *object) { return (char *)object + (uintptr_t)table(object)[kEngineOffset]; }

SWIFT void encore15_our_size(void *object, double width, double height, double *out);
SWIFT void *encore15_our_geometries(void *object, const double *size, double x, double y);
SWIFT bool encore15_our_alignment(void *object, uint64_t key, const double *size, double *out);
SWIFT void *encore15_our_spacing(void *object);
SWIFT double encore15_our_priority(void *object);

static SWIFT Size size(const Proposal *proposal, SELF) {
    double out[2];
    encore15_our_size(self, lengthOf(proposal->width), lengthOf(proposal->height), out);
    return (Size){out[0], out[1]};
}
static SWIFT void *geometries(double width, double height, double proposedWidth, double proposedHeight, double x, double y, SELF) {
    const double size[4] = {width, height, proposedWidth, proposedHeight};
    return encore15_our_geometries(self, size, x, y);
}
static SWIFT OptionalLength alignment(uint64_t key, double width, double height, double proposedWidth, double proposedHeight, SELF) {
    const double size[4] = {width, height, proposedWidth, proposedHeight};
    double out = 0;
    const bool found = encore15_our_alignment(self, key, size, &out);
    return found ? (OptionalLength){bitsOf(out), 0} : (OptionalLength){0, 1};
}
static SWIFT void *spacing(SELF) { return encore15_our_spacing(self); }
static SWIFT double priority(SELF) { return encore15_our_priority(self); }

// `type` is the class above for _CircleLayout. The memory is the Swift runtime's, made for this instance of the generic class.
void encore15_redirect(void **type) {
    type[kPriority] = (void *)priority;
    type[kSpacing] = (void *)spacing;
    type[kSize] = (void *)size;
    type[kGeometries] = (void *)geometries;
    type[kAlignment] = (void *)alignment;
}
