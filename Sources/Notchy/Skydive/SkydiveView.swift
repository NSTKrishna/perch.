import AppKit
import SwiftUI
import NotchyCore

/// The pet, its parachute and the tag it stands on, hung from the notch's lower edge: the view's top
/// is that edge, so the pet comes out of the notch rather than appearing under it.
///
/// The whole flight is handed to Core Animation as one set of keyframes; Perch does no work per frame.
final class SkydiveView: NSView {
    enum Layout {
        static let size = CGSize(width: 300, height: 290)
        static let pet: CGFloat = 36
        static let tagHeight: CGFloat = 25
        /// One block of the parachute, about the size of the pet's own.
        static let block: CGFloat = 4
        /// Where the lines meet at the pet's back, and how far above that the parachute starts.
        static let harness: CGFloat = 25
        static let lines: CGFloat = 25
    }

    var onClick: (() -> Void)?

    /// Everything that flies. Drawn where it comes to rest, and moved from there.
    private let rig = PassthroughView()
    private let pet = PetView()
    private let art: PetArt
    private let canopy = CALayer()
    private let sign = CALayer()
    private let dot = CALayer()
    private let label = CATextLayer()
    private let text: String
    private static let hoverText = "Open chat"

    private static let rest = SkydiveFlight.pose(at: SkydiveFlight.rests)
    /// The feet, at rest.
    private static let feet = CGPoint(x: Layout.size.width / 2 + rest.drift, y: Layout.size.height - rest.depth)

