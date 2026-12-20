import PromoCodeCore
import SwiftUI

/// The coupon-ticket palette, shared with the Android app.
enum Brand {
    static let ink = Color(hex: 0x1C1830)
    static let violet = Color(hex: 0x5B3FD0)
    static let violetDeep = Color(hex: 0x3D25A8)
    static let violetSoft = Color(hex: 0xECE8FB)
    static let violetDash = Color(hex: 0xCBC2F2)
    static let violetInk = Color(hex: 0x4A3F7A)
    static let onVioletMuted = Color(hex: 0xE4DDFF)
    static let ground = Color(hex: 0xF2F1F7)
    static let line = Color(hex: 0xE3E0EE)
    static let muted = Color(hex: 0x625D74)
    static let sun = Color(hex: 0xFFC94D)
    static let sunSoft = Color(hex: 0xFFF3DC)
    static let sunDash = Color(hex: 0xF0D49A)
    static let sunDeep = Color(hex: 0x6B4000)
    static let codeDash = Color(hex: 0xC4BED8)
    static let here = Color(hex: 0x2E6B31)
}

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }
}

extension Font {
    /// Promo codes and member numbers read like a printed ticket.
    static func code(_ size: CGFloat) -> Font { .system(size: size, weight: .bold, design: .monospaced) }
    /// Big numbers on stubs and tickets.
    static func display(_ size: CGFloat) -> Font { .system(size: size, weight: .bold, design: .rounded) }
}

// MARK: - Liquid Glass

extension View {
    /// Liquid Glass where the SDK and OS have it (iOS 26), frosted material before that.
    @ViewBuilder
    func glassSurface<S: Shape>(in shape: S, tint: Color? = nil) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            self.glassEffect(tint.map { Glass.regular.tint($0).interactive() } ?? Glass.regular.interactive(), in: shape)
        } else {
            materialSurface(in: shape, tint: tint)
        }
        #else
        materialSurface(in: shape, tint: tint)
        #endif
    }

    private func materialSurface<S: Shape>(in shape: S, tint: Color?) -> some View {
        background {
            ZStack {
                shape.fill(.ultraThinMaterial)
                if let tint { shape.fill(tint.opacity(0.85)) }
            }
        }
        .overlay { shape.stroke(.white.opacity(0.6), lineWidth: 1) }
        .shadow(color: Brand.ink.opacity(0.14), radius: 12, y: 6)
    }
}

// MARK: - Ticket

/// A rounded card with a half-circle bite out of the top and bottom edge
/// where the stub tears off, like a paper coupon.
struct TicketShape: Shape {
    var stubWidth: CGFloat
    var notch: CGFloat = 10
    var corner: CGFloat = 22

    func path(in rect: CGRect) -> Path {
        let card = Path(roundedRect: rect, cornerRadius: corner, style: .continuous)
        var bites = Path()
        bites.addEllipse(in: CGRect(x: rect.minX + stubWidth - notch, y: rect.minY - notch, width: notch * 2, height: notch * 2))
        bites.addEllipse(in: CGRect(x: rect.minX + stubWidth - notch, y: rect.maxY - notch, width: notch * 2, height: notch * 2))
        return card.subtracting(bites)
    }
}

/// How a coupon's stub reads: a small line, the big value, a small line.
struct StubParts {
    var top: String?
    var main: String?
    var bottom: String
    var systemImage: String?
    var warm = false
}

extension Discount {
    var stubParts: StubParts {
        switch self {
        case .percentage(let p): return StubParts(top: nil, main: "\(Self.trimmed(p))%", bottom: "OFF")
        case .fixedAmount(let a, let currency): return StubParts(top: Self.symbol(currency), main: Self.trimmed(a), bottom: "OFF")
        case .buyOneGetOne: return StubParts(top: nil, main: "1+1", bottom: "FREE", warm: true)
        case .freeShipping: return StubParts(top: nil, main: nil, bottom: "FREE SHIP", systemImage: "shippingbox.fill")
        }
    }

    private static func trimmed(_ v: Double) -> String {
        v.truncatingRemainder(dividingBy: 1) == 0 ? String(Int(v)) : String(format: "%.1f", v)
    }

    private static func symbol(_ code: String) -> String {
        let f = NumberFormatter()
        f.numberStyle = .currency
        f.currencyCode = code
        return f.currencySymbol ?? code
    }
}

struct DiscountStub: View {
    let discount: Discount
    var dimmed = false
    var width: CGFloat = 84

    var body: some View {
        let parts = discount.stubParts
        let warm = parts.warm && !dimmed
        let big: Color = dimmed ? Brand.muted : (warm ? Brand.sunDeep : Brand.violetDeep)
        let small: Color = dimmed ? Brand.muted : (warm ? Brand.sunDeep : Brand.violetInk)
        VStack(spacing: 2) {
            if let top = parts.top { Text(top).font(.caption.weight(.bold)).foregroundStyle(small) }
            if let image = parts.systemImage {
                Image(systemName: image).font(.system(size: 26, weight: .semibold)).foregroundStyle(big)
            } else if let main = parts.main {
                Text(main).font(.display(main.count > 4 ? 20 : 28)).foregroundStyle(big).lineLimit(1).minimumScaleFactor(0.6)
            }
            Text(parts.bottom).font(.system(size: 11, weight: .bold)).tracking(1.1).foregroundStyle(small)
        }
        .padding(.horizontal, 6)
        .frame(width: width)
        .frame(maxHeight: .infinity)
        .background(dimmed ? Color(hex: 0xF0EEF6) : (warm ? Brand.sunSoft : Brand.violetSoft))
        .overlay(alignment: .trailing) {
            Rule(vertical: true)
                .stroke(warm ? Brand.sunDash : (dimmed ? Brand.line : Brand.violetDash), style: StrokeStyle(lineWidth: 2, dash: [6, 5]))
                .frame(width: 2)
                .padding(.vertical, 12)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(discount.label())
    }
}

/// The coupon card for lists: discount stub, perforation, then [content].
struct TicketCard<Content: View>: View {
    let discount: Discount
    var dimmed = false
    var stubWidth: CGFloat = 84
    @ViewBuilder let content: Content

