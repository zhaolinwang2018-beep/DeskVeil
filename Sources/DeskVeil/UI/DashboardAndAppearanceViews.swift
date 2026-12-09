import SwiftUI

struct DashboardPageView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                // Hero Card
                HStack(spacing: 20) {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 8) {
                            Image(systemName: "shield.lefthalf.filled")
                                .foregroundColor(.cyan)
                                .font(.system(size: 18, weight: .semibold))
                            Text("静幕 · DeskVeil")
                                .font(.system(size: 22, weight: .bold))
                        }

                        Text("离席时一键锁住键鼠操作，让编译、训练与 AI 编程任务照常运行，还能隔屏一眼掌握实时进度。")
                            .font(.system(size: 13))
                            .foregroundColor(.secondary)
                            .fixedSize(horizontal: false, vertical: true)

                        HStack(spacing: 12) {
                            Button {
                                model.requestLock()
                            } label: {
                                Label(model.hasPassword ? "立即锁屏" : "设置密码并锁屏", systemImage: "lock.fill")
                                    .font(.system(size: 13, weight: .semibold))
                                    .padding(.horizontal, 6)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(.indigo)
                            .controlSize(.large)

                            Button {
                                model.startLockPreview()
                            } label: {
                                Label("预览锁屏", systemImage: "eye")
                                    .font(.system(size: 13, weight: .medium))
                            }
                            .buttonStyle(.bordered)
                            .controlSize(.large)
                        }
                        .padding(.top, 4)

                        Text(model.shortcutEnabled
                             ? "全局快捷键：\(model.shortcutBinding.displayString)"
                             : "全局快捷键未启用（可在通用设置中开启）")
                            .font(.system(size: 11))
                            .foregroundColor(.secondary)
                    }

                    Spacer()

                    // Mini Interactive Theme Preview
                    MiniLockPreviewCard(model: model)
                        .frame(width: 220, height: 140)
                        .onTapGesture {
                            model.startLockPreview()
                        }
                }
                .padding(20)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(Color.primary.opacity(0.08), lineWidth: 1)
                )

                // Quick Status Grid
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 14) {
                    // Password Card
                    QuickCard(
                        icon: "key.fill",
                        iconColor: model.hasPassword ? .green : .orange,
                        title: "应用密码",
                        subtitle: model.hasPassword ? "已设置 · 点击管理或修改" : "首次锁屏前需设置至少 6 位密码"
                    ) {
                        model.selectedSection = .password
                    }

                    // AI Live Status Card
                    QuickCard(
                        icon: "cpu",
                        iconColor: .cyan,
                        title: "AI 实时进度",
                        subtitle: model.connectedToolsCount > 0
                            ? "已接入 \(model.connectedToolsCount) 款工具 · 点击管理"
                            : "检测到 \(model.detectedToolsCount) 款本机 AI 工具"
                    ) {
                        model.selectedSection = .liveStatus
                    }
                }

                // Wake Control Section
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Label("保持唤醒", systemImage: "bolt.shield.fill")
                            .font(.system(size: 15, weight: .semibold))
                        Spacer()
                        Text(model.keepSystemAwake ? "锁定期间生效，解锁自动恢复" : "沿用系统休眠设置")
                            .font(.system(size: 11))
                            .foregroundColor(.secondary)
                    }

                    Toggle(isOn: $model.keepSystemAwake) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("保持后台运行")
                                .font(.system(size: 13, weight: .medium))
                            Text("阻止 Mac 闲置休眠，确保后台构建与 AI 代理不断档。")
                                .font(.system(size: 11))
                                .foregroundColor(.secondary)
                        }
                    }

                    Divider()

                    Toggle(isOn: $model.keepDisplayAwake) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("保持屏幕常亮")
                                .font(.system(size: 13, weight: .medium))
                            Text("阻止显示器自动熄灭，方便远处随时扫一眼任务进度。")
                                .font(.system(size: 11))
                                .foregroundColor(.secondary)
                        }
                    }
                    .disabled(!model.keepSystemAwake)
                }
                .padding(18)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(Color.primary.opacity(0.08), lineWidth: 1)
                )
            }
            .padding(24)
        }
    }
}

struct QuickCard: View {
    let icon: String
    let iconColor: Color
    let title: String
    let subtitle: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 18))
                    .foregroundColor(iconColor)
                    .frame(width: 36, height: 36)
                    .background(iconColor.opacity(0.14), in: RoundedRectangle(cornerRadius: 10, style: .continuous))

                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.primary)
                    Text(subtitle)
                        .font(.system(size: 11))
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundColor(.secondary)
            }
            .padding(14)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(Color.primary.opacity(0.08), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
    }
}

struct MiniLockPreviewCard: View {
    @ObservedObject var model: AppModel

