import CoreGraphics

/// Pets drawn for Perch, for agents that come without one. Characters of their own, not the makers'
/// logos: a spark for Gemini, a block for Cursor, and Perch's bird for whoever is left.
///
/// Eleven blocks by nine, the size of Claude's, so they move the same way. `o` is an eye, `l` and
/// `r` are legs, `.` is nothing, and everything else is a colour.
public enum PerchPet {
    public static func pet(for agentID: String) -> PixelPet? {
        switch agentID {
        case "gemini-cli": spark
        case "cursor": block
        default: nil
        }
    }

    /// In the agent's colour. For an agent whose own pet isn't on this Mac.
    public static func bird(for agentID: String) -> PixelPet? {
        let color = switch agentID {
        case "claude-code": "#D97757"
        case "codex": "#7A80FF"
        default: "#9AA6B8"
        }
        return PixelPet(rows: [
            "....###....",
            "...#####...",
            "..#o###o#..",
            "..###y###..",
            ".#########.",
            "##wwwwwww##",
            "##wwwwwww##",
            "..wwwwwww..",
            "...l...r...",
        ], colors: ["#": color, "w": "#F3ECE4", "y": "#F5B83D", "l": "#F5B83D", "r": "#F5B83D"])
    }

    private static let spark = PixelPet(rows: [
        ".....e.....",
        "....#e#....",
        "...##g##...",
        ".##ggcgg##.",
        "e#gocccog#e",
        ".##ggcgg##.",
        "...##g##...",
        "...l...r...",
        "...l...r...",
    ], colors: ["#": "#6E8CF8", "e": "#5B8DF8", "g": "#858CF8", "c": "#9A8CF8", "l": "#4A7FE6", "r": "#4A7FE6"])

    private static let block = PixelPet(rows: [
        "..ttttttttt",
        ".ttttttttts",
        "#########ss",
        "##o####o#ss",
        "#########ss",
        "#########ss",
        "#########s.",
        ".l.r...l.r.",
        ".l.r...l.r.",
    ], colors: ["#": "#C8CBD3", "t": "#FFFFFF", "s": "#878B96", "l": "#A9ADB8", "r": "#A9ADB8"])
}

extension PixelPet {
    /// A pet from rows of letters, top row first. `#` is its main colour.
    init?(rows: [String], colors: [Character: String]) {
        let grid = rows.map(Array.init), side = 4.2
        guard let width = grid.first?.count, width > 0, grid.allSatisfy({ $0.count == width }), let main = colors["#"] else { return nil }
        func cell(_ column: Int, _ row: Int) -> CGRect {
            CGRect(x: Double(column) * side, y: Double(grid.count - 1 - row) * side, width: side, height: side)
        }
        var body: [CGRect] = [], eyes: [CGRect] = [], paint: [Paint] = [], legs: [Int: Paint] = [:]
        for (row, letters) in grid.enumerated() {
            for (column, letter) in letters.enumerated() where letter != "." {
                let rect = cell(column, row)
                switch letter {
                case "l", "r":
                    guard let color = colors[letter] else { return nil }
                    legs[column] = Paint(rect: legs[column]?.rect.union(rect) ?? rect, color: color)
                case "o":
                    eyes.append(rect)
                    // What shows when it blinks.
                    if column > 0, letters[column - 1] != "#", let color = colors[letters[column - 1]] {
                        paint.append(Paint(rect: rect, color: color))
                    }
                default:
                    guard let color = colors[letter] else { return nil }
                    body.append(rect)
                    if letter != "#" { paint.append(Paint(rect: rect, color: color)) }
                }
            }
        }
        guard eyes.count == 2, (2...8).contains(legs.count) else { return nil }
        let ordered = legs.sorted { $0.key < $1.key }.map(\.value)
        self.init(size: CGSize(width: Double(width) * side, height: Double(grid.count) * side), body: body, eyes: eyes,
                  legs: ordered.map(\.rect), color: main, paint: paint, legColors: ordered.map(\.color))
    }
}
