import Foundation
import LeashCore

extension ConfigurationFile {
    /// Application Support in the app's container.
    static var app: ConfigurationFile? {
        let folder = try? FileManager.default.url(
            for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        return folder.map { ConfigurationFile(url: $0.appendingPathComponent("configuration.json")) }
    }
}
