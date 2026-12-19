// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Alex Smola

import SwiftUI
import AppKit
import PresenterKit

/// Window-level actions the presenter UI delegates back to the AppDelegate.
struct PresenterActions {
    var openFile: () -> Void = {}
    var toggleFullscreen: () -> Void = {}
    var cycleDisplay: () -> Void = {}
    var exportAnnotated: () -> Void = {}
}

private let pageBG = Color(red: 0.09, green: 0.09, blue: 0.10)

struct PresenterView: View {
    @Bindable var model: PresentationModel
    var actions = PresenterActions()
    var filmstripSnapshotItemLimit: Int? = nil

    var body: some View {
        VStack(spacing: 0) {
            TopBar(model: model, actions: actions)
            GeometryReader { geo in
                ZStack(alignment: .topLeading) {
                    pageBG
                    if model.document == nil {
                        emptyState
                    } else {
                        let f = presenterLayoutFrames(
                            preset: model.preset,
                            in: geo.size,
                            primaryFraction: model.presenterSplitRatio,
                            showsNotes: model.showsNotesPanel,
                            showsFilmstrip: model.showFilmstrip,
                            filmstripFraction: model.filmstripFraction
                        )
                        place(SlideCard(model: model, index: model.currentIndex, kind: .slide,
                                        label: "Current", accent: true,
                                        interactive: true, showAnnotations: true,
                                        renderPixelWidth: 3072,
                                        alignment: f.currentAlignment), f.current)
                        place(nextCard(alignment: f.nextAlignment), f.next)
                        if let notes = f.notes {
                            place(NotesCard(model: model, renderPixelWidth: 2048), notes)
                        }
                        place(StatusBar(model: model), f.status)
                        splitter(
                            f.splitter,
                            availableLength: f.splitter.axis == .vertical
                                ? f.current.width + f.next.width
                                : f.current.height + f.next.height
                        )
                        if let filmstrip = f.filmstrip {
                            place(SlideFilmstrip(model: model, snapshotItemLimit: filmstripSnapshotItemLimit), filmstrip)
                        }
                        if let filmstripSplitter = f.filmstripSplitter {
                            filmstripResizeHandle(filmstripSplitter, in: geo.size)
                        }
                    }
                }
            }
        }
        .background(Color.black)
        .overlay { if model.showOverview { OverviewGrid(model: model) } }
        .overlay { if model.showHelp { HelpOverlay(model: model) } }
    }

    @ViewBuilder private func nextCard(alignment: PresenterCardAlignment) -> some View {
        if let n = model.nextIndex {
            SlideCard(model: model, index: n, kind: .slide, label: "Next",
                      renderPixelWidth: 1536, alignment: alignment)
        } else {
            SlideCard(model: model, index: -1, kind: .slide, label: "Next",
                      renderPixelWidth: 1536, alignment: alignment)
        }
    }

    private func place<V: View>(_ view: V, _ r: CGRect) -> some View {
        view.frame(width: r.width, height: r.height).position(x: r.midX, y: r.midY)
    }

    private func splitter(_ layout: PresenterSplitterLayout, availableLength: CGFloat) -> some View {
        return SplitterHandle(
            axis: layout.axis,
            fraction: model.presenterSplitRatio,
            availableLength: max(1, availableLength),
            onChange: { model.updatePresenterSplitRatio($0) },
            onCommit: { model.savePresenterSplitRatio() },
            onReset: {
                model.resetPresenterSplitRatio()
                model.savePresenterSplitRatio()
            }
        )
        .frame(
            width: layout.axis == .vertical ? 22 : layout.frame.width,
            height: layout.axis == .horizontal ? 22 : layout.frame.height
        )
        .position(x: layout.frame.midX, y: layout.frame.midY)
        .zIndex(10)
    }

    private func filmstripResizeHandle(_ layout: PresenterSplitterLayout, in size: CGSize) -> some View {
        SplitterHandle(
            axis: .horizontal,
            fraction: model.filmstripFraction,
            availableLength: max(1, size.height - 70),
            dragDirection: -1,
            onChange: { model.updateFilmstripFraction($0) },
            onCommit: { model.savePresenterLayoutSettings() },
            onReset: {
                model.resetFilmstripFraction()
                model.savePresenterLayoutSettings()
            }
        )
        .frame(width: layout.frame.width, height: 22)
        .position(x: layout.frame.midX, y: layout.frame.midY)
        .zIndex(11)
    }

