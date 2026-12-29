// A property descriptor that says nothing: a key path then uses what the program itself knows of the property. The patcher puts it
// where a descriptor is missing on iOS 15, whose Swift does not check for none.
    .section __TEXT,__const
    .globl _encore_trivial_property
    .p2align 2
_encore_trivial_property:
    .long 0
