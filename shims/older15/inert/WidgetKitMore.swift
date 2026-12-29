// Widgets that are set up with App Intents (iOS 17), for iOS 15: ordinary ones, with the settings that the app starts with.
// inert: without extension.AppIntentConfiguration
// inert: without WidgetConfiguration.supportedFamilies
// inert: without extension.StaticConfiguration
// inert: without extension.IntentConfiguration
import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

private struct EncoreTimeline<Provider: EncorePartWidgetKit::AppIntentTimelineProvider>: WidgetKit::TimelineProvider {
    let provider: Provider
    func placeholder(in context: Context) -> Provider.Entry { provider.placeholder(in: context) }
    func getSnapshot(in context: Context, completion: @escaping (Provider.Entry) -> Void) {
        Task { completion(await provider.snapshot(for: Provider.Intent(), in: context)) }
    }
    func getTimeline(in context: Context, completion: @escaping (WidgetKit::Timeline<Provider.Entry>) -> Void) {
        Task { completion(await provider.timeline(for: Provider.Intent(), in: context)) }
    }
    func relevance() async -> WidgetKit::WidgetRelevance<Void> { fatalError("iOS 15 does not ask") }
}
@MainActor @preconcurrency public struct AppIntentConfiguration<Intent: WidgetConfigurationIntent, Content: View>: WidgetConfiguration {
    private let configuration: WidgetKit::StaticConfiguration<Content>
    public init<Provider: EncorePartWidgetKit::AppIntentTimelineProvider>(kind: String, intent: Intent.Type = Intent.self, provider: Provider,
                                                                          @ViewBuilder content: @escaping (Provider.Entry) -> Content) where Provider.Intent == Intent {
        configuration = WidgetKit::StaticConfiguration(kind: kind, provider: EncoreTimeline(provider: provider), content: content)
    }
    public var body: some WidgetConfiguration { configuration }
}

// A Live Activity. iOS 15 has none, but an extension without any widget ends in an error there: a widget that no size shows.
private struct EncoreNothing: WidgetKit::TimelineProvider {
    struct Entry: WidgetKit::TimelineEntry { let date = Date() }
    func placeholder(in context: Context) -> Entry { Entry() }
    func getSnapshot(in context: Context, completion: @escaping (Entry) -> Void) { completion(Entry()) }
    func getTimeline(in context: Context, completion: @escaping (WidgetKit::Timeline<Entry>) -> Void) { completion(WidgetKit::Timeline(entries: [Entry()], policy: .never)) }
    func relevance() async -> WidgetKit::WidgetRelevance<Void> { fatalError("iOS 15 does not ask") }
}
@MainActor @preconcurrency public struct ActivityConfiguration<Attributes: ActivityAttributes>: WidgetConfiguration {
    public init<Content: View>(for attributesType: Attributes.Type, @ViewBuilder content: @escaping (EncorePartWidgetKit::ActivityViewContext<Attributes>) -> Content,
                               dynamicIsland: @escaping (EncorePartWidgetKit::ActivityViewContext<Attributes>) -> EncorePartWidgetKit::DynamicIsland) {}
    public var body: some WidgetConfiguration {
        WidgetKit::StaticConfiguration(kind: "encore.activity", provider: EncoreNothing()) { _ in EmptyView() }.WidgetKit::supportedFamilies([])
    }
}
