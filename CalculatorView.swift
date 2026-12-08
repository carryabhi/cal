import SwiftUI

private enum CalcKey {
    case clear, sign, percent, decimal, equals
    case digit(Int)
    case op(CalcOperation)
}

struct CalculatorView: View {
    @EnvironmentObject private var appState: AppState
    @StateObject private var calc = CalculatorEngine()

    /// false when used only as a privacy cover in the app switcher.
    var interactive: Bool = true

    private let spacing: CGFloat = 14
    private let rows: [[CalcKey]] = [
        [.clear, .sign, .percent, .op(.divide)],
        [.digit(7), .digit(8), .digit(9), .op(.multiply)],
        [.digit(4), .digit(5), .digit(6), .op(.subtract)],
        [.digit(1), .digit(2), .digit(3), .op(.add)],
        [.digit(0), .decimal, .equals]
    ]

    var body: some View {
        GeometryReader { geo in
            let size = max(40, min((geo.size.width - spacing * 5) / 4, 100))
            VStack(spacing: spacing) {
                Spacer(minLength: 0)

                Text(calc.formattedDisplay)
                    .font(.system(size: 90, weight: .light))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .minimumScaleFactor(0.35)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.horizontal, spacing + 10)
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 20).onEnded { value in
                            if abs(value.translation.width) > 30 { calc.backspace() }
                        }
                    )

                ForEach(rows.indices, id: \.self) { r in
                    HStack(spacing: spacing) {
                        ForEach(rows[r].indices, id: \.self) { c in
                            button(for: rows[r][c], size: size)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.bottom, spacing)
        }
        .background(Color.black.ignoresSafeArea())
        .allowsHitTesting(interactive)
    }

    @ViewBuilder
    private func button(for key: CalcKey, size: CGFloat) -> some View {
        switch key {
        case .clear:
            CalcButton(title: calc.clearLabel, style: .function, size: size) { calc.clear() }
        case .sign:
            CalcButton(title: "+/−", style: .function, size: size) { calc.toggleSign() }
        case .percent:
            CalcButton(title: "%", style: .function, size: size) { calc.percent() }
        case .decimal:
            CalcButton(title: ".", style: .digit, size: size) { calc.inputDecimal() }
        case .digit(let d):
            CalcButton(title: "\(d)", style: .digit, size: size, wide: d == 0) { calc.inputDigit(d) }
        case .op(let op):
            CalcButton(title: op.symbol,
                       style: calc.highlighted == op ? .operatorActive : .operator,
                       size: size) { calc.setOperation(op) }
        case .equals:
            CalcButton(title: "=", style: .operator, size: size) { pressEquals() }
        }
    }

    /// The secret door: if the keys typed match your code (default 8+8), "=" opens the vault.
    private func pressEquals() {
        if appState.tryUnlock(with: calc.keySequence) {
            calc.allClear()
        } else {
            calc.equals()
        }
    }
}

private struct CalcButton: View {
    enum Style { case digit, function, `operator`, operatorActive }

    let title: String
    let style: Style
    let size: CGFloat
    var wide: Bool = false
    let action: () -> Void

    private var background: Color {
        switch style {
        case .digit: return Color(white: 0.2)
        case .function: return Color(white: 0.65)
        case .operator: return .orange
        case .operatorActive: return .white
        }
    }

    private var foreground: Color {
        switch style {
        case .digit, .operator: return .white
        case .function: return .black
        case .operatorActive: return .orange
        }
    }

    var body: some View {
        let width = wide ? size * 2 + 14 : size
        Button(action: action) {
            Text(title)
                .font(.system(size: size * (title.count > 2 ? 0.32 : 0.42), weight: .medium))
                .frame(maxWidth: .infinity, alignment: wide ? .leading : .center)
                .padding(.leading, wide ? size * 0.38 : 0)
                .frame(width: width, height: size)
                .foregroundStyle(foreground)
                .background(background)
                .clipShape(Capsule())
        }
        .buttonStyle(PressStyle())
    }
}

private struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .brightness(configuration.isPressed ? 0.25 : 0)
            .animation(.easeOut(duration: 0.15), value: configuration.isPressed)
    }
}
