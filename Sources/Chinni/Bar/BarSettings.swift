import ChinniCore
import SwiftUI

/// What stands beside the icon, whether it comes up with the Mac, and which part stands where on the cube.
struct BarSettings: View {
    @Environment(BarModel.self) private var model
    @State private var held: BarModel.Page?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            caption(tr("Belgi yonidagi son"))
            BesidePicker(chosen: model.beside, free: model.disk?.free, isInPanel: true) { model.beside = $0; BarControl.tellChanged() }
            caption(tr("Kub bölaklari")).padding(.top, 6)
            // Laid out as on the cube: left and right, above and below.
            VStack(spacing: 6) {
                HStack(spacing: 6) { side(0); side(2) }
                HStack(spacing: 6) { side(1); side(3) }
            }
            Text(held == nil ? tr("Ikkitasini bosing, örni almaşadi") : tr("Endi örnini oladiganini bosing")).font(.ui(.note)).foregroundStyle(CubeInk.soft)
            Toggle(isOn: Binding(get: { model.startsAtLogin }, set: { model.setLogin($0) })) { Text(tr("Mac yonganda özi çiqsin")).frame(maxWidth: .infinity, alignment: .leading) }
                .toggleStyle(.switch).controlSize(.small).tint(Color(hex: 0x1c4fd6))
                .padding(.horizontal, 12).frame(height: 45)
                .background(BarInk.cell, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .place("login", corner: 14) { model.setLogin(!model.startsAtLogin) }
                .padding(.top, 6)
            VStack(alignment: .leading, spacing: 2) {
                Button(tr("Menyu qatoridan olib taşlaş")) { BarControl.remove() }.buttonStyle(CubeLinkStyle()).place("remove", gap: 5) { BarControl.remove() }
                Text(tr("Keyin Cubeam sozlamalaridan qaytarsa böladi")).font(.ui(.small)).foregroundStyle(CubeInk.soft)
            }
            .padding(.horizontal, 4)
        }
        .padding(.horizontal, 14)
        .animation(.snappy(duration: 0.3), value: model.sides)
    }
    private func caption(_ t: String) -> some View { Text(t).font(.ui(.note, .semibold)).padding(.horizontal, 4).accessibilityAddTraits(.isHeader) }

    private func side(_ i: Int) -> some View {
        let p = model.sides[i], isHeld = held == p
        func press() {
            if let h = held { held = nil; if h != p { model.swap(h, p) } } else { held = p }
        }
        return Button(action: press) {
            HStack(spacing: 8) {
                Image(systemName: BarText.symbol(p)).font(.system(size: 14)).foregroundStyle(CubeInk.mark).frame(width: 20)
                Text(BarText.title(p)).font(.ui(.body, isHeld ? .semibold : .regular)).lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12).frame(height: 38)
            .background(isHeld ? BarInk.lit : BarInk.cell, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay { if isHeld { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(CubeInk.mark, lineWidth: 2) } }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .place("side-\(i)", corner: 14, run: press)
        .accessibilityAddTraits(isHeld ? .isSelected : [])
    }
}