    init(art: PetArt, text: String, scale: CGFloat) {
        self.art = art
        self.text = text
        super.init(frame: CGRect(origin: .zero, size: Layout.size))
        wantsLayer = true
        rig.frame = bounds
        rig.wantsLayer = true
        addSubview(rig)
        rig.layer?.masksToBounds = false
        buildCanopy()
        buildTag(scale: scale)
        pet.frame = CGRect(x: Self.feet.x - Layout.pet / 2, y: Self.feet.y - 5, width: Layout.pet, height: Layout.pet)
        rig.addSubview(pet)
        setAccessibilityElement(true)
        setAccessibilityRole(.button)
        setAccessibilityLabel("\(text). Open chat")
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { frame.contains(point) ? self : nil }
    override func mouseDown(with event: NSEvent) { onClick?() }
    override func accessibilityPerformPress() -> Bool { onClick?(); return onClick != nil }

    /// Where the pet and its tag are at this moment, for the mouse.
    func target(at time: Double) -> CGRect {
        let pose = SkydiveFlight.pose(at: time)
        guard time >= SkydiveFlight.opens else { return .null }
        let feet = CGPoint(x: bounds.midX + pose.drift, y: bounds.maxY - pose.depth)
        let width = max(sign.bounds.width, Layout.pet)
        return CGRect(x: feet.x - width / 2, y: feet.y - Layout.tagHeight, width: width, height: Layout.tagHeight + Layout.pet)
            .insetBy(dx: -4, dy: -4)
    }

    /// Under the pointer, the tag says what a click does.
    var isHovered = false {
        didSet {
            guard isHovered != oldValue else { return }
            write(isHovered ? Self.hoverText : text)
            sign.borderColor = NSColor.white.withAlphaComponent(isHovered ? 0.5 : 0.16).cgColor
        }
    }

    // MARK: Moving

    func show(_ mood: PetMood) {
        pet.configure(art: art, mood: mood, size: Layout.pet, isAwake: true, greets: false)
    }

    /// Plays the flight once and stays as it lands.
    func fly() {
        let rate = 60.0, times = Array(stride(from: 0, through: SkydiveFlight.rests, by: 1 / rate))
        let poses = times.map(SkydiveFlight.pose)
        func play(_ key: String, on layer: CALayer?, _ value: (SkydiveFlight.Pose) -> Any) {
            let animation = CAKeyframeAnimation(keyPath: key)
            animation.values = poses.map(value)
            animation.duration = SkydiveFlight.rests
            animation.calculationMode = .linear
            layer?.add(animation, forKey: "skydive." + key)
        }
        play("transform", on: rig.layer) { NSValue(caTransform3D: Self.place($0)) }
        play("transform", on: canopy) { NSValue(caTransform3D: Self.spread($0)) }
        play("opacity", on: canopy) { 1 - $0.crumple }
        play("transform.scale", on: sign) { $0.tag }
        settle()
    }

    /// As it lands, without the flight.
    func settle() {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        rig.layer?.transform = Self.place(Self.rest)
        canopy.transform = Self.spread(Self.rest)
        canopy.opacity = 0
        sign.setValue(1, forKeyPath: "transform.scale")
        CATransaction.commit()
    }

    /// Swung from the top of the parachute, then moved from the resting place to where it is now.
    private static func place(_ pose: SkydiveFlight.Pose) -> CATransform3D {
        let pivot = CGPoint(x: feet.x, y: feet.y + Layout.harness + Layout.lines + CGFloat(Canopy.rows.count) * Layout.block)
        var transform = CATransform3DMakeTranslation(-pivot.x, -pivot.y, 0)
        transform = CATransform3DConcat(transform, CATransform3DMakeRotation(pose.tilt, 0, 0, 1))
        return CATransform3DConcat(transform, CATransform3DMakeTranslation(
            pivot.x + pose.drift - rest.drift, pivot.y + rest.depth - pose.depth, 0))
    }

    /// Fills upwards first, then wide; on the ground it sinks over to one side.
    private static func spread(_ pose: SkydiveFlight.Pose) -> CATransform3D {
        let open = max(pose.canopy, 0.001)
        var transform = CATransform3DMakeScale(open * open * (1 + 0.15 * pose.crumple), open * (1 - 0.75 * pose.crumple), 1)
        transform = CATransform3DConcat(transform, CATransform3DMakeRotation(-0.9 * pose.crumple, 0, 0, 1))
        return transform
    }

    // MARK: Drawing

    /// The parachute in blocks, as the pet is: a dome of five panels with a scalloped hem.
    private enum Canopy {
        static let rows: [ClosedRange<Int>] = [6...10, 4...12, 2...14, 1...15, 0...16, 0...16]
        static let columns = 17
        static let panels: [ClosedRange<Int>] = [0...2, 3...6, 7...9, 10...13, 14...16]
        static let hem: Set<Int> = [0, 2, 3, 6, 7, 9, 10, 13, 14, 16]
        /// Where a line is tied, in columns from the left.
        static let ties: [CGFloat] = [0.5, 3, 7, 10, 14, 16.5]
    }

    private func buildCanopy() {
        let block = Layout.block, rows = Canopy.rows.count
        let width = CGFloat(Canopy.columns) * block, height = Layout.lines + CGFloat(rows) * block
        canopy.bounds = CGRect(x: 0, y: 0, width: width, height: height)
        canopy.anchorPoint = CGPoint(x: 0.5, y: 0)
        canopy.position = CGPoint(x: Self.feet.x, y: Self.feet.y + Layout.harness)
        rig.layer?.addSublayer(canopy)

        let ropes = CGMutablePath()
        for tie in Canopy.ties {
            let x = tie * block
            ropes.move(to: CGPoint(x: x, y: Layout.lines + block * 0.5))
            ropes.addLine(to: CGPoint(x: width / 2 + (x - width / 2) * 0.22, y: 0))
        }
        // Light with a dark edge, so they show over any window.
        for (color, line) in [(NSColor.black.withAlphaComponent(0.35), 2.0), (NSColor(white: 0.93, alpha: 1), 1.0)] {
            let shape = CAShapeLayer()
            shape.path = ropes
            shape.strokeColor = color.cgColor
            shape.lineWidth = line
            shape.fillColor = nil
            canopy.addSublayer(shape)
        }

        let green = NSColor(srgbRed: 0.25, green: 0.76, blue: 0.46, alpha: 1), cream = NSColor(srgbRed: 0.98, green: 0.96, blue: 0.91, alpha: 1)
        for (index, panel) in Canopy.panels.enumerated() {
            let cloth = CGMutablePath(), shade = CGMutablePath()
            for (row, columns) in Canopy.rows.enumerated() {
                let isHem = row == rows - 1
                for column in panel where columns.contains(column) && (!isHem || Canopy.hem.contains(column)) {
                    let rect = CGRect(x: CGFloat(column) * block, y: height - CGFloat(row + 1) * block, width: block, height: block)
                    cloth.addRect(rect.insetBy(dx: -0.05, dy: -0.05))
                    if row >= rows - 2 { shade.addRect(rect.insetBy(dx: -0.05, dy: -0.05)) }
                }
            }
            for (path, color) in [(cloth, index.isMultiple(of: 2) ? green : cream), (shade, NSColor.black.withAlphaComponent(0.13))] {
                let shape = CAShapeLayer()
                shape.path = path.normalized(using: .winding) // One outline, so no seams show between blocks.
                shape.fillColor = color.cgColor
                canopy.addSublayer(shape)
            }
        }
    }

    /// The notch's own black, with the news on it.
    private func buildTag(scale: CGFloat) {
        sign.anchorPoint = CGPoint(x: 0.5, y: 1) // Unfolds from under the pet's feet.
        sign.position = Self.feet
        sign.backgroundColor = NSColor.black.cgColor
        sign.cornerRadius = Layout.tagHeight / 2
        sign.cornerCurve = .continuous
        sign.borderWidth = 1
        sign.borderColor = NSColor.white.withAlphaComponent(0.16).cgColor
        sign.shadowOpacity = 0.3
        sign.shadowRadius = 5
        sign.shadowOffset = CGSize(width: 0, height: -2)
        rig.layer?.addSublayer(sign)

        dot.backgroundColor = NSColor(srgbRed: 0.25, green: 0.76, blue: 0.46, alpha: 1).cgColor
        dot.cornerRadius = 1
        sign.addSublayer(dot)
        label.contentsScale = scale
        label.actions = ["contents": NSNull()]
        sign.addSublayer(label)
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        write(text)
        CATransaction.commit()
    }

    /// Puts words on the tag and fits it around them.
    private func write(_ text: String) {
        let text = Self.styled(text), measured = text.size()
        let width = ceil(measured.width), height = ceil(measured.height), radius = Layout.tagHeight / 2
        let mark: CGFloat = 6, inset: CGFloat = 12, gap: CGFloat = 7
        sign.bounds = CGRect(x: 0, y: 0, width: inset * 2 + mark + gap + width, height: Layout.tagHeight)
        sign.shadowPath = CGPath(roundedRect: sign.bounds, cornerWidth: radius, cornerHeight: radius, transform: nil)
        dot.frame = CGRect(x: inset, y: (Layout.tagHeight - mark) / 2, width: mark, height: mark)
        label.frame = CGRect(x: inset + mark + gap, y: (Layout.tagHeight - height) / 2, width: width, height: height)
        label.string = text
    }

    private static func styled(_ text: String) -> NSAttributedString {
        NSAttributedString(string: text, attributes: [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 12, weight: .semibold), .foregroundColor: NSColor.white])
    }
}

private final class PassthroughView: NSView {
    override func hitTest(_ point: NSPoint) -> NSView? { nil }
}
