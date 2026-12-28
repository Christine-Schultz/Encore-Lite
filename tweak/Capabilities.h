#pragma once
// What the shared hooks, patcher and control app may do on the running system.
#include "System.h"

static inline bool ELCapabilityEnabled(uint32_t capability) {
    const ELSystem *here = ELSystemHere();
    return here && (here->capabilities & capability) == capability;
}

// The iOS 15 compatibility fixture keeps its forced update path so rollback and repatching can be tested on device.
static inline bool ELFixtureBundle(NSString *identifier) {
    return [identifier isEqual:@"dev.px86.encorecompatpatched"];
}
