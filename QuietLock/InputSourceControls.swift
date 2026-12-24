import QuietLockCore
import SwiftUI

struct InputSourceControls: View {
    @ObservedObject var model: InputSourceLockModel
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: "keyboard")
                .font(.system(size: 14, weight: .light))
                .foregroundStyle(model.isLocked ? QuietLockStyle.accent : QuietLockStyle.secondaryText(colorScheme))
                .frame(width: 32, height: 32)
                .background((model.isLocked ? QuietLockStyle.accent : Color.primary).opacity(model.isLocked ? 0.09 : 0.05),
                            in: RoundedRectangle(cornerRadius: 9))
            VStack(alignment: .leading, spacing: 5) {
                Text(localized("Input Source Lock", "输入法锁定"))
                    .font(.system(size: 12, weight: .medium))
                Text(detail)
                    .font(.system(size: 10.5))
                    .foregroundStyle(QuietLockStyle.secondaryText(colorScheme))
                    .lineLimit(1)
                    .help(detail)
            }
            Spacer(minLength: 0)
            Toggle(localized("Lock the input source", "锁定输入法"), isOn: Binding(
                get: { model.isLocked }, set: { model.setLocked($0) }
            ))
            .labelsHidden()
            .toggleStyle(AccentSwitchStyle())
            .disabled(!model.isLocked && model.current == nil)
            .accessibilityValue(model.isLocked ? localized("On", "已开启") : localized("Off", "已关闭"))
            .help(localized("Keep the current input source and switch back whenever it changes.",
                             "锁定当前输入法，被切换时自动切回。"))
            Menu {
                ForEach(model.sources) { source in
                    Toggle(source.name, isOn: Binding(
                        get: { model.lockedID == source.id }, set: { _ in model.lock(to: source.id) }
                    ))
                }
            } label: {
                Image(systemName: "chevron.up.chevron.down")
                    .font(.system(size: 10, weight: .medium))
                    .frame(width: 20, height: 28)
                    .contentShape(Rectangle())
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .fixedSize()
            .foregroundStyle(QuietLockStyle.secondaryText(colorScheme))
            .help(localized("Choose the input source to lock", "选择要锁定的输入法"))
            .accessibilityLabel(localized("Choose the input source to lock", "选择要锁定的输入法"))
        }
        .padding(.horizontal, 12)
        .frame(height: 64)
        .animation(QuietLockStyle.animation(reduceMotion: reduceMotion), value: model.isLocked)
        .background(Color.primary.opacity(colorScheme == .dark ? 0.025 : 0.02), in: RoundedRectangle(cornerRadius: 13))
        .overlay {
            RoundedRectangle(cornerRadius: 13).strokeBorder(Color.primary.opacity(0.055), lineWidth: 0.5)
        }
    }

    private var detail: String {
        guard model.isLocked else {
            guard let current = model.current else { return localized("Unknown", "状态未知") }
            return localized("Off · now \(current.name)", "未锁定 · 当前 \(current.name)")
        }
        guard let locked = model.lockedSource else { return localized("Locked source unavailable", "锁定的输入法不可用") }
        return model.isEnforced ? localized("Locked to \(locked.name)", "已锁定 \(locked.name)")
            : localized("Waiting for \(locked.name)", "等待切回 \(locked.name)")
    }
}