    private var emptyState: some View {
        VStack(spacing: 10) {
            Image(systemName: "rectangle.on.rectangle.angled")
                .font(.system(size: 52)).foregroundStyle(.secondary)
            Text("Open a PDF to begin (⌘O)").foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

}

// MARK: - Resizable presenter split

private struct SplitterHandle: View {
    let axis: PresenterSplitterAxis
    let fraction: CGFloat
    let availableLength: CGFloat
    var dragDirection: CGFloat = 1
    let onChange: (CGFloat) -> Void
    let onCommit: () -> Void
    let onReset: () -> Void

    @State private var hovering = false
    @State private var dragging = false
    @State private var dragStartFraction: CGFloat?

    var body: some View {
        ZStack {
            Color.clear
            Capsule()
                .fill(Color.white.opacity(hovering || dragging ? 0.62 : 0.14))
                .frame(
                    width: axis == .vertical ? (hovering || dragging ? 3 : 1) : nil,
                    height: axis == .horizontal ? (hovering || dragging ? 3 : 1) : nil
                )
                .padding(axis == .vertical ? .vertical : .horizontal, 8)
        }
        .contentShape(Rectangle())
        .onHover { inside in
            hovering = inside
            if inside { cursor.set() } else { NSCursor.arrow.set() }
        }
        .onDisappear { NSCursor.arrow.set() }
        .gesture(
            DragGesture(minimumDistance: 2, coordinateSpace: .global)
                .onChanged { value in
                    if dragStartFraction == nil { dragStartFraction = fraction }
                    dragging = true
                    cursor.set()
                    let candidate = splitterDragFraction(
                        startFraction: dragStartFraction ?? fraction,
                        startLocation: value.startLocation,
                        currentLocation: value.location,
                        axis: axis,
                        availableLength: availableLength,
                        direction: dragDirection
                    )
                    if dragDirection < 0 {
                        onChange(FilmstripRatio.normalized(candidate))
                    } else {
                        onChange(PresenterLayoutRatio.normalized(candidate))
                    }
                }
                .onEnded { _ in
                    if dragging { onCommit() }
                    dragging = false
                    dragStartFraction = nil
                    if hovering { cursor.set() } else { NSCursor.arrow.set() }
                }
        )
        .onTapGesture(count: 2) { onReset() }
        .help(axis == .vertical
              ? "Drag to resize Current and Next; double-click to reset"
              : "Drag to resize Large Slide and Filmstrip; double-click to reset")
    }

    private var cursor: NSCursor {
        axis == .vertical ? .resizeLeftRight : .resizeUpDown
    }
}

// MARK: - Slide card (hugs the slide's aspect ratio)

struct SlideCard: View {
    let model: PresentationModel
    let index: Int
    let kind: RegionKind
    var label: String? = nil
    var accent: Bool = false
    var interactive: Bool = false
    var showAnnotations: Bool = false
    var topAlign: Bool = false
    var renderPixelWidth: CGFloat? = nil
    var alignment: PresenterCardAlignment = .center

    var body: some View {
        GeometryReader { geo in
            let aspect = (kind == .slide) ? model.slideAspect : model.notesAspect
            let s = fittedSize(aspect: aspect, in: geo.size)
            let offset = cardOffset(content: s, container: geo.size)
            content(size: s)
                .frame(width: s.width, height: s.height)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(accent ? Color.accentColor.opacity(0.9) : Color.white.opacity(0.12),
                                      lineWidth: accent ? 2 : 1)
                )
                .overlay(alignment: .topLeading) { labelBadge }
                .shadow(color: .black.opacity(0.5), radius: 11, x: 0, y: 5)
                .offset(x: offset.x, y: offset.y)
        }
    }

    private func cardOffset(content: CGSize, container: CGSize) -> CGPoint {
        switch alignment {
        case .topLeading:
            return .zero
        case .bottomTrailing:
            return CGPoint(x: container.width - content.width, y: container.height - content.height)
        case .center:
            return CGPoint(x: (container.width - content.width) / 2,
                           y: topAlign ? 0 : (container.height - content.height) / 2)
        }
    }

    @ViewBuilder private func content(size: CGSize) -> some View {
        if let img = renderedImage(pixelWidth: renderPixelWidth ?? size.width * 2) {
            let zoom: CGFloat = (model.magnify && model.pointer != nil
                                 && kind == .slide && index == model.currentIndex) ? 2.2 : 1.0
            let anchor = model.pointer.map { UnitPoint(x: $0.x, y: $0.y) } ?? .center
            ZStack {
                Color.black
                ZStack {
                    Image(nsImage: img).resizable().interpolation(.high)
                        .frame(width: size.width, height: size.height)
                    if showAnnotations {
                        AnnotationOverlay(model: model, index: index, fit: CGRect(origin: .zero, size: size))
                    }
                }
                .scaleEffect(zoom, anchor: anchor)
                .clipped()
                if interactive {
                    InteractionLayer(model: model, fit: CGRect(origin: .zero, size: size))
                }
            }
        } else {
            ZStack {
                Color(white: 0.14)
                Text(placeholder).multilineTextAlignment(.center)
                    .font(.headline).foregroundStyle(.secondary)
            }
        }
    }

    private var placeholder: String {
        if kind == .notes { return "No notes" }
        return index < 0 ? "End of deck" : "—"
    }

    private var labelBadge: some View {
        Group {
            if let label {
                Text(label.uppercased())
                    .font(.system(size: 10, weight: .bold)).tracking(0.6)
                    .foregroundStyle(.white.opacity(0.95))
                    .padding(.horizontal, 7).padding(.vertical, 3)
                    .background(.black.opacity(0.5), in: Capsule())
                    .padding(7)
            }
        }
    }

    private func renderedImage(pixelWidth: CGFloat) -> NSImage? {
        guard let doc = model.document, index >= 0, index < model.pageCount,
              let page = doc.page(at: index) else { return nil }
        let region: CGRect
        switch kind {
        case .slide:
            region = model.slideRegion(for: page)
        case .notes:
            guard let n = model.notesRegion(for: page) else { return nil }
            region = n
        }
        guard region.width > 0, region.height > 0 else { return nil }
        let bucket = max(64, (pixelWidth / 128).rounded() * 128)
        let key = "\(model.docToken)|\(index)|\(kind)|\(model.isSplit)|\(Int(bucket))"
        return SlideRenderer.shared.image(page: page, region: region, key: key, pixelWidth: bucket)
    }
}

// MARK: - Notes card (image half for split decks, text for sidecar notes)

struct NotesCard: View {
    let model: PresentationModel
    var renderPixelWidth: CGFloat? = nil

