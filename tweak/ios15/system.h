#pragma once
// iOS 15.6 (19G71) only for now: one library for the first RootHide target, and no features enabled until each is ported and tested.
static const char *const kProvided15[] = {
    "/usr/lib/EncoreApps16.dylib",
};
static const ELSystem kSystem15 = {
    .major = 15, .oldestMinor = 6, .newestMinor = 6, .byMinor = true,
    .provided = kProvided15, .providedCount = sizeof kProvided15 / sizeof *kProvided15,
    .runtimeHooks = "", .fromOriginals = true, .uikit = false, .packs = false, .arriveLate = false,
    .capabilities = ELCapPatch | ELCapAutomatic | ELCapLaunchGating,
};
