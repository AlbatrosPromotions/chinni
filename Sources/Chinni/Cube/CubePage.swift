import ChinniCore
import SwiftUI

/// Every page stands in the one room of the cube, and this is which one it is.
enum CubePage: Hashable {
    case welcome, home, part(CubePart), search, assistant, history
}

extension AppModel {
    var page: CubePage {
        if isWelcome { return .welcome }
        switch current {
        case .home: return .home
        case .search: return .search
        case .assistant: return .assistant
        case .history: return .history
        default: return CubePart(current).map(CubePage.part) ?? .home
        }
    }

    /// Where the cube of the Mac stands on this page.
    var stand: CubeFacts.Stand {
        switch page {
        case .welcome: return .aside
        case .search:
            guard [.intro, .scanning, .results].contains(self[.search].phase) else { return .middle }
            return search.isBlank ? .aside : .beside
        case .assistant:
            guard [.intro, .scanning, .results].contains(self[.assistant].phase) else { return .middle }
            return [.review, .plan].contains(assistant.stage) ? .beside : .aside
        default: return .middle
        }
    }

    /// What the history shows in place of the cube.
    var days: DaysFacts? { page == .history && self[.history].phase == .results ? history.days : nil }
}

/// The upper edge of a page: the way back at the left, beside the three buttons of the window, and its own words at the right.
struct CubeBar<Words: View>: View {
    let title: String
    let back: () -> Void
    @ViewBuilder let words: Words
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                BackButton(title: title, action: back)
                Spacer()
                words
            }
            .padding(.leading, 78)
            .padding(.trailing, 14)
            .frame(height: 30)
            Spacer(minLength: 0)
        }
    }
}

private struct BackButton: View {
    let title: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: "chevron.left").font(.system(size: 11, weight: .semibold))
                Text(title).font(.ui(.body, .medium)).lineLimit(1).truncationMode(.middle).frame(maxWidth: 220, alignment: .leading).fixedSize()
            }
            .frame(height: 28)
        }
        .buttonStyle(CubeLinkStyle())
        .keyboardShortcut("[", modifiers: .command)
        .accessibilityLabel(tr("Orqaga") + ", " + title)
    }
}

/// The figure of a page and the line under it, which keeps its place also when it has nothing to say.
struct CubeHeading<Line: View>: View {
    let text: String
    @ViewBuilder let line: Line
    var body: some View {
        VStack(spacing: 5) {
            CubeFigure(text)
            line.font(.ui(.body)).foregroundStyle(CubeInk.soft).lineLimit(1).minimumScaleFactor(0.8).frame(height: 20)
        }
    }
}

/// A sheet of milky glass in the room, for the few things that need an edge.
struct Pane: ViewModifier {
    var radius: CGFloat = 16
    @Environment(\.colorScheme) private var scheme
    func body(content: Content) -> some View {
        content.background(.white.opacity(scheme == .dark ? 0.08 : 0.42), in: RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

/// Where a page of questions has its words, and where its list stands once there is an answer.
extension CubeLayout {
    /// Beside a large cube, as on the greeting.
    var words: (left: CGFloat, width: CGFloat) { (size.width * 0.06, max(380, size.width * 0.40)) }
    /// Beside a small one.
    var list: (left: CGFloat, right: CGFloat) { (InsideList.left(size.width), 26) }
    /// The middle of the small cube.
    var small: CGPoint { CGPoint(x: InsideBody.side.x, y: size.height * InsideBody.side.y) }
}

/// Rows go under at both ends instead of being cut off.
struct ListFade: View {
    /// How much of the lower end goes under: more where a button stands over it.
    var foot: CGFloat = 70
    var body: some View {
        VStack(spacing: 0) {
            LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom).frame(height: 8)
            Color.black
            LinearGradient(colors: [.black, .clear], startPoint: .top, endPoint: .bottom).frame(height: foot)
        }
    }
}
