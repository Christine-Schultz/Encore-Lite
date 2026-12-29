// Swift.Clock, Swift.InstantProtocol, Swift.ContinuousClock on iOS 15.6.
// Declarations and ABI match swift-6.4.2 stdlib/public/Concurrency/Clock.swift,
// ContinuousClock.swift and stdlib/public/core/{Instant,DurationProtocol}.swift.
// Built with -module-abi-name Swift so clients' Swift module imports resolve here.
import Darwin

public protocol DurationProtocol: Comparable, AdditiveArithmetic, Sendable {
  static func / (lhs: Self, rhs: Int) -> Self
  static func /= (lhs: inout Self, rhs: Int)
  static func * (lhs: Self, rhs: Int) -> Self
  static func *= (lhs: inout Self, rhs: Int)
  static func / (lhs: Self, rhs: Self) -> Double
}

extension DurationProtocol {
  public static func /= (lhs: inout Self, rhs: Int) { lhs = lhs / rhs }
  public static func *= (lhs: inout Self, rhs: Int) { lhs = lhs * rhs }
}

extension Duration: DurationProtocol {}

public protocol InstantProtocol<Duration>: Comparable, Hashable, Sendable {
  associatedtype Duration: DurationProtocol
  func advanced(by duration: Duration) -> Self
  func duration(to other: Self) -> Duration
}

public protocol Clock<Duration>: Sendable {
  associatedtype Duration
  associatedtype Instant: InstantProtocol where Instant.Duration == Duration
  var now: Instant { get }
  var minimumResolution: Instant.Duration { get }
  func sleep(until deadline: Instant, tolerance: Instant.Duration?) async throws
}

extension Clock {
  public func sleep(for duration: Instant.Duration, tolerance: Instant.Duration? = nil) async throws {
    try await sleep(until: now.advanced(by: duration), tolerance: tolerance)
  }
  public func measure(_ work: () throws -> Void) rethrows -> Instant.Duration {
    let start = now
    try work()
    return start.duration(to: now)
  }
}

public struct ContinuousClock: Sendable {
  public struct Instant: Sendable {
    internal var _value: Duration
    internal init(_value: Duration) { self._value = _value }
  }
  public init() {}
}

extension ContinuousClock.Instant: Codable {}

extension Duration {
  internal init(_seconds s: Int64, nanoseconds n: Int64) {
    self.init(secondsComponent: s, attosecondsComponent: n * 1_000_000_000)
  }
}

extension Clock where Self == ContinuousClock {
  public static var continuous: ContinuousClock { ContinuousClock() }
}

extension ContinuousClock: Clock {
  public var now: ContinuousClock.Instant { ContinuousClock.now }
  public var minimumResolution: Duration {
    var ts = timespec()
    clock_getres(CLOCK_MONOTONIC_RAW, &ts)
    return Duration(_seconds: Int64(ts.tv_sec), nanoseconds: Int64(ts.tv_nsec))
  }
  public static var now: ContinuousClock.Instant {
    var ts = timespec()
    clock_gettime(CLOCK_MONOTONIC_RAW, &ts)
    return Instant(_value: Duration(_seconds: Int64(ts.tv_sec), nanoseconds: Int64(ts.tv_nsec)))
  }
  public func sleep(until deadline: Instant, tolerance: Duration? = nil) async throws {
    let current = ContinuousClock.now
    guard current < deadline else { return }
    let delta = deadline._value - current._value
    let (seconds, attoseconds) = delta.components
    var ns: UInt64 = 0
    if seconds > 0 {
      let (scaled, overflow1) = UInt64(seconds).multipliedReportingOverflow(by: 1_000_000_000)
      let extra = UInt64(max(0, attoseconds / 1_000_000_000))
      let (sum, overflow2) = scaled.addingReportingOverflow(extra)
      ns = (overflow1 || overflow2) ? UInt64.max : sum
    } else if seconds == 0 && attoseconds > 0 {
      ns = UInt64(attoseconds / 1_000_000_000)
    }
    if ns > 0 { try await Task<Never, Never>.sleep(nanoseconds: ns) }
  }
}

extension ContinuousClock {
  public var systemEpoch: Instant { unsafeBitCast(Duration.seconds(0), to: Instant.self) }
}

