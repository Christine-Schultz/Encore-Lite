// The asynchronous pictures of a video, and the largest photo of a camera (iOS 16), for iOS 15.
import AVFoundation

private final class Once: @unchecked Sendable {
    private var done = false
    private let lock = NSLock()
    func first() -> Bool { lock.lock(); defer { lock.unlock() }; let was = done; done = true; return !was }
}

extension AVAssetImageGenerator {
    public func image(at time: CMTime) async throws -> (image: CGImage, actualTime: CMTime) {
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<(image: CGImage, actualTime: CMTime), Error>) in
            let once = Once()
            generateCGImagesAsynchronously(forTimes: [NSValue(time: time)]) { _, image, actual, result, error in
                guard once.first() else { return }
                if let image { continuation.resume(returning: (image, actual)) }
                else { continuation.resume(throwing: result == .cancelled ? CancellationError() : error ?? AVError(.unknown)) }
            }
        }
    }
    public func images(for times: [CMTime]) -> AVAssetImageGenerator.EncoreAVFoundation15::Images { .init(generator: self, times: times) }

    public struct Images: AsyncSequence, AsyncIteratorProtocol {
        @frozen public enum Element: Sendable {
            case success(requestedTime: CMTime, image: CGImage, actualTime: CMTime)
            case failure(requestedTime: CMTime, error: any Error)
        }
        let generator: AVAssetImageGenerator, times: [CMTime]
        var at = 0
        init(generator: AVAssetImageGenerator, times: [CMTime]) { (self.generator, self.times) = (generator, times) }
        public func makeAsyncIterator() -> Self { self }
        public mutating func next() async -> Element? {
            guard at < times.count, !Task.isCancelled else { return nil }
            let time = times[at]
            at += 1
            let generator = self.generator
            return await withCheckedContinuation { (continuation: CheckedContinuation<Element, Never>) in
                let once = Once()
                generator.generateCGImagesAsynchronously(forTimes: [NSValue(time: time)]) { asked, image, actual, _, error in
                    guard once.first() else { return }
                    if let image { continuation.resume(returning: .success(requestedTime: asked, image: image, actualTime: actual)) }
                    else { continuation.resume(returning: .failure(requestedTime: asked, error: error ?? AVError(.unknown))) }
                }
            }
        }
    }
}
extension AVAssetImageGenerator.EncoreAVFoundation15::Images.Element {
    public var requestedTime: CMTime {
        switch self { case .success(let time, _, _): return time; case .failure(let time, _): return time }
    }
    public var image: CGImage { get throws {
        switch self { case .success(_, let image, _): return image; case .failure(_, let error): throw error }
    } }
    public var actualTime: CMTime { get throws {
        switch self { case .success(_, _, let time): return time; case .failure(_, let error): throw error }
    } }
}
extension AVCaptureDevice.Format {
    public var supportedMaxPhotoDimensions: [CMVideoDimensions] { [highResolutionStillImageDimensions] }
    public var secondaryNativeResolutionZoomFactors: [CGFloat] { [] }
}
