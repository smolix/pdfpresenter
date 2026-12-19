// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Alex Smola

import XCTest
import CoreGraphics
@testable import PresenterKit

final class PresenterLayoutTests: XCTestCase {
    func testLayoutPresetIncludesDistinctLargeSlideFocus() {
        XCTAssertEqual(LayoutPreset.allCases.count, 4)
        XCTAssertEqual(LayoutPreset.largeSlideFocus.title, "Large Slide Focus")
        XCTAssertNotEqual(LayoutPreset.largeSlideFocus, .slideFocus)
    }

    func testFilmstripFractionDefaultsToTwelvePercentAndClampsToRange() {
        XCTAssertEqual(FilmstripRatio.normalized(nil), 0.12, accuracy: 0.0001)
        XCTAssertEqual(FilmstripRatio.normalized(0.01), 0.09, accuracy: 0.0001)
        XCTAssertEqual(FilmstripRatio.normalized(0.50), 0.20, accuracy: 0.0001)
    }

    func testSplitFractionDefaultsToSeventySixPercentAndClampsToAllowedRange() {
        XCTAssertEqual(PresenterLayoutRatio.normalized(nil), 0.76, accuracy: 0.0001)
        XCTAssertEqual(PresenterLayoutRatio.normalized(0.20), 0.55, accuracy: 0.0001)
        XCTAssertEqual(PresenterLayoutRatio.normalized(0.95), 0.88, accuracy: 0.0001)
    }

    func testSplitterDragUsesFixedScreenCoordinates() {
        let fraction = splitterDragFraction(
            startFraction: 0.70,
            startLocation: CGPoint(x: 700, y: 300),
            currentLocation: CGPoint(x: 760, y: 300),
            axis: .vertical,
            availableLength: 1000,
            direction: 1
        )

        XCTAssertEqual(fraction, 0.76, accuracy: 0.0001)
    }

    func testSettingsKeepIndependentRatiosForEveryLayout() {
        var settings = PresenterLayoutSettings()

        settings.setRatio(0.61, for: .notesRight)
        settings.setRatio(0.72, for: .notesBottom)
        settings.setRatio(0.84, for: .slideFocus)

        XCTAssertEqual(settings.ratio(for: .notesRight), 0.61, accuracy: 0.0001)
        XCTAssertEqual(settings.ratio(for: .notesBottom), 0.72, accuracy: 0.0001)
        XCTAssertEqual(settings.ratio(for: .slideFocus), 0.84, accuracy: 0.0001)
    }

    func testSettingsStoreRoundTripsRatiosByLayout() throws {
        let suiteName = "PresenterLayoutTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = PresenterLayoutSettingsStore(defaults: defaults)
        var settings = PresenterLayoutSettings()
        settings.setRatio(0.63, for: .notesRight)
        settings.setRatio(0.81, for: .slideFocus)

        store.save(settings)

        XCTAssertEqual(store.load(), settings)
    }

    func testSettingsRoundTripFilmstripVisibilityHeightAndAllLayoutRatios() throws {
        let suiteName = "PresenterLayoutTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = PresenterLayoutSettingsStore(defaults: defaults)
        var settings = PresenterLayoutSettings()
        settings.setRatio(0.60, for: .notesRight)
        settings.setRatio(0.65, for: .notesBottom)
        settings.setRatio(0.70, for: .slideFocus)
        settings.setRatio(0.85, for: .largeSlideFocus)
        settings.showFilmstrip = false
        settings.filmstripFraction = 0.18

        store.save(settings)

        let loaded = store.load()
        XCTAssertEqual(loaded, settings)
        XCTAssertEqual(loaded.ratio(for: .largeSlideFocus), 0.85, accuracy: 0.0001)
        XCTAssertFalse(loaded.showFilmstrip)
        XCTAssertEqual(loaded.filmstripFraction, 0.18, accuracy: 0.0001)
    }

    func testLegacySettingsDecodeWithVisibleDefaultFilmstrip() throws {
        let suiteName = "PresenterLayoutTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        defaults.set(Data(#"{"ratios":["notesRight",0.61]}"#.utf8), forKey: "presenterLayoutSettings")

        let loaded = PresenterLayoutSettingsStore(defaults: defaults).load()

        XCTAssertEqual(loaded.ratio(for: .notesRight), 0.61, accuracy: 0.0001)
        XCTAssertTrue(loaded.showFilmstrip)
        XCTAssertEqual(loaded.filmstripFraction, 0.12, accuracy: 0.0001)
    }

    func testCorruptStoredSettingsFallBackToDefaults() throws {
        let suiteName = "PresenterLayoutTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        defaults.set(Data("not-json".utf8), forKey: "presenterLayoutSettings")

        let loaded = PresenterLayoutSettingsStore(defaults: defaults).load()

        XCTAssertEqual(loaded, PresenterLayoutSettings())
        XCTAssertTrue(loaded.showFilmstrip)
        XCTAssertEqual(loaded.filmstripFraction, 0.12, accuracy: 0.0001)
    }

