// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Alex Smola

import XCTest
@testable import PresenterKit

final class FilmstripPolicyTests: XCTestCase {
    func testCurrentAndVisiblePagesComeBeforeAdjacentPages() {
        let indices = filmstripPrefetchIndices(current: 12, visible: 10..<15, pageCount: 30)

        XCTAssertEqual(Array(indices.prefix(5)), [12, 10, 11, 13, 14])
        XCTAssertTrue(indices.contains(9))
        XCTAssertTrue(indices.contains(15))
    }

    func testDuplicateAndOutOfRangePagesAreRemoved() {
        let indices = filmstripPrefetchIndices(current: 0, visible: 0..<2, pageCount: 3, neighborRadius: 2)

        XCTAssertEqual(indices, [0, 1, 2])
    }

    func testZeroPageDeckReturnsNoRequests() {
        XCTAssertEqual(filmstripPrefetchIndices(current: 0, visible: 0..<0, pageCount: 0), [])
    }

    func testOnePageDeckRequestsOnlyFirstPage() {
        XCTAssertEqual(filmstripPrefetchIndices(current: 0, visible: 0..<1, pageCount: 1), [0])
    }

    func testLastPageNeverRequestsPageCount() {
        let indices = filmstripPrefetchIndices(current: 9, visible: 8..<10, pageCount: 10)

        XCTAssertFalse(indices.contains(10))
        XCTAssertTrue(indices.allSatisfy { (0..<10).contains($0) })
    }

    func testVisibleWindowDoesNotRequestEntireLargeDeck() {
        let indices = filmstripPrefetchIndices(current: 250, visible: 248..<253, pageCount: 500)

        XCTAssertLessThanOrEqual(indices.count, 9)
        XCTAssertLessThan(indices.count, 500)
    }

    func testCacheLimitsMatchBoundedThumbnailBudget() {
        XCTAssertEqual(FilmstripThumbnailPolicy.cacheCountLimit, 64)
        XCTAssertEqual(FilmstripThumbnailPolicy.cacheCostLimit, 48 * 1024 * 1024)
        XCTAssertEqual(FilmstripThumbnailPolicy.pixelWidth, 512)
    }
}
