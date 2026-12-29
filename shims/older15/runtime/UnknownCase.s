// The number of an enum's case that iOS 15 does not have (tweak/patcher/rewrite.cpp puts this where the import would be empty). No enum
// has that many cases, so comparing with it is false.
    .section __TEXT,__const
    .globl _encore_unknown_case
    .p2align 2
_encore_unknown_case:
    .long 0xfe
