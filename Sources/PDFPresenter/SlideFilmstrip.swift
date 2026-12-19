// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Alex Smola

import SwiftUI
import AppKit
import PresenterKit

struct SlideFilmstrip: View {
    @Bindable var model: PresentationModel
    var snapshotItemLimit: Int? = nil

    var body: some View {
        GeometryReader { geometry in
            let thumbnailHeight = max(40, geometry.size.height - 28)
            let thumbnailWidth = max(72, thumbnailHeight * model.slideAspect)
            let thumbnailSize = CGSize(width: thumbnailWidth, height: thumbnailHeight)
            if let snapshotItemLimit {
                HStack(alignment: .top, spacing: 10) {
                    thumbnailCells(size: thumbnailSize, count: min(snapshotItemLimit, model.pageCount))
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 4)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .clipped()
            } else {
                ScrollViewReader { proxy in
                    ScrollView(.horizontal) {
                        LazyHStack(alignment: .top, spacing: 10) {
                            thumbnailCells(size: thumbnailSize, count: model.pageCount)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                    }
                    .scrollIndicators(.visible)
                    .onAppear { scrollCurrent(proxy, animated: false) }
                    .onChange(of: model.currentIndex) { _, _ in scrollCurrent(proxy, animated: true) }
                }
            }
        }
        .background(Color(white: 0.115), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(Color.white.opacity(0.10), lineWidth: 1)
        )
    }

    @ViewBuilder private func thumbnailCells(size: CGSize, count: Int) -> some View {
        ForEach(0..<max(0, count), id: \.self) { index in
            FilmstripThumbnailCell(model: model, index: index, imageSize: size).id(index)
        }
    }

    private func scrollCurrent(_ proxy: ScrollViewProxy, animated: Bool) {
        guard model.pageCount > 0, (0..<model.pageCount).contains(model.currentIndex) else { return }
        if animated {
            withAnimation(.easeOut(duration: 0.18)) { proxy.scrollTo(model.currentIndex, anchor: .center) }
        } else {
            proxy.scrollTo(model.currentIndex, anchor: .center)
        }
    }
}

private struct FilmstripThumbnailCell: View {
    let model: PresentationModel
    let index: Int
    let imageSize: CGSize
    @State private var image: NSImage?

    var body: some View {
        let displayedImage = image ?? model.filmstripThumbnailRenderer.cachedImage(index: index)
        VStack(spacing: 3) {
            ZStack {
                Color.black
                if let displayedImage {
                    Image(nsImage: displayedImage)
                        .resizable()
                        .interpolation(.high)
                        .aspectRatio(model.slideAspect, contentMode: .fit)
                } else {
                    ProgressView().controlSize(.small).tint(.white.opacity(0.75))
                }
            }
            .frame(width: imageSize.width, height: imageSize.height)
            .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .strokeBorder(index == model.currentIndex ? Color.accentColor : Color.white.opacity(0.22),
                                  lineWidth: index == model.currentIndex ? 3 : 1)
            )
            Text("\(index + 1)")
                .font(.system(size: 10, weight: index == model.currentIndex ? .bold : .regular))
                .foregroundStyle(index == model.currentIndex
                                 ? Color.accentColor
                                 : Color.white.opacity(0.72))
                .monospacedDigit()
        }
        .contentShape(Rectangle())
        .onTapGesture {
            model.markReturn()
            model.goTo(index)
        }
        .onAppear { requestImage() }
        .onChange(of: model.docToken) { _, _ in requestImage() }
        .onChange(of: model.isSplit) { _, _ in requestImage() }
    }

    private func requestImage() {
        let requestedToken = model.docToken
        let requestedSplit = model.isSplit
        if let cached = model.filmstripThumbnailRenderer.cachedImage(index: index) {
            image = cached
        } else {
            image = nil
            model.filmstripThumbnailRenderer.request(index: index, priority: .userInitiated) { loaded in
                guard model.docToken == requestedToken, model.isSplit == requestedSplit else { return }
                image = loaded
            }
        }
        let nearby = filmstripPrefetchIndices(
            current: model.currentIndex,
            visible: index..<(index + 1),
            pageCount: model.pageCount
        )
        model.filmstripThumbnailRenderer.prefetch(indices: nearby.filter { $0 != index })
    }
}
