// SPDX-License-Identifier: Apache-2.0
// Copyright 2026 Alex Smola

import AppKit
import PDFKit
import PresenterKit

struct FilmstripRendererDiagnostics {
    let renderedPages: Set<Int>
    let renderedOrder: [Int]
    let coalescedRequests: Int
    let staleResults: Int
    let cachedImages: Int
}

/// Presenter-filmstrip renderer. Its private PDFDocument and every PDFPage it
/// creates stay on one serial queue; UI-owned PDFKit objects never cross queues.
final class FilmstripThumbnailRenderer: @unchecked Sendable {
    typealias Completion = (NSImage?) -> Void

    private struct Configuration: Equatable {
        let url: URL
        let generation: Int
        let split: Bool
    }

    private struct WorkRequest {
        let index: Int
        let configuration: Configuration
        let cacheKey: String
    }

    private let queue = DispatchQueue(label: "org.smola.pdfpresenter.filmstrip", qos: .userInitiated)
    private let lock = NSLock()
    private let cache = NSCache<NSString, NSImage>()

    private var configuration: Configuration?
    private var pending: [String: [Completion]] = [:]
    private var userInitiatedWork: [WorkRequest] = []
    private var utilityWork: [WorkRequest] = []
    private var drainScheduled = false
    private var cacheKeys: [String] = []
    private var renderedPages: Set<Int> = []
    private var renderedOrder: [Int] = []
    private var coalescedRequests = 0
    private var staleResults = 0

    // Queue-confined PDFKit state.
    private var queueConfiguration: Configuration?
    private var document: PDFDocument?

    init() {
        cache.countLimit = FilmstripThumbnailPolicy.cacheCountLimit
        cache.totalCostLimit = FilmstripThumbnailPolicy.cacheCostLimit
    }

    func configure(url: URL, generation: Int, split: Bool) {
        let next = Configuration(url: url.standardizedFileURL, generation: generation, split: split)
        withLock {
            guard configuration != next else { return }
            configuration = next
            pending.removeAll()
            userInitiatedWork.removeAll()
            utilityWork.removeAll()
            cacheKeys.removeAll()
            cache.removeAllObjects()
        }
        queue.async { [weak self] in
            guard let self, self.currentConfiguration == next else { return }
            self.document = PDFDocument(url: next.url)
            self.queueConfiguration = next
        }
    }

    func clear() {
        withLock {
            configuration = nil
            pending.removeAll()
            userInitiatedWork.removeAll()
            utilityWork.removeAll()
            cacheKeys.removeAll()
            cache.removeAllObjects()
        }
        queue.async { [weak self] in
            self?.document = nil
            self?.queueConfiguration = nil
        }
    }

    func cachedImage(index: Int) -> NSImage? {
        guard let config = currentConfiguration else { return nil }
        return cachedImage(forKey: key(config: config, index: index))
    }

    func request(index: Int, priority: DispatchQoS.QoSClass, completion: @escaping Completion) {
        guard let config = currentConfiguration else {
            DispatchQueue.main.async { completion(nil) }
            return
        }
        let cacheKey = key(config: config, index: index)
        if let image = cachedImage(forKey: cacheKey) {
            DispatchQueue.main.async { [weak self] in
                guard self?.currentConfiguration == config else { return }
                completion(image)
            }
            return
        }

        let shouldScheduleDrain: Bool = withLock {
            if pending[cacheKey] != nil {
                pending[cacheKey, default: []].append(completion)
                coalescedRequests += 1
                if priority != .utility && priority != .background,
                   let utilityIndex = utilityWork.firstIndex(where: { $0.cacheKey == cacheKey }) {
                    let promoted = utilityWork.remove(at: utilityIndex)
                    userInitiatedWork.insert(promoted, at: 0)
                }
                return false
            }
            pending[cacheKey] = [completion]
            let work = WorkRequest(index: index, configuration: config, cacheKey: cacheKey)
            if priority == .utility || priority == .background {
                utilityWork.append(work)
            } else {
                userInitiatedWork.append(work)
            }
            if drainScheduled { return false }
            drainScheduled = true
            return true
        }
        guard shouldScheduleDrain else { return }

        queue.async { [weak self] in
            self?.drainRequests()
        }
    }

    func prefetch(indices: [Int]) {
        for index in indices {
            request(index: index, priority: .utility) { _ in }
        }
    }

    /// Verification-only bounded warmup. Production filmstrip cells use request/prefetch.
    func prewarmSynchronously(indices: [Int]) {
        guard let config = currentConfiguration else { return }
        queue.sync {
            ensureDocument(for: config)
            for index in indices where cachedImage(forKey: key(config: config, index: index)) == nil {
                guard currentConfiguration == config,
                      let page = document?.page(at: index),
                      let rendered = Self.render(page: page, split: config.split) else { continue }
                guard storeIfCurrent(rendered.image, cost: rendered.cost,
                                     key: key(config: config, index: index), config: config) else { continue }
                _ = withLock { renderedPages.insert(index) }
            }
        }
    }

