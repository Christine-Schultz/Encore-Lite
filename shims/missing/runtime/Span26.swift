// Span of iOS 26: apps bring its code with them, but not the type. Module Swift (module-abi-name).
@frozen public struct Span<Element: ~Copyable>: ~Escapable, Copyable, BitwiseCopyable {
  @usableFromInline internal let _pointer: UnsafeRawPointer?
  @usableFromInline internal let _count: Int
  @lifetime(immortal) public init() { _pointer = nil; _count = 0 }
}

// The place an app fills when it makes an array of a known size. Its functions come with the app, but not the type either.
@frozen public struct OutputSpan<Element: ~Copyable>: ~Copyable, ~Escapable {
  @usableFromInline internal let _pointer: UnsafeMutableRawPointer?
  public let capacity: Int
  @usableFromInline internal var _count: Int
  @lifetime(immortal) public init() { _pointer = nil; capacity = 0; _count = 0 }
  deinit {
    if _count > 0, let _pointer { _pointer.assumingMemoryBound(to: Element.self).deinitialize(count: _count) }
  }
}
