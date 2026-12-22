import SwiftUI
import UIKit

// StoneMotion Fieldwork brand tokens for the iOS app.
// Source of truth: the "StoneMotion Fieldwork launch and names" artboard (lime #CCFF00 on black #16161A,
// Sora for the name and titles). Every color is a light/dark pair, so views never hard-code a hex value.
//
// Use the semantic names:
//   .sfSurface100  page background        .sfInk / .sfInkMuted   text and icons
//   .sfSurface200  cards, inputs          .sfAccentStrong        active and selected: ink in light mode, lime in dark
//   .sfSurface300  wells, tracks          .sfAccent              brand lime, FILL only (unreadable as text on white)
//   .sfPrimaryFill the main button: black in light mode, lime in dark
//   .sfSuccess / .sfWarning / .sfDanger / .sfInfo   status, always paired with a word or icon
//                  Status color goes on a small icon, a dot or a short line of text. Buttons, card
//                  backgrounds and decoration stay ink, surface or lime.
//   .sfOnFill      label color on top of any filled control (primaryFill, accentStrong, warning, danger)

private extension UIColor {
    convenience init(hex: UInt32) {
        self.init(
            red: CGFloat((hex >> 16) & 0xFF) / 255,
            green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255,
            alpha: 1
        )
    }
}

private func sfDynamic(light: UInt32, dark: UInt32) -> Color {
    Color(UIColor { traits in
        UIColor(hex: traits.userInterfaceStyle == .dark ? dark : light)
    })
}

extension ShapeStyle where Self == Color {
    // Surfaces
    static var sfSurface100: Color { sfDynamic(light: 0xF4F2F0, dark: 0x16161A) }
    static var sfSurface200: Color { sfDynamic(light: 0xFFFFFF, dark: 0x222228) }
    static var sfSurface300: Color { sfDynamic(light: 0xE8E5E2, dark: 0x2E2E35) }

    // Text and lines
    static var sfInk: Color { sfDynamic(light: 0x16161A, dark: 0xF4F2F0) }
    static var sfInkMuted: Color { sfDynamic(light: 0x55555E, dark: 0xA9A9B2) }
    static var sfHairline: Color { sfDynamic(light: 0xE8E5E2, dark: 0x3A3A42) }
    static var sfBorderStrong: Color { sfDynamic(light: 0x7D7D86, dark: 0x7D7D86) }
    static var sfStone: Color { sfDynamic(light: 0x7D7D86, dark: 0x7D7D86) }

    // Brand lime. On white it can't be read as text, so accentStrong is ink there.
    static var sfAccent: Color { sfDynamic(light: 0xCCFF00, dark: 0xCCFF00) }
    static var sfAccentStrong: Color { sfDynamic(light: 0x16161A, dark: 0xCCFF00) }
    static var sfPrimaryFill: Color { sfDynamic(light: 0x16161A, dark: 0xCCFF00) }

    // Status
    static var sfSuccess: Color { sfDynamic(light: 0x1B6E36, dark: 0x5FD38A) }
    static var sfWarning: Color { sfDynamic(light: 0xB54708, dark: 0xFF9F45) }
    static var sfDanger: Color { sfDynamic(light: 0xC01D3A, dark: 0xFF7A85) }
    static var sfInfo: Color { sfDynamic(light: 0x2F5E8E, dark: 0x7FA8D6) }

    // Label on a filled control: white on the dark light-mode fills, black on the
    // lighter dark-mode fills (keeps 4.5:1 in both themes).
    static var sfOnFill: Color { sfDynamic(light: 0xFFFFFF, dark: 0x16161A) }
}

// MARK: - Type

/// Sora, the brand face, for the name and for titles. Body text stays in the system font.
enum SFBrandFont {
    /// The bold instance inside the variable Sora.ttf.
    static let boldName = "Sora-Regular_Bold"