    func testSettingsRoundTripNotesMode() throws {
        for mode in [SplitMode.auto, .splitRight, .single] {
            let suiteName = "PresenterLayoutTests.\(UUID().uuidString)"
            let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
            defer { defaults.removePersistentDomain(forName: suiteName) }
            let store = PresenterLayoutSettingsStore(defaults: defaults)
            var settings = PresenterLayoutSettings()
            settings.notesMode = mode

            store.save(settings)

            XCTAssertEqual(store.load().notesMode, mode)
        }
    }

    func testAutoNotesDecisionChangesWithDocumentWithoutMutatingMode() {
        var settings = PresenterLayoutSettings()
        settings.notesMode = .auto
        let plain = SplitDetection(detectedSplit: false, pageIsWide: false)
        let detected = SplitDetection(detectedSplit: true, pageIsWide: true)

        XCTAssertFalse(shouldShowNotesPanel(mode: settings.notesMode, detection: plain,
                                            hasSidecarNotes: false, preset: .notesRight))
        XCTAssertTrue(shouldShowNotesPanel(mode: settings.notesMode, detection: detected,
                                           hasSidecarNotes: false, preset: .notesRight))
        XCTAssertEqual(settings.notesMode, .auto)
    }

    func testNotesBottomFramesUseRequestedCurrentNextWidthRatioWithoutOverlap() throws {
        let frames = presenterLayoutFrames(
            preset: .notesBottom,
            in: CGSize(width: 1200, height: 800),
            primaryFraction: 0.76
        )

        XCTAssertEqual(frames.current.width / (frames.current.width + frames.next.width), 0.76, accuracy: 0.0001)
        XCTAssertLessThanOrEqual(frames.current.maxX, frames.next.minX)
        XCTAssertLessThanOrEqual(frames.current.maxY, try XCTUnwrap(frames.notes).minY)
        XCTAssertEqual(frames.splitter.axis, .vertical)
    }

    func testSlideFocusFramesUseRequestedLargeSlideFilmstripHeightRatioWithoutOverlap() throws {
        let frames = presenterLayoutFrames(
            preset: .slideFocus,
            in: CGSize(width: 1200, height: 800),
            primaryFraction: 0.76
        )

        XCTAssertEqual(frames.current.height / (frames.current.height + frames.next.height), 0.76, accuracy: 0.0001)
        XCTAssertLessThanOrEqual(frames.current.maxY, frames.next.minY)
        XCTAssertEqual(frames.next.minY, try XCTUnwrap(frames.notes).minY, accuracy: 0.0001)
        XCTAssertEqual(frames.splitter.axis, .horizontal)
    }

    func testWindowResizePreservesRelativeSplitFraction() {
        let small = presenterLayoutFrames(
            preset: .notesRight,
            in: CGSize(width: 900, height: 600),
            primaryFraction: 0.68
        )
        let large = presenterLayoutFrames(
            preset: .notesRight,
            in: CGSize(width: 1800, height: 1200),
            primaryFraction: 0.68
        )

        XCTAssertEqual(small.current.width / (small.current.width + small.next.width), 0.68, accuracy: 0.0001)
        XCTAssertEqual(large.current.width / (large.current.width + large.next.width), 0.68, accuracy: 0.0001)
    }

    func testNotesPanelVisibilityFollowsModeAvailabilityAndPreset() {
        let detected = SplitDetection(detectedSplit: true, pageIsWide: true)
        let plain = SplitDetection(detectedSplit: false, pageIsWide: false)

        XCTAssertFalse(shouldShowNotesPanel(mode: .single, detection: detected,
                                            hasSidecarNotes: true, preset: .notesRight))
        XCTAssertFalse(shouldShowNotesPanel(mode: .auto, detection: plain,
                                            hasSidecarNotes: false, preset: .notesRight))
        XCTAssertTrue(shouldShowNotesPanel(mode: .auto, detection: detected,
                                           hasSidecarNotes: false, preset: .notesRight))
        XCTAssertTrue(shouldShowNotesPanel(mode: .auto, detection: plain,
                                           hasSidecarNotes: true, preset: .notesBottom))
        XCTAssertTrue(shouldShowNotesPanel(mode: .splitRight, detection: plain,
                                           hasSidecarNotes: false, preset: .slideFocus))
        XCTAssertFalse(shouldShowNotesPanel(mode: .auto, detection: detected,
                                            hasSidecarNotes: true, preset: .largeSlideFocus))
    }

    func testNotesRightWithoutNotesReassignsFullHeightToCurrentAndNext() {
        let frames = presenterLayoutFrames(preset: .notesRight, in: CGSize(width: 1512, height: 900),
                                           primaryFraction: 0.76, showsNotes: false,
                                           showsFilmstrip: false, filmstripFraction: 0.12)

        XCTAssertNil(frames.notes)
        XCTAssertEqual(frames.current.minY, frames.next.minY, accuracy: 0.001)
        XCTAssertEqual(frames.current.height, frames.next.height, accuracy: 0.001)
    }