extension ContinuousClock.Instant: InstantProtocol {
  public static var now: ContinuousClock.Instant { ContinuousClock.now }
  public func advanced(by duration: Duration) -> ContinuousClock.Instant {
    ContinuousClock.Instant(_value: _value + duration)
  }
  public func duration(to other: ContinuousClock.Instant) -> Duration {
    other._value - _value
  }
  public func hash(into hasher: inout Hasher) { hasher.combine(_value) }
  public static func == (lhs: ContinuousClock.Instant, rhs: ContinuousClock.Instant) -> Bool { lhs._value == rhs._value }
  public static func < (lhs: ContinuousClock.Instant, rhs: ContinuousClock.Instant) -> Bool { lhs._value < rhs._value }
  public static func + (lhs: ContinuousClock.Instant, rhs: Duration) -> ContinuousClock.Instant { lhs.advanced(by: rhs) }
  public static func += (lhs: inout ContinuousClock.Instant, rhs: Duration) { lhs = lhs.advanced(by: rhs) }
  public static func - (lhs: ContinuousClock.Instant, rhs: Duration) -> ContinuousClock.Instant { lhs.advanced(by: .zero - rhs) }
  public static func -= (lhs: inout ContinuousClock.Instant, rhs: Duration) { lhs = lhs.advanced(by: .zero - rhs) }
  public static func - (lhs: ContinuousClock.Instant, rhs: ContinuousClock.Instant) -> Duration { rhs.duration(to: lhs) }
}

// Measures time while the device is awake. Declarations: stdlib/public/Concurrency/SuspendingClock.swift.
public struct SuspendingClock: Sendable {
  public struct Instant: Sendable {
    internal var _value: Duration
    internal init(_value: Duration) { self._value = _value }
  }
  public init() {}
}

extension SuspendingClock.Instant: Codable {}

extension Clock where Self == SuspendingClock {
  public static var suspending: SuspendingClock { SuspendingClock() }
}

extension SuspendingClock: Clock {
  public var now: SuspendingClock.Instant { SuspendingClock.now }
  public static var now: SuspendingClock.Instant {
    var ts = timespec()
    clock_gettime(CLOCK_UPTIME_RAW, &ts)
    return Instant(_value: Duration(_seconds: Int64(ts.tv_sec), nanoseconds: Int64(ts.tv_nsec)))
  }
  public var minimumResolution: Duration {
    var ts = timespec()
    clock_getres(CLOCK_UPTIME_RAW, &ts)
    return Duration(_seconds: Int64(ts.tv_sec), nanoseconds: Int64(ts.tv_nsec))
  }
  public func sleep(until deadline: Instant, tolerance: Duration? = nil) async throws {
    let left = deadline._value - SuspendingClock.now._value
    guard left > .zero else { return try Task<Never, Never>.checkCancellation() }
    try await ContinuousClock().sleep(until: ContinuousClock.now.advanced(by: left), tolerance: tolerance)
  }
}

extension SuspendingClock {
  public var systemEpoch: Instant { unsafeBitCast(Duration.seconds(0), to: Instant.self) }
}

extension SuspendingClock.Instant: InstantProtocol {
  public static var now: SuspendingClock.Instant { SuspendingClock.now }
  public func advanced(by duration: Duration) -> SuspendingClock.Instant { SuspendingClock.Instant(_value: _value + duration) }
  public func duration(to other: SuspendingClock.Instant) -> Duration { other._value - _value }
  public func hash(into hasher: inout Hasher) { hasher.combine(_value) }
  public static func == (lhs: SuspendingClock.Instant, rhs: SuspendingClock.Instant) -> Bool { lhs._value == rhs._value }
  public static func < (lhs: SuspendingClock.Instant, rhs: SuspendingClock.Instant) -> Bool { lhs._value < rhs._value }
  public static func + (lhs: SuspendingClock.Instant, rhs: Duration) -> SuspendingClock.Instant { lhs.advanced(by: rhs) }
  public static func += (lhs: inout SuspendingClock.Instant, rhs: Duration) { lhs = lhs.advanced(by: rhs) }
  public static func - (lhs: SuspendingClock.Instant, rhs: Duration) -> SuspendingClock.Instant { lhs.advanced(by: .zero - rhs) }
  public static func -= (lhs: inout SuspendingClock.Instant, rhs: Duration) { lhs = lhs.advanced(by: .zero - rhs) }
  public static func - (lhs: SuspendingClock.Instant, rhs: SuspendingClock.Instant) -> Duration { rhs.duration(to: lhs) }
}

extension Task where Success == Never, Failure == Never {
  public static func sleep<C: Clock>(until deadline: C.Instant, tolerance: C.Instant.Duration? = nil, clock: C) async throws {
    try await clock.sleep(until: deadline, tolerance: tolerance)
  }
}

extension Task where Success == Never, Failure == Never { public static var basePriority: TaskPriority? { currentPriority } }
