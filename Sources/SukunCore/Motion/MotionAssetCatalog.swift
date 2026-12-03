import CoreGraphics
import Foundation

// MARK: - Motion Manifest & Asset Catalog (Shared Cross-Platform Lottie Pipeline)

/// Metadata entry for a single exercise motion asset in `Resources/Motion/manifest.json`.
public struct MotionManifestEntry: Codable, Equatable, Sendable {
    public let file: String
    public let loop: Bool
    public let reducedMotionFrame: Double

    public init(file: String, loop: Bool = false, reducedMotionFrame: Double = 0.55) {
        self.file = file
        self.loop = loop
        self.reducedMotionFrame = reducedMotionFrame
    }
}

/// Top-level `Resources/Motion/manifest.json` schema shared between Sukun macOS and Windows.
public struct MotionManifest: Codable, Equatable, Sendable {
    public let version: Int
    public let exercises: [String: MotionManifestEntry]

    public init(version: Int = 1, exercises: [String: MotionManifestEntry] = [:]) {
        self.version = version
        self.exercises = exercises
    }
}

// MARK: - Lightweight Zero-Dependency Lottie Vector Model

/// RGBA color with channels in `0...1`.
public struct LottieRGBA: Equatable, Sendable {
    public let r: Double
    public let g: Double
    public let b: Double
    public let a: Double

    public init(r: Double, g: Double, b: Double, a: Double) {
        self.r = r
        self.g = g
        self.b = b
        self.a = a
    }
}

/// A Lottie scalar or multi-dimensional keyframe.
public struct LottieKeyframe: Equatable, Sendable {
    public let frame: Double
    public let start: [Double]
    public let end: [Double]
    public let hold: Bool

    public init(frame: Double, start: [Double], end: [Double], hold: Bool = false) {
        self.frame = frame
        self.start = start
        self.end = end
        self.hold = hold
    }
}

/// A Lottie animated or static numeric/vector property.
public enum LottieAnimatedValue: Equatable, Sendable {
    case constant([Double])
    case keyframes([LottieKeyframe])

    /// Evaluates the property at a given Lottie frame number.
    public func value(at frame: Double, defaultValue: [Double]) -> [Double] {
        switch self {
        case .constant(let values):
            return values.isEmpty ? defaultValue : values

        case .keyframes(let frames):
            guard let first = frames.first else { return defaultValue }
            if frames.count == 1 || frame <= first.frame {
                return first.start.isEmpty ? defaultValue : first.start
            }
            for index in 0..<(frames.count - 1) {
                let current = frames[index]
                let next = frames[index + 1]
                if frame >= current.frame && frame <= next.frame {
                    if current.hold {
                        return current.start
                    }
                    let span = max(0.0001, next.frame - current.frame)
                    let rawT = min(1.0, max(0.0, (frame - current.frame) / span))
                    // Smooth ease-in-out curve for calm physiological movement.
                    let t = rawT * rawT * (3.0 - 2.0 * rawT)
                    let target = current.end.isEmpty ? next.start : current.end
                    return Self.lerp(current.start, target, t: t)
                }
            }
            if let last = frames.last {
                return last.end.isEmpty ? last.start : last.end
            }
            return defaultValue
        }
    }

    public func scalar(at frame: Double, defaultValue: Double = 0) -> Double {
        value(at: frame, defaultValue: [defaultValue]).first ?? defaultValue
    }

    public func point(at frame: Double, defaultValue: CGPoint = .zero) -> CGPoint {
        let v = value(at: frame, defaultValue: [Double(defaultValue.x), Double(defaultValue.y)])
        let x = v.count > 0 ? v[0] : Double(defaultValue.x)
        let y = v.count > 1 ? v[1] : Double(defaultValue.y)
        return CGPoint(x: x, y: y)
    }

    private static func lerp(_ a: [Double], _ b: [Double], t: Double) -> [Double] {
        let count = max(a.count, b.count)
        guard count > 0 else { return [] }
        return (0..<count).map { idx in
            let v0 = idx < a.count ? a[idx] : 0
            let v1 = idx < b.count ? b[idx] : v0
            return v0 + (v1 - v0) * t
        }
    }
}

extension LottieAnimatedValue: Decodable {
    private enum CodingKeys: String, CodingKey {
        case a
        case k
    }

    private struct RawKeyframe: Decodable {
        let t: Double?
        let s: [Double]?
        let e: [Double]?
        let h: Int?
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let animated = (try? container.decode(Int.self, forKey: .a)) ?? 0