    func testNotesBottomWithoutNotesReassignsFormerNotesHeight() {
        let without = presenterLayoutFrames(preset: .notesBottom, in: CGSize(width: 1512, height: 900),
                                            primaryFraction: 0.76, showsNotes: false,
                                            showsFilmstrip: false, filmstripFraction: 0.12)
        let withNotes = presenterLayoutFrames(preset: .notesBottom, in: CGSize(width: 1512, height: 900),
                                              primaryFraction: 0.76, showsNotes: true,
                                              showsFilmstrip: false, filmstripFraction: 0.12)

        XCTAssertNil(without.notes)
        XCTAssertGreaterThan(without.current.height, withNotes.current.height)
        XCTAssertEqual(without.current.height, without.next.height, accuracy: 0.001)
    }

    func testSlideFocusWithoutNotesGivesEntireLowerRowToNext() {
        let frames = presenterLayoutFrames(preset: .slideFocus, in: CGSize(width: 1512, height: 900),
                                           primaryFraction: 0.76, showsNotes: false,
                                           showsFilmstrip: false, filmstripFraction: 0.12)

        XCTAssertNil(frames.notes)
        XCTAssertEqual(frames.next.width, frames.current.width, accuracy: 0.001)
        XCTAssertEqual(frames.next.minX, frames.current.minX, accuracy: 0.001)
    }

    func testLargeSlideFocusUsesVerticalRatioWithoutNotesOrOverlap() {
        let frames = presenterLayoutFrames(preset: .largeSlideFocus, in: CGSize(width: 1512, height: 900),
                                           primaryFraction: 0.76, showsNotes: true,
                                           showsFilmstrip: false, filmstripFraction: 0.12)

        XCTAssertNil(frames.notes)
        XCTAssertEqual(frames.splitter.axis, .vertical)
        XCTAssertEqual(frames.current.width / (frames.current.width + frames.next.width), 0.76, accuracy: 0.0001)
        XCTAssertLessThanOrEqual(frames.current.maxX, frames.next.minX)
        XCTAssertEqual(frames.currentAlignment, .topLeading)
        XCTAssertEqual(frames.nextAlignment, .bottomTrailing)
    }

    func testFilmstripHiddenReturnsAllSpaceAndOmitsSplitter() {
        let hidden = presenterLayoutFrames(preset: .notesRight, in: CGSize(width: 1512, height: 900),
                                           primaryFraction: 0.76, showsNotes: false,
                                           showsFilmstrip: false, filmstripFraction: 0.12)
        let shown = presenterLayoutFrames(preset: .notesRight, in: CGSize(width: 1512, height: 900),
                                          primaryFraction: 0.76, showsNotes: false,
                                          showsFilmstrip: true, filmstripFraction: 0.12)

        XCTAssertNil(hidden.filmstrip)
        XCTAssertNil(hidden.filmstripSplitter)
        XCTAssertNotNil(shown.filmstrip)
        XCTAssertNotNil(shown.filmstripSplitter)
        XCTAssertGreaterThan(hidden.current.height, shown.current.height)
    }

    func testFilmstripMinDefaultMaxUseNineTwelveTwentyPercent() throws {
        let size = CGSize(width: 1512, height: 900)
        let minFrames = presenterLayoutFrames(preset: .notesRight, in: size, primaryFraction: 0.76,
                                              showsNotes: false, showsFilmstrip: true, filmstripFraction: 0.09)
        let defaultFrames = presenterLayoutFrames(preset: .notesRight, in: size, primaryFraction: 0.76,
                                                  showsNotes: false, showsFilmstrip: true, filmstripFraction: 0.12)
        let maxFrames = presenterLayoutFrames(preset: .notesRight, in: size, primaryFraction: 0.76,
                                              showsNotes: false, showsFilmstrip: true, filmstripFraction: 0.20)
        let workingHeight: CGFloat = 900 - 56 - 14

        XCTAssertEqual(try XCTUnwrap(minFrames.filmstrip).height / workingHeight, 0.09, accuracy: 0.0001)
        XCTAssertEqual(try XCTUnwrap(defaultFrames.filmstrip).height / workingHeight, 0.12, accuracy: 0.0001)
        XCTAssertEqual(try XCTUnwrap(maxFrames.filmstrip).height / workingHeight, 0.20, accuracy: 0.0001)
    }

    func testSmallCanvasFramesStayNonNegativeAndNonOverlapping() throws {
        let frames = presenterLayoutFrames(preset: .largeSlideFocus, in: CGSize(width: 640, height: 360),
                                           primaryFraction: 0.88, showsNotes: false,
                                           showsFilmstrip: true, filmstripFraction: 0.20)

        for frame in [frames.current, frames.next, frames.status, try XCTUnwrap(frames.filmstrip)] {
            XCTAssertGreaterThanOrEqual(frame.width, 0)
            XCTAssertGreaterThanOrEqual(frame.height, 0)
        }
        XCTAssertLessThanOrEqual(frames.current.maxX, frames.next.minX)
        XCTAssertLessThanOrEqual(frames.current.maxY, try XCTUnwrap(frames.filmstrip).minY)
    }
}
