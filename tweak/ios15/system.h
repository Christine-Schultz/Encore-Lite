#pragma once
// iOS 15.6 (RootHide): the iOS 15 Lite library and its companion libraries, with patching, decryption, launch gating and App Store hooks enabled.
static const char *const kProvided15[] = {
    "/usr/lib/EncoreApps16.dylib", "/usr/lib/swift/libswiftObservation.dylib", "/usr/lib/swift/libswiftSynchronization.dylib",
    "/usr/lib/swift/libswift_errno.dylib", "/usr/lib/swift/libswift_stdio.dylib", "/usr/lib/swift/libswift_signal.dylib",
    "/System/Library/Frameworks/ImagePlayground.framework/ImagePlayground",
    "/System/Library/Frameworks/ContactProvider.framework/ContactProvider",
};
static const ELSystem kSystem15 = {
    .major = 15, .oldestMinor = 6, .newestMinor = 6, .byMinor = true,
    .provided = kProvided15, .providedCount = sizeof kProvided15 / sizeof *kProvided15,
    .runtimeHooks = "", .fromOriginals = true, .uikit = false, .packs = false, .arriveLate = false,
    .capabilities = ELCapPatch | ELCapAutomatic | ELCapLaunchGating | ELCapInstaller | ELCapEncrypted,
};
