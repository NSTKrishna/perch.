import Foundation

/// When an agent's pet jumps out of the closed notch with the news, and what its tag says.
public enum Skydive {
    /// Shorter turns end while the user is still looking.
    public static let worthwhile: TimeInterval = 30

    /// Whether a turn that ended like this, after `took` seconds, is worth a jump. An unknown
    /// length isn't.
    public static func isWorthIt(_ phase: AgentTurn.Phase, took: TimeInterval?) -> Bool {
        guard phase == .done, let took else { return false }
        return took >= worthwhile
    }

    /// Never what was asked or answered: anyone may be looking at the screen.
    public static func tag(took: TimeInterval) -> String { "Done in " + length(took) }

    static func length(_ seconds: TimeInterval) -> String {
        let seconds = max(0, Int(seconds.rounded()))
        if seconds < 60 { return "\(seconds)s" }
        if seconds < 3600 { return seconds % 60 == 0 ? "\(seconds / 60)m" : "\(seconds / 60)m \(seconds % 60)s" }
        let minutes = seconds % 3600 / 60
        return minutes == 0 ? "\(seconds / 3600)h" : "\(seconds / 3600)h \(minutes)m"
    }
}

/// How long turns take, by the session or turn they belong to.
///
/// A session elsewhere is known only by the end of its log. Once a long turn's start is further back
/// than that, it looks like a turn of its own with no known start: the start noted before still holds.
public struct TurnClock: Sendable {
    private var starts: [String: Date] = [:]

    public init() {}

    /// A turn began, or was first seen, at `now`; `start` is when its log says it began, if it does.
    public mutating func began(_ id: String, start: Date? = nil, now: Date = .now) {
        starts[id] = start ?? starts[id] ?? now
    }

    /// How long the turn ran, if its start is known at all.
    public mutating func ended(_ id: String, start: Date? = nil, at end: Date = .now) -> TimeInterval? {
        let noted = starts.removeValue(forKey: id)
        return (start ?? noted).map { end.timeIntervalSince($0) }
    }
}

/// The jump itself, as a position for every moment: legs out of the notch, let go, fall, parachute,
/// drift down, land. Depth and speed carry over from each part to the next, so nothing jerks.
public enum SkydiveFlight {
    public struct Pose: Equatable, Sendable {
        /// How far the feet are below the notch's lower edge.
        public var depth = 0.0
        /// Sideways from where it jumped.
        public var drift = 0.0
        /// Swinging under the parachute, in radians.
        public var tilt = 0.0
        /// 0 packed, 1 open; a little over 1 as it snaps open.
        public var canopy = 0.0
        /// 0 up, 1 crumpled on the ground.
        public var crumple = 0.0
        /// The tag it stands on: 0 folded away, 1 full size.
        public var tag = 0.0
    }

    /// It lets go of the notch, the parachute opens, it lands, and everything has come to rest.
    public static let letsGo = 0.75
    public static let opens = 1.17
    public static let lands = 4.8
    public static let rests = 5.7

    /// How far the legs hang out before it lets go.
    static let dangle = 15.0
    private static let gravity = 840.0
    /// Speed under the parachute, in points a second, and how hard the parachute and the ground brake.
    private static let glide = 26.0
    private static let drag = 7.0
    private static let landing = 6.0
    private static let swing = 2.4

    public static func pose(at time: Double) -> Pose {
        var pose = Pose()
        pose.depth = depth(at: time)
        let open = time - opens
        guard open > 0 else { return pose }

        // Builds up as the parachute catches, and dies down before the ground.
        let envelope = (1 - exp(-3 * open)) * smooth((lands - time) / 1.3)
        pose.tilt = 0.17 * envelope * sin(2 * .pi * open / swing)
        pose.drift = 22 * smooth(open / (lands - opens)) - 5 * envelope * sin(2 * .pi * open / swing)
        pose.canopy = spring(open)
        pose.crumple = smooth((time - lands - 0.12) / 0.5)
        pose.tag = spring(open - 0.22)
        return pose
    }

    private static func depth(at time: Double) -> Double {
        guard time > letsGo else { return dangle * smooth(time / 0.34) }
        let falling = min(time, opens) - letsGo
        var depth = dangle + gravity * falling * falling / 2
        guard time > opens else { return depth }
        let extra = gravity * (opens - letsGo) - glide, open = min(time, lands) - opens
        depth += glide * open + extra * (1 - exp(-drag * open)) / drag
        guard time > lands else { return depth }
        return depth + glide * (1 - exp(-landing * (time - lands))) / landing
    }

    /// 0 to 1 with no sudden start or stop.
    private static func smooth(_ x: Double) -> Double {
        let x = min(max(x, 0), 1)
        return x * x * (3 - 2 * x)
    }

    /// 0 to 1, past it once and back.
    private static func spring(_ time: Double) -> Double { time <= 0 ? 0 : 1 - exp(-9 * time) * cos(13 * time) }
}
