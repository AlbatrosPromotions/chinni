import Foundation

/// The one thing the panel says when it opens. Only the first of these that is true is said.
public enum Headline: Sendable, Equatable {
    /// One app has most of the processor, and closing it helps at once.
    case busy(Program)
    /// The Mac stood still a moment ago, and nobody has looked who it was.
    case froze(Freeze)
    /// Memory held by what nobody uses.
    case idle([Idler])
    case ill(Diagnosis)
    /// A mouse or headphones are about to go out.
    case low(Gadget)
    case fine

    /// `freeze` only when it has not been looked at yet.
    public static func of(_ s: Diagnosis.Signs, freeze: Freeze? = nil, idle: [Idler] = [], gadgets: [Gadget] = []) -> Headline {
        let d = Diagnosis.of(s)
        if s.load > 0.6, let p = s.programs.max(by: { $0.cpu < $1.cpu }), p.cpu / Double(max(1, s.cores)) > 0.4, !p.isSystem, p.tool == nil, !p.bundle.isEmpty { return .busy(p) }
        if let freeze { return .froze(freeze) }
        switch d.cause {
        case .disk, .heat: return .ill(d)
        default: break
        }
        if Idle.isWorth(idle) { return .idle(idle) }
        if d.cause != .fine, d.cause != .lowPower { return .ill(d) }
        if let g = gadgets.filter(\.isLow).min(by: { ($0.charge ?? 0) < ($1.charge ?? 0) }) { return .low(g) }
        return d.cause == .fine ? .fine : .ill(d)
    }
}
