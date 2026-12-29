// Foundation seam: iOS 16's URL.DirectoryHint and the path-component appending APIs.
// The existing iOS 15.6 appendingPathComponent API does the encoding and trailing slash handling.
import Foundation

extension URL {
    public enum DirectoryHint: Sendable {
        case isDirectory
        case notDirectory
        case checkFileSystem
        case inferFromPath
    }

    private func _encoreIsDirectory(_ hint: URL.EncoreFoundationSeam::DirectoryHint, component: String) -> Bool {
        switch hint {
        case .isDirectory:
            return true
        case .notDirectory:
            return false
        case .checkFileSystem:
            var isDirectory: ObjCBool = false
            let candidate = appendingPathComponent(component, isDirectory: false).path
            if FileManager.default.fileExists(atPath: candidate, isDirectory: &isDirectory) {
                return isDirectory.boolValue
            }
            return component.hasSuffix("/")
        case .inferFromPath:
            return component.hasSuffix("/")
        }
    }

    public init(filePath path: String, directoryHint: URL.EncoreFoundationSeam::DirectoryHint = .inferFromPath, relativeTo base: URL? = nil) {
        let isDirectory: Bool
        switch directoryHint {
        case .isDirectory:
            isDirectory = true
        case .notDirectory:
            isDirectory = false
        case .checkFileSystem:
            var flag: ObjCBool = false
            if FileManager.default.fileExists(atPath: path, isDirectory: &flag) {
                isDirectory = flag.boolValue
            } else {
                isDirectory = path.hasSuffix("/")
            }
        case .inferFromPath:
            isDirectory = path.hasSuffix("/")
        }
        let ns = NSURL(fileURLWithPath: path, isDirectory: isDirectory, relativeTo: base)
        self = ns as URL
    }

    public func appending(queryItems: [URLQueryItem]) -> URL {
        guard !queryItems.isEmpty, var components = URLComponents(url: self, resolvingAgainstBaseURL: true) else { return self }
        components.queryItems = (components.queryItems ?? []) + queryItems
        return components.url ?? self
    }

    public mutating func append(queryItems: [URLQueryItem]) {
        self = appending(queryItems: queryItems)
    }

    private func _encoreAppending<S: StringProtocol>(_ component: S, directoryHint: URL.EncoreFoundationSeam::DirectoryHint) -> URL {
        let value = String(component)
        return appendingPathComponent(value, isDirectory: _encoreIsDirectory(directoryHint, component: value))
    }

    public func appending<S: StringProtocol>(path: S, directoryHint: URL.EncoreFoundationSeam::DirectoryHint = .inferFromPath) -> URL {
        _encoreAppending(path, directoryHint: directoryHint)
    }

    public mutating func append<S: StringProtocol>(path: S, directoryHint: URL.EncoreFoundationSeam::DirectoryHint = .inferFromPath) {
        self = appending(path: path, directoryHint: directoryHint)
    }

    public func appending<S: StringProtocol>(component: S, directoryHint: URL.EncoreFoundationSeam::DirectoryHint = .inferFromPath) -> URL {
        _encoreAppending(component, directoryHint: directoryHint)
    }

    public mutating func append<S: StringProtocol>(component: S, directoryHint: URL.EncoreFoundationSeam::DirectoryHint = .inferFromPath) {
        self = appending(component: component, directoryHint: directoryHint)
    }

    private func _encoreAppendingComponents<S: StringProtocol>(_ components: [S],
                                                               directoryHint: URL.EncoreFoundationSeam::DirectoryHint) -> URL {
        guard !components.isEmpty else { return self }
        var result = self
        for component in components.dropLast() {
            result = result.appending(component: String(component), directoryHint: URL.EncoreFoundationSeam::DirectoryHint.isDirectory)
        }
        if let last = components.last {
            result = result.appending(component: String(last), directoryHint: directoryHint)
        }
        return result
    }

    public func appending<S: StringProtocol>(components: S..., directoryHint: URL.EncoreFoundationSeam::DirectoryHint = .inferFromPath) -> URL {
        _encoreAppendingComponents(components, directoryHint: directoryHint)
    }

    public mutating func append<S: StringProtocol>(components: S..., directoryHint: URL.EncoreFoundationSeam::DirectoryHint = .inferFromPath) {
        self = _encoreAppendingComponents(components, directoryHint: directoryHint)
    }
}

// The app's folders.
extension URL {
    private static func folder(_ place: FileManager.SearchPathDirectory) -> URL {
        FileManager.default.urls(for: place, in: .userDomainMask).first ?? URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true)
    }
    public static var documentsDirectory: URL { folder(.documentDirectory) }
    public static var applicationSupportDirectory: URL { folder(.applicationSupportDirectory) }
    public static var cachesDirectory: URL { folder(.cachesDirectory) }
    public static var libraryDirectory: URL { folder(.libraryDirectory) }
    public static var downloadsDirectory: URL { folder(.downloadsDirectory) }
    public static var desktopDirectory: URL { folder(.desktopDirectory) }
    public static var picturesDirectory: URL { folder(.picturesDirectory) }
    public static var musicDirectory: URL { folder(.musicDirectory) }
    public static var moviesDirectory: URL { folder(.moviesDirectory) }
    public static var sharedPublicDirectory: URL { folder(.sharedPublicDirectory) }
    public static var userDirectory: URL { folder(.userDirectory) }
    public static var applicationDirectory: URL { folder(.applicationDirectory) }
    public static var trashDirectory: URL { folder(.trashDirectory) }
    public static var temporaryDirectory: URL { FileManager.default.temporaryDirectory }
    public static var homeDirectory: URL { URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true) }
    public static func currentDirectory() -> URL { URL(fileURLWithPath: FileManager.default.currentDirectoryPath, isDirectory: true) }
}

extension URLComponents {
    public var encodedHost: String? {
        get { percentEncodedHost }
        set { percentEncodedHost = newValue }
    }
}
