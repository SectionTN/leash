import Foundation
import NetworkExtension

autoreleasepool {
    NEProvider.startSystemExtensionMode()
}
ServiceListener.shared.start()
dispatchMain()