    var body: some View {
        if model.isSplit {
            SlideCard(model: model, index: model.currentIndex, kind: .notes, label: "Notes",
                      topAlign: true, renderPixelWidth: renderPixelWidth)
        } else {
            NotesTextCard(model: model)
        }
    }
}

struct NotesTextCard: View {
    let model: PresentationModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("NOTES").font(.system(size: 10, weight: .bold)).tracking(0.6)
                .foregroundStyle(.white.opacity(0.95))
                .padding(.horizontal, 7).padding(.vertical, 3)
                .background(.black.opacity(0.5), in: Capsule())
                .padding(.leading, 10).padding(.top, 9).padding(.bottom, 6)
            ScrollView {
                Text(text)
                    .font(.system(.title3))
                    .foregroundStyle(hasNotes ? .white : .secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .textSelection(.enabled)
                    .padding(.horizontal, 16).padding(.bottom, 16)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Color(white: 0.13), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.white.opacity(0.12), lineWidth: 1)
        )
    }

    private var hasNotes: Bool { model.currentNotesText != nil }
    private var text: String {
        model.currentNotesText ?? (model.hasSidecarNotes ? "—" : "No notes for this slide")
    }
}

// MARK: - Status bar (timer / countdown / clock / progress)

struct StatusBar: View {
    let model: PresentationModel

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            HStack(spacing: 18) {
                timerView
                HStack(spacing: 6) {
                    Image(systemName: "clock")
                    Text(clockString()).monospacedDigit()
                }
                .foregroundStyle(.secondary)

                if model.blank != .none {
                    Label(model.blank == .black ? "Black" : "White", systemImage: "eye.slash")
                        .font(.callout).foregroundStyle(.orange)
                }
                if model.magnify {
                    Label("Zoom", systemImage: "plus.magnifyingglass").font(.callout).foregroundStyle(.blue)
                }

                Spacer()

                Text("Slide \(model.currentLabel) of \(model.pageCount)")
                    .monospacedDigit().foregroundStyle(.secondary)
                ProgressCapsule(
                    fraction: model.pageCount > 0
                        ? CGFloat(model.currentIndex + 1) / CGFloat(model.pageCount) : 0
                )
                .frame(width: 170, height: 6)
            }
            .padding(.horizontal, 18)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .foregroundStyle(.white)
            .background(Color(white: 0.13), in: RoundedRectangle(cornerRadius: 10))
        }
    }

    @ViewBuilder private var timerView: some View {
        if let rem = model.remaining {
            let over = rem < 0
            HStack(spacing: 7) {
                Image(systemName: over ? "exclamationmark.triangle.fill" : "timer")
                Text((over ? "−" : "") + elapsedString(abs(rem)))
                    .font(.system(.title2, design: .rounded).weight(.semibold)).monospacedDigit()
            }
            .foregroundStyle(timerColor(rem))
            Text("/ \(elapsedString(model.talkLength))")
                .font(.callout).foregroundStyle(.secondary).monospacedDigit()
        } else {
            HStack(spacing: 7) {
                Image(systemName: "timer")
                Text(elapsedString(model.elapsed))
                    .font(.system(.title2, design: .rounded).weight(.semibold)).monospacedDigit()
            }
        }
    }

    private func timerColor(_ rem: TimeInterval) -> Color {
        let warn = max(120, model.talkLength * 0.15)
        if rem <= 0 { return .red }
        if rem <= warn { return .orange }
        return .white
    }
}

