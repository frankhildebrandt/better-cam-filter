import Foundation

struct AccessoryProposal {
    let alpha: [UInt8]
    let evidence: [UInt8]
    let metalPixels: [Int]
}

struct AccessorySamples {
    let rgba: [UInt8]
    let alpha: [UInt8]
    let width: Int
    let height: Int

    func proposal(collectMetal: Bool = false) -> AccessoryProposal {
        AccessoryRegions.propose(rgba: rgba, alpha: alpha, width: width, height: height, collectMetal: collectMetal)
    }
}

/// Bounded appearance-based additions anchored to the semantic foreground mask.
enum AccessoryRegions {
    private static let dark = AccessoryMaterial.dark
    private static let midtone = AccessoryMaterial.midtone
    private static let highlight = AccessoryMaterial.highlight

    static func refine(rgba: [UInt8], alpha: [UInt8], width: Int, height: Int) -> [UInt8] {
        propose(rgba: rgba, alpha: alpha, width: width, height: height).alpha
    }

    static func restoreMetal(from coarse: AccessorySamples, in fine: AccessorySamples, evidence: inout [UInt8]) {
        let metal = coarse.proposal(collectMetal: true).metalPixels
        guard !metal.isEmpty else { return }
        // Partition fine pixel centers by their nearest coarse sample, also for 768:512.
        func boundaries(_ source: Int, _ target: Int) -> [Int] {
            (0...source).map { (2 * $0 * target + source - 1) / (2 * source) }
        }
        let columns = boundaries(coarse.width, fine.width)
        let rows = boundaries(coarse.height, fine.height)
        for source in metal {
            let x = source % coarse.width, y = source / coarse.width, reference = source * 4
            for row in rows[y]..<rows[y + 1] {
                for column in columns[x]..<columns[x + 1] {
                    let pixel = row * fine.width + column, offset = pixel * 4
                    guard evidence[pixel] == 0, AccessoryMaterial.category(fine.rgba, at: offset) >= midtone else { continue }
                    // Reject mixed edge samples where the coarse pixel overlaps the room.
                    if (0..<3).allSatisfy({ abs(Int(fine.rgba[offset + $0]) - Int(coarse.rgba[reference + $0])) <= 28 }) {
                        evidence[pixel] = 255
                    }
                }
            }
        }
    }

    /// A dark shirt can join a chair and a microphone into one oversized component.
    /// Only in that case, separate the visible parts along the person silhouette.
    private static func candidates(in categories: [UInt8], person: [UInt8], rgba: [UInt8],
                                   width: Int, height: Int) -> [AccessoryCandidate] {
        let limit = person.count / 5
        var split: [UInt8] = []
        var candidates = PixelComponents.compactMap(categories, width: width, height: height) { region -> AccessoryCandidate? in
            guard let candidate = AccessoryCandidate(region, width: width, person: person, rgba: rgba) else { return nil }
            guard region.label == dark, region.count > limit,
                  candidate.pixels.count(where: { person[$0] < 128 }) > limit else { return candidate }
            guard candidate.pixels.contains(where: { person[$0] > 200 }) else { return nil }
            if split.isEmpty { split = [UInt8](repeating: 0, count: person.count) }
            for pixel in candidate.pixels where person[pixel] < 128 { split[pixel] = dark }
            return nil
        }
        if !split.isEmpty {
            candidates += PixelComponents.compactMap(split, width: width, height: height) {
                AccessoryCandidate($0, width: width, person: person, rgba: rgba)
            }
        }
        return candidates
    }

