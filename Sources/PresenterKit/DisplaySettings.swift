// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Alex Smola

import Foundation

public struct DisplayIdentity: Codable, Equatable, Sendable {
    public let uuid: String?
    public let name: String
    public let pixelWidth: Int
    public let pixelHeight: Int

    public init(uuid: String?, name: String, pixelWidth: Int, pixelHeight: Int) {
        self.uuid = uuid
        self.name = name
        self.pixelWidth = pixelWidth
        self.pixelHeight = pixelHeight
    }
}

public enum DisplayPreferenceResolver {
    public static func preferredID<ID: Equatable>(
        for preference: DisplayIdentity,
        among candidates: [(id: ID, identity: DisplayIdentity)]
    ) -> ID? {
        if let uuid = preference.uuid,
           let exact = candidates.first(where: { $0.identity.uuid == uuid }) {
            return exact.id
        }
        return candidates.first {
            $0.identity.name == preference.name
                && $0.identity.pixelWidth == preference.pixelWidth
                && $0.identity.pixelHeight == preference.pixelHeight
        }?.id
    }
}

public enum DisplayRouting {
    public static func audienceFullscreenTarget<ID: Equatable>(
        settings: DisplaySettings,
        connected: [(id: ID, identity: DisplayIdentity)],
        automaticID: ID?
    ) -> ID? {
        guard settings.audienceFullscreen else { return nil }
        guard let preference = settings.audience else { return automaticID }
        return DisplayPreferenceResolver.preferredID(for: preference, among: connected)
    }
}

public struct DisplaySettings: Codable, Equatable, Sendable {
    public var presenter: DisplayIdentity?
    public var audience: DisplayIdentity?
    public var audienceFullscreen: Bool

    public init(
        presenter: DisplayIdentity? = nil,
        audience: DisplayIdentity? = nil,
        audienceFullscreen: Bool = false
    ) {
        self.presenter = presenter
        self.audience = audience
        self.audienceFullscreen = audienceFullscreen
    }
}

public final class DisplaySettingsStore {
    private static let key = "displaySettings"
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public func load() -> DisplaySettings {
        guard let data = defaults.data(forKey: Self.key),
              let settings = try? JSONDecoder().decode(DisplaySettings.self, from: data) else {
            return DisplaySettings()
        }
        return settings
    }

    public func save(_ settings: DisplaySettings) {
        guard let data = try? JSONEncoder().encode(settings) else { return }
        defaults.set(data, forKey: Self.key)
    }
}