    var body: some View {
        ZStack {
            // Simulated desktop grid behind transparent/frosted themes
            if !model.theme.isWallpaper {
                LinearGradient(
                    colors: [Color.blue.opacity(0.45), Color.purple.opacity(0.4), Color.teal.opacity(0.45)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                VStack(spacing: 6) {
                    RoundedRectangle(cornerRadius: 4).fill(.white.opacity(0.25)).frame(width: 120, height: 8)
                    RoundedRectangle(cornerRadius: 4).fill(.white.opacity(0.18)).frame(width: 90, height: 8)
                }
            }

            ThemeBackdropView(
                theme: model.theme,
                frostedIntensity: model.frostedIntensity,
                transparencyLevel: model.transparencyLevel,
                animated: model.enableLockAnimations
            )

            VStack(spacing: 6) {
                if !model.minimalLockMode {
                    Text("18:30")
                        .font(.system(size: 26, weight: .thin, design: .rounded))
                        .foregroundColor(.white)
                    if model.showLiveStatusOnLock {
                        HStack(spacing: 4) {
                            Circle().fill(.cyan).frame(width: 5, height: 5)
                            Text("Codex · 运行中")
                                .font(.system(size: 9, weight: .medium))
                                .foregroundColor(.white.opacity(0.9))
                        }
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color.white.opacity(0.15), in: Capsule())
                    }
                    RoundedRectangle(cornerRadius: 6)
                        .fill(Color.white.opacity(0.2))
                        .frame(width: 110, height: 18)
                } else {
                    Spacer()
                    HStack {
                        Spacer()
                        RoundedRectangle(cornerRadius: 6)
                            .fill(Color.white.opacity(0.26))
                            .frame(width: 82, height: 16)
                            .padding(10)
                    }
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color.white.opacity(0.2), lineWidth: 1)
        )
        .shadow(color: .black.opacity(0.2), radius: 8, y: 4)
    }
}

struct AppearancePageView: View {
    @ObservedObject var model: AppModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("锁屏外观")
                            .font(.system(size: 20, weight: .bold))
                        Text("从完全遮蔽隐私的壁纸到透明监看桌面进度，自由切换。")
                            .font(.system(size: 12))
                            .foregroundColor(.secondary)
                    }
                    Spacer()
                    Button {
                        model.startLockPreview()
                    } label: {
                        Label("全屏预览", systemImage: "arrow.up.left.and.arrow.down.right")
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.indigo)
                }

                // Theme Grid
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                    ForEach(LockTheme.allCases) { item in
                        Button {
                            model.theme = item
                        } label: {
                            VStack(alignment: .leading, spacing: 8) {
                                ThemeBackdropView(
                                    theme: item,
                                    frostedIntensity: model.frostedIntensity,
                                    transparencyLevel: model.transparencyLevel,
                                    animated: model.enableLockAnimations && model.theme == item
                                )
                                .frame(height: 76)
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .stroke(model.theme == item ? Color.cyan : Color.white.opacity(0.15), lineWidth: model.theme == item ? 2.5 : 1)
                                )

                                HStack {
                                    Text(item.displayName)
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundColor(.primary)
                                    Spacer()
                                    if model.theme == item {
                                        Image(systemName: "checkmark.circle.fill")
                                            .foregroundColor(.cyan)
                                            .font(.system(size: 13))
                                    }
                                }
                                Text(item.subtitle)
                                    .font(.system(size: 10))
                                    .foregroundColor(.secondary)
                                    .lineLimit(2)
                            }
                            .padding(10)
                            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }

                // Sliders for Frosted / Transparent
                if model.theme == .frosted {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("磨砂模糊强度")
                                .font(.system(size: 13, weight: .semibold))
                            Spacer()
                            Text("\(Int(model.frostedIntensity))%")
                                .font(.system(size: 12, design: .monospaced))
                                .foregroundColor(.secondary)
                        }
                        Slider(value: $model.frostedIntensity, in: 15...100, step: 5)
                        Text("数值越高，磨砂模糊越深，旁人越看不清桌面上的代码与文字。")
                            .font(.system(size: 11))
                            .foregroundColor(.secondary)
                    }
                    .padding(16)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }

                if model.theme == .transparent {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("桌面透明度")
                                .font(.system(size: 13, weight: .semibold))
                            Spacer()
                            Text("\(Int(model.transparencyLevel))%")
                                .font(.system(size: 12, design: .monospaced))
                                .foregroundColor(.secondary)
                        }
                        Slider(value: $model.transparencyLevel, in: 0...100, step: 5)
                        Text("数值越高，桌面越清晰；调到 100% 时桌面几乎完全透出，同时键鼠保持锁定。")
                            .font(.system(size: 11))
                            .foregroundColor(.secondary)
                    }
                    .padding(16)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }

                // Lock Content Options
                VStack(alignment: .leading, spacing: 14) {
                    Text("锁屏显示内容")
                        .font(.system(size: 14, weight: .semibold))

                    Toggle(isOn: $model.showLiveStatusOnLock) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("在锁屏展示 AI 编程进度")
                                .font(.system(size: 13, weight: .medium))
                            Text("实时显示运行中、等待审批与已完成的任务胶囊。")
                                .font(.system(size: 11))
                                .foregroundColor(.secondary)
                        }
                    }

                    Divider()

                    Toggle(isOn: $model.minimalLockMode) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("简洁锁屏模式")
                                .font(.system(size: 13, weight: .medium))
                            Text("隐藏居中大时钟，仅在右下角保留轻量解锁输入框，适合透明看进度。")
                                .font(.system(size: 11))
                                .foregroundColor(.secondary)
                        }
                    }

                    Divider()

                    Toggle(isOn: $model.enableLockAnimations) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("流畅动态光效（Apple 极简风）")
                                .font(.system(size: 13, weight: .medium))
                            Text("为锁屏背景增加柔和流动光晕、呼吸状态灯与解锁弹性过渡动画。")
                                .font(.system(size: 11))
                                .foregroundColor(.secondary)
                        }
                    }
                }
                .padding(16)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .padding(24)
        }
    }
}