    /// Screen titles in the navigation bar. Call once, before the first bar is built.
    @MainActor
    static func applyToNavigationBars() {
        if let large = UIFont(name: boldName, size: 30) {
            UINavigationBar.appearance().largeTitleTextAttributes = [
                .font: UIFontMetrics(forTextStyle: .largeTitle).scaledFont(for: large), .kern: -0.6,
            ]
        }
        if let inline = UIFont(name: boldName, size: 16) {
            UINavigationBar.appearance().titleTextAttributes = [
                .font: UIFontMetrics(forTextStyle: .headline).scaledFont(for: inline, maximumPointSize: 22), .kern: -0.3,
            ]
        }
    }

    /// The Visit tab's badge means "a visit is open", not "something is wrong": lime, not red.
    @MainActor
    static func applyToTabBadges() {
        let bar = UITabBarAppearance()
        for item in [bar.stackedLayoutAppearance, bar.inlineLayoutAppearance, bar.compactInlineLayoutAppearance] {
            for state in [item.normal, item.selected] {
                state.badgeBackgroundColor = UIColor(hex: 0xCCFF00)
                state.badgeTextAttributes = [.foregroundColor: UIColor(hex: 0x16161A)]
            }
        }
        UITabBar.appearance().standardAppearance = bar
    }
}

extension View {
    /// Title text in Sora bold; grows with the phone's text size setting.
    func sfDisplay(_ size: CGFloat, relativeTo style: Font.TextStyle = .title2) -> some View {
        font(.custom(SFBrandFont.boldName, size: size, relativeTo: style))
            .tracking(size * -0.02)
    }
}

// MARK: - Chevron mark

/// One of the four chevrons, in the artboard's coordinates (viewBox 28 8 106 80).
private struct SFChevron: Shape {
    let left: CGFloat
    let thickness: CGFloat

    func path(in rect: CGRect) -> Path {
        let s = min(rect.width / 106, rect.height / 80)
        let ox = rect.midX - 53 * s
        let oy = rect.midY - 40 * s
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: ox + (x - 28) * s, y: oy + (y - 8) * s) }
        var path = Path()
        path.addLines([
            pt(left, 12), pt(left + thickness, 12), pt(left + thickness + 32, 48),
            pt(left + thickness, 84), pt(left, 84), pt(left + 32, 48),
        ])
        path.closeSubpath()
        return path
    }
}

/// The StoneMotion mark: a lead chevron with three fading echoes behind it.
/// `arrived` holds how far each piece has slid in, back echo first; all 1 is the logo.
struct ChevronMark: View {
    static let aspect: CGFloat = 106 / 80

    var color: Color = .sfInk
    var arrived: [CGFloat] = [1, 1, 1, 1]

    private static let pieces: [(left: CGFloat, thickness: CGFloat, opacity: Double, travel: CGFloat)] = [
        (30, 3, 0.3, 120), (40, 6, 0.55, 120), (54, 12, 0.8, 120), (78, 20, 1, 170),
    ]

    var body: some View {
        GeometryReader { geo in
            ZStack {
                ForEach(0..<4, id: \.self) { i in
                    let piece = Self.pieces[i]
                    SFChevron(left: piece.left, thickness: piece.thickness)
                        .fill(color.opacity(piece.opacity))
                        .opacity(arrived[i])
                        .offset(x: (arrived[i] - 1) * piece.travel * geo.size.width / 106)
                }
            }
        }
        .aspectRatio(Self.aspect, contentMode: .fit)
        .accessibilityElement()
        .accessibilityLabel("StoneMotion")
    }
}

// MARK: - Tape measure

/// The tape measure's ticks: 31 marks, a long one every fifth.
private struct SFTapeMeasure: Shape {
    func path(in rect: CGRect) -> Path {
        let s = rect.width / 212
        var path = Path()
        for i in 0...30 {
            let height: CGFloat = i.isMultiple(of: 5) ? 12 : 7
            path.addRect(CGRect(x: rect.minX + CGFloat(i) * 7 * s, y: rect.maxY - height * s, width: 2 * s, height: height * s))
        }
        return path
    }
}

// MARK: - Brand background

