extension String {
  // The standard library's function works on the string's bytes; this one on its scalars, with the same recognizer.
  public func _wordIndex(after i: String.Index) -> String.Index {
    let scalars = unicodeScalars
    guard i < scalars.endIndex else { return i }
    var recognizer = Unicode._WordRecognizer(after: scalars[i])
    var i = scalars.index(after: i)
    var candidate = i
    while i < scalars.endIndex {
      let r = recognizer.hasBreak(before: scalars[i])
      if r.setCandidate { candidate = i }
      if r.breakAtCandidate { return candidate }
      if r.breakHere { return i }
      scalars.formIndex(after: &i)
    }
    return recognizer.hasCandidateBreakAtEnd() ? candidate : i
  }
}

// From the standard library's UnicodeHelpers.swift, for text already known to be valid.
internal func _decodeScalar(_ utf8: UnsafeBufferPointer<UInt8>, startingAt i: Int) -> (Unicode.Scalar, scalarLength: Int) {
  let first = UInt32(utf8[i])
  func next(_ n: Int) -> UInt32 { UInt32(utf8[i &+ n]) & 0x3f }
  if first < 0x80 { return (Unicode.Scalar(_unchecked(first)), 1) }
  if first < 0xe0 { return (Unicode.Scalar(_unchecked((first & 0x1f) << 6 | next(1))), 2) }
  if first < 0xf0 { return (Unicode.Scalar(_unchecked((first & 0x0f) << 12 | next(1) << 6 | next(2))), 3) }
  return (Unicode.Scalar(_unchecked((first & 0x07) << 18 | next(1) << 12 | next(2) << 6 | next(3))), 4)
}
private func _unchecked(_ value: UInt32) -> Unicode.Scalar { Unicode.Scalar(value) ?? "\u{fffd}" }
extension Unicode.Scalar { fileprivate init(_ scalar: Unicode.Scalar) { self = scalar } }

extension String {
  // The start of the character that `i` is in.
  public func _index(roundingDown i: Index) -> Index {
    let scalars = unicodeScalars
    guard i > startIndex, i < endIndex, let i = i.samePosition(in: scalars) ?? scalars.indices(before: i) else { return i }
    let previous = index(before: i)
    return index(after: previous) > i ? previous : i
  }
}
extension Substring {
  public func _index(roundingDown i: Index) -> Index {
    let scalars = unicodeScalars
    guard i > startIndex, i < endIndex, let i = i.samePosition(in: base.unicodeScalars) ?? scalars.indices(before: i) else { return i }
    let previous = index(before: i)
    return index(after: previous) > i ? previous : i
  }
}
extension BidirectionalCollection where Index == String.Index, Element == Unicode.Scalar {
  // An index in the middle of a scalar's bytes: the scalar's start.
  fileprivate func indices(before i: Index) -> Index? {
    var at = endIndex
    while at > startIndex { formIndex(before: &at); if at <= i { return at } }
    return nil
  }
}
