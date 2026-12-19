// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Alex Smola

import Foundation
import CoreGraphics

public enum PresenterLayoutRatio {
    public static let defaultFraction: CGFloat = 0.76
    public static let minimumFraction: CGFloat = 0.55
    public static let maximumFraction: CGFloat = 0.88

    public static func normalized(_ value: CGFloat?) -> CGFloat {
        min(max(value ?? defaultFraction, minimumFraction), maximumFraction)
    }
}

public enum FilmstripRatio {
    public static let defaultFraction: CGFloat = 0.12
    public static let minimumFraction: CGFloat = 0.09
    public static let maximumFraction: CGFloat = 0.20

    public static func normalized(_ value: CGFloat?) -> CGFloat {
        min(max(value ?? defaultFraction, minimumFraction), maximumFraction)
    }
}

public struct PresenterLayoutSettings: Codable, Equatable, Sendable {
    private var ratios: [LayoutPreset: Double]
    public var showFilmstrip: Bool
    public var notesMode: SplitMode
    private var filmstripFractionValue: Double

    public init(
        ratios: [LayoutPreset: Double] = [:],
        showFilmstrip: Bool = true,
        notesMode: SplitMode = .auto,
        filmstripFraction: CGFloat = FilmstripRatio.defaultFraction
    ) {
        self.ratios = ratios
        self.showFilmstrip = showFilmstrip
        self.notesMode = notesMode
        self.filmstripFractionValue = Double(FilmstripRatio.normalized(filmstripFraction))
    }

    public var filmstripFraction: CGFloat {
        get { FilmstripRatio.normalized(CGFloat(filmstripFractionValue)) }
        set { filmstripFractionValue = Double(FilmstripRatio.normalized(newValue)) }
    }

    public func ratio(for preset: LayoutPreset) -> CGFloat {
        PresenterLayoutRatio.normalized(ratios[preset].map { CGFloat($0) })
    }

    public mutating func setRatio(_ ratio: CGFloat, for preset: LayoutPreset) {
        ratios[preset] = Double(PresenterLayoutRatio.normalized(ratio))
    }

    private enum CodingKeys: String, CodingKey {
        case ratios, showFilmstrip, notesMode, filmstripFraction
    }

    public init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        ratios = try values.decodeIfPresent([LayoutPreset: Double].self, forKey: .ratios) ?? [:]
        showFilmstrip = try values.decodeIfPresent(Bool.self, forKey: .showFilmstrip) ?? true
        notesMode = try values.decodeIfPresent(SplitMode.self, forKey: .notesMode) ?? .auto
        let fraction = try values.decodeIfPresent(Double.self, forKey: .filmstripFraction)
        filmstripFractionValue = Double(FilmstripRatio.normalized(fraction.map { CGFloat($0) }))
    }

    public func encode(to encoder: Encoder) throws {
        var values = encoder.container(keyedBy: CodingKeys.self)
        try values.encode(ratios, forKey: .ratios)
        try values.encode(showFilmstrip, forKey: .showFilmstrip)
        try values.encode(notesMode, forKey: .notesMode)
        try values.encode(Double(filmstripFraction), forKey: .filmstripFraction)
    }
}

public final class PresenterLayoutSettingsStore {
    private static let key = "presenterLayoutSettings"
    private let defaults: UserDefaults

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public func load() -> PresenterLayoutSettings {
        guard let data = defaults.data(forKey: Self.key),
              let settings = try? JSONDecoder().decode(PresenterLayoutSettings.self, from: data) else {
            return PresenterLayoutSettings()
        }
        return settings
    }

    public func save(_ settings: PresenterLayoutSettings) {
        guard let data = try? JSONEncoder().encode(settings) else { return }
        defaults.set(data, forKey: Self.key)
    }
}

public enum PresenterSplitterAxis: Equatable, Sendable {
    case vertical
    case horizontal
}

/// Converts pointer locations from a fixed coordinate space into a relative
/// splitter fraction. A fixed space is essential because the splitter view
/// itself moves while its fraction changes.
public func splitterDragFraction(
    startFraction: CGFloat,
    startLocation: CGPoint,
    currentLocation: CGPoint,
    axis: PresenterSplitterAxis,
    availableLength: CGFloat,
    direction: CGFloat = 1
) -> CGFloat {
    guard availableLength > 0 else { return startFraction }
    let delta = axis == .vertical
        ? currentLocation.x - startLocation.x
        : currentLocation.y - startLocation.y
    return startFraction + direction * delta / availableLength
}

public struct PresenterSplitterLayout: Equatable, Sendable {
    public let axis: PresenterSplitterAxis
    public let frame: CGRect
}

public enum PresenterCardAlignment: Equatable, Sendable {
    case center
    case topLeading
    case bottomTrailing
}

public struct PresenterLayoutFrames: Equatable, Sendable {
    public let current: CGRect
    public let next: CGRect
    public let notes: CGRect?
    public let status: CGRect
    public let splitter: PresenterSplitterLayout
    public let filmstrip: CGRect?
    public let filmstripSplitter: PresenterSplitterLayout?
    public let currentAlignment: PresenterCardAlignment
    public let nextAlignment: PresenterCardAlignment
}

public func shouldShowNotesPanel(
    mode: SplitMode,
    detection: SplitDetection,
    hasSidecarNotes: Bool,
    preset: LayoutPreset
) -> Bool {
    guard preset != .largeSlideFocus else { return false }
    switch mode {
    case .single:
        return false
    case .auto:
        return detection.detectedSplit || hasSidecarNotes
    case .splitRight:
        return true
    }
}

