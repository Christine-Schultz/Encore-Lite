import CoreSpotlight
import Foundation

// iOS 16 cannot store indexed AppEntity instances. Signal the unavailable
// feature to the caller rather than claiming that device search was updated.
extension CSSearchableIndex {
    @_silgen_name("$sSo17CSSearchableIndexC10AppIntentsE05indexC8Entities_8priorityySayxG_SitYaKAC13IndexedEntityRzlF")
    public func encoreIndex<T: IndexedEntity>(_ entities: [T], priority: Int) async throws {
        throw CocoaError(.featureUnsupported)
    }

    @_silgen_name("$sSo17CSSearchableIndexC10AppIntentsE06deleteC8Entities6ofTypeyxm_tYaKAC13IndexedEntityRzlF")
    public func encoreDelete<T: IndexedEntity>(ofType type: T.Type) async throws {
        throw CocoaError(.featureUnsupported)
    }
}

extension CSSearchableItemAttributeSet {
    // Nothing on this system looks for the entity behind an item.
    @_silgen_name("$sSo28CSSearchableItemAttributeSetC10AppIntentsE09associateE6Entity_8priorityyx_SitAC07IndexedH0RzlF")
    public func encoreAssociate<T: IndexedEntity>(_ entity: T, priority: Int) {}
}
