// SwiftUI's PhotosPicker (iOS 16) for iOS 15, with the system's picker. Module _PhotosUI_SwiftUI (module-abi-name).
import CoreTransferable
import Photos
import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

public struct PhotosPickerSelectionBehavior: Equatable, Hashable, Sendable {
    let kind: UInt8
    public static let `default` = Self(kind: 0), ordered = Self(kind: 1), continuous = Self(kind: 2), continuousAndOrdered = Self(kind: 3)
}
public struct PhotosPickerItem: Equatable, Hashable, @unchecked Sendable {
    public struct EncodingDisambiguationPolicy: Equatable, Hashable, Sendable {
        let mode: Int
        public static let automatic = Self(mode: 0), current = Self(mode: 1), compatible = Self(mode: 2)
    }
    let result: PHPickerResult?
    let identifier: String?
    init(_ result: PHPickerResult) { (self.result, identifier) = (result, result.assetIdentifier) }
    public init(itemIdentifier: String) { (result, identifier) = (nil, itemIdentifier) }
    public var itemIdentifier: String? { identifier }
    public var supportedContentTypes: [UTType] { result?.itemProvider.registeredTypeIdentifiers.compactMap { UTType($0) } ?? [] }
    @discardableResult @preconcurrency public func loadTransferable<T: Transferable>(type: T.Type, completionHandler: @escaping @Sendable (Result<T?, any Error>) -> Void) -> Progress {
        guard let provider = result?.itemProvider else { completionHandler(.success(nil)); return Progress() }
        return provider.loadTransferable(type: type) { completionHandler($0.map { Optional($0) }) }
    }
    public func loadTransferable<T: Transferable>(type: T.Type) async throws -> sending T? {
        nonisolated(unsafe) let value: T? = try await withCheckedThrowingContinuation { done in loadTransferable(type: type) { done.resume(with: $0) } }
        return value
    }
    public static func == (a: Self, b: Self) -> Bool { a.identifier == b.identifier && a.result?.itemProvider === b.result?.itemProvider }
    public func hash(into hasher: inout Hasher) { hasher.combine(identifier); hasher.combine(result.map { ObjectIdentifier($0.itemProvider) }) }
}

