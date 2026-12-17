import SwiftUI

/// Orange filled call-to-action.
struct PrimaryButton: View {
    let title: String
    var symbol: String? = nil
    let action: () -> Void

    init(title: String, symbol: String, action: @escaping () -> Void) {
        self.title = title
        self.symbol = symbol
        self.action = action
    }

    init(title: String, action: @escaping () -> Void) {
        self.title = title
        self.symbol = nil
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let symbol {
                    Image(systemName: symbol)
                }
                Text(title)
            }
            .font(.system(size: 17, weight: .bold))
            .foregroundStyle(Palette.text)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(
                LinearGradient(colors: [Palette.accentSoft, Palette.accent], startPoint: .topLeading, endPoint: .bottomTrailing),
                in: .capsule
            )
            .overlay {
                Capsule()
                    .strokeBorder(Color.white.opacity(0.18), lineWidth: 1)
            }
        }
        .buttonStyle(PressableStyle())
    }
}

/// Raised dark secondary action.
struct SecondaryButton: View {
    let title: String
    let symbol: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Label(title, systemImage: symbol)
                .font(.system(size: 16, weight: .bold))
                .foregroundStyle(Palette.text)
                .frame(maxWidth: .infinity, minHeight: 50)
                .background(Palette.surfaceRaised, in: .capsule)
                .overlay {
                    Capsule().strokeBorder(Palette.hairline, lineWidth: 1)
                }
        }
        .buttonStyle(PressableStyle())
    }
}

/// Dark pill CTA used on Scan for setup.
struct DarkCTAButton: View {
    let title: String
    var symbol: String = "arrow.right"
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Text(title)
                Image(systemName: symbol)
            }
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(Palette.text)
            .frame(maxWidth: .infinity, minHeight: 52)
            .background(
                LinearGradient(colors: [Palette.surfaceElevated, Palette.surfaceRaised], startPoint: .top, endPoint: .bottom),
                in: .capsule
            )
            .overlay {
                Capsule()
                    .strokeBorder(
                        LinearGradient(colors: [Color.white.opacity(0.22), Color.white.opacity(0.05)], startPoint: .top, endPoint: .bottom),
                        lineWidth: 1
                    )
            }
        }
        .buttonStyle(PressableStyle())
    }
}
