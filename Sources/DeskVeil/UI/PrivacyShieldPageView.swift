import SwiftUI

struct PrivacyShieldPageView: View {
    @ObservedObject var model: AppModel
    @State private var manualAppName: String = ""

    private var isBlacklistMode: Bool {
        model.windowFilterMode != .whitelist
    }

    private var currentList: [AppFilterEntry] {
        isBlacklistMode ? model.blacklistedApps : model.whitelistedApps
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("应用隐私遮罩")
                            .font(.system(size: 20, weight: .bold))
                        Text("在「透明监看」或「磨砂玻璃」锁屏下，按黑白名单精确遮黑指定窗口，防止聊天或敏感页面暴露。")
                            .font(.system(size: 12))
                            .foregroundColor(.secondary)
                    }
                    Spacer()
                    Button {
                        model.startLockPreview()
                    } label: {
                        Label("预览遮罩效果", systemImage: "eye")
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.indigo)
                }

                // Helpful hint if using an opaque wallpaper
                if model.windowFilterMode != .off && model.theme.isWallpaper {
                    HStack(spacing: 10) {
                        Image(systemName: "lightbulb.fill")
                            .foregroundColor(.orange)
                        Text("当前锁屏外观是全屏壁纸（已遮蔽整个桌面）。切到「透明监看」即可一边看进度、一边只遮黑黑名单软件。")
                            .font(.system(size: 12))
                        Spacer()
                        Button("切为透明监看") {
                            model.theme = .transparent
                            model.transparencyLevel = 80
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                    .padding(12)
                    .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }

                // Mode & Mask Style Card
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text("过滤模式")
                            .font(.system(size: 13, weight: .semibold))
                        Spacer()
                        Picker("", selection: $model.windowFilterMode) {
                            ForEach(WindowFilterMode.allCases) { mode in
                                Text(mode.displayName).tag(mode)
                            }
                        }
                        .pickerStyle(.segmented)
                        .frame(width: 290)
                    }

                    Text(model.windowFilterMode.descriptionText)
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)

                    if model.windowFilterMode == .blacklist {
                        Divider()
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text("黑名单处理方式")
                                    .font(.system(size: 13, weight: .semibold))
                                Spacer()
                                Picker("", selection: $model.blacklistAction) {
                                    ForEach(BlacklistAction.allCases) { action in
                                        Text(action.displayName).tag(action)
                                    }
                                }
                                .pickerStyle(.segmented)
                                .frame(width: 240)
                            }
                            Text(model.blacklistAction.descriptionText)
                                .font(.system(size: 11))
                                .foregroundColor(.secondary)
                        }
                    }

                    if model.windowFilterMode == .whitelist || (model.windowFilterMode == .blacklist && model.blacklistAction == .maskWindows) {
                        Divider()
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("遮罩样式")
                                    .font(.system(size: 13, weight: .semibold))
                                Text("被遮挡软件的露出区域将使用纯黑或深黑磨砂完全覆盖。")
                                    .font(.system(size: 11))
                                    .foregroundColor(.secondary)
                            }
                            Spacer()
                            Picker("", selection: $model.windowMaskStyle) {
                                ForEach(WindowMaskStyle.allCases) { style in
                                    Text(style.displayName).tag(style)
                                }
                            }
                            .pickerStyle(.segmented)
                            .frame(width: 190)
                        }
                    }
                }
                .padding(16)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                if model.windowFilterMode != .off {
                    // Current Active List Card
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Label(
                                isBlacklistMode ? "黑名单（这些软件的窗口将被涂黑遮盖）" : "白名单（仅展示这些软件的窗口，其余全部涂黑）",
                                systemImage: isBlacklistMode ? "nosign" : "checkmark.shield.fill"
                            )
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(isBlacklistMode ? .orange : .green)
                            Spacer()
                            Text("共 \(currentList.count) 项")
                                .font(.system(size: 11))
                                .foregroundColor(.secondary)
                        }

                        if currentList.isEmpty {
                            Text(isBlacklistMode
                                 ? "黑名单为空，请在下方勾选需要遮盖的软件（如微信）。"
                                 : "白名单为空：当前模式下锁屏将全屏涂黑；请在下方勾选允许展示的软件（如终端、IDE）。")
                                .font(.system(size: 12))
                                .foregroundColor(.secondary)
                                .padding(.vertical, 6)
                        } else {
                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 170), spacing: 8)], alignment: .leading, spacing: 8) {
                                ForEach(currentList) { entry in
                                    HStack(spacing: 6) {
                                        Text(entry.name)
                                            .font(.system(size: 12, weight: .medium))
                                            .lineLimit(1)
                                        Spacer(minLength: 4)
                                        Button {
                                            model.removeApp(entry, fromBlacklist: isBlacklistMode)
                                        } label: {
                                            Image(systemName: "xmark.circle.fill")
                                                .foregroundColor(.secondary)
                                                .font(.system(size: 13))
                                        }
                                        .buttonStyle(.plain)
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(Color.primary.opacity(0.06), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                }
                            }
                        }

                        Divider()

                        // Manual add
                        HStack(spacing: 8) {
                            TextField("手动输入应用名称或 Bundle ID（如 微信 / com.tencent.xinWeChat）", text: $manualAppName)
                                .textFieldStyle(.roundedBorder)
                                .onSubmit { addManualEntry() }
                            Button("添加") {
                                addManualEntry()
                            }
                            .buttonStyle(.bordered)
                            .disabled(manualAppName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        }
                    }
                    .padding(16)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                    // Running Apps Picker
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("当前正在运行的软件（点击勾选）")
                                .font(.system(size: 13, weight: .semibold))
                            Spacer()
                            Button("刷新列表") {
                                model.refreshRunningApps()
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                        }

                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 165), spacing: 8)], alignment: .leading, spacing: 8) {
                            ForEach(model.runningApps) { app in
                                let entry = AppFilterEntry(name: app.name, bundleIdentifier: app.bundleIdentifier)
                                let selected = model.isApp(entry, inBlacklist: isBlacklistMode)
                                Button {
                                    model.toggleApp(entry, inBlacklist: isBlacklistMode)
                                } label: {
                                    HStack(spacing: 6) {
                                        Image(systemName: selected ? "checkmark.circle.fill" : "plus.circle")
                                            .foregroundColor(selected ? (isBlacklistMode ? .orange : .green) : .secondary)
                                            .font(.system(size: 13))
                                        Text(app.name)
                                            .font(.system(size: 12))
                                            .foregroundColor(.primary)
                                            .lineLimit(1)
                                        Spacer(minLength: 2)
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 7)
                                    .background(
                                        selected
                                            ? (isBlacklistMode ? Color.orange.opacity(0.14) : Color.green.opacity(0.14))
                                            : Color.primary.opacity(0.04),
                                        in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .padding(16)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                    // Common Privacy Presets (especially handy for Blacklist)
                    if isBlacklistMode {
                        VStack(alignment: .leading, spacing: 10) {
                            Text("常见通讯与隐私软件快捷预设")
                                .font(.system(size: 13, weight: .semibold))

                            LazyVGrid(columns: [GridItem(.adaptive(minimum: 155), spacing: 8)], alignment: .leading, spacing: 8) {
                                ForEach(AppFilterEntry.commonPrivacyPresets) { preset in
                                    let selected = model.isApp(preset, inBlacklist: true)
                                    Button {
                                        model.toggleApp(preset, inBlacklist: true)
                                    } label: {
                                        HStack(spacing: 6) {
                                            Image(systemName: selected ? "checkmark.circle.fill" : "plus.circle")
                                                .foregroundColor(selected ? .orange : .secondary)
                                                .font(.system(size: 13))
                                            Text(preset.name)
                                                .font(.system(size: 12))
                                                .foregroundColor(.primary)
                                                .lineLimit(1)
                                            Spacer(minLength: 2)
                                        }
                                        .padding(.horizontal, 10)
                                        .padding(.vertical, 7)
                                        .background(
                                            selected ? Color.orange.opacity(0.14) : Color.primary.opacity(0.04),
                                            in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        )
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        .padding(16)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                }
            }
            .padding(24)
        }
        .onAppear {
            model.refreshRunningApps()
        }
    }

    private func addManualEntry() {
        let trimmed = manualAppName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let isBundleID = trimmed.contains(".") && !trimmed.contains(" ")
        let entry = AppFilterEntry(
            name: trimmed,
            bundleIdentifier: isBundleID ? trimmed : ""
        )
        if !model.isApp(entry, inBlacklist: isBlacklistMode) {
            model.toggleApp(entry, inBlacklist: isBlacklistMode)
        }
        manualAppName = ""
    }
}
