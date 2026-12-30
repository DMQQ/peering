import PeeringKit
import RemoteCore

extension SessionModel {
    /// What a host is drawn as: the person's pick, else the computer it says it is.
    func computerFrame(ofHost hostID: String?) -> ComputerFrame {
        guard let hostID else { return .macBook }
        return pickedComputerFrame(ofHost: hostID) ?? automaticComputerFrame(ofHost: hostID)
    }

    func pickedComputerFrame(ofHost hostID: String) -> ComputerFrame? {
        hostPictures.pick(forHost: hostID).flatMap(ComputerFrame.init(rawValue:))
    }

    func automaticComputerFrame(ofHost hostID: String) -> ComputerFrame {
        ComputerFrame(
            model: hostPictures.model(ofHost: hostID),
            isWindows: HostPlatformMemory().platform(forHostID: hostID) == .windows
        )
    }

    /// Nil goes back to the computer the host says it is.
    func setComputerFrame(_ frame: ComputerFrame?, forHost hostID: String) {
        hostPictures.setPick(frame?.rawValue, forHost: hostID)
        publishKnownMacs()
    }

    func rememberModel(from hello: ServerHello) {
        if hostPictures.remember(model: hello.hostModel, forHost: hello.serverID) { publishKnownMacs() }
    }
}