/// The black brand ground (launch, sign-in, the job to do now). The same in light and dark mode.
struct SFBrandBackground: View {
    var body: some View {
        LinearGradient(
            colors: [Color(UIColor(hex: 0x2E2E35)), Color(UIColor(hex: 0x16161A))],
            startPoint: UnitPoint(x: 0.33, y: 0), endPoint: UnitPoint(x: 0.67, y: 1)
        )
    }
}

// MARK: - Launch

private struct SFBrandNamespaceKey: EnvironmentKey {
    static let defaultValue: Namespace.ID? = nil
}

extension EnvironmentValues {
    /// Shared between the launch screen and login so the big mark glides from one to the other.
    var sfBrandNamespace: Namespace.ID? {
        get { self[SFBrandNamespaceKey.self] }
        set { self[SFBrandNamespaceKey.self] = newValue }
    }
}

extension View {
    /// Tags the big mark so it moves, rather than cuts, between launch and login. Goes before `.frame`.
    @ViewBuilder
    func sfBrandMark(_ namespace: Namespace.ID?) -> some View {
        if let namespace {
            matchedGeometryEffect(id: "brandMark", in: namespace)
        } else {
            self
        }
    }
}

/// Launch screen: the echoes slide in, the lead chevron lands, a tape measure draws itself across the
/// bottom, the name rises, and light sweeps over like sun on a polished slab.
/// The full sequence plays the first time the app is opened; after that a quick version without the sweep.
struct SFLaunchView: View {
    enum Style {
        case full, quick

        /// How long RootView holds the launch screen, including a beat on the finished logo.
        var duration: Duration { self == .full ? .milliseconds(2850) : .milliseconds(1050) }

        fileprivate typealias Step = (delay: Double, length: Double)
        /// Back echo to lead chevron.
        fileprivate var chevrons: [Step] {
            self == .full
                ? [(0, 0.95), (0.2, 0.95), (0.39, 0.95), (0.59, 0.98)]
                : [(0, 0.4), (0.06, 0.4), (0.12, 0.4), (0.18, 0.42)]
        }
        fileprivate var tape: Step { self == .full ? (1.02, 1.1) : (0.25, 0.5) }
        fileprivate var name: Step { self == .full ? (1.58, 0.55) : (0.35, 0.35) }
        fileprivate var byline: Step { self == .full ? (1.97, 0.47) : (0.45, 0.35) }
    }

    let style: Style

    @Environment(\.sfBrandNamespace) private var brandNamespace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var arrived: [CGFloat] = [0, 0, 0, 0]
    @State private var tape: CGFloat = 0
    @State private var name: CGFloat = 0
    @State private var byline: CGFloat = 0
    @State private var sweep: CGFloat = 0
    @State private var ground: Double = 0

