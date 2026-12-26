import Darwin
import Foundation
import Security

/// Lets only HyprAvatar of the same signing team see the camera. A name or process ID could be forged or reused.
struct StageAuthorization: Sendable {
    /// The kernel's flag for a hardened process, into which other apps cannot inject code.
    private static let hardened: UInt32 = 0x0001_0000

    func allows(socket: Int32) -> Bool {
        guard let token = Self.auditToken(of: socket),
              let code = ProducerAuthorization(identifier: "de.frankhildebrandt.HyprAvatar")
                .validate([kSecGuestAttributeAudit as String: token]).code else { return false }
        return Self.isHardened(code)
    }

    private static func auditToken(of socket: Int32) -> Data? {
        var token = audit_token_t()
        var size = socklen_t(MemoryLayout.size(ofValue: token))
        guard getsockopt(socket, SOL_LOCAL, LOCAL_PEERTOKEN, &token, &size) == 0,
              size == MemoryLayout.size(ofValue: token) else { return nil }
        return withUnsafeBytes(of: token) { Data($0) }
    }

    private static func isHardened(_ code: SecCode) -> Bool {
        var information: CFDictionary?
        // The C interface takes a running process in place of a file, but Swift imports them as unrelated types.
        guard SecCodeCopySigningInformation(unsafeBitCast(code, to: SecStaticCode.self),
                                            SecCSFlags(rawValue: kSecCSDynamicInformation),
                                            &information) == errSecSuccess,
              let status = (information as? [String: Any])?[kSecCodeInfoStatus as String] as? UInt32 else { return false }
        return status & hardened != 0
    }
}

extension CameraConfiguration {
    /// Offers the cut-out person.
    static var stageSocket: URL? { sharedFile("stage.sock") }
    /// Receives the whole stage as the picture of the virtual camera.
    static var stageOutputSocket: URL? { sharedFile("output.sock") }
    /// Offers only the movements of the face.
    static var faceSocket: URL? { sharedFile("face.sock") }

    /// HyprAvatar belongs to the same app group and finds the sockets there. Nil without a signing team.
    private static func sharedFile(_ name: String) -> URL? {
        guard let team = ProducerAuthorization().teamIdentifier else { return nil }
        return FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: "\(team).\(appGroup)")?
            .appending(path: name)
    }
}
