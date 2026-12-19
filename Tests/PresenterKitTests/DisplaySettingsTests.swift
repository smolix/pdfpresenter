import XCTest
@testable import PresenterKit

final class DisplaySettingsTests: XCTestCase {
    func testResolverPrefersUUIDOverMatchingNameAndResolution() {
        let saved = DisplayIdentity(uuid: "wanted", name: "Studio Display", pixelWidth: 5120, pixelHeight: 2880)
        let candidates = [
            (id: 1, identity: DisplayIdentity(uuid: "other", name: "Studio Display", pixelWidth: 5120, pixelHeight: 2880)),
            (id: 2, identity: DisplayIdentity(uuid: "wanted", name: "Renamed Display", pixelWidth: 3840, pixelHeight: 2160)),
        ]

        XCTAssertEqual(DisplayPreferenceResolver.preferredID(for: saved, among: candidates), 2)
    }

    func testResolverFallsBackToNameAndResolutionWhenUUIDIsUnavailable() {
        let saved = DisplayIdentity(uuid: "disconnected-uuid", name: "DELL U2720Q", pixelWidth: 3840, pixelHeight: 2160)
        let candidates = [
            (id: 7, identity: DisplayIdentity(uuid: "replacement-uuid", name: "DELL U2720Q", pixelWidth: 3840, pixelHeight: 2160)),
        ]

        XCTAssertEqual(DisplayPreferenceResolver.preferredID(for: saved, among: candidates), 7)
    }

    func testResolverDoesNotMatchResolutionWithoutTheSavedName() {
        let saved = DisplayIdentity(uuid: nil, name: "Projector", pixelWidth: 1920, pixelHeight: 1080)
        let candidates = [
            (id: 9, identity: DisplayIdentity(uuid: nil, name: "Conference TV", pixelWidth: 1920, pixelHeight: 1080)),
        ]

        XCTAssertNil(DisplayPreferenceResolver.preferredID(for: saved, among: candidates))
    }

    func testSettingsStoreRoundTripsDisplayChoicesAndFullscreenIntent() throws {
        let suiteName = "DisplaySettingsTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let store = DisplaySettingsStore(defaults: defaults)
        let settings = DisplaySettings(
            presenter: DisplayIdentity(uuid: "presenter", name: "Built-in Retina Display", pixelWidth: 3024, pixelHeight: 1964),
            audience: DisplayIdentity(uuid: "audience", name: "Projector", pixelWidth: 1920, pixelHeight: 1080),
            audienceFullscreen: true
        )

        store.save(settings)

        XCTAssertEqual(store.load(), settings)
    }

    func testSettingsStoreDefaultsToAutomaticDisplaysAndWindowedAudience() throws {
        let suiteName = "DisplaySettingsTests.\(UUID().uuidString)"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }

        XCTAssertEqual(DisplaySettingsStore(defaults: defaults).load(), DisplaySettings())
    }

    func testFullscreenRoutingDoesNotUseAutomaticDisplayWhenSavedAudienceIsDisconnected() {
        let settings = DisplaySettings(
            audience: DisplayIdentity(uuid: "projector", name: "Projector", pixelWidth: 1920, pixelHeight: 1080),
            audienceFullscreen: true
        )
        let connected = [
            (id: 3, identity: DisplayIdentity(uuid: "conference-tv", name: "Conference TV", pixelWidth: 3840, pixelHeight: 2160)),
        ]

        XCTAssertNil(DisplayRouting.audienceFullscreenTarget(
            settings: settings,
            connected: connected,
            automaticID: 3
        ))
    }

    func testFullscreenRoutingRestoresSavedAudienceWhenItReconnects() {
        let settings = DisplaySettings(
            audience: DisplayIdentity(uuid: "projector", name: "Projector", pixelWidth: 1920, pixelHeight: 1080),
            audienceFullscreen: true
        )
        let connected = [
            (id: 3, identity: DisplayIdentity(uuid: "conference-tv", name: "Conference TV", pixelWidth: 3840, pixelHeight: 2160)),
            (id: 4, identity: DisplayIdentity(uuid: "projector", name: "Projector", pixelWidth: 1920, pixelHeight: 1080)),
        ]

        XCTAssertEqual(DisplayRouting.audienceFullscreenTarget(
            settings: settings,
            connected: connected,
            automaticID: 3
        ), 4)
    }
}