struct EncorePhotos {
    var limit: Int
    var filter: PHPickerFilter?
    var ordered = false
    var mode: Int
    var library: PHPhotoLibrary?
    var chosen: ([EncorePhotos15::PhotosPickerItem]) -> Void
}
private struct EncorePhotosSheet: UIViewControllerRepresentable {
    let photos: EncorePhotos
    let close: () -> Void
    final class Coordinator: NSObject, PHPickerViewControllerDelegate {
        var sheet: EncorePhotosSheet
        init(_ sheet: EncorePhotosSheet) { self.sheet = sheet }
        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            sheet.close()
            if !results.isEmpty { sheet.photos.chosen(results.map { PhotosPickerItem($0) }) }
        }
    }
    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeUIViewController(context: Context) -> PHPickerViewController {
        var configuration = photos.library.map { PHPickerConfiguration(photoLibrary: $0) } ?? PHPickerConfiguration()
        configuration.selectionLimit = photos.limit
        configuration.filter = photos.filter
        if photos.ordered { configuration.selection = .ordered }
        configuration.preferredAssetRepresentationMode = photos.mode == 1 ? .current : photos.mode == 2 ? .compatible : .automatic
        let picker = PHPickerViewController(configuration: configuration)
        picker.delegate = context.coordinator
        return picker
    }
    func updateUIViewController(_ controller: PHPickerViewController, context: Context) { context.coordinator.sheet = self }
}
private func one(_ selection: Binding<EncorePhotos15::PhotosPickerItem?>, _ filter: PHPickerFilter?, _ policy: EncorePhotos15::PhotosPickerItem.EncodingDisambiguationPolicy, _ library: PHPhotoLibrary?) -> EncorePhotos {
    EncorePhotos(limit: 1, filter: filter, mode: policy.mode, library: library) { selection.wrappedValue = $0.first }
}
private func several(_ selection: Binding<[EncorePhotos15::PhotosPickerItem]>, _ most: Int?, _ behavior: EncorePhotos15::PhotosPickerSelectionBehavior, _ filter: PHPickerFilter?,
                     _ policy: EncorePhotos15::PhotosPickerItem.EncodingDisambiguationPolicy, _ library: PHPhotoLibrary?) -> EncorePhotos {
    EncorePhotos(limit: most ?? 0, filter: filter, ordered: behavior.kind & 1 == 1, mode: policy.mode, library: library) { selection.wrappedValue = $0 }
}
extension View {
    nonisolated fileprivate func encorePhotos(_ isPresented: Binding<Bool>, _ photos: EncorePhotos) -> some View {
        sheet(isPresented: isPresented) { EncorePhotosSheet(photos: photos) { isPresented.wrappedValue = false }.ignoresSafeArea() }
    }
    nonisolated public func photosPicker(isPresented: Binding<Bool>, selection: Binding<EncorePhotos15::PhotosPickerItem?>, matching filter: PHPickerFilter? = nil,
                                         preferredItemEncoding: EncorePhotos15::PhotosPickerItem.EncodingDisambiguationPolicy = .automatic) -> some View {
        encorePhotos(isPresented, one(selection, filter, preferredItemEncoding, nil))
    }
    nonisolated public func photosPicker(isPresented: Binding<Bool>, selection: Binding<[EncorePhotos15::PhotosPickerItem]>, maxSelectionCount: Int? = nil,
                                         selectionBehavior: EncorePhotos15::PhotosPickerSelectionBehavior = .default, matching filter: PHPickerFilter? = nil,
                                         preferredItemEncoding: EncorePhotos15::PhotosPickerItem.EncodingDisambiguationPolicy = .automatic) -> some View {
        encorePhotos(isPresented, several(selection, maxSelectionCount, selectionBehavior, filter, preferredItemEncoding, nil))
    }
    nonisolated public func photosPicker(isPresented: Binding<Bool>, selection: Binding<EncorePhotos15::PhotosPickerItem?>, matching filter: PHPickerFilter? = nil,
                                         preferredItemEncoding: EncorePhotos15::PhotosPickerItem.EncodingDisambiguationPolicy = .automatic, photoLibrary: PHPhotoLibrary) -> some View {
        encorePhotos(isPresented, one(selection, filter, preferredItemEncoding, photoLibrary))
    }
    nonisolated public func photosPicker(isPresented: Binding<Bool>, selection: Binding<[EncorePhotos15::PhotosPickerItem]>, maxSelectionCount: Int? = nil,
                                         selectionBehavior: EncorePhotos15::PhotosPickerSelectionBehavior = .default, matching filter: PHPickerFilter? = nil,
                                         preferredItemEncoding: EncorePhotos15::PhotosPickerItem.EncodingDisambiguationPolicy = .automatic, photoLibrary: PHPhotoLibrary) -> some View {
        encorePhotos(isPresented, several(selection, maxSelectionCount, selectionBehavior, filter, preferredItemEncoding, photoLibrary))
    }
}
private final class EncoreShown: ObservableObject { @Published var shown = false }
private struct EncorePhotosButton<Label: View>: View {
    let photos: EncorePhotos
    let label: Label
    @StateObject private var state: EncoreShown
    init(photos: EncorePhotos, label: Label) { (self.photos, self.label) = (photos, label); _state = StateObject(wrappedValue: EncoreShown()) }
    var body: some View { Button { state.shown = true } label: { label }.encorePhotos($state.shown, photos) }
}
@MainActor @preconcurrency public struct PhotosPicker<Label: View>: View {
    let photos: EncorePhotos
    let label: Label
    nonisolated init(_ photos: EncorePhotos, _ label: Label) { (self.photos, self.label) = (photos, label) }
    @preconcurrency nonisolated public init(selection: Binding<EncorePhotos15::PhotosPickerItem?>, matching filter: PHPickerFilter? = nil,
                                            preferredItemEncoding: EncorePhotos15::PhotosPickerItem.EncodingDisambiguationPolicy = .automatic, @ViewBuilder label: @Sendable () -> Label) {
        self.init(one(selection, filter, preferredItemEncoding, nil), label())
    }
    @preconcurrency nonisolated public init(selection: Binding<[EncorePhotos15::PhotosPickerItem]>, maxSelectionCount: Int? = nil, selectionBehavior: EncorePhotos15::PhotosPickerSelectionBehavior = .default,
                                            matching filter: PHPickerFilter? = nil, preferredItemEncoding: EncorePhotos15::PhotosPickerItem.EncodingDisambiguationPolicy = .automatic, @ViewBuilder label: @Sendable () -> Label) {
        self.init(several(selection, maxSelectionCount, selectionBehavior, filter, preferredItemEncoding, nil), label())
    }
    @preconcurrency nonisolated public init(selection: Binding<EncorePhotos15::PhotosPickerItem?>, matching filter: PHPickerFilter? = nil,
                                            preferredItemEncoding: EncorePhotos15::PhotosPickerItem.EncodingDisambiguationPolicy = .automatic, photoLibrary: PHPhotoLibrary, @ViewBuilder label: @Sendable () -> Label) {
        self.init(one(selection, filter, preferredItemEncoding, photoLibrary), label())
    }
    @preconcurrency nonisolated public init(selection: Binding<[EncorePhotos15::PhotosPickerItem]>, maxSelectionCount: Int? = nil, selectionBehavior: EncorePhotos15::PhotosPickerSelectionBehavior = .default,
                                            matching filter: PHPickerFilter? = nil, preferredItemEncoding: EncorePhotos15::PhotosPickerItem.EncodingDisambiguationPolicy = .automatic, photoLibrary: PHPhotoLibrary,
                                            @ViewBuilder label: @Sendable () -> Label) {
        self.init(several(selection, maxSelectionCount, selectionBehavior, filter, preferredItemEncoding, photoLibrary), label())
    }
    @MainActor @preconcurrency public var body: some View { EncorePhotosButton(photos: photos, label: label) }
}
extension PhotosPicker where Label == Text {
    nonisolated public init(_ titleKey: LocalizedStringKey, selection: Binding<EncorePhotos15::PhotosPickerItem?>, matching filter: PHPickerFilter? = nil,
                            preferredItemEncoding: EncorePhotos15::PhotosPickerItem.EncodingDisambiguationPolicy = .automatic) { self.init(one(selection, filter, preferredItemEncoding, nil), Text(titleKey)) }
    @_disfavoredOverload nonisolated public init<S: StringProtocol>(_ title: S, selection: Binding<EncorePhotos15::PhotosPickerItem?>, matching filter: PHPickerFilter? = nil,
                            preferredItemEncoding: EncorePhotos15::PhotosPickerItem.EncodingDisambiguationPolicy = .automatic) { self.init(one(selection, filter, preferredItemEncoding, nil), Text(title)) }
    nonisolated public init(_ titleKey: LocalizedStringKey, selection: Binding<[EncorePhotos15::PhotosPickerItem]>, maxSelectionCount: Int? = nil, selectionBehavior: EncorePhotos15::PhotosPickerSelectionBehavior = .default,
                            matching filter: PHPickerFilter? = nil, preferredItemEncoding: EncorePhotos15::PhotosPickerItem.EncodingDisambiguationPolicy = .automatic) {
        self.init(several(selection, maxSelectionCount, selectionBehavior, filter, preferredItemEncoding, nil), Text(titleKey))
    }
    @_disfavoredOverload nonisolated public init<S: StringProtocol>(_ title: S, selection: Binding<[EncorePhotos15::PhotosPickerItem]>, maxSelectionCount: Int? = nil,
                            selectionBehavior: EncorePhotos15::PhotosPickerSelectionBehavior = .default, matching filter: PHPickerFilter? = nil,
                            preferredItemEncoding: EncorePhotos15::PhotosPickerItem.EncodingDisambiguationPolicy = .automatic) {
        self.init(several(selection, maxSelectionCount, selectionBehavior, filter, preferredItemEncoding, nil), Text(title))
    }
}
