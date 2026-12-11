import Foundation

public enum Generator: String, CaseIterable, Sendable {
    case name = "Name", password = "Password", number = "Number", uuid = "UUID"
    case email = "Email", lorem = "Lorem Ipsum", hex = "Hex Color"

    public var hint: String {
        switch self {
        case .name: "English names · type mm for Myanmar"
        case .password: "Length · default 20"
        case .number: "Range · default 1 100"
        case .lorem: "Word count · default 20"
        case .uuid, .email, .hex: "Press ⌘R to regenerate"
        }
    }

    public enum Output: Equatable {
        case values([String])
        case error(String)
    }

    public func generate(_ raw: String) -> Output {
        let input = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        switch self {
        case .password:
            guard let count = Int(input.isEmpty ? "20" : input), (4...256).contains(count) else {
                return .error("Enter a length from 4 to 256.")
            }
            // SystemRandomNumberGenerator uses the OS secure random source.
            let groups = ["abcdefghijkmnopqrstuvwxyz", "ABCDEFGHJKLMNPQRSTUVWXYZ", "23456789", "!@#$%&*+-_=.?"]
            let pool = Array(groups.joined())
            var chars = groups.map { $0.randomElement()! }
            while chars.count < count { chars.append(pool.randomElement()!) }
            return .values([String(chars.shuffled())])
        case .number:
            let parts: [String]
            if input.contains(",") || input.contains("…") {
                parts = input.components(separatedBy: CharacterSet(charactersIn: ",…"))
                    .map { $0.trimmingCharacters(in: .whitespaces) }
            } else {
                parts = input.split(whereSeparator: { $0.isWhitespace }).map(String.init)
            }
            guard parts.count <= 2, let low = Int(parts.count == 2 ? parts[0] : "1"),
                  let high = Int(parts.last ?? "100"), low <= high else {
                return .error("Enter a range such as 10 500.")
            }
            return .values([String(Int.random(in: low...high))])
        case .uuid, .email, .hex:
            guard input.isEmpty else { return .error("Clear the input to generate a value.") }
            switch self {
            case .uuid: return .values([UUID().uuidString.lowercased()])
            case .hex: return .values([String(format: "#%06X", Int.random(in: 0...0xFFFFFF))])
            default: return .values(Self.names().map { $0.lowercased().replacingOccurrences(of: " ", with: ".") + "@example.com" })
            }
        case .name:
            guard ["", "mm", "en"].contains(input) else { return .error("Choose en for English or mm for Myanmar.") }
            return .values(Self.names(myanmar: input == "mm"))
        case .lorem:
            guard let count = Int(input.isEmpty ? "20" : input), (1...500).contains(count) else {
                return .error("Enter a word count from 1 to 500.")
            }
            let pool = "dolor sit amet consectetur adipiscing elit sed do eiusmod tempor incididunt ut labore et dolore magna aliqua enim ad minim veniam quis nostrud exercitation ullamco laboris nisi aliquip ex ea commodo consequat duis aute irure reprehenderit voluptate velit esse cillum fugiat nulla pariatur".split(separator: " ")
            var words = Array(["Lorem", "ipsum"].prefix(count))
            while words.count < count { words.append(String(pool.randomElement()!)) }
            return .values([words.joined(separator: " ") + "."])
        }
    }

    private static func names(myanmar: Bool = false) -> [String] {
        let first = myanmar ? "Aung Thiri Khin Min Wai Kyaw Hnin Zin Htet Myat Ei May Thu Han Yoon Thant" :
            "Ada Aaron Alex Amara Ava Ben Clara Chloe Daniel Ella Emily Ethan Evelyn Felix Grace Hannah Harper Hugo Isaac James Kai Leo Liam Lucas Lucy Maya Mia Noah Oliver Olivia Owen Ravi Ruby Sam Sophia Theo Zoe"
        let last = myanmar ? "Htet Aung Kyaw Win Khant Linn Oo Mon Zaw Tun Wai Min Nwe Soe" :
            "Bennett Brooks Baker Brown Carter Chen Davis Ellis Evans Fischer Green Garcia Hall Hill Hughes Ito Jones Kim Lee Liu Miller Morgan Nguyen Park Parker Patel Reed Rivera Ross Roy Shah Singh Smith Taylor Tran Wilson Wong Young"
        let middle = "Min Thant Wai Myat Thu Htet Pyae Naing Thet".split(separator: " ")
        return zip(first.split(separator: " ").shuffled(), last.split(separator: " ").shuffled()).prefix(5).map { a, b in
            myanmar ? "\(a) \(middle.randomElement()!) \(b)" : "\(a) \(b)"
        }
    }
}
