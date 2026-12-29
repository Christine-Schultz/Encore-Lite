// Two functions of the Swift runtime that iOS 15.6 has and 15.0 does not. "Not unique" is always a safe answer (the caller copies), so an object of
// Objective-C's own, which these two cannot count, gets it.
#include <stdint.h>
extern _Bool swift_isUniquelyReferencedNonObjC_nonNull(const void *);
extern _Bool swift_isUniquelyReferencedNonObjC_nonNull_bridgeObject(uintptr_t);
__attribute__((visibility("default"))) _Bool swift_isUniquelyReferenced_nonNull(const void *object) { return swift_isUniquelyReferencedNonObjC_nonNull(object); }
__attribute__((visibility("default"))) _Bool swift_isUniquelyReferenced_nonNull_bridgeObject(uintptr_t bits) { return swift_isUniquelyReferencedNonObjC_nonNull_bridgeObject(bits); }
