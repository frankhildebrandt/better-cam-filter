import CoreImage
import CoreML

enum CustomSegmentationError: LocalizedError {
    case missingModel, unsupportedInput, unsupportedOutput, invalidMask

    var errorDescription: String? {
        switch self {
        case .missingModel: "Bitte zuerst ein Custom-Modell in der Konfiguration importieren."
        case .unsupportedInput: "Das Modell benötigt genau einen Bildeingang ohne weitere Eingaben oder Zustände."
        case .unsupportedOutput: "Das Modell muss eine Graustufenmaske oder eine Float-Alpha-Maske [H,W], [1,H,W] oder [1,1,H,W] ausgeben. Die sieben bekannten U²-Net-Ausgänge werden ebenfalls unterstützt."
        case .invalidMask: "Die Modellmaske muss endliche Vordergrundwerte zwischen 0 und 1 enthalten (1 = behalten)."
        }
    }
}

/// Decode foreground probabilities with their declared strides; tensor row zero is the image's top row.
enum CustomMaskDecoder {
    static func size(of shape: [NSNumber]) throws -> (width: Int, height: Int) {
        let dimensions = shape.map(\.intValue)
        guard (2...4).contains(dimensions.count), dimensions.dropLast(2).allSatisfy({ $0 == 1 }),
              let width = dimensions.last, width > 0,
              let height = dimensions.dropLast().last, height > 0,
              width <= Int.max / MemoryLayout<Float>.stride / height else {
            throw CustomSegmentationError.unsupportedOutput
        }
        return (width, height)
    }

    static func image(from array: MLMultiArray) throws -> CIImage {
        let (width, height) = try size(of: array.shape)
        let strides = array.strides.map(\.intValue)
        guard let dx = strides.last, let dy = strides.dropLast().last, dx >= 0, dy >= 0 else {
            throw CustomSegmentationError.unsupportedOutput
        }
        let rowBytes = width * MemoryLayout<Float>.stride
        // Lock Core ML's backing storage once and write an independent mask for deferred CI rendering.
        let data = try array.withUnsafeBytes { bytes in
            func decode<T, Value: BinaryFloatingPoint>(_ type: T.Type, convert: (T) -> Value) throws -> Data {
                let source = bytes.bindMemory(to: type)
                let (lastRow, rowOverflow) = (height - 1).multipliedReportingOverflow(by: dy)
                let (lastColumn, columnOverflow) = (width - 1).multipliedReportingOverflow(by: dx)
                guard !rowOverflow, !columnOverflow, lastRow < source.count, lastColumn < source.count - lastRow else {
                    throw CustomSegmentationError.unsupportedOutput
                }
                var data = Data(count: rowBytes * height)
                try data.withUnsafeMutableBytes { destination in
                    let pixels = destination.bindMemory(to: Float.self)
                    for y in 0..<height {
                        for x in 0..<width {
                            let value = convert(source[y * dy + x * dx])
                            guard value.isFinite, value >= 0, value <= 1 else { throw CustomSegmentationError.invalidMask }
                            pixels[y * width + x] = Float(value)
                        }
                    }
                }
                return data
            }
            switch array.dataType {
            case .float32: return try decode(Float.self) { $0 }
            case .double: return try decode(Double.self) { $0 }
            case .float16: return try decode(UInt16.self, convert: halfFloat)
            default: throw CustomSegmentationError.unsupportedOutput
            }
        }
        return CIImage(bitmapData: data, bytesPerRow: rowBytes,
                       size: CGSize(width: width, height: height), format: .Lf, colorSpace: nil)
    }

    /// Decode IEEE binary16 on Intel as well as Apple Silicon without Swift Float16 availability.
    private static func halfFloat(_ bits: UInt16) -> Float {
        let sign = UInt32(bits & 0x8000) << 16
        let exponent = UInt32((bits >> 10) & 0x1f)
        let mantissa = UInt32(bits & 0x03ff)
        if exponent == 0 {
            let value = Float(mantissa) / 16_777_216
            return sign == 0 ? value : -value
        }
        if exponent == 31 { return Float(bitPattern: sign | 0x7f800000 | (mantissa << 13)) }
        return Float(bitPattern: sign | ((exponent + 112) << 23) | (mantissa << 13))
    }
}
