import CoreML
import Foundation

/// Tiny real Core ML neural network: a 4x4 grayscale image becomes its own alpha mask.
/// Encoded from Apple's public Core ML protobuf format; no training weights or third-party assets.
struct CustomModelFixture {
    let directory: URL
    let source: URL
    let compiled: URL

    enum Unsupported: CaseIterable { case tensorInput, colorOutput, classChannels }

    static func make(imageOutput: Bool = false, unsupported: Unsupported? = nil) throws -> Self {
        let array = "CAESKgoRCgVpbWFnZRoIIgYIBBAEGApSFQoFYWxwaGEaDCoKCAEIBAgEEKCABKIfKgooCg5pZGVudGl0eV9hbHBoYRIFaW1hZ2UaBWFscGhhkggHKgUNgYCAOw=="
        let image = "CAESJgoRCgVpbWFnZRoIIgYIBBAEGApSEQoFYWxwaGEaCCIGCAQQBBgKoh8qCigKDmlkZW50aXR5X2FscGhhEgVpbWFnZRoFYWxwaGGSCAcqBQ0AAIA/"
        let data: String
        switch unsupported {
        case .tensorInput:
            data = "CAESLgoVCgVpbWFnZRoMKgoIAQgECAQQoIAEUhUKBWFscGhhGgwqCggBCAQIBBCggASiHyoKKAoOaWRlbnRpdHlfYWxwaGESBWltYWdlGgVhbHBoYZIIByoFDQAAgD8="
        case .colorOutput:
            data = "CAESJgoRCgVpbWFnZRoIIgYIBBAEGBRSEQoFYWxwaGEaCCIGCAQQBBgUoh8qCigKDmlkZW50aXR5X2FscGhhEgVpbWFnZRoFYWxwaGGSCAcqBQ0AAIA/"
        case .classChannels:
            data = "CAESKgoRCgVpbWFnZRoIIgYIBBAEGBRSFQoFYWxwaGEaDCoKCAMIBAgEEKCABKIfKgooCg5pZGVudGl0eV9hbHBoYRIFaW1hZ2UaBWFscGhhkggHKgUNgYCAOw=="
        case nil: data = imageOutput ? image : array
        }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let source = directory.appendingPathComponent("IdentityAlpha-\(directory.lastPathComponent).mlmodel")
        try Data(base64Encoded: data)!.write(to: source)
        do { return try Self(directory: directory, source: source, compiled: MLModel.compileModel(at: source)) }
        catch { try? FileManager.default.removeItem(at: directory); throw error }
    }

    func remove() {
        try? FileManager.default.removeItem(at: directory)
        try? FileManager.default.removeItem(at: compiled)
    }
}
