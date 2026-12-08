import Foundation

enum CalcOperation: Hashable {
    case add, subtract, multiply, divide

    var symbol: String {
        switch self {
        case .add: return "+"
        case .subtract: return "−"
        case .multiply: return "×"
        case .divide: return "÷"
        }
    }

    func apply(_ a: Double, _ b: Double) -> Double {
        switch self {
        case .add: return a + b
        case .subtract: return a - b
        case .multiply: return a * b
        case .divide: return b == 0 ? .nan : a / b
        }
    }
}

/// A normal, fully working calculator, modelled on the iPhone's.
final class CalculatorEngine: ObservableObject {
    /// Raw number on screen, e.g. "-1234.5" (no thousands separators).
    @Published private(set) var display = "0"
    /// The operator button that should appear highlighted.
    @Published private(set) var highlighted: CalcOperation?

    private var stored: Double?
    private var pending: CalcOperation?
    private var isTyping = false        // new digits append to the display
    private var operandEntered = false  // display holds a new number since the last operator
    private let maxDigits = 9

    /// Every key pressed since the last "=" / clear, e.g. "8+8". Used for the secret code.
    private(set) var keySequence = ""

    var clearLabel: String { (operandEntered && display != "0") ? "C" : "AC" }

    private var currentValue: Double { Double(display) ?? 0 }

    /// Display with thousands separators, e.g. "1,234,567.89".
    var formattedDisplay: String {
        guard !display.contains("e"), display != "Error" else { return display }
        var text = display
        var sign = ""
        if text.hasPrefix("-") { sign = "-"; text.removeFirst() }
        let parts = text.split(separator: ".", omittingEmptySubsequences: false)
        var integer = String(parts[0])
        var grouped = ""
        while integer.count > 3 {
            grouped = "," + integer.suffix(3) + grouped
            integer = String(integer.dropLast(3))
        }
        grouped = integer + grouped
        return sign + grouped + (parts.count > 1 ? "." + parts[1] : "")
    }

    func inputDigit(_ digit: Int) {
        if display == "Error" { allClear() }
        keySequence += "\(digit)"
        if isTyping {
            guard display.filter(\.isNumber).count < maxDigits else { return }
            if display == "0" {
                display = "\(digit)"
            } else if display == "-0" {
                display = "-\(digit)"
            } else {
                display += "\(digit)"
            }
        } else {
            display = "\(digit)"
            isTyping = true
        }
        operandEntered = true
        highlighted = nil
    }

    func inputDecimal() {
        if display == "Error" { allClear() }
        keySequence += "."
        if !isTyping {
            display = "0."
            isTyping = true
        } else if !display.contains(".") {
            display += "."
        }
        operandEntered = true
        highlighted = nil
    }

    func setOperation(_ op: CalcOperation) {
        guard display != "Error" else { return }
        keySequence += op.symbol
        if let pendingOp = pending, let storedValue = stored, operandEntered {
            let result = pendingOp.apply(storedValue, currentValue)
            show(result)
            stored = result.isFinite ? result : nil
        } else {
            stored = currentValue
        }
        pending = op
        isTyping = false
        operandEntered = false
        highlighted = op
    }

    func equals() {
        if let pendingOp = pending, let storedValue = stored {
            show(pendingOp.apply(storedValue, currentValue))
        }
        stored = nil
        pending = nil
        isTyping = false
        operandEntered = false
        highlighted = nil
        keySequence = ""
    }

    func clear() {
        keySequence = ""
        if clearLabel == "C" {
            display = "0"
            isTyping = false
            operandEntered = false
            highlighted = pending
        } else {
            allClear()
        }
    }

    func allClear() {
        keySequence = ""
        display = "0"
        stored = nil
        pending = nil
        isTyping = false
        operandEntered = false
        highlighted = nil
    }

    func toggleSign() {
        guard display != "Error" else { return }
        keySequence += "±"
        if !operandEntered && pending != nil {
            display = "-0"
            isTyping = true
        } else if display.hasPrefix("-") {
            display.removeFirst()
        } else {
            display = "-" + display
        }
        operandEntered = true
        highlighted = nil
    }

    func percent() {
        guard display != "Error" else { return }
        keySequence += "%"
        show(currentValue / 100)
        isTyping = false
        operandEntered = true
    }

    /// Swipe left or right on the number to delete the last digit.
    func backspace() {
        guard isTyping, display != "Error" else { return }
        display.removeLast()
        if !keySequence.isEmpty { keySequence.removeLast() }
        if display.isEmpty || display == "-" { display = "0" }
    }

    private func show(_ value: Double) {
        display = Self.format(value)
    }

    static func format(_ value: Double) -> String {
        guard value.isFinite else { return "Error" }
        if value == 0 { return "0" }
        if abs(value) < 1e9, value == value.rounded() {
            return String(format: "%.0f", value)
        }
        return String(format: "%.9g", value)
    }
}