    func waitUntilIdle() { queue.sync {} }

    var diagnostics: FilmstripRendererDiagnostics {
        withLock {
            FilmstripRendererDiagnostics(
                renderedPages: renderedPages,
                renderedOrder: renderedOrder,
                coalescedRequests: coalescedRequests,
                staleResults: staleResults,
                cachedImages: cacheKeys.count
            )
        }
    }

    func resetDiagnostics() {
        withLock {
            renderedPages = []
            renderedOrder = []
            coalescedRequests = 0
            staleResults = 0
        }
    }

    private func drainRequests() {
        while true {
            let work: WorkRequest? = withLock {
                if !userInitiatedWork.isEmpty { return userInitiatedWork.removeFirst() }
                if !utilityWork.isEmpty { return utilityWork.removeFirst() }
                drainScheduled = false
                return nil
            }
            guard let work else { return }
            renderRequest(index: work.index, config: work.configuration, cacheKey: work.cacheKey)
        }
    }

    private func renderRequest(index: Int, config: Configuration, cacheKey: String) {
        guard currentConfiguration == config else {
            discardPending(cacheKey, stale: true)
            return
        }
        ensureDocument(for: config)
        guard let page = document?.page(at: index),
              let rendered = Self.render(page: page, split: config.split) else {
            publish(nil, cacheKey: cacheKey, config: config)
            return
        }
        guard currentConfiguration == config else {
            discardPending(cacheKey, stale: true)
            return
        }
        guard storeIfCurrent(rendered.image, cost: rendered.cost, key: cacheKey, config: config) else {
            discardPending(cacheKey, stale: true)
            return
        }
        withLock {
            renderedPages.insert(index)
            renderedOrder.append(index)
        }
        publish(rendered.image, cacheKey: cacheKey, config: config)
    }

    private func ensureDocument(for config: Configuration) {
        guard queueConfiguration != config else { return }
        document = PDFDocument(url: config.url)
        queueConfiguration = config
    }

    private func publish(_ image: NSImage?, cacheKey: String, config: Configuration) {
        guard currentConfiguration == config else {
            discardPending(cacheKey, stale: true)
            return
        }
        let callbacks: [Completion] = withLock { pending.removeValue(forKey: cacheKey) ?? [] }
        DispatchQueue.main.async { [weak self] in
            guard self?.currentConfiguration == config else { return }
            callbacks.forEach { $0(image) }
        }
    }

    private func discardPending(_ cacheKey: String, stale: Bool) {
        withLock {
            pending.removeValue(forKey: cacheKey)
            if stale { staleResults += 1 }
        }
    }

    private var currentConfiguration: Configuration? { withLock { configuration } }

    private func key(config: Configuration, index: Int) -> String {
        "\(config.generation)|\(config.split)|\(index)|\(FilmstripThumbnailPolicy.pixelWidth)"
    }

    private func cachedImage(forKey key: String) -> NSImage? {
        withLock {
            guard let image = cache.object(forKey: key as NSString) else { return nil }
            if let existing = cacheKeys.firstIndex(of: key) { cacheKeys.remove(at: existing) }
            cacheKeys.append(key)
            return image
        }
    }

    @discardableResult
    private func storeIfCurrent(_ image: NSImage, cost: Int, key: String, config: Configuration) -> Bool {
        withLock {
            guard configuration == config else { return false }
            cache.setObject(image, forKey: key as NSString, cost: cost)
            if let existing = cacheKeys.firstIndex(of: key) { cacheKeys.remove(at: existing) }
            cacheKeys.append(key)
            while cacheKeys.count > FilmstripThumbnailPolicy.cacheCountLimit {
                let evicted = cacheKeys.removeFirst()
                cache.removeObject(forKey: evicted as NSString)
            }
            return true
        }
    }

    private func withLock<T>(_ body: () -> T) -> T {
        lock.lock()
        defer { lock.unlock() }
        return body()
    }

    private static func render(page: PDFPage, split: Bool) -> (image: NSImage, cost: Int)? {
        let bounds = page.bounds(for: .cropBox)
        let region = split
            ? CGRect(x: bounds.minX, y: bounds.minY, width: bounds.width / 2, height: bounds.height)
            : bounds
        guard region.width > 0, region.height > 0 else { return nil }
        let pixelWidth = CGFloat(FilmstripThumbnailPolicy.pixelWidth)
        let scale = pixelWidth / region.width
        let width = max(1, Int(pixelWidth.rounded()))
        let height = max(1, Int((region.height * scale).rounded()))
        guard let context = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        context.setFillColor(NSColor.white.cgColor)
        context.fill(CGRect(x: 0, y: 0, width: width, height: height))
        context.scaleBy(x: scale, y: scale)
        context.translateBy(x: -region.minX, y: -region.minY)
        page.draw(with: .cropBox, to: context)
        guard let cgImage = context.makeImage() else { return nil }
        return (NSImage(cgImage: cgImage, size: region.size), width * height * 4)
    }
}
