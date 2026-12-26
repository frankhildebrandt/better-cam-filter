/// Eight-connected regions of equal nonzero labels.
enum PixelComponents {
    struct Region {
        let label: UInt8
        let count: Int
        fileprivate let width: Int
        let runs: [Range<Int>]

        /// Inspect the ends of each run before deciding whether its pixels are needed.
        var bounds: (left: Int, right: Int, top: Int, bottom: Int) {
            var left = width, right = 0, bottom = 0
            for run in runs {
                let x = run.lowerBound % width
                left = min(left, x)
                right = max(right, x + run.count - 1)
                bottom = max(bottom, run.lowerBound / width)
            }
            // Components are discovered from the first nonzero label in row-major order.
            return (left, right, runs[0].lowerBound / width, bottom)
        }

        var pixels: [Int] {
            var result = [Int]()
            result.reserveCapacity(count)
            for run in runs { result.append(contentsOf: run) }
            return result
        }
    }

    /// Keep a single work buffer. Large background regions and isolated speckles can
    /// be rejected by the caller without allocating an array of their pixel indices.
    static func forEachRegion(_ categories: [UInt8], width: Int, height: Int, _ visit: (Region) -> Void) {
        guard width > 0, height > 0, categories.count / width == height, categories.count % width == 0 else { return }
        var unvisited = categories
        var runs = [Range<Int>]()
        for start in categories.indices where unvisited[start] != 0 {
            let label = unvisited[start]
            var count = 0
            runs.removeAll(keepingCapacity: true)

            // Consume each horizontal run once. Only its two adjacent rows can
            // contain new neighbors, including diagonals at either end.
            func takeRun(at pixel: Int) -> Int {
                let row = pixel / width * width
                var left = pixel, end = pixel + 1
                while left > row && unvisited[left - 1] == label { left -= 1 }
                while end < row + width && unvisited[end] == label { end += 1 }
                let run = left..<end
                for index in run { unvisited[index] = 0 }
                count += run.count
                runs.append(run)
                return end
            }

            _ = takeRun(at: start)
            var cursor = 0
            while cursor < runs.count {
                let run = runs[cursor]
                cursor += 1
                let row = run.lowerBound / width
                let left = max(0, run.lowerBound % width - 1)
                let end = min(width, (run.upperBound - 1) % width + 2)
                for neighbor in [row - 1, row + 1] where neighbor >= 0 && neighbor < height {
                    var next = neighbor * width + left
                    let limit = neighbor * width + end
                    while next < limit {
                        if unvisited[next] == label { next = takeRun(at: next) }
                        else { next += 1 }
                    }
                }
            }
            visit(Region(label: label, count: count, width: width, runs: runs))
        }
    }
}