        if animated == 1, let rawFrames = try? container.decode([RawKeyframe].self, forKey: .k) {
            let parsed = rawFrames.compactMap { kf -> LottieKeyframe? in
                guard let t = kf.t, let s = kf.s else { return nil }
                return LottieKeyframe(frame: t, start: s, end: kf.e ?? s, hold: kf.h == 1)
            }.sorted { $0.frame < $1.frame }
            self = .keyframes(parsed)
            return
        }

        if let array = try? container.decode([Double].self, forKey: .k) {
            self = .constant(array)
        } else if let scalar = try? container.decode(Double.self, forKey: .k) {
            self = .constant([scalar])
        } else {
            self = .constant([])
        }
    }
}

/// Evaluatable Lottie transform (`ks` on layers or `tr` inside shape groups).
public struct LottieTransform: Decodable, Equatable, Sendable {
    public let position: LottieAnimatedValue
    public let anchor: LottieAnimatedValue
    public let scale: LottieAnimatedValue
    public let rotation: LottieAnimatedValue
    public let opacity: LottieAnimatedValue

    private enum CodingKeys: String, CodingKey {
        case p, a, s, r, o
    }

    public init(
        position: LottieAnimatedValue = .constant([0, 0]),
        anchor: LottieAnimatedValue = .constant([0, 0]),
        scale: LottieAnimatedValue = .constant([100, 100]),
        rotation: LottieAnimatedValue = .constant([0]),
        opacity: LottieAnimatedValue = .constant([100])
    ) {
        self.position = position
        self.anchor = anchor
        self.scale = scale
        self.rotation = rotation
        self.opacity = opacity
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        position = (try? c.decode(LottieAnimatedValue.self, forKey: .p)) ?? .constant([0, 0])
        anchor = (try? c.decode(LottieAnimatedValue.self, forKey: .a)) ?? .constant([0, 0])
        scale = (try? c.decode(LottieAnimatedValue.self, forKey: .s)) ?? .constant([100, 100])
        rotation = (try? c.decode(LottieAnimatedValue.self, forKey: .r)) ?? .constant([0])
        opacity = (try? c.decode(LottieAnimatedValue.self, forKey: .o)) ?? .constant([100])
    }

    public func affineTransform(at frame: Double) -> CGAffineTransform {
        let p = position.point(at: frame)
        let a = anchor.point(at: frame)
        let s = scale.point(at: frame, defaultValue: CGPoint(x: 100, y: 100))
        let rotDeg = rotation.scalar(at: frame, defaultValue: 0)
        let rad = CGFloat(rotDeg * .pi / 180.0)

        var transform = CGAffineTransform.identity
        transform = transform.translatedBy(x: p.x, y: p.y)
        if abs(rad) > 0.0001 {
            transform = transform.rotated(by: rad)
        }
        if abs(s.x - 100) > 0.001 || abs(s.y - 100) > 0.001 {
            transform = transform.scaledBy(x: s.x / 100.0, y: s.y / 100.0)
        }
        if a != .zero {
            transform = transform.translatedBy(x: -a.x, y: -a.y)
        }
        return transform
    }

    public func opacityFactor(at frame: Double) -> Double {
        min(1.0, max(0.0, opacity.scalar(at: frame, defaultValue: 100.0) / 100.0))
    }
}

/// Cubic Bezier path geometry from a Lottie `sh` item.
public struct LottieBezierData: Decodable, Equatable, Sendable {
    public let vertices: [[Double]]
    public let inTangents: [[Double]]
    public let outTangents: [[Double]]
    public let closed: Bool

    private enum CodingKeys: String, CodingKey {
        case v, i, o, c
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        vertices = (try? c.decode([[Double]].self, forKey: .v)) ?? []
        inTangents = (try? c.decode([[Double]].self, forKey: .i)) ?? []
        outTangents = (try? c.decode([[Double]].self, forKey: .o)) ?? []
        closed = (try? c.decode(Bool.self, forKey: .c)) ?? false
    }

