extension DecimalValue {
    /// Rounds a decimal numeral to three fractional digits, half to even
    /// (RFC 9651 §4.1.5), or returns `nil` if the numeral is malformed or
    /// the rounded value has more than 12 integer digits.
    ///
    /// The numeral is `[-|+]digits[.digits][(e|E)[-|+]digits]`, the form
    /// that `Double.description`, `Float.description` and
    /// `Decimal.description` produce. Rounding works on the written digits,
    /// so `0.5015` rounds to `0.502` (a tie) even though the nearest `Double`
    /// is slightly below it; the httpwg serialisation tests require this.
    init?(roundingNumeral numeral: String) {
        let bytes = Array(numeral.utf8)
        var i = 0
        var negative = false
        if i < bytes.count, bytes[i] == 0x2D || bytes[i] == 0x2B { // - or +
            negative = bytes[i] == 0x2D
            i += 1
        }
        // Significant digits, without leading zeros, and the power of ten
        // that scales them: value = digits * 10^exponent.
        var digits: [UInt8] = []
        var exponent = 0
        var sawDigit = false
        var sawDot = false
        while i < bytes.count {
            let b = bytes[i]
            if BareItem.isDigit(b) {
                sawDigit = true
                if !(digits.isEmpty && b == 0x30) { digits.append(b - 0x30) }
                if sawDot { exponent -= 1 }
            } else if b == 0x2E, !sawDot { // .
                sawDot = true
            } else {
                break
            }
            i += 1
        }
        guard sawDigit else { return nil }
        if i < bytes.count {
            guard bytes[i] == 0x65 || bytes[i] == 0x45 else { return nil } // e E
            i += 1
            var expNegative = false
            if i < bytes.count, bytes[i] == 0x2D || bytes[i] == 0x2B {
                expNegative = bytes[i] == 0x2D
                i += 1
            }
            var e = 0
            var sawExpDigit = false
            while i < bytes.count, BareItem.isDigit(bytes[i]) {
                guard e < 1_000_000 else { return nil }
                e = e * 10 + Int(bytes[i] - 0x30)
                sawExpDigit = true
                i += 1
            }
            guard sawExpDigit else { return nil }
            exponent += expNegative ? -e : e
        }
        guard i == bytes.count else { return nil }
        if digits.isEmpty {
            self.rawValue = 0
            return
        }
        // Scale to milli-units: digits * 10^(exponent + 3), then round.
        let shift = exponent + 3
        var magnitude = 0
        if shift >= 0 {
            guard digits.count + shift <= 15 else { return nil }
            for d in digits { magnitude = magnitude * 10 + Int(d) }
            for _ in 0..<shift { magnitude *= 10 }
        } else {
            let keep = digits.count + shift // digits before the rounding point
            guard keep <= 15 else { return nil }
            var roundUp = false
            if keep >= 0 {
                for d in digits[0..<keep] { magnitude = magnitude * 10 + Int(d) }
                let dropped = digits[keep...]
                let first = dropped.first ?? 0
                if first > 5 {
                    roundUp = true
                } else if first == 5 {
                    let aboveHalf = dropped.dropFirst().contains { $0 != 0 }
                    roundUp = aboveHalf || magnitude % 2 == 1
                }
            }
            // keep < 0: the value is below 0.1 milli-units, so it rounds to 0.
            if roundUp { magnitude += 1 }
        }
        guard magnitude <= DecimalValue.maxMagnitude else { return nil }
        self.rawValue = negative ? -magnitude : magnitude
    }
}
