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
        guard var answer = try? parser.sum(), parser.peek() == nil, answer.isFinite else { return nil }
        let result = NSDecimalNumber(decimal: answer).stringValue
        // Round only the final quotient, keeping leading fractional zeros and all integer digits.
        if parser.approximate, let point = result.firstIndex(of: ".") {
            let fraction = result[result.index(after: point)...]
            let places = fraction.prefix(while: { $0 == "0" }).count + 16
            if fraction.count > places {
                var rounded = Decimal()
                NSDecimalRound(&rounded, &answer, places, .plain)
                return NSDecimalNumber(decimal: rounded).stringValue
            }
        }
        return answer == 0 ? "0" : result
    }

    private enum Invalid: Error { case expression }
    private struct Parser {
        let chars: [Character]
        var index = 0
        var approximate = false
        mutating func peek() -> Character? {
            while index < chars.count, chars[index].isWhitespace { index += 1 }
            return index < chars.count ? chars[index] : nil
        }
        mutating func take(_ candidates: String) -> Bool {
            guard let next = peek(), candidates.contains(next) else { return false }
            index += 1
            return true
        }
        mutating func sum() throws -> Decimal {
            var value = try product()
            while true {
                if take("+") { value += try product() }
                else if take("-−") { value -= try product() }
                else { return value }
            }
        }
        mutating func product() throws -> Decimal {
            var value = try unary()
            while true {
                if take("*×") { value *= try unary() }
                else if take("/÷") {
                    let divisor = try unary()
                    guard divisor != 0 else { throw Invalid.expression }
                    let dividend = value
                    value /= divisor
                    if value * divisor != dividend { approximate = true }
                } else { return value }
            }
        }
        mutating func unary() throws -> Decimal {
            if take("-−") { return try -unary() }
            if take("+") { return try unary() }
            var value: Decimal
            if take("(") {
                value = try sum()
                guard take(")") else { throw Invalid.expression }
            } else {
                let start = index
                var point = false
                var digits = 0
                while index < chars.count {
                    let char = chars[index]
                    if char == "." && !point { point = true }
                    else if char.isASCII && char.isNumber { digits += 1 }
                    else { break }
                    index += 1
                }
                guard (1...38).contains(digits),
                      let number = Decimal(string: String(chars[start..<index]), locale: Locale(identifier: "en_US_POSIX")),
                      number.isFinite else { throw Invalid.expression }
                value = number
            }
            if take("%") { value /= 100 }
            if take("^") {
                let exponent = try unary()
                if exponent < 0 { approximate = true }
                value = try power(value, exponent)
            }
            guard value.isFinite else { throw Invalid.expression }
            return value
        }

        private func power(_ base: Decimal, _ exponent: Decimal) throws -> Decimal {
            guard base.isFinite, exponent.isFinite, !(base == 0 && exponent < 0) else {
                throw Invalid.expression
            }
            let exp = NSDecimalNumber(decimal: exponent)
            if abs(exponent) <= 1024, Decimal(exp.intValue) == exponent {
                var factor = exponent < 0 ? 1 / base : base
                var result: Decimal = 1
                let status = NSDecimalPower(&result, &factor, abs(exp.intValue), .plain)
                guard status == .noError || status == .lossOfPrecision else { throw Invalid.expression }
                return result
            }
            // Foundation's decimal power only accepts nonnegative whole exponents.
            let result = pow(NSDecimalNumber(decimal: base).doubleValue, exp.doubleValue)
            guard result.isFinite, result != 0 || base == 0, let decimal = Decimal(string: String(result), locale: Locale(identifier: "en_US_POSIX"))
            else { throw Invalid.expression }
            return decimal
        }
    }
}