    var body: some View {
        let shape = TicketShape(stubWidth: stubWidth)
        HStack(spacing: 0) {
            DiscountStub(discount: discount, dimmed: dimmed, width: stubWidth)
            VStack(alignment: .leading, spacing: 8) { content }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(minHeight: 118)
        .background(Color.white)
        .clipShape(shape)
        .overlay { shape.stroke(Brand.line, lineWidth: 1) }
        .contentShape(shape)
    }
}

/// The promo code in a dashed, typewriter-style pill.
struct CodePill: View {
    let code: String
    var size: CGFloat = 15

    var body: some View {
        Text(code)
            .font(.code(size))
            .tracking(size * 0.06)
            .lineLimit(1)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Brand.ground, in: RoundedRectangle(cornerRadius: 8))
            .overlay {
                RoundedRectangle(cornerRadius: 8).strokeBorder(Brand.codeDash, style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
            }
    }
}

/// A dashed tear line with a bite on each side.
struct Perforation: View {
    var background: Color = Brand.ground

    var body: some View {
        ZStack {
            Rule()
                .stroke(Color(hex: 0xD8D2EE), style: StrokeStyle(lineWidth: 2, dash: [6, 5]))
                .padding(.horizontal, 16)
            HStack {
                Circle().fill(background).frame(width: 24, height: 24).offset(x: -12)
                Spacer()
                Circle().fill(background).frame(width: 24, height: 24).offset(x: 12)
            }
        }
        .frame(height: 24)
        .accessibilityHidden(true)
    }
}

/// A straight line through the middle of its frame, for dashed tear lines.
struct Rule: Shape {
    var vertical = false

    func path(in rect: CGRect) -> Path {
        var p = Path()
        if vertical {
            p.move(to: CGPoint(x: rect.midX, y: rect.minY))
            p.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        } else {
            p.move(to: CGPoint(x: rect.minX, y: rect.midY))
            p.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        }
        return p
    }
}

// MARK: - Chips

enum ChipTone {
    case urgent, warn, ok, neutral

    var colors: (background: Color, foreground: Color) {
        switch self {
        case .urgent: return (Color(hex: 0xFDECEA), Color(hex: 0xB3261E))
        case .warn: return (Color(hex: 0xFFF3DC), Color(hex: 0x8A5300))
        case .ok: return (Color(hex: 0xE7F3E8), Color(hex: 0x2E6B31))
        case .neutral: return (Color(hex: 0xF0EEF6), Color(hex: 0x4A4560))
        }
    }
}

struct StatusChip: View {
    let text: String
    let tone: ChipTone

    init(_ text: String, _ tone: ChipTone) {
        self.text = text
        self.tone = tone
    }

    var body: some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .lineLimit(1)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .foregroundStyle(tone.colors.foreground)
            .background(tone.colors.background, in: RoundedRectangle(cornerRadius: 6))
    }
}

extension Expiry {
    var tone: ChipTone {
        switch self {
        case .never: return .neutral
        case .expired, .today: return .urgent
        case .inDays(let d): return d <= 2 ? .urgent : (d <= 7 ? .warn : .ok)
        }
    }

    /// Chip-sized: "2 days left", "Until 31 Jan".
    func shortText(_ expiresOn: Day?) -> String {
        switch self {
        case .never: return "No expiry"
        case .expired: return "Expired"
        case .today: return "Last day"
        case .inDays(let d):
            if d == 1 { return "1 day left" }
            if d <= 7 { return "\(d) days left" }
            guard let expiresOn else { return "\(d) days left" }
            return "Until \(expiresOn.noonDate.formatted(.dateTime.day().month(.abbreviated)))"
        }
    }
}

// MARK: - Screen parts

/// White rounded block that groups rows on the tinted background.
struct CardSection<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content }
            .background(Color.white, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

/// Small capitals above a [CardSection].
struct SectionLabel: View {
    let text: String
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text.uppercased())
            .font(.footnote.weight(.semibold))
            .tracking(0.8)
            .foregroundStyle(Brand.muted)
            .padding(.horizontal, 4)
    }
}

/// Rounded square behind a list icon.
struct IconTile: View {
    let systemImage: String
    var background: Color = Brand.violetSoft
    var tint: Color = Brand.violetDeep
    var size: CGFloat = 40

    var body: some View {
        Image(systemName: systemImage)
            .font(.system(size: size * 0.42, weight: .semibold))
            .foregroundStyle(tint)
            .frame(width: size, height: size)
            .background(background, in: RoundedRectangle(cornerRadius: size * 0.3, style: .continuous))
            .accessibilityHidden(true)
    }
}