    /// Builds a `CGPath` matching the Lottie cubic Bezier representation.
    public func makeCGPath() -> CGPath {
        let path = CGMutablePath()
        guard let first = vertices.first, first.count >= 2 else { return path }

        func pt(_ arr: [Double]) -> CGPoint {
            CGPoint(x: arr.count > 0 ? arr[0] : 0, y: arr.count > 1 ? arr[1] : 0)
        }
        func tangent(_ list: [[Double]], at index: Int) -> CGPoint {
            guard index < list.count else { return .zero }
            return pt(list[index])
        }

        let start = pt(first)
        path.move(to: start)

        let count = vertices.count
        for index in 1..<count {
            let prev = pt(vertices[index - 1])
            let curr = pt(vertices[index])
            let outT = tangent(outTangents, at: index - 1)
            let inT = tangent(inTangents, at: index)

            if outT == .zero && inT == .zero {
                path.addLine(to: curr)
            } else {
                let c1 = CGPoint(x: prev.x + outT.x, y: prev.y + outT.y)
                let c2 = CGPoint(x: curr.x + inT.x, y: curr.y + inT.y)
                path.addCurve(to: curr, control1: c1, control2: c2)
            }
        }

        if closed && count >= 2 {
            let last = pt(vertices[count - 1])
            let outT = tangent(outTangents, at: count - 1)
            let inT = tangent(inTangents, at: 0)
            if outT == .zero && inT == .zero {
                path.closeSubpath()
            } else {
                let c1 = CGPoint(x: last.x + outT.x, y: last.y + outT.y)
                let c2 = CGPoint(x: start.x + inT.x, y: start.y + inT.y)
                path.addCurve(to: start, control1: c1, control2: c2)
                path.closeSubpath()
            }
        }

        return path
    }
}

/// Fill style (`fl`) inside a Lottie shape group.
public struct LottieFill: Decodable, Equatable, Sendable {
    public let color: LottieAnimatedValue
    public let opacity: LottieAnimatedValue

    private enum CodingKeys: String, CodingKey { case c, o }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        color = (try? c.decode(LottieAnimatedValue.self, forKey: .c)) ?? .constant([1, 1, 1, 1])
        opacity = (try? c.decode(LottieAnimatedValue.self, forKey: .o)) ?? .constant([100])
    }

    public func resolvedColor(at frame: Double, inheritedOpacity: Double) -> LottieRGBA {
        let rgba = color.value(at: frame, defaultValue: [1, 1, 1, 1])
        let r = rgba.count > 0 ? rgba[0] : 1
        let g = rgba.count > 1 ? rgba[1] : 1
        let b = rgba.count > 2 ? rgba[2] : 1
        let a = rgba.count > 3 ? rgba[3] : 1
        let o = min(1.0, max(0.0, opacity.scalar(at: frame, defaultValue: 100) / 100.0))
        return LottieRGBA(r: r, g: g, b: b, a: min(1.0, max(0.0, a * o * inheritedOpacity)))
    }
}

/// Stroke style (`st`) inside a Lottie shape group.
public struct LottieStroke: Decodable, Equatable, Sendable {
    public let color: LottieAnimatedValue
    public let opacity: LottieAnimatedValue
    public let width: LottieAnimatedValue
    public let lineCap: Int
    public let lineJoin: Int

    private enum CodingKeys: String, CodingKey { case c, o, w, lc, lj }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        color = (try? c.decode(LottieAnimatedValue.self, forKey: .c)) ?? .constant([1, 1, 1, 1])
        opacity = (try? c.decode(LottieAnimatedValue.self, forKey: .o)) ?? .constant([100])
        width = (try? c.decode(LottieAnimatedValue.self, forKey: .w)) ?? .constant([2])
        lineCap = (try? c.decode(Int.self, forKey: .lc)) ?? 2
        lineJoin = (try? c.decode(Int.self, forKey: .lj)) ?? 2
    }

    public var cgLineCap: CGLineCap {
        switch lineCap {
        case 1: return .butt
        case 3: return .square
        default: return .round
        }
    }

    public var cgLineJoin: CGLineJoin {
        switch lineJoin {
        case 1: return .miter
        case 3: return .bevel
        default: return .round
        }
    }

    public func resolvedColor(at frame: Double, inheritedOpacity: Double) -> LottieRGBA {
        let rgba = color.value(at: frame, defaultValue: [1, 1, 1, 1])
        let r = rgba.count > 0 ? rgba[0] : 1
        let g = rgba.count > 1 ? rgba[1] : 1
        let b = rgba.count > 2 ? rgba[2] : 1
        let a = rgba.count > 3 ? rgba[3] : 1
        let o = min(1.0, max(0.0, opacity.scalar(at: frame, defaultValue: 100) / 100.0))
        return LottieRGBA(r: r, g: g, b: b, a: min(1.0, max(0.0, a * o * inheritedOpacity)))
    }
}

