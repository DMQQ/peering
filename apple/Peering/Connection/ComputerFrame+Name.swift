import Foundation

extension ComputerFrame {
    var name: String {
        switch self {
        case .macBook: String(localized: "MacBook")
        case .olderMacBook: String(localized: "Older MacBook")
        case .iMac: String(localized: "iMac")
        case .macMini: String(localized: "Mac mini or Studio")
        case .windowsPC: String(localized: "Windows PC")
        }
    }
}