    var body: some View {
        GeometryReader { geo in
            // The artboard's phone is 268 wide; everything scales up from there.
            let s = geo.size.width / 268

            ZStack {
                // iOS shows a flat color while the app opens; the gradient fades up from it.
                Color("LaunchBackground")
                SFBrandBackground().opacity(ground)

                if style == .full && !reduceMotion {
                    // An overlay, so the band can be taller than the screen without stretching the layout.
                    Color.clear.overlay {
                        LinearGradient(colors: [.white.opacity(0), .white.opacity(0.14), .white.opacity(0)],
                                       startPoint: .leading, endPoint: .trailing)
                            .frame(width: 120 * s, height: geo.size.height * 1.4)
                            .rotationEffect(.degrees(20))
                            .offset(x: (-340 + 680 * sweep) * s)
                    }
                }

                VStack(spacing: 28 * s) {
                    ChevronMark(color: .sfAccent, arrived: arrived)
                        .sfBrandMark(brandNamespace)
                        .frame(width: 150 * s, height: 113 * s)
                    VStack(spacing: 8 * s) {
                        SFWordmark(size: 36 * s, color: .sfAccent)
                            .opacity(name)
                            .offset(y: (1 - name) * 14 * s)
                        SFByline(size: 13 * s, color: .white.opacity(0.72))
                            .opacity(byline)
                            .offset(y: (1 - byline) * 14 * s)
                    }
                }

                SFTapeMeasure()
                    .fill(Color.sfAccent.opacity(0.55))
                    .frame(width: 212 * s, height: 16 * s)
                    .mask(alignment: .leading) {
                        Rectangle().frame(width: 212 * s * tape)
                    }
                    .frame(maxHeight: .infinity, alignment: .bottom)
                    .padding(.bottom, 64 * s)
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .clipped()
        }
        .ignoresSafeArea()
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Fieldwork by StoneMotion")
        .onAppear(perform: play)
    }

    private func play() {
        guard !reduceMotion else {
            arrived = [1, 1, 1, 1]
            (tape, name, byline, ground) = (1, 1, 1, 1)
            return
        }
        func ease(_ step: Style.Step) -> Animation {
            .timingCurve(0.2, 0.8, 0.2, 1, duration: step.length).delay(step.delay)
        }
        withAnimation(.easeOut(duration: 0.3)) { ground = 1 }
        for (i, step) in style.chevrons.enumerated() {
            withAnimation(ease(step)) { arrived[i] = 1 }
        }
        withAnimation(.timingCurve(0.25, 0.1, 0.25, 1, duration: style.tape.length).delay(style.tape.delay)) { tape = 1 }
        withAnimation(ease(style.name)) { name = 1 }
        withAnimation(ease(style.byline)) { byline = 1 }
        withAnimation(.timingCurve(0.25, 0.1, 0.25, 1, duration: 1.2).delay(1.42)) { sweep = 1 }
    }
}

// MARK: - Logo lockup

/// "Fieldwork" in Sora bold, set tight. A logo, so it doesn't grow with the text size setting.
struct SFWordmark: View {
    let size: CGFloat
    var color: Color = .sfInk

    var body: some View {
        Text("Fieldwork")
            .font(.custom(SFBrandFont.boldName, fixedSize: size))
            .tracking(size * -0.04)
            .foregroundStyle(color)
            .lineLimit(1)
            .fixedSize()
    }
}

/// "BY STONEMOTION", spaced capitals, always under the name.
struct SFByline: View {
    let size: CGFloat
    var color: Color = .sfInkMuted

    var body: some View {
        Text("BY STONEMOTION")
            .font(.system(size: size, weight: .semibold))
            .tracking(size * 0.14)
            // Tracking adds space after the last letter too; take it back so the line centers.
            .padding(.trailing, size * -0.14)
            .foregroundStyle(color)
            .lineLimit(1)
            .fixedSize()
    }
}

/// Chevrons beside the name. In the navigation bar the byline would be too small to read, so it's
/// left off there; everywhere else it ties the app to StoneMotion.
struct SFLogoLockup: View {
    var nameSize: CGFloat = 19
    var showsByline = false