/// Recursive Lottie shape tree items (`gr`, `sh`, `el`, `rc`, `fl`, `st`, `tr`).
public indirect enum LottieShapeItem: Equatable, Sendable {
    case group(items: [LottieShapeItem])
    case path(LottieBezierData)
    case ellipse(position: LottieAnimatedValue, size: LottieAnimatedValue)
    case rect(position: LottieAnimatedValue, size: LottieAnimatedValue, cornerRadius: LottieAnimatedValue)
    case fill(LottieFill)
    case stroke(LottieStroke)
    case transform(LottieTransform)
    case unsupported
}

extension LottieShapeItem: Decodable {
    private enum CodingKeys: String, CodingKey {
        case ty, it, ks, p, s, r
    }

    private struct PathWrapper: Decodable {
        let k: LottieBezierData
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let type = (try? c.decode(String.self, forKey: .ty)) ?? ""

        switch type {
        case "gr":
            let items = (try? c.decode([LottieShapeItem].self, forKey: .it)) ?? []
            self = .group(items: items)
        case "sh":
            if let wrapped = try? c.decode(PathWrapper.self, forKey: .ks) {
                self = .path(wrapped.k)
            } else {
                self = .unsupported
            }
        case "el":
            let p = (try? c.decode(LottieAnimatedValue.self, forKey: .p)) ?? .constant([0, 0])
            let s = (try? c.decode(LottieAnimatedValue.self, forKey: .s)) ?? .constant([0, 0])
            self = .ellipse(position: p, size: s)
        case "rc":
            let p = (try? c.decode(LottieAnimatedValue.self, forKey: .p)) ?? .constant([0, 0])
            let s = (try? c.decode(LottieAnimatedValue.self, forKey: .s)) ?? .constant([0, 0])
            let r = (try? c.decode(LottieAnimatedValue.self, forKey: .r)) ?? .constant([0])
            self = .rect(position: p, size: s, cornerRadius: r)
        case "fl":
            self = .fill(try LottieFill(from: decoder))
        case "st":
            self = .stroke(try LottieStroke(from: decoder))
        case "tr":
            self = .transform(try LottieTransform(from: decoder))
        default:
            self = .unsupported
        }
    }
}

/// A single Lottie shape layer (`ty == 4`).
public struct LottieLayer: Decodable, Equatable, Sendable {
    public let index: Int
    public let type: Int
    public let name: String
    public let inPoint: Double
    public let outPoint: Double
    public let transform: LottieTransform
    public let shapes: [LottieShapeItem]
    public let isHidden: Bool

    private enum CodingKeys: String, CodingKey {
        case ind, ty, nm, ip, op, ks, shapes, hd
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        index = (try? c.decode(Int.self, forKey: .ind)) ?? 0
        type = (try? c.decode(Int.self, forKey: .ty)) ?? 4
        name = (try? c.decode(String.self, forKey: .nm)) ?? ""
        inPoint = (try? c.decode(Double.self, forKey: .ip)) ?? 0
        outPoint = (try? c.decode(Double.self, forKey: .op)) ?? 120
        transform = (try? c.decode(LottieTransform.self, forKey: .ks)) ?? LottieTransform()
        shapes = (try? c.decode([LottieShapeItem].self, forKey: .shapes)) ?? []
        isHidden = (try? c.decode(Bool.self, forKey: .hd)) ?? false
    }
}

/// Decoded Lottie vector composition (`motion/*.json`).
public struct LottieComposition: Decodable, Equatable, Sendable {
    public let version: String
    public let frameRate: Double
    public let inPoint: Double
    public let outPoint: Double
    public let width: Double
    public let height: Double
    public let name: String
    public let layers: [LottieLayer]

    private enum CodingKeys: String, CodingKey {
        case v, fr, ip, op, w, h, nm, layers
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = (try? c.decode(String.self, forKey: .v)) ?? "5.7.4"
        frameRate = (try? c.decode(Double.self, forKey: .fr)) ?? 30
        inPoint = (try? c.decode(Double.self, forKey: .ip)) ?? 0
        outPoint = (try? c.decode(Double.self, forKey: .op)) ?? 120
        width = (try? c.decode(Double.self, forKey: .w)) ?? 320
        height = (try? c.decode(Double.self, forKey: .h)) ?? 240
        name = (try? c.decode(String.self, forKey: .nm)) ?? ""
        layers = (try? c.decode([LottieLayer].self, forKey: .layers)) ?? []
    }