    /// Track approved components independently of which pixels Vision already calls foreground.
    static func propose(rgba: [UInt8], alpha: [UInt8], width: Int, height: Int,
                        collectMetal: Bool = false) -> AccessoryProposal {
        let empty = AccessoryProposal(alpha: alpha, evidence: [UInt8](repeating: 0, count: alpha.count), metalPixels: [])
        guard width > 0, height > 0 else { return empty }
        let count = alpha.count
        guard count / width == height, count % width == 0, rgba.count / 4 == count, rgba.count % 4 == 0
        else { return empty }
        guard let first = alpha.firstIndex(where: { $0 > 200 }), let last = alpha.lastIndex(where: { $0 > 200 })
        else { return empty }
        let top = first / width, bottom = last / width
        let categories = (0..<count).map { AccessoryMaterial.category(rgba, at: $0 * 4) }
        let candidates = candidates(in: categories, person: alpha, rgba: rgba, width: width, height: height)
        guard candidates.contains(where: { $0.material < midtone }) else { return empty }
        let attachable = candidates.count(where: { $0.material != highlight })
        let personArea = alpha[first...last].count(where: { $0 > 200 })
        let shoulderStart = top + (bottom - top) / 3
        let torsoStart = top + (bottom - top) * 55 / 100
        var result = alpha
        var evidence = empty.evidence
        var metalPixels = [Int]()
        var anchors = alpha
        for pixel in 0..<(torsoStart * width) { anchors[pixel] = 0 }
        var accepted = Set<Int>()
        var remaining = count / 4
        let reach = min(254, max(2, Int((Double(width) * 0.025).rounded())))
        // Each pass can cross one material boundary, e.g. boom, plug, cable.
        let maxPasses = 4
        for pass in 0..<maxPasses {
            func eligible(_ index: Int) -> Bool {
                let candidate = candidates[index]
                return candidate.material != highlight && (pass > 0 || candidate.material != midtone)
                    && (pass < 2 || candidate.slender) && !accepted.contains(index)
            }
            guard candidates.indices.contains(where: eligible) else { break }
            let proximity = AccessoryProximity(anchors, width: width, height: height, reach: reach)
            let previousCount = accepted.count
            for identifier in candidates.indices where eligible(identifier) {
                let candidate = candidates[identifier]
                let region = candidate.pixels
                guard let (contact, anchor, added) = proximity.contact(for: candidate, result: result, person: alpha,
                    shoulder: pass == 0 ? shoulderStart..<torsoStart : nil, limit: min(count / 5, remaining))
                else { continue }
                if candidate.material == midtone {
                    guard proximity.distance[contact] <= 1,
                          touchesHardware(region, categories: categories, evidence: evidence, width: width, height: height)
                    else { continue }
                }
                accepted.insert(identifier)
                remaining -= added
                // A small, torso-anchored component can be the capsule all the way up
                // to the mouth, including when Vision puts it inside the person mask.
                // Keep the upper part of a body-sized component out of the history.
                let accessorySized = region.count <= personArea / 3 && !candidate.touchesTop
                for pixel in region {
                    result[pixel] = 255
                    if accessorySized || alpha[pixel] < 128 || pixel / width >= torsoStart { evidence[pixel] = 255 }
                    if pass + 1 < maxPasses && anchors[pixel] <= 200
                        && (pixel / width >= torsoStart || (candidate.slender && alpha[pixel] < 128)) {
                        anchors[pixel] = 255
                    }
                }
                if collectMetal && candidate.material == midtone {
                    metalPixels.append(contentsOf: region.filter { evidence[$0] > 200 })
                }
                if anchor != contact {
                    let radius = max(1, Int(Double(width) * (candidate.material == dark ? 0.009 : 0.003)))
                    bridge(from: contact, to: anchor, radius: radius, alpha: &result,
                           evidence: &evidence, original: alpha, remaining: &remaining, width: width, height: height)
                }
            }
            if accepted.count == previousCount || accepted.count == attachable { break }
        }
        // A specular reflection can be almost white. Complete only compact islands
        // enclosed by accepted hardware, leaving the gaps between separate rails open.
        for candidate in candidates where candidate.material == highlight {
            let region = candidate.pixels
            guard region.count <= remaining,
                  enclosedByHardware(region, categories: categories, evidence: evidence, width: width, height: height)
            else { continue }
            for pixel in region {
                if result[pixel] < 128 { remaining -= 1 }
                result[pixel] = 255
                evidence[pixel] = 255
            }
            if collectMetal { metalPixels.append(contentsOf: region) }
        }
        return AccessoryProposal(alpha: result, evidence: evidence, metalPixels: metalPixels)
    }

    private static func touchesHardware(_ pixels: [Int], categories: [UInt8], evidence: [UInt8],
                                        width: Int, height: Int) -> Bool {
        for pixel in pixels {
            let x = pixel % width, y = pixel / width
            for ny in max(0, y - 1)...min(height - 1, y + 1) {
                for nx in max(0, x - 1)...min(width - 1, x + 1) {
                    let neighbor = ny * width + nx
                    if evidence[neighbor] > 200 && (dark..<midtone).contains(categories[neighbor]) { return true }
                }
            }
        }
        return false
    }

    private static func enclosedByHardware(_ pixels: [Int], categories: [UInt8], evidence: [UInt8],
                                           width: Int, height: Int) -> Bool {
        var border = 0, supported = 0, metal = 0
        for pixel in pixels {
            let x = pixel % width, y = pixel / width
            guard x > 0, x + 1 < width, y > 0, y + 1 < height else { return false }
            for neighbor in [pixel - 1, pixel + 1, pixel - width, pixel + width] where categories[neighbor] != highlight {
                border += 1
                if evidence[neighbor] > 200 {
                    supported += 1
                    if categories[neighbor] == midtone { metal += 1 }
                }
            }
        }
        return border > 0 && supported * 4 >= border * 3 && metal * 2 >= border
    }

    private static func bridge(from start: Int, to end: Int, radius: Int, alpha: inout [UInt8],
                               evidence: inout [UInt8], original: [UInt8], remaining: inout Int, width: Int, height: Int) {
        let x0 = start % width, y0 = start / width, x1 = end % width, y1 = end / width
        let steps = max(abs(x1 - x0), abs(y1 - y0), 1)
        for step in 0...steps {
            let x = x0 + (x1 - x0) * step / steps, y = y0 + (y1 - y0) * step / steps
            for ny in max(0, y - radius)...min(height - 1, y + radius) {
                for nx in max(0, x - radius)...min(width - 1, x + radius)
                where (nx - x) * (nx - x) + (ny - y) * (ny - y) <= radius * radius {
                    let pixel = ny * width + nx
                    if original[pixel] < 128 && alpha[pixel] < 128 {
                        guard remaining > 0 else { continue }
                        remaining -= 1
                    }
                    alpha[pixel] = 255
                    evidence[pixel] = 255
                }
            }
        }
    }
}
