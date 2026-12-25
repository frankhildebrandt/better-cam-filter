import Foundation
import Security

/// Validates another running process, usually the producer, against this process's own Apple signing team.
struct ProducerAuthorization {
    private let requirement: SecRequirement?
    let teamIdentifier: String?

    init(identifier: String = "de.bettercam.app",
         teamIdentifier: String? = ProducerAuthorization.currentTeamIdentifier()) {
        self.teamIdentifier = teamIdentifier
        guard let teamIdentifier, teamIdentifier.utf8.count == 10,
              teamIdentifier.utf8.allSatisfy({ (65...90).contains($0) || (48...57).contains($0) }) else {
            requirement = nil
            return
        }
        let expression = "identifier \"\(identifier)\" and anchor apple generic and certificate leaf[subject.OU] = \"\(teamIdentifier)\""
        var requirement: SecRequirement?
        guard SecRequirementCreateWithString(expression as CFString, [], &requirement) == errSecSuccess else {
            self.requirement = nil
            return
        }
        self.requirement = requirement
    }

    func allows(processID: pid_t) -> Bool {
        validationStatus(processID: processID) == errSecSuccess
    }

    func validationStatus(processID: pid_t) -> OSStatus {
        guard processID > 0 else { return errSecParam }
        return validate([kSecGuestAttributePid as String: processID]).status
    }

    /// Look up the process and check its signature. The code is only present when it is valid.
    func validate(_ process: [String: Any]) -> (status: OSStatus, code: SecCode?) {
        guard let requirement else { return (errSecAuthFailed, nil) }
        var code: SecCode?
        // Kernel-backed code lookup avoids opening another process's executable from the CMIO sandbox.
        let attributes = process.merging([kSecGuestAttributeDynamicCode as String: true]) { $1 }
        let found = SecCodeCopyGuestWithAttributes(nil, attributes as CFDictionary, [], &code)
        guard found == errSecSuccess else { return (found, nil) }
        guard let code else { return (errSecAuthFailed, nil) }
        let status = SecCodeCheckValidity(code, SecCSFlags(rawValue: kSecCSStrictValidate), requirement)
        return (status, status == errSecSuccess ? code : nil)
    }

    private static func currentTeamIdentifier() -> String? {
        var code: SecCode?
        var staticCode: SecStaticCode?
        var information: CFDictionary?
        guard SecCodeCopySelf([], &code) == errSecSuccess, let code,
              SecCodeCopyStaticCode(code, [], &staticCode) == errSecSuccess, let staticCode,
              SecCodeCopySigningInformation(staticCode, SecCSFlags(rawValue: kSecCSSigningInformation),
                                           &information) == errSecSuccess else { return nil }
        return (information as? [String: Any])?[kSecCodeInfoTeamIdentifier as String] as? String
    }
}