    /// Total duration of one full motion cycle in seconds.
    public var durationSeconds: Double {
        let frames = max(1.0, outPoint - inPoint)
        return frames / max(1.0, frameRate)
    }

    /// Converts normalized progress (`0...1`) into a clamped Lottie frame number.
    public func frame(forNormalizedProgress progress: Double) -> Double {
        let clamped = min(1.0, max(0.0, progress))
        return inPoint + clamped * max(0.0, outPoint - inPoint)
    }
}

/// Loaded motion asset combining its manifest entry and parsed vector composition.
public struct LoadedMotionAsset: Equatable, Sendable {
    public let exerciseID: String
    public let entry: MotionManifestEntry
    public let composition: LottieComposition

    public init(exerciseID: String, entry: MotionManifestEntry, composition: LottieComposition) {
        self.exerciseID = exerciseID
        self.entry = entry
        self.composition = composition
    }
}

// MARK: - Thread-Safe Bundle Loader & Cache

/// Loads and caches the shared cross-platform Lottie exercise motion assets from `SukunCore`'s resource bundle.
public final class MotionAssetCatalog: @unchecked Sendable {
    public static let shared = MotionAssetCatalog()

    private let lock = NSLock()
    private let bundle: Bundle
    private var cachedManifest: MotionManifest?
    private var assetCache: [String: LoadedMotionAsset] = [:]

    public init(bundle: Bundle? = nil) {
        self.bundle = bundle ?? SukunLocalizer.resolveResourceBundle()
    }

    /// Loads `Resources/Motion/manifest.json` once and caches the result.
    public func manifest() -> MotionManifest {
        lock.lock()
        if let existing = cachedManifest {
            lock.unlock()
            return existing
        }
        lock.unlock()

        let loaded = Self.loadManifest(from: bundle) ?? MotionManifest()
        lock.lock()
        cachedManifest = loaded
        lock.unlock()
        return loaded
    }

    /// Returns the decoded Lottie asset for `exerciseID`, or `nil` if unavailable so views can gracefully fall back.
    public func asset(for exerciseID: String) -> LoadedMotionAsset? {
        lock.lock()
        if let cached = assetCache[exerciseID] {
            lock.unlock()
            return cached
        }
        lock.unlock()

        let manifest = manifest()
        guard let entry = manifest.exercises[exerciseID] else { return nil }
        guard let url = Self.resolveMotionFileURL(filename: entry.file, bundle: bundle),
              let data = try? Data(contentsOf: url),
              let composition = try? JSONDecoder().decode(LottieComposition.self, from: data),
              !composition.layers.isEmpty else {
            return nil
        }

        let loaded = LoadedMotionAsset(exerciseID: exerciseID, entry: entry, composition: composition)
        lock.lock()
        assetCache[exerciseID] = loaded
        lock.unlock()
        return loaded
    }

    // MARK: - Private Bundle Lookup

    private static func loadManifest(from bundle: Bundle) -> MotionManifest? {
        guard let url = resolveMotionFileURL(filename: "manifest.json", bundle: bundle),
              let data = try? Data(contentsOf: url) else {
            return nil
        }
        return try? JSONDecoder().decode(MotionManifest.self, from: data)
    }

    private static func resolveMotionFileURL(filename: String, bundle: Bundle) -> URL? {
        let baseName = (filename as NSString).deletingPathExtension
        let ext = (filename as NSString).pathExtension
        let bundleRoot = bundle.bundleURL

        let candidates: [URL?] = [
            bundle.url(forResource: baseName, withExtension: ext, subdirectory: "Resources/Motion"),
            bundle.url(forResource: baseName, withExtension: ext, subdirectory: "Motion"),
            bundle.url(forResource: baseName, withExtension: ext),
            bundleRoot.appendingPathComponent("Resources/Motion/\(filename)"),
            bundleRoot.appendingPathComponent("Contents/Resources/Resources/Motion/\(filename)"),
            bundleRoot.appendingPathComponent("Contents/Resources/Motion/\(filename)"),
            bundleRoot.appendingPathComponent("Motion/\(filename)")
        ]

        for candidate in candidates {
            if let url = candidate, FileManager.default.fileExists(atPath: url.path) {
                return url
            }
        }
        return nil
    }
}
