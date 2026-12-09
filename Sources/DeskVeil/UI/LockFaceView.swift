import SwiftUI
import AppKit
import LocalAuthentication
import LocalAuthenticationEmbeddedUI
import DeskVeilShared

/// Embeds macOS `LAAuthenticationView` so resting a finger on Touch ID unlocks immediately
/// without needing to click a button or open a separate modal system prompt.
struct EmbeddedTouchIDHostView: NSViewRepresentable {
    var isActive: Bool
    var retryToken: Int
    var onSuccess: () -> Void
    var onError: (String) -> Void

    final class Coordinator {
        var context: LAContext?
        var lastToken: Int = -1
        var isEvaluating = false

        func invalidate() {
            context?.invalidate()
            context = nil
            isEvaluating = false
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeNSView(context: Context) -> NSView {
        let container = NSView(frame: NSRect(x: 0, y: 0, width: 32, height: 32))
        if isActive {
            armTouchID(in: container, coordinator: context.coordinator)
        }
        return container
    }

    func updateNSView(_ nsView: NSView, context: Context) {
        if !isActive {
            context.coordinator.invalidate()
            nsView.subviews.forEach { $0.removeFromSuperview() }
            return
        }
        if context.coordinator.lastToken != retryToken || !context.coordinator.isEvaluating {
            armTouchID(in: nsView, coordinator: context.coordinator)
        }
    }

    static func dismantleNSView(_ nsView: NSView, coordinator: Coordinator) {
        coordinator.invalidate()
    }

    private func armTouchID(in container: NSView, coordinator: Coordinator) {
        coordinator.invalidate()
        coordinator.lastToken = retryToken

        let laContext = LAContext()
        laContext.localizedFallbackTitle = "使用应用密码"
        var err: NSError?
        guard laContext.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &err) else {
            return
        }

        let authView = LAAuthenticationView(context: laContext, controlSize: .small)
        authView.translatesAutoresizingMaskIntoConstraints = false
        container.subviews.forEach { $0.removeFromSuperview() }
        container.addSubview(authView)
        NSLayoutConstraint.activate([
            authView.centerXAnchor.constraint(equalTo: container.centerXAnchor),
            authView.centerYAnchor.constraint(equalTo: container.centerYAnchor)
        ])

        coordinator.context = laContext
        coordinator.isEvaluating = true

        // Slight delay ensures the LAAuthenticationView is attached to the key window before evaluating
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
            guard coordinator.context === laContext else { return }
            laContext.evaluatePolicy(
                .deviceOwnerAuthenticationWithBiometrics,
                localizedReason: "轻触 Touch ID 解锁静幕"
            ) { success, evalError in
                DispatchQueue.main.async {
                    guard coordinator.context === laContext else { return }
                    coordinator.isEvaluating = false
                    if success {
                        onSuccess()
                    } else if let laErr = evalError as? LAError {
                        switch laErr.code {
                        case .appCancel, .systemCancel, .userCancel, .userFallback:
                            break
                        case .authenticationFailed:
                            onError("指纹未匹配，请重试或输入密码")
                        default:
                            onError(laErr.localizedDescription)
                        }
                    }
                }
            }
        }
    }
}

struct VisualEffectBackdrop: NSViewRepresentable {
    var material: NSVisualEffectView.Material
    var blendingMode: NSVisualEffectView.BlendingMode = .behindWindow
    var state: NSVisualEffectView.State = .active

    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = material
        view.blendingMode = blendingMode
        view.state = state
        return view
    }

    func updateNSView(_ nsView: NSVisualEffectView, context: Context) {
        nsView.material = material
        nsView.blendingMode = blendingMode
        nsView.state = state
    }
}

struct ThemeBackdropView: View {
    let theme: LockTheme
    let frostedIntensity: Double
    let transparencyLevel: Double
    var animated: Bool = true

