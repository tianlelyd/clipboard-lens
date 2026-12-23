import SwiftUI

struct ToolsPanel: View {
    @ObservedObject var model: AuditModel
    let l: Language
    @FocusState private var focus: Bool
    @Environment(\.colorScheme) private var scheme
    private var ink: Color { Palette.ink(scheme) }
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Picker(l("Test", "测试"), selection: $model.blind) {
                    Text(l("Samples", "样本")).tag(false)
                    Text(l("Voice test", "语音盲测")).tag(true)
                }.pickerStyle(.segmented).labelsHidden().fixedSize()
                Spacer()
                if model.blind {
                    Button(model.challenge == nil ? l("Copy meeting", "复制会议时间") : l("New meeting", "换题并复制"))
                    {
                        model.newChallenge()
                        focus = true
                    }.disabled(!model.running)
                    Button(l("Reveal", "揭晓")) { model.revealed = true }.disabled(
                        model.revealed || model.challenge == nil)
                } else {
                    ForEach([Sample.short, .long], id: \.self) { s in
                        Button {
                            model.copy(s)
                            focus = true
                        } label: {
                            Text(
                                l("Copy ", "复制 ") + s.label + "  ·  " + String(s.text(l).utf8.count) + " B")
                        }.help(s.text(l)).disabled(!model.running)
                    }
                }
                Button {
                    model.toolsOpen = false
                } label: {
                    Glyph(icon: "xmark", title: l("Close tests", "收起测试"))
                }.buttonStyle(.plain)
            }
            if model.blind {
                if model.revealed, let c = model.challenge {
                    Text(
                        l("Start: ", "原定 ") + c.start + "   →   " + l("17 minutes later: ", "推迟 17 分钟后 ")
                            + c.answer
                    )
                    .fontWeight(.semibold).foregroundStyle(ink).monospacedDigit()
                } else {
                    Text(
                        l(
                            "Copy a hidden time. Ask your voice tool “If the meeting moves 17 minutes later, when does it start?”",
                            "复制随机会议时间后，用语音指令问「刚才那场会议推迟 17 分钟，几点开始？」"))
                }
            } else if let m = model.current {
                Text(
                    l("Sample ", "样本 ") + m.label + "   ·   " + l("Version ", "版本 ") + String(m.version)
                        + "   ·   " + l.reads(model.matches) + "  "
                        + l("matched by text format, version and size", "按纯文本格式、版本和字节数匹配")
                ).foregroundStyle(ink)
            } else {
                Text(
                    l(
                        "Copy A, wait five seconds, then paste. Repeat with B and compare the readers.",
                        "复制 A，静候五秒再粘贴。换成 B 后重复，比较读取的进程。"))
            }
            TextField(
                l("Scratch field for typing, pasting or dictation", "试写框，可手动输入、粘贴或听写"), text: $model.scratch
            )
            .focused($focus).textFieldStyle(.roundedBorder).accessibilityLabel(l("Scratch field", "试写框"))
            Text(
                l(
                    "Copying replaces the clipboard and clears this field. Previous contents won’t be restored.",
                    "复制样本或日程将覆盖剪贴板并清空试写框，旧内容不会恢复。")
            ).font(.system(size: 11.5)).foregroundStyle(.secondary)
        }.font(.system(size: 12.5)).padding(.horizontal, 22).padding(.vertical, 10)
            .background(ink.opacity(0.055))
        Divider()
    }
}
