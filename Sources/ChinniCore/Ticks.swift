/// Which rows stay ticked when a list is read anew: what the person ticked or unticked by hand holds, the rest is ticked as on the first look.
public enum Ticks {
    /// `lost` counts what was ticked by hand and is gone, or is no longer what the person saw when they ticked it.
    public static func carry(_ ticked: Set<String>, from old: [CleanItem], to new: [CleanItem]) -> (ticked: Set<String>, lost: Int) {
        let before = Dictionary(old.map { ($0.id, $0) }) { a, _ in a }
        var next: Set<String> = [], kept = 0
        for item in new {
            guard let was = before[item.id], was.preselected != ticked.contains(item.id) else {
                if item.preselected { next.insert(item.id) }
                continue
            }
            // Unticked by hand.
            if was.preselected { continue }
            // The same rule as at the moment of removal: anything new since the person looked needs another look.
            if item.verdict <= was.verdict, item.verdict == .safe || item.note == was.note { next.insert(item.id); kept += 1 }
        }
        // Either the whole worktree goes or only its caches, never both.
        for item in new { if let parent = item.parentID, next.contains(parent) { next.remove(item.id) } }
        return (next, old.count { !$0.preselected && ticked.contains($0.id) } - kept)
    }
}
