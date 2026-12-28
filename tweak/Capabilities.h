#pragma once
// What the shared hooks, patcher and control app may do on the running system.
#include "System.h"
#include <string.h>

static inline bool ELCapabilityEnabled(uint32_t capability) {
    const ELSystem *here = ELSystemHere();
    return here && (here->capabilities & capability) == capability;
}

// The fixture test bundle keeps its forced update path on every supported system.
static inline bool ELFixtureBundle(NSString *identifier) {
    return [identifier isEqual:@"dev.px86.encorecompatpatched"];
}
// Every supported system handles ordinary third-party apps; no iOS 15 trial allowlist.
static inline bool ELBundleAllowed(NSString *identifier, NSString *version) {
    (void)identifier;
    (void)version;
    return ELSystemHere() != NULL;
}