struct ProgressCapsule: View {
    let fraction: CGFloat
    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(0.15))
                Capsule().fill(Color.accentColor).frame(width: max(4, g.size.width * fraction))
            }
        }
    }
}

// MARK: - Top bar

struct TopBar: View {
    @Bindable var model: PresentationModel
    let actions: PresenterActions

    var body: some View {
        HStack(spacing: 10) {
            Button { actions.openFile() } label: { Image(systemName: "folder") }
                .help("Open PDF (⌘O)")

            Divider().frame(height: 18)

            Button { model.goPrev() } label: { Image(systemName: "chevron.left") }
            Text("\(model.currentLabel) / \(model.pageCount)")
                .monospacedDigit().frame(minWidth: 58)
                .help("Document page \(model.currentLabel) — physical slide \(model.pageCount == 0 ? 0 : model.currentIndex + 1) of \(model.pageCount)")
            Button { model.goNext() } label: { Image(systemName: "chevron.right") }

            Divider().frame(height: 18)

            Button { model.toggleTimer() } label: {
                Image(systemName: model.timerRunning ? "pause.fill" : "play.fill")
            }.help("Start/pause timer (P)")
            Button { model.resetTimer() } label: { Image(systemName: "arrow.counterclockwise") }
                .help("Reset timer (R)")

            Spacer(minLength: 8)

            Picker("", selection: $model.tool) {
                Image(systemName: "cursorarrow").tag(Tool.off)
                Image(systemName: "cursorarrow.rays").tag(Tool.laser)
                Image(systemName: "flashlight.on.fill").tag(Tool.spotlight)
                Image(systemName: "pencil.tip").tag(Tool.pen)
                Image(systemName: "highlighter").tag(Tool.highlighter)
                Image(systemName: "eraser").tag(Tool.eraser)
            }
            .pickerStyle(.segmented).frame(width: 208).labelsHidden()

            if model.tool == .pen || model.tool == .highlighter {
                HStack(spacing: 5) {
                    ForEach(0..<annotationNSColors.count, id: \.self) { i in
                        Circle().fill(annotationColor(i)).frame(width: 16, height: 16)
                            .overlay(Circle().stroke(Color.primary.opacity(model.penColorIndex == i ? 0.9 : 0.25),
                                                     lineWidth: model.penColorIndex == i ? 2 : 1))
                            .onTapGesture { model.penColorIndex = i }
                    }
                }
            }

            Button { model.magnify.toggle() } label: {
                Image(systemName: model.magnify ? "plus.magnifyingglass" : "magnifyingglass")
            }
            .foregroundStyle(model.magnify ? Color.accentColor : .primary).help("Magnifier (Z)")
            Button { model.clearAnnotations() } label: { Image(systemName: "trash") }
                .help("Clear annotations (C)")

            Divider().frame(height: 18)

            Button { model.toggleBlack() } label: { Image(systemName: "rectangle.fill") }
                .foregroundStyle(model.blank == .black ? Color.accentColor : .primary).help("Blank black (B)")
            Button { model.toggleWhite() } label: { Image(systemName: "rectangle") }
                .foregroundStyle(model.blank == .white ? Color.accentColor : .primary).help("Blank white (W)")
            Button { model.showOverview.toggle() } label: { Image(systemName: "square.grid.3x3") }
                .help("Overview (Tab)")
            Button { model.toggleFilmstrip() } label: {
                Image(systemName: "rectangle.bottomthird.inset.filled")
            }
            .foregroundStyle(model.showFilmstrip ? Color.accentColor : .primary)
            .help("Show Slide Filmstrip")
            Button { model.showHelp.toggle() } label: { Image(systemName: "questionmark.circle") }
                .help("Keyboard shortcuts (?)")

            Menu {
                Picker("Layout", selection: $model.preset) {
                    ForEach(LayoutPreset.allCases, id: \.self) { p in Text(p.title).tag(p) }
                }
                Picker("Notes", selection: $model.splitMode) {
                    Text("Auto-detect").tag(SplitMode.auto)
                    Text("Split (Beamer)").tag(SplitMode.splitRight)
                    Text("No notes").tag(SplitMode.single)
                }
                Picker("Talk length", selection: $model.talkLength) {
                    Text("No target").tag(TimeInterval(0))
                    ForEach([5, 10, 15, 20, 25, 30, 40, 45, 60], id: \.self) { m in
                        Text("\(m) min").tag(TimeInterval(m * 60))
                    }
                }
                Divider()
                Button("Export Annotated PDF…") { actions.exportAnnotated() }
                Divider()
                Button("Toggle Audience Full-Screen (F)") { actions.toggleFullscreen() }
                Button("Move Audience to Next Display (⌃M)") { actions.cycleDisplay() }
                Divider()
                Button("Keyboard Shortcuts (?)") { model.showHelp = true }
            } label: { Image(systemName: "slider.horizontal.3") }
            .menuStyle(.borderlessButton).frame(width: 38)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .buttonStyle(.borderless)
        .background(.bar)
    }
}

// MARK: - Overview grid

struct OverviewGrid: View {
    let model: PresentationModel
    private let columns = [GridItem(.adaptive(minimum: 210), spacing: 14)]