public func presenterLayoutFrames(
    preset: LayoutPreset,
    in size: CGSize,
    primaryFraction: CGFloat,
    showsNotes: Bool = true,
    showsFilmstrip: Bool = false,
    filmstripFraction: CGFloat = FilmstripRatio.defaultFraction
) -> PresenterLayoutFrames {
    let pad: CGFloat = 14
    let statusHeight: CGFloat = 56
    let width = max(0, size.width)
    let height = max(0, size.height)
    let contentX = min(pad, width)
    let contentY = min(pad, height)
    let contentWidth = max(0, width - 2 * pad)
    let workingHeight = max(0, height - statusHeight - pad)
    let status = CGRect(
        x: contentX,
        y: max(0, height - statusHeight),
        width: contentWidth,
        height: max(0, statusHeight - pad)
    )
    let fraction = PresenterLayoutRatio.normalized(primaryFraction)
    let filmstripHeight = showsFilmstrip ? workingHeight * FilmstripRatio.normalized(filmstripFraction) : 0
    let filmstripGap = showsFilmstrip ? pad : 0
    let contentHeight = max(0, workingHeight - filmstripHeight - filmstripGap)
    let filmstrip = showsFilmstrip ? CGRect(
        x: contentX,
        y: contentY + contentHeight + pad,
        width: contentWidth,
        height: filmstripHeight
    ) : nil
    let filmstripSplitter = showsFilmstrip ? PresenterSplitterLayout(
        axis: .horizontal,
        frame: CGRect(x: contentX, y: contentY + contentHeight, width: contentWidth, height: pad)
    ) : nil

    switch preset {
    case .notesRight:
        let usableWidth = max(0, contentWidth - pad)
        let leftWidth = usableWidth * fraction
        let rightWidth = usableWidth - leftWidth
        let nextHeight = showsNotes ? max(0, contentHeight - pad) * 0.46 : contentHeight
        return PresenterLayoutFrames(
            current: CGRect(x: contentX, y: contentY, width: leftWidth, height: contentHeight),
            next: CGRect(x: contentX + leftWidth + pad, y: contentY, width: rightWidth, height: nextHeight),
            notes: showsNotes ? CGRect(x: contentX + leftWidth + pad, y: contentY + nextHeight + pad,
                                      width: rightWidth, height: max(0, contentHeight - nextHeight - pad)) : nil,
            status: status,
            splitter: PresenterSplitterLayout(
                axis: .vertical,
                frame: CGRect(x: contentX + leftWidth, y: contentY, width: pad, height: contentHeight)
            ),
            filmstrip: filmstrip,
            filmstripSplitter: filmstripSplitter,
            currentAlignment: .center,
            nextAlignment: .center
        )

    case .notesBottom:
        let topHeight = showsNotes ? max(0, contentHeight - pad) * 0.64 : contentHeight
        let usableWidth = max(0, contentWidth - pad)
        let leftWidth = usableWidth * fraction
        let rightWidth = usableWidth - leftWidth
        return PresenterLayoutFrames(
            current: CGRect(x: contentX, y: contentY, width: leftWidth, height: topHeight),
            next: CGRect(x: contentX + leftWidth + pad, y: contentY, width: rightWidth, height: topHeight),
            notes: showsNotes ? CGRect(x: contentX, y: contentY + topHeight + pad,
                                      width: contentWidth, height: max(0, contentHeight - topHeight - pad)) : nil,
            status: status,
            splitter: PresenterSplitterLayout(
                axis: .vertical,
                frame: CGRect(x: contentX + leftWidth, y: contentY, width: pad, height: topHeight)
            ),
            filmstrip: filmstrip,
            filmstripSplitter: filmstripSplitter,
            currentAlignment: .center,
            nextAlignment: .center
        )

    case .slideFocus:
        let usableHeight = max(0, contentHeight - pad)
        let topHeight = usableHeight * fraction
        let bottomHeight = usableHeight - topHeight
        let halfWidth = showsNotes ? max(0, contentWidth - pad) / 2 : contentWidth
        return PresenterLayoutFrames(
            current: CGRect(x: contentX, y: contentY, width: contentWidth, height: topHeight),
            next: CGRect(x: contentX, y: contentY + topHeight + pad, width: halfWidth, height: bottomHeight),
            notes: showsNotes ? CGRect(x: contentX + halfWidth + pad, y: contentY + topHeight + pad,
                                      width: halfWidth, height: bottomHeight) : nil,
            status: status,
            splitter: PresenterSplitterLayout(
                axis: .horizontal,
                frame: CGRect(x: contentX, y: contentY + topHeight, width: contentWidth, height: pad)
            ),
            filmstrip: filmstrip,
            filmstripSplitter: filmstripSplitter,
            currentAlignment: .center,
            nextAlignment: .center
        )

    case .largeSlideFocus:
        let usableWidth = max(0, contentWidth - pad)
        let leftWidth = usableWidth * fraction
        let rightWidth = usableWidth - leftWidth
        return PresenterLayoutFrames(
            current: CGRect(x: contentX, y: contentY, width: leftWidth, height: contentHeight),
            next: CGRect(x: contentX + leftWidth + pad, y: contentY, width: rightWidth, height: contentHeight),
            notes: nil,
            status: status,
            splitter: PresenterSplitterLayout(
                axis: .vertical,
                frame: CGRect(x: contentX + leftWidth, y: contentY, width: pad, height: contentHeight)
            ),
            filmstrip: filmstrip,
            filmstripSplitter: filmstripSplitter,
            currentAlignment: .topLeading,
            nextAlignment: .bottomTrailing
        )
    }
}
