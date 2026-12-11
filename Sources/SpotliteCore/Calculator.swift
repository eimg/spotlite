import Foundation

public enum Calculator {
    public static func looksLikeMath(_ input: String) -> Bool {
        guard let first = input.first else { return false }
        return (first.isNumber || ".(+-−".contains(first)) &&
            input.allSatisfy { $0.isNumber || $0.isWhitespace || ".()+-*/^%×÷−".contains($0) }
    }

    public static func result(_ input: String) -> String? {
        guard input.utf8.count <= 512 else { return nil }
        var parser = Parser(chars: Array(input))
        guard let answer = try? parser.sum(), parser.peek() == nil, answer.isFinite else { return nil }
        return answer == 0 ? "0" : String(format: "%.14g", answer)
    }

    private enum Invalid: Error { case expression }
    private struct Parser {
        let chars: [Character]
        var index = 0
        mutating func peek() -> Character? {
            while index < chars.count, chars[index].isWhitespace { index += 1 }
            return index < chars.count ? chars[index] : nil
        }
        mutating func take(_ candidates: String) -> Bool {
            guard let next = peek(), candidates.contains(next) else { return false }
            index += 1
            return true
        }
        mutating func sum() throws -> Double {
            var value = try product()
            while true {
                if take("+") { value += try product() }
                else if take("-−") { value -= try product() }
                else { return value }
            }
        }
        mutating func product() throws -> Double {
            var value = try unary()
            while true {
                if take("*×") { value *= try unary() }
                else if take("/÷") {
                    let divisor = try unary()
                    guard divisor != 0 else { throw Invalid.expression }
                    value /= divisor
                } else { return value }
            }
        }
        mutating func unary() throws -> Double {
            if take("-−") { return try -unary() }
            if take("+") { return try unary() }
            var value: Double
            if take("(") {
                value = try sum()
                guard take(")") else { throw Invalid.expression }
            } else {
                let start = index
                while index < chars.count && (chars[index].isNumber || chars[index] == ".") { index += 1 }
                guard let number = Double(String(chars[start..<index])), number.isFinite else { throw Invalid.expression }
                value = number
            }
            if take("%") { value /= 100 }
            if take("^") { value = pow(value, try unary()) }
            guard value.isFinite else { throw Invalid.expression }
            return value
        }
    }
}