    var body: some View {
        ZStack {
            baseLayer

            if animated {
                TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
                    let t = timeline.date.timeIntervalSinceReferenceDate
                    ambientAnimationLayer(time: t)
                }
            }
        }
    }

    @ViewBuilder
    private var baseLayer: some View {
        switch theme {
        case .frosted:
            VisualEffectBackdrop(material: .hudWindow)
                .opacity(max(0.18, frostedIntensity / 100.0))
            Color.black.opacity(0.12 + (frostedIntensity / 100.0) * 0.42)

        case .transparent:
            let darkness = max(0.03, (100.0 - transparencyLevel) / 100.0 * 0.88)
            Color.black.opacity(darkness)

        case .aurora:
            LinearGradient(
                colors: [
                    Color(red: 0.03, green: 0.05, blue: 0.13),
                    Color(red: 0.06, green: 0.13, blue: 0.24),
                    Color(red: 0.03, green: 0.09, blue: 0.15)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

        case .obsidian:
            LinearGradient(
                colors: [
                    Color(red: 0.04, green: 0.04, blue: 0.06),
                    Color(red: 0.08, green: 0.09, blue: 0.12)
                ],
                startPoint: .top,
                endPoint: .bottom
            )

        case .amberDusk:
            LinearGradient(
                colors: [
                    Color(red: 0.10, green: 0.05, blue: 0.07),
                    Color(red: 0.22, green: 0.11, blue: 0.09),
                    Color(red: 0.08, green: 0.06, blue: 0.12)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

        case .celadon:
            LinearGradient(
                colors: [
                    Color(red: 0.03, green: 0.10, blue: 0.11),
                    Color(red: 0.06, green: 0.19, blue: 0.18),
                    Color(red: 0.03, green: 0.08, blue: 0.11)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
    }

    private func ambientAnimationLayer(time t: TimeInterval) -> some View {
        Canvas { context, size in
            let w = size.width
            let h = size.height
            let minDim = min(w, h)

            switch theme {
            case .aurora:
                // Slow, silky Apple-style aurora orbs drifting across twilight sky
                drawOrb(
                    in: &context,
                    center: CGPoint(x: w * (0.28 + 0.16 * sin(t * 0.18)), y: h * (0.26 + 0.10 * cos(t * 0.14))),
                    radius: minDim * 0.62,
                    color: Color(red: 0.18, green: 0.72, blue: 0.88).opacity(0.26)
                )
                drawOrb(
                    in: &context,
                    center: CGPoint(x: w * (0.74 + 0.14 * cos(t * 0.15)), y: h * (0.62 + 0.12 * sin(t * 0.12))),
                    radius: minDim * 0.68,
                    color: Color(red: 0.36, green: 0.28, blue: 0.92).opacity(0.24)
                )
                drawOrb(
                    in: &context,
                    center: CGPoint(x: w * (0.50 + 0.20 * sin(t * 0.11 + 1.4)), y: h * (0.38 + 0.14 * cos(t * 0.16))),
                    radius: minDim * 0.50,
                    color: Color(red: 0.16, green: 0.86, blue: 0.72).opacity(0.16)
                )

            case .obsidian:
                // Minimalist rotating lunar horizon glow + subtle ambient shimmer
                let angle = t * 0.12
                drawOrb(
                    in: &context,
                    center: CGPoint(x: w * 0.5 + cos(angle) * w * 0.22, y: h * 0.42 + sin(angle) * h * 0.14),
                    radius: minDim * 0.58,
                    color: Color.white.opacity(0.075)
                )
                drawOrb(
                    in: &context,
                    center: CGPoint(x: w * 0.5 - cos(angle * 0.7) * w * 0.25, y: h * 0.65),
                    radius: minDim * 0.48,
                    color: Color(red: 0.42, green: 0.52, blue: 0.82).opacity(0.11)
                )

            case .amberDusk:
                // Warm golden-hour atmospheric drift
                drawOrb(
                    in: &context,
                    center: CGPoint(x: w * (0.52 + 0.18 * sin(t * 0.16)), y: h * (0.28 + 0.08 * cos(t * 0.13))),
                    radius: minDim * 0.64,
                    color: Color(red: 0.98, green: 0.58, blue: 0.26).opacity(0.28)
                )
                drawOrb(
                    in: &context,
                    center: CGPoint(x: w * (0.26 + 0.12 * cos(t * 0.14)), y: h * (0.72 + 0.09 * sin(t * 0.11))),
                    radius: minDim * 0.55,
                    color: Color(red: 0.86, green: 0.34, blue: 0.48).opacity(0.20)
                )

            case .celadon:
                // Calm jade caustic light ripples
                drawOrb(
                    in: &context,
                    center: CGPoint(x: w * (0.34 + 0.15 * sin(t * 0.17)), y: h * (0.64 + 0.12 * cos(t * 0.14))),
                    radius: minDim * 0.60,
                    color: Color(red: 0.28, green: 0.86, blue: 0.70).opacity(0.22)
                )
                drawOrb(
                    in: &context,
                    center: CGPoint(x: w * (0.72 + 0.13 * cos(t * 0.13)), y: h * (0.28 + 0.10 * sin(t * 0.15))),
                    radius: minDim * 0.54,
                    color: Color(red: 0.22, green: 0.62, blue: 0.78).opacity(0.19)
                )

            case .frosted:
                // Subtle specular glass sheen sweeping gently across frosted surface
                let phase = 0.5 + 0.45 * sin(t * 0.22)
                drawOrb(
                    in: &context,
                    center: CGPoint(x: w * phase, y: h * (0.24 + 0.12 * cos(t * 0.16))),
                    radius: minDim * 0.55,
                    color: Color.white.opacity(0.08)
                )
                drawOrb(
                    in: &context,
                    center: CGPoint(x: w * (1.0 - phase), y: h * 0.78),
                    radius: minDim * 0.48,
                    color: Color.cyan.opacity(0.06)
                )

            case .transparent:
                // Ultra-minimal edge breathing luminance so desktop remains crystal clear
                let breath = 0.035 + 0.025 * (0.5 + 0.5 * sin(t * 0.45))
                drawOrb(
                    in: &context,
                    center: CGPoint(x: w * 0.5, y: h * 0.05),
                    radius: minDim * 0.5,
                    color: Color.cyan.opacity(breath)
                )
            }
        }
        .allowsHitTesting(false)
    }

    private func drawOrb(in context: inout GraphicsContext, center: CGPoint, radius: CGFloat, color: Color) {
        let rect = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
        let gradient = Gradient(colors: [color, color.opacity(0.32), .clear])
        context.fill(
            Path(ellipseIn: rect),
            with: .radialGradient(gradient, center: center, startRadius: 0, endRadius: radius)
        )
    }
}

struct ShakeEffect: GeometryEffect {
    var animatableData: CGFloat

    func effectValue(size: CGSize) -> ProjectionTransform {
        let offset = sin(animatableData * .pi * 4) * 10
        return ProjectionTransform(CGAffineTransform(translationX: offset, y: 0))
    }
}

/// Isolated clock header so per-second ticks never re-render the password input field.
struct LockClockHeaderView: View {
    let isPreview: Bool
    let animated: Bool
    @State private var pulse = false

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1.0)) { context in
            let now = context.date
            VStack(spacing: 8) {
                Text(timeString(now))
                    .font(.system(size: 78, weight: .ultraLight, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(.white)
                    .shadow(color: .black.opacity(0.32), radius: 16, y: 4)

                Text(dateString(now))
                    .font(.system(size: 16, weight: .medium))
                    .foregroundColor(.white.opacity(0.84))

                HStack(spacing: 7) {
                    Circle()
                        .fill(Color.cyan)
                        .frame(width: 6, height: 6)
                        .scaleEffect(animated && pulse ? 1.35 : 0.9)
                        .opacity(animated && pulse ? 1.0 : 0.55)
                        .shadow(color: .cyan.opacity(0.8), radius: 4)
                    Text(isPreview ? "静幕 · 预览模式" : "桌面已锁定 · 后台任务照常运行")
                        .font(.system(size: 12, weight: .medium))
                }
                .foregroundColor(.white.opacity(0.82))
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .background(.ultraThinMaterial, in: Capsule())
                .overlay(Capsule().stroke(Color.white.opacity(0.18), lineWidth: 1))
                .padding(.top, 4)
            }
        }
        .onAppear {
            if animated {
                withAnimation(.easeInOut(duration: 2.2).repeatForever(autoreverses: true)) {
                    pulse = true
                }
            }
        }
    }

    private func timeString(_ date: Date) -> String {
        let fmt = DateFormatter()
        fmt.dateFormat = "HH:mm"
        return fmt.string(from: date)
    }

    private func dateString(_ date: Date) -> String {
        let fmt = DateFormatter()
        fmt.locale = Locale(identifier: "zh_CN")
        fmt.dateFormat = "M月d日 EEEE"
        return fmt.string(from: date)
    }
}

struct WindowPrivacyOverlayView: View {
    @ObservedObject var monitor: WindowPrivacyMonitor
    let mode: WindowFilterMode
    let blacklistAction: BlacklistAction
    let maskStyle: WindowMaskStyle
    let screenCGFrame: CGRect

    var body: some View {
        if mode == .off {
            EmptyView()
        } else if mode == .blacklist {
            if blacklistAction == .hideApps {
                EmptyView()
            } else {
                smartBlacklistOverlay
            }
        } else {
            whitelistOverlay
        }
    }

    private var maskColor: Color {
        maskStyle == .solidBlack ? Color.black : Color(red: 0.04, green: 0.05, blue: 0.08).opacity(0.96)
    }

    /// Z-order aware blacklist mask:
    /// Draws back-to-front so non-blacklisted windows in front (e.g. Codex) punch out cleanly
    /// and are NEVER obscured by a blacklisted window sitting behind them (e.g. WPS).
    private var smartBlacklistOverlay: some View {
        Canvas { context, size in
            for win in monitor.windows.reversed() {
                guard let rect = WindowPrivacyMonitor.localRect(of: win.cgBounds, in: screenCGFrame) else {
                    continue
                }
                let path = Path(roundedRect: rect, cornerRadius: 10)
                if win.isMatchedByList {
                    context.blendMode = .normal
                    context.fill(path, with: .color(maskColor))
                } else {
                    context.blendMode = .destinationOut
                    context.fill(path, with: .color(.black))
                }
            }
        }
        .frame(width: screenCGFrame.width, height: screenCGFrame.height)
        .allowsHitTesting(false)
    }

    private var whitelistOverlay: some View {
        Canvas { context, size in
            // 1. Paint full-screen opaque mask first
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(maskColor))

            // 2. Painter's algorithm back-to-front:
            //    Whitelisted windows punch a transparent cutout; non-whitelisted windows
            //    above them paint the opaque mask right back over the overlap!
            for win in monitor.windows.reversed() {
                guard let rect = WindowPrivacyMonitor.localRect(of: win.cgBounds, in: screenCGFrame) else {
                    continue
                }
                let path = Path(roundedRect: rect, cornerRadius: 10)
                if win.isMatchedByList {
                    context.blendMode = .destinationOut
                    context.fill(path, with: .color(.black))
                } else {
                    context.blendMode = .normal
                    context.fill(path, with: .color(maskColor))
                }
            }
        }
        .frame(width: screenCGFrame.width, height: screenCGFrame.height)
        .allowsHitTesting(false)
    }
}

struct LockFaceView: View {
    @ObservedObject var model: AppModel
    @ObservedObject var liveMonitor: LiveStatusMonitor
    let isPreview: Bool
    let isPrimaryDisplay: Bool
    let screenCGFrame: CGRect

    @State private var passwordInput: String = ""
    @State private var errorMessage: String?
    @State private var isAuthenticatingTouchID: Bool = false
    @State private var touchIDRetryToken: Int = 0
    @State private var appeared: Bool = false
    @State private var shakeTrigger: CGFloat = 0

    init(model: AppModel, isPreview: Bool, isPrimaryDisplay: Bool, screenCGFrame: CGRect) {
        self.model = model
        self.liveMonitor = model.liveMonitor
        self.isPreview = isPreview
        self.isPrimaryDisplay = isPrimaryDisplay
        self.screenCGFrame = screenCGFrame
    }

    var body: some View {
        ZStack {
            ThemeBackdropView(
                theme: model.theme,
                frostedIntensity: model.frostedIntensity,
                transparencyLevel: model.transparencyLevel,
                animated: model.enableLockAnimations
            )
            .ignoresSafeArea()

            WindowPrivacyOverlayView(
                monitor: model.windowPrivacyMonitor,
                mode: model.windowFilterMode,
                blacklistAction: model.blacklistAction,
                maskStyle: model.windowMaskStyle,
                screenCGFrame: screenCGFrame
            )
            .ignoresSafeArea()

            Group {
                if model.minimalLockMode {
                    minimalLayout
                } else {
                    standardLayout
                }
            }
            .opacity(appeared ? 1 : 0)
            .scaleEffect(appeared ? 1.0 : 0.97)
            .offset(y: appeared ? 0 : 12)

            if isPreview && isPrimaryDisplay {
                VStack {
                    HStack(spacing: 12) {
                        Label("锁屏外观预览", systemImage: "eye.fill")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(.white)
                        Button("结束预览") {
                            model.endLockPreview()
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.cyan)
                        .controlSize(.small)
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(.ultraThinMaterial, in: Capsule())
                    .overlay(Capsule().stroke(Color.white.opacity(0.22), lineWidth: 1))
                    .padding(.top, 36)
                    Spacer()
                }
            }
        }
        .onAppear {
            if model.enableLockAnimations {
                withAnimation(.spring(response: 0.6, dampingFraction: 0.86)) {
                    appeared = true
                }
            } else {
                appeared = true
            }
        }
    }

    private var standardLayout: some View {
        VStack(spacing: 28) {
            Spacer()

            LockClockHeaderView(isPreview: isPreview, animated: model.enableLockAnimations)

            // Live AI Task Stack
            if model.showLiveStatusOnLock && !liveMonitor.displayedRecords.isEmpty {
                LockLiveStatusStackView(
                    records: liveMonitor.displayedRecords,
                    hideTitles: model.hideTaskTitlesPrivacyMode,
                    animated: model.enableLockAnimations
                )
            }

            // Unlock Card
            unlockBox
                .frame(width: 344)

            Spacer()
        }
        .padding(32)
    }

    private var minimalLayout: some View {
        VStack {
            HStack {
                if model.showLiveStatusOnLock && !liveMonitor.displayedRecords.isEmpty {
                    LockLiveStatusStackView(
                        records: liveMonitor.displayedRecords,
                        hideTitles: model.hideTaskTitlesPrivacyMode,
                        animated: model.enableLockAnimations
                    )
                    .padding(28)
                }
                Spacer()
            }
            Spacer()
            HStack {
                Spacer()
                unlockBox
                    .frame(width: 314)
                    .padding(32)
            }
        }
    }

    private var unlockBox: some View {
        VStack(spacing: 12) {
            HStack(spacing: 8) {
                NativeSecureField(
                    placeholder: isPreview ? "解锁密码输入框预览" : "输入应用密码解锁",
                    text: $passwordInput,
                    isDisabled: isPreview || model.cooldownSecondsRemaining > 0,
                    isLightOnDark: true,
                    autoFocus: !isPreview && isPrimaryDisplay,
                    onSubmit: handleSubmit
                )
                .frame(height: 22)

                if model.touchIDEnabled && model.touchIDAvailability.isUsable {
                    if !isPreview && isPrimaryDisplay {
                        EmbeddedTouchIDHostView(
                            isActive: model.isLocked && !isAuthenticatingTouchID,
                            retryToken: touchIDRetryToken,
                            onSuccess: {
                                model.unlockFromEmbeddedTouchID()
                            },
                            onError: { msg in
                                errorMessage = msg
                                // Re-arm embedded Touch ID automatically after brief pause
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                                    if model.isLocked {
                                        touchIDRetryToken += 1
                                    }
                                }
                            }
                        )
                        .frame(width: 30, height: 30)
                        .contentShape(Circle())
                        .onTapGesture {
                            triggerTouchID()
                        }
                        .help("直接轻触 Touch ID 解锁，或点击打开系统验证窗口")
                    } else {
                        Button {
                            triggerTouchID()
                        } label: {
                            Image(systemName: "touchid")
                                .font(.system(size: 18, weight: .medium))
                                .foregroundColor(.white.opacity(0.9))
                                .frame(width: 30, height: 30)
                                .background(Color.white.opacity(0.14), in: Circle())
                        }
                        .buttonStyle(.plain)
                        .disabled(isPreview)
                    }
                }

                Button {
                    handleSubmit()
                } label: {
                    Image(systemName: "arrow.right.circle.fill")
                        .font(.system(size: 22))
                        .foregroundColor(.white.opacity(0.92))
                }
                .buttonStyle(.plain)
                .disabled(isPreview || model.cooldownSecondsRemaining > 0)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .stroke(Color.white.opacity(0.26), lineWidth: 1)
            )
            .modifier(ShakeEffect(animatableData: shakeTrigger))

            if let errorMessage {
                Text(errorMessage)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(Color(red: 1.0, green: 0.62, blue: 0.58))
                    .multilineTextAlignment(.center)
            } else if model.cooldownSecondsRemaining > 0 {
                Text("错误次数过多，请在 \(model.cooldownSecondsRemaining) 秒后重试")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundColor(.orange)
            } else if !isPreview {
                Text(model.touchIDEnabled && model.touchIDAvailability.isUsable
                     ? "直接轻触 Touch ID 即可解锁，或输入应用密码后按回车"
                     : "输入应用密码后按回车解锁")
                    .font(.system(size: 11))
                    .foregroundColor(.white.opacity(0.65))
                    .multilineTextAlignment(.center)
            }
        }
    }

    private func handleSubmit() {
        guard !isPreview else { return }
        if passwordInput.isEmpty && model.touchIDEnabled && model.touchIDAvailability.isUsable {
            triggerTouchID()
            return
        }
        errorMessage = model.attemptUnlock(password: passwordInput)
        if errorMessage != nil {
            passwordInput = ""
            withAnimation(.default) {
                shakeTrigger += 1
            }
        }
    }

    private func triggerTouchID() {
        guard !isPreview, !isAuthenticatingTouchID else { return }
        isAuthenticatingTouchID = true
        errorMessage = nil
        Task {
            let err = await model.attemptTouchIDUnlock()
            await MainActor.run {
                isAuthenticatingTouchID = false
                if let err {
                    errorMessage = err
                }
            }
        }
    }
}

struct LockLiveStatusStackView: View {
    let records: [LiveStatusRecord]
    let hideTitles: Bool
    let animated: Bool
    @State private var pulse = false

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1.0)) { context in
            let now = context.date
            VStack(alignment: .leading, spacing: 8) {
                ForEach(records.prefix(4)) { record in
                    HStack(spacing: 10) {
                        ZStack {
                            if animated && (record.state == .running || record.state == .waiting) {
                                Circle()
                                    .fill(dotColor(for: record.state).opacity(0.35))
                                    .frame(width: 15, height: 15)
                                    .scaleEffect(pulse ? 1.25 : 0.7)
                                    .opacity(pulse ? 0.15 : 0.75)
                            }
                            Circle()
                                .fill(dotColor(for: record.state))
                                .frame(width: 8, height: 8)
                                .shadow(color: dotColor(for: record.state).opacity(0.8), radius: 4)
                        }
                        .frame(width: 15, height: 15)

                        Text(record.tool)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(.white)

                        Text(record.state.displayName)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(dotColor(for: record.state))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(dotColor(for: record.state).opacity(0.18), in: Capsule())

                        if !hideTitles {
                            Text(record.summary)
                                .font(.system(size: 12))
                                .foregroundColor(.white.opacity(0.85))
                                .lineLimit(1)
                        }

                        Spacer(minLength: 8)

                        Text(elapsedText(from: record.startedAt, to: now))
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundColor(.white.opacity(0.62))
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 9)
                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(Color.white.opacity(0.18), lineWidth: 1)
                    )
                }
                if records.count > 4 {
                    Text("还有 \(records.count - 4) 项进行中的 AI 任务")
                        .font(.system(size: 11))
                        .foregroundColor(.white.opacity(0.68))
                        .padding(.leading, 8)
                }
            }
            .frame(maxWidth: 460)
        }
        .onAppear {
            if animated {
                withAnimation(.easeInOut(duration: 1.5).repeatForever(autoreverses: true)) {
                    pulse = true
                }
            }
        }
    }

    private func dotColor(for state: LiveTaskState) -> Color {
        switch state {
        case .running: return .cyan
        case .waiting: return .orange
        case .done: return .green
        case .failed: return .red
        }
    }

    private func elapsedText(from start: Date, to end: Date) -> String {
        let secs = max(0, Int(end.timeIntervalSince(start)))
        if secs < 60 { return "\(secs)s" }
        let mins = secs / 60
        let rem = secs % 60
        return String(format: "%d:%02d", mins, rem)
    }
}
