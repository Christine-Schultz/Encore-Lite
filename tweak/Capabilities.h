#pragma once
// What the shared hooks, patcher and control app may do on the running system.
#include "System.h"

static inline bool ELCapabilityEnabled(uint32_t capability) {
    const ELSystem *here = ELSystemHere();
    return here && (here->capabilities & capability) == capability;
}

// The first iOS 15.6 milestone accepts only the verified unencrypted fixture; iOS 16/17 keep their normal app handling.
static inline bool ELBundleAllowed(NSString *identifier) {
    const ELSystem *here = ELSystemHere();
    if (!here) return false;
    if (here->major == 15) return [identifier isEqual:@"dev.px86.encorecompatpatched"];
    return YES;
}
