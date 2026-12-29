// clang -Wall -Werror tweak/tests/DecryptDayMode.c -o /tmp/mode && /tmp/mode        as it ships; again with -DEL_DECRYPT_DAY_AVAILABLE=1
#include <assert.h>
#include <stdio.h>
#include "../DecryptDayMode.h"

int main(void) {
    // ELNeedsDecryptDay: an app needs iOS 26 or later.
    assert(ELNeedsDecryptDay("26.0") && ELNeedsDecryptDay("27") && !ELNeedsDecryptDay("18.7") && !ELNeedsDecryptDay("") && !ELNeedsDecryptDay(NULL));
    // ELDecryptDayOn: the flag file present means on, absent means off. While decrypt.day is not available it is always off. Only exercised when the real flag is not already
    // set, so a developer's own setting on this machine is never clobbered.
    if (access(EL_DECRYPT_DAY_FILE, F_OK) != 0) {
        assert(!ELDecryptDayOn());
        FILE *f = fopen(EL_DECRYPT_DAY_FILE, "w"); assert(f); fputs("on", f); fclose(f);
        assert(ELDecryptDayOn() == EL_DECRYPT_DAY_AVAILABLE);
        assert(unlink(EL_DECRYPT_DAY_FILE) == 0);
        assert(!ELDecryptDayOn());
    }
    puts("decrypt.day switch passed");
    return 0;
}
