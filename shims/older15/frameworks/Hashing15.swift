// Hashing a time (iOS 16's Core Media), for iOS 15.
import CoreMedia

extension CMTime: @retroactive Hashable {
    public func hash(into hasher: inout Hasher) {
        guard isNumeric else { hasher.combine(flags.rawValue); return }
        // Equal times can have different scales.
        hasher.combine(seconds)
    }
}
extension CMTimeRange: @retroactive Hashable {
    public func hash(into hasher: inout Hasher) { hasher.combine(start); hasher.combine(duration) }
}
