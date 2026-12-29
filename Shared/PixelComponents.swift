/// Eight-connected regions of equal nonzero labels.
enum PixelComponents {
    /// Bounds are inclusive. The first run is always on the topmost occupied row.
    struct Region {
        private(set) var label: UInt8 = 0
        private(set) var top = 0
        private(set) var left = 0
        private(set) var right = 0
        private(set) var bottom = 0
        private(set) var count = 0
        private(set) var runs = [Range<Int>]()

        var length: Int { max(right - left, bottom - top) + 1 }

        /// Expand scan lines only for regions that passed the size and shape checks.
        var pixels: [Int] {
            var result = [Int]()
            result.reserveCapacity(count)
            for run in runs { result.append(contentsOf: run) }
            return result
        }

        fileprivate mutating func reset(label: UInt8, top: Int, width: Int) {
            self.label = label
            self.top = top
            left = width
            right = 0
            bottom = 0
            count = 0
            runs.removeAll(keepingCapacity: true)
        }

        fileprivate mutating func add(_ run: Range<Int>, row: Int, width: Int) {
            runs.append(run)
            count += run.count
            left = min(left, run.lowerBound - row * width)
            right = max(right, run.upperBound - row * width - 1)
            bottom = max(bottom, row)
        }
    }

    static func regions(_ categories: [UInt8], width: Int, height: Int) -> [[Int]] {
        compactMap(categories, width: width, height: height) { $0.pixels }
    }

    static func compactMap<T>(_ categories: [UInt8], width: Int, height: Int,
                              _ transform: (Region) -> T?) -> [T] {
        var result = [T]()
        forEachRegion(categories, width: width, height: height) { region in
            if let value = transform(region) { result.append(value) }
        }
        return result
    }

    /// Visit components in raster order, reusing the run buffer across discarded regions.
    /// Scan only the two adjacent rows, including diagonals at either end of each run.
    static func forEachRegion(_ categories: [UInt8], width: Int, height: Int, _ visit: (Region) -> Void) {
        guard width > 0, height > 0, categories.count / width == height, categories.count % width == 0 else { return }
        var unvisited = categories
        var region = Region()
        var nextStart = 0
        while let start = unvisited[nextStart...].firstIndex(where: { $0 != 0 }) {
            let label = unvisited[start]
            region.reset(label: label, top: start / width, width: width)

            func takeRun(at pixel: Int, row: Int) -> Int {
                let offset = row * width
                var left = pixel, end = pixel + 1
                while left > offset && unvisited[left - 1] == label { left -= 1 }
                while end < offset + width && unvisited[end] == label { end += 1 }
                let run = left..<end
                for index in run { unvisited[index] = 0 }
                region.add(run, row: row, width: width)
                return end
            }

            nextStart = takeRun(at: start, row: region.top)
            var cursor = 0
            while cursor < region.runs.count {
                let run = region.runs[cursor]
                cursor += 1
                let row = run.lowerBound / width
                let left = max(0, run.lowerBound - row * width - 1)
                let end = min(width, run.upperBound - row * width + 1)
                func scan(_ neighbor: Int) {
                    var next = neighbor * width + left
                    let limit = neighbor * width + end
                    while next < limit {
                        if unvisited[next] == label { next = takeRun(at: next, row: neighbor) }
                        else { next += 1 }
                    }
                }
                if row > 0 { scan(row - 1) }
                if row + 1 < height { scan(row + 1) }
            }
            visit(region)
        }
    }
}