    var body: some View {
        // Proportions from the artboard's lockup: 34pt name, 62 x 47 mark, 18 gap, 12pt byline.
        HStack(spacing: nameSize * (showsByline ? 0.53 : 0.4)) {
            ChevronMark(color: .sfPrimaryFill)
                .frame(height: nameSize * (showsByline ? 1.38 : 1.05))
            VStack(alignment: .leading, spacing: nameSize * 0.06) {
                SFWordmark(size: nameSize)
                if showsByline {
                    SFByline(size: max(nameSize * 0.35, 9), color: .sfAccentStrong)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(showsByline ? "Fieldwork by StoneMotion" : "Fieldwork")
    }
}

extension View {
    /// Puts the logo lockup centered in the navigation bar.
    func sfBrandBar() -> some View {
        toolbar {
            ToolbarItem(placement: .principal) {
                SFLogoLockup()
            }
        }
    }

    /// Stone page background behind a ScrollView or List.
    func sfScreenBackground() -> some View {
        scrollContentBackground(.hidden)
            .background(Color.sfSurface100.ignoresSafeArea())
    }

    /// The bar with a visit's main button: page color with a hairline on top.
    func sfBottomBar() -> some View {
        background(Color.sfSurface100.ignoresSafeArea(edges: .bottom))
            .overlay(alignment: .top) {
                Rectangle().fill(Color.sfHairline).frame(height: 1)
            }
    }

    /// Card: surface-200 on the page, 16pt corners, 1px hairline instead of a shadow.
    func sfCard() -> some View {
        background(Color.sfSurface200)
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .stroke(Color.sfHairline, lineWidth: 1)
            )
    }

    /// A message that needs attention (location off, blockers, flagged work): a plain card. The
    /// colored icon inside carries the status, so the page doesn't fill up with tinted boxes.
    func sfNotice() -> some View { sfCard() }

    /// The one card that matters now: the black brand ground with lime on it, in light and dark mode alike.
    func sfBrandCard() -> some View {
        background(SFBrandBackground())
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .overlay(
                RoundedRectangle(cornerRadius: 16)
                    .stroke(Color.sfHairline, lineWidth: 1)
            )
            .environment(\.colorScheme, .dark)
    }
}

// MARK: - Text field

/// Text field on a card or page: page-colored well with a hairline, 8pt corners. The system's
/// rounded border goes solid black in dark mode.
struct SFTextFieldStyle: TextFieldStyle {
    func _body(configuration: TextField<Self._Label>) -> some View {
        configuration
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(Color.sfSurface100)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(Color.sfBorderStrong.opacity(0.5), lineWidth: 1))
    }
}

// MARK: - Section label

/// Sentence-case label above a group of content, in ink-muted.
struct SFSectionLabel: View {
    let text: String

    init(_ text: String) {
        self.text = text
    }

    var body: some View {
        Text(text)
            .font(.footnote.weight(.semibold))
            .foregroundStyle(Color.sfInkMuted)
    }
}

// MARK: - Empty state

/// Empty state with the one-color chevron mark in stone.
struct SFEmptyState: View {
    let title: String
    var message: String? = nil

    var body: some View {
        VStack(spacing: 12) {
            ChevronMark(color: .sfStone)
                .frame(height: 40)
                .padding(.bottom, 4)
                .accessibilityHidden(true)
            Text(title)
                .sfDisplay(18, relativeTo: .headline)
                .multilineTextAlignment(.center)
                .foregroundStyle(Color.sfInk)
            if let message {
                Text(message)
                    .font(.subheadline)
                    .foregroundStyle(Color.sfInkMuted)
                    .multilineTextAlignment(.center)
            }
        }
        .padding(32)
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Filled action button

/// Full-width filled action (Complete visit, Confirm & complete): `fill` with on-fill text when it
/// can be tapped; gray with muted text when disabled, so it never fades into the background.
struct SFFilledButtonStyle: ButtonStyle {
    var fill: Color = .sfPrimaryFill
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(isEnabled ? Color.sfOnFill : Color.sfInkMuted)
            .background(isEnabled ? fill.opacity(configuration.isPressed ? 0.85 : 1) : Color.sfSurface300)
            .clipShape(Capsule())
    }
}

// MARK: - Secondary button

/// Outlined button for the second action on a screen (take a photo, pick from library), so the
/// one solid button stays the obvious next step. surface-200 fill, border-strong outline.
struct SFSecondaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .foregroundStyle(Color.sfInk.opacity(isEnabled ? 1 : 0.4))
            .background(configuration.isPressed ? Color.sfSurface300 : Color.sfSurface200)
            .clipShape(Capsule())
            .overlay(Capsule().stroke(Color.sfBorderStrong, lineWidth: 1))
    }
}

// MARK: - Primary button

/// Brand primary button: a solid pill, black with white text in light mode, lime with black text in dark.
struct SFPrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .foregroundStyle(isEnabled ? Color.sfOnFill : Color.sfInkMuted)
            .background(isEnabled ? Color.sfPrimaryFill.opacity(configuration.isPressed ? 0.85 : 1) : Color.sfSurface300)
            .clipShape(Capsule())
    }
}
