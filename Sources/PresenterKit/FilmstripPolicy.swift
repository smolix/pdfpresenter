// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Alex Smola

import Foundation

public enum FilmstripThumbnailPolicy {
    public static let pixelWidth = 512
    public static let cacheCountLimit = 64
    public static let cacheCostLimit = 48 * 1024 * 1024
}

public func filmstripPrefetchIndices(
    current: Int,
    visible: Range<Int>,
    pageCount: Int,
    neighborRadius: Int = 2
) -> [Int] {
    guard pageCount > 0 else { return [] }
    var result: [Int] = []
    var seen: Set<Int> = []

    func append(_ index: Int) {
        guard (0..<pageCount).contains(index), seen.insert(index).inserted else { return }
        result.append(index)
    }

    append(current)
    visible.forEach(append)

    let radius = max(0, neighborRadius)
    if radius > 0 {
        for distance in 1...radius {
            append(current - distance)
            append(current + distance)
            append(visible.lowerBound - distance)
            append(visible.upperBound - 1 + distance)
        }
    }
    return result
}