    var body: some View {
        ZStack {
            Color.black.opacity(0.96).ignoresSafeArea()
            VStack(spacing: 0) {
                HStack {
                    Text("All Slides").font(.headline).foregroundStyle(.white)
                    Spacer()
                    Button("Close (Esc)") { model.showOverview = false }
                }
                .padding()
                ScrollView {
                    LazyVGrid(columns: columns, spacing: 14) {
                        ForEach(Array(0..<max(0, model.pageCount)), id: \.self) { i in
                            VStack(spacing: 5) {
                                SlideImageView(model: model, index: i, kind: .slide)
                                    .aspectRatio(model.slideAspect, contentMode: .fit)
                                    .frame(height: 118)
                                    .clipShape(RoundedRectangle(cornerRadius: 5))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 5)
                                            .stroke(i == model.currentIndex ? Color.accentColor : Color.white.opacity(0.2),
                                                    lineWidth: i == model.currentIndex ? 3 : 1)
                                    )
                                Text(model.label(for: i)).font(.caption)
                                    .foregroundStyle(i == model.currentIndex ? Color.accentColor : .white)
                            }
                            .contentShape(Rectangle())
                            .onTapGesture { model.markReturn(); model.goTo(i); model.showOverview = false }
                        }
                    }
                    .padding()
                }
            }
        }
    }
}
