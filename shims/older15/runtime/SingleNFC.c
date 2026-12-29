// The single scalar a character composes to (NFC), or a value that is no scalar when it stays more than one.
#include <CoreFoundation/CoreFoundation.h>

uint32_t _encore_single_nfc(const uint8_t *utf8, intptr_t count) {
    const uint32_t none = 0xffffffff;
    if (count <= 0) return none;
    CFMutableStringRef text = CFStringCreateMutable(NULL, 0);
    CFStringRef part = CFStringCreateWithBytes(NULL, utf8, count, kCFStringEncodingUTF8, false);
    uint32_t result = none;
    if (text && part) {
        CFStringAppend(text, part);
        CFStringNormalize(text, kCFStringNormalizationFormC);
        const CFIndex length = CFStringGetLength(text);
        const UniChar first = length ? CFStringGetCharacterAtIndex(text, 0) : 0;
        if (length == 1) result = first;
        else if (length == 2 && CFStringIsSurrogateHighCharacter(first))
            result = CFStringGetLongCharacterForSurrogatePair(first, CFStringGetCharacterAtIndex(text, 1));
    }
    if (part) CFRelease(part);
    if (text) CFRelease(text);
    return result;
}
