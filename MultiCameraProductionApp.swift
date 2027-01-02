import SwiftUI
import AVKit
import AVFoundation
import UIKit
import UniformTypeIdentifiers
import LinkPresentation

@main
struct MultiCameraProductionApp: App {
    var body: some Scene {
        WindowGroup {
            IOSApplicationRootView()
        }
    }
}

private struct IOSApplicationRootView: View {
    @State private var showingMasterProduction = false

    var body: some View {
        ProductionLauncherView {
            showingMasterProduction = true
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(StudioLaunchPalette.background.ignoresSafeArea())
        .fullScreenCover(isPresented: $showingMasterProduction) {
            IOSHubRoleView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.black.ignoresSafeArea())
                .ignoresSafeArea()
        }
    }
}

private struct ProductionLauncherView: View {
    private let onStartMasterProduction: () -> Void

    init(onStartMasterProduction: @escaping () -> Void) {
        self.onStartMasterProduction = onStartMasterProduction
    }

    var body: some View {
        NavigationView {
            ScrollView {
                VStack(spacing: 0) {
                    HStack(spacing: 10) {
                        Image("AppLogo")
                            .resizable()
                            .scaledToFit()
                            .frame(width: 36, height: 36)
                            .clipShape(RoundedRectangle(cornerRadius: 9))
                            .accessibilityLabel("SMSTUDIO logo")
                        VStack(alignment: .leading, spacing: 2) {
                            Text("SMSTUDIO")
                                .font(.system(size: 16, weight: .bold))
                                .foregroundColor(StudioLaunchPalette.text)
                            Text("Your Studio. Everywhere.")
                                .font(.system(size: 10))
                                .foregroundColor(StudioLaunchPalette.muted)
                        }
                        Spacer()
                        NavigationLink(destination: IOSStudioSettingsView()) {
                            Text("Settings")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(StudioLaunchPalette.text)
                                .frame(width: 86, height: 42)
                                .background(StudioLaunchPalette.panel)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12)
                                        .stroke(StudioLaunchPalette.border, lineWidth: 1)
                                )
                        }
                    }
                    .padding(.top, 12)
                    .padding(.bottom, 30)

                    VStack(alignment: .leading, spacing: 0) {
                        Text("MOBILE PRODUCTION WORKSPACE")
                            .font(.system(size: 10, weight: .semibold))
                            .tracking(1.2)
                            .foregroundColor(StudioLaunchPalette.muted)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(StudioLaunchPalette.panel)
                            .clipShape(Capsule())
                            .overlay(Capsule().stroke(StudioLaunchPalette.border, lineWidth: 1))
                            .padding(.bottom, 18)

                        Text("Start your\nproduction")
                            .font(.system(size: 32, weight: .bold))
                            .foregroundColor(StudioLaunchPalette.text)
                            .fixedSize(horizontal: false, vertical: true)

                        Text("Choose how you want to join. Your production space is ready when you are.")
                            .font(.system(size: 14))
                            .foregroundColor(StudioLaunchPalette.muted)
                            .padding(.top, 12)
                            .padding(.bottom, 24)

                        launchAction(
                            title: "Master Production",
                            subtitle: "Control the production",
                            fill: StudioLaunchPalette.blue,
                            border: StudioLaunchPalette.blue
                        ) {
                            onStartMasterProduction()
                        }
                        launchLink(
                            title: "Remote Camera",
                            subtitle: "Join as a camera source",
                            destination: RemoteCameraNodeView()
                        )
                        .padding(.top, 10)
                        launchLink(
                            title: "Photography",
                            subtitle: "Capture and design event photos",
                            destination: IOSPhotographyView(),
                            fill: StudioLaunchPalette.photography,
                            border: StudioLaunchPalette.photography
                        )
                        .padding(.top, 10)

                        Text("Preview and switch paired camera feeds, create branded event photos, or start production to record and stream your program.")
                            .font(.system(size: 11))
                            .foregroundColor(StudioLaunchPalette.muted)
                            .padding(.top, 20)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    Spacer(minLength: 28)
                    Text("SMSTUDIO  ·  MULTI-CAMERA STUDIO")
                        .font(.system(size: 10, weight: .medium))
                        .tracking(0.8)
                        .foregroundColor(StudioLaunchPalette.muted)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 14)
                        .padding(.bottom, 12)
                }
                .padding(.horizontal, 22)
                .frame(maxWidth: .infinity)
            }
            .background(StudioLaunchPalette.background.ignoresSafeArea())
            .navigationBarHidden(true)
        }
        .navigationViewStyle(.stack)
        .statusBarHidden()
        .preferredColorScheme(.dark)
    }

    private func launchLink<Destination: View>(
        title: String,
        subtitle: String,
        destination: Destination,
        fill: Color = StudioLaunchPalette.panel,
        border: Color = StudioLaunchPalette.border
    ) -> some View {
        NavigationLink(destination: destination) {
            launchLabel(title: title, subtitle: subtitle, fill: fill, border: border)
        }
        .buttonStyle(.plain)
    }

    private func launchAction(
        title: String,
        subtitle: String,
        fill: Color,
        border: Color,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            launchLabel(title: title, subtitle: subtitle, fill: fill, border: border)
        }
        .buttonStyle(.plain)
    }

    private func launchLabel(
        title: String,
        subtitle: String,
        fill: Color,
        border: Color
    ) -> some View {
        HStack(spacing: 4) {
            Text(title)
                .font(.system(size: 11, weight: .bold))
            Text("· \(subtitle)")
                .font(.system(size: 11))
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Spacer(minLength: 0)
        }
        .foregroundColor(StudioLaunchPalette.text)
        .padding(.horizontal, 14)
        .frame(maxWidth: .infinity, minHeight: 58, alignment: .leading)
        .background(fill)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(border, lineWidth: 1)
        )
    }
}

private enum StudioLaunchPalette {
    static let background = Color(red: 0.031, green: 0.043, blue: 0.071)
    static let panel = Color(red: 0.082, green: 0.106, blue: 0.153)
    static let border = Color(red: 0.161, green: 0.196, blue: 0.267)
    static let text = Color(red: 0.961, green: 0.969, blue: 0.984)
    static let muted = Color(red: 0.604, green: 0.651, blue: 0.722)
    static let blue = Color(red: 0.141, green: 0.388, blue: 0.922)
    static let cyan = Color(red: 0.412, green: 0.714, blue: 1)
    static let photography = Color(red: 0.298, green: 0.506, blue: 0.596)
}

private struct IOSStudioSettingsView: View {
    @StateObject private var accountManager = StudioAccountManager()
    @StateObject private var productionSettings = ProductionSettingsManager()
    @StateObject private var productionAudio = MasterProductionAudio()
    @StateObject private var productionAI = ProductionAIManager()
    @StateObject private var publishingManager = ProgramPublishingManager()
    @Environment(\.dismiss) private var dismiss
    @State private var loginEmail = ""
    @State private var loginPassword = ""
    @State private var feedbackMessage = ""
    @State private var destinationName = ""
    @State private var destinationServerURL = ""
    @State private var destinationStreamKey = ""

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Settings")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundColor(StudioLaunchPalette.text)
                    .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
                Button("Done") { dismiss() }
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(StudioLaunchPalette.text)
                    .frame(width: 68, height: 44)
                    .background(StudioLaunchPalette.panel)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(StudioLaunchPalette.border, lineWidth: 1)
                    )
            }
            .padding(.vertical, 8)

            ScrollView {
                VStack(spacing: 10) {
                    settingsCard("About SMStudio") {
                        Text("Sinteki Multicam Studio")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(StudioLaunchPalette.text)
                        Text("Built for live production and remote cameras.")
                            .font(.system(size: 12))
                            .foregroundColor(StudioLaunchPalette.muted)
                    }

                    settingsCard("Feedback & suggestions") {
                        Text("Share an idea or report an issue with SMStudio.")
                            .font(.system(size: 12))
                            .foregroundColor(StudioLaunchPalette.muted)
                        TextField("Your feedback", text: $feedbackMessage)
                            .textFieldStyle(.roundedBorder)
                        settingsButton("Send feedback", primary: true) {
                            accountManager.submitFeedback(
                                category: "ios",
                                email: loginEmail,
                                message: feedbackMessage
                            )
                        }
                        .disabled(feedbackMessage.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        if let error = accountManager.errorMessage {
                            settingsMessage(error, color: .red)
                        }
                    }

                    settingsCard("Subscriptions & payments") {
                        Text(accountManager.status)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(StudioLaunchPalette.text)
                        if let email = accountManager.account?.email {
                            Text(email)
                                .font(.system(size: 12))
                                .foregroundColor(StudioLaunchPalette.muted)
                            Text(accountManager.entitlements.hasPremium
                                 ? "Premium or trial active"
                                 : "Free account")
                                .font(.system(size: 11))
                                .foregroundColor(StudioLaunchPalette.muted)
                            settingsButton("Refresh account status") {
                                accountManager.refreshSession()
                            }
                            settingsButton("Sign out") {
                                accountManager.logout()
                            }
                        } else {
                            TextField("Email", text: $loginEmail)
                                .textContentType(.emailAddress)
                                .keyboardType(.emailAddress)
                                .textFieldStyle(.roundedBorder)
                            SecureField("Password", text: $loginPassword)
                                .textContentType(.password)
                                .textFieldStyle(.roundedBorder)
                            settingsButton("Sign in", primary: true) {
                                accountManager.login(email: loginEmail, password: loginPassword)
                            }
                        }
                        settingsButton("Subscription options") {
                            accountManager.loadPlans()
                        }
                        ForEach(accountManager.plans) { plan in
                            HStack {
                                Text(plan.name)
                                    .font(.system(size: 12))
                                    .foregroundColor(StudioLaunchPalette.text)
                                Spacer()
                                Button("Subscribe") {
                                    accountManager.createCheckout(plan: plan) { url in
                                        guard let url else { return }
                                        UIApplication.shared.open(url, options: [:]) { opened in
                                            if !opened {
                                                accountManager.checkoutLaunchFailed(
                                                    "Unable to open the secure checkout page."
                                                )
                                            }
                                        }
                                    }
                                }
                                .buttonStyle(.bordered)
                                .tint(StudioLaunchPalette.cyan)
                                .disabled(accountManager.checkoutPending)
                            }
                        }
                        if let checkoutStatus = accountManager.checkoutStatus {
                            settingsMessage(checkoutStatus)
                        }
                        if let error = accountManager.errorMessage {
                            settingsMessage(error, color: .red)
                        }
                    }

                    settingsCard("Production") {
                        Text("Video format applies to the program, recordings, and streaming.")
                            .font(.system(size: 11))
                            .foregroundColor(StudioLaunchPalette.muted)
                        Picker("Resolution", selection: Binding(
                            get: {
                                "\(productionSettings.preferences.resolutionWidth)x\(productionSettings.preferences.resolutionHeight)"
                            },
                            set: { value in
                                productionSettings.preferences.resolutionWidth =
                                    value == "1280x720" ? 1280 : 1920
                                productionSettings.preferences.resolutionHeight =
                                    value == "1280x720" ? 720 : 1080
                            }
                        )) {
                            Text("720p").tag("1280x720")
                            Text("1080p").tag("1920x1080")
                        }
                        .pickerStyle(.segmented)
                        Stepper(
                            "Frame rate: \(productionSettings.preferences.frameRate) fps",
                            value: $productionSettings.preferences.frameRate,
                            in: 24...30
                        )
                        Toggle(
                            "Local camera mirror",
                            isOn: $productionSettings.preferences.localMirrorEnabled
                        )
                        Toggle(
                            "Graphics by default",
                            isOn: $productionSettings.preferences.graphicsEnabled
                        )
                        Toggle(
                            "Camera autopilot",
                            isOn: $productionSettings.preferences.autopilotEnabled
                        )
                        Toggle(
                            "Monitor audio",
                            isOn: $productionSettings.preferences.monitorAudioEnabled
                        )
                        settingsButton("Save settings", primary: true) {
                            productionSettings.save()
                        }
                        settingsButton("Reset to defaults") {
                            productionSettings.reset()
                        }
                        if let error = productionSettings.errorMessage {
                            settingsMessage(error, color: .red)
                        }
                    }

                    settingsCard("Video recording") {
                        Text("Production recordings, livestreams, and manual clips share one H.264 video and AAC audio encoder. This avoids duplicate encoding; local recordings use the current production audio mix and are saved as MP4.")
                            .font(.system(size: 11))
                            .foregroundColor(StudioLaunchPalette.muted)
                    }

                    settingsCard("Microphone audio") {
                        Text("Noise reduction is applied to the shared production microphone signal before it reaches recording, clips, and live audio consumers.")
                            .font(.system(size: 11))
                            .foregroundColor(StudioLaunchPalette.muted)
                        Toggle("Noise reduction", isOn: $productionAudio.noiseReductionEnabled)
                        Picker("Suppression backend", selection: $productionAudio.noiseSuppressionMode) {
                            ForEach(AudioNoiseSuppressionMode.allCases) { mode in
                                Text(mode.title).tag(mode)
                            }
                        }
                        .pickerStyle(.menu)
                        .disabled(!productionAudio.noiseReductionEnabled)
                        Toggle("Limiter", isOn: $productionAudio.limiterEnabled)
                        Toggle("Noise gate", isOn: $productionAudio.noiseGateEnabled)
                        Toggle("Compressor", isOn: $productionAudio.compressorEnabled)
                        Text(productionAudio.noiseSuppressionStatus.message)
                            .font(.system(size: 10))
                            .foregroundColor(StudioLaunchPalette.muted)
                    }

                    settingsCard("AI production assistant") {
                        Text("When enabled, production audio is sent to the selected provider for live interpretation. This may use mobile data and incur provider charges.")
                            .font(.system(size: 11))
                            .foregroundColor(StudioLaunchPalette.muted)
                        Picker("AI assistant", selection: $productionAI.provider) {
                            ForEach(ProductionAIProvider.allCases) { provider in
                                Text(provider.title).tag(provider)
                            }
                        }
                        .pickerStyle(.menu)
                        if productionAI.provider != .off {
                            SecureField("Provider API key", text: $productionAI.apiKey)
                                .textFieldStyle(.roundedBorder)
                        }
                        Toggle("Analyze production audio", isOn: $productionAI.audioAnalysisEnabled)
                        Toggle("Allow Bible actions", isOn: $productionAI.allowsBibleActions)
                        Toggle("Allow clear actions", isOn: $productionAI.allowsClearActions)
                        Toggle("Allow sermon points", isOn: $productionAI.allowsSermonPoints)
                        Toggle("Allow camera autopilot", isOn: $productionAI.allowsAutocam)
                        HStack(spacing: 8) {
                            settingsButton("Start AI", primary: true) {
                                productionAI.start()
                            }
                            settingsButton("Stop AI") {
                                productionAI.stop()
                            }
                        }
                        settingsMessage(productionAI.status)
                        if let error = productionAI.errorMessage {
                            settingsMessage(error, color: .red)
                        }
                    }

                    settingsCard("Streaming destinations") {
                        Text("RTMP/RTMPS URLs and stream keys are stored securely on this device.")
                            .font(.system(size: 11))
                            .foregroundColor(StudioLaunchPalette.muted)
                        ForEach(publishingManager.destinations) { destination in
                            HStack {
                                Button(destination.name) {
                                    destinationName = destination.name
                                    destinationServerURL = destination.serverURL
                                    destinationStreamKey = ""
                                    publishingManager.selectedDestinationID = destination.id
                                }
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(StudioLaunchPalette.cyan)
                                .lineLimit(1)
                                Spacer(minLength: 6)
                                Button("Delete", role: .destructive) {
                                    do {
                                        try publishingManager.deleteDestination(destination)
                                    } catch {
                                        publishingManager.reportConfigurationError(error)
                                    }
                                }
                                .font(.system(size: 11, weight: .medium))
                            }
                            Text(destination.serverURL)
                                .font(.system(size: 10))
                                .foregroundColor(StudioLaunchPalette.muted)
                                .lineLimit(1)
                        }
                        TextField("Destination name", text: $destinationName)
                            .textContentType(.name)
                            .textFieldStyle(.roundedBorder)
                        TextField("RTMP or RTMPS server URL", text: $destinationServerURL)
                            .keyboardType(.URL)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .textFieldStyle(.roundedBorder)
                        SecureField("Stream key", text: $destinationStreamKey)
                            .textFieldStyle(.roundedBorder)
                        HStack(spacing: 8) {
                            settingsButton("Add destination") {
                                publishingManager.selectedDestinationID = nil
                                destinationName = ""
                                destinationServerURL = ""
                                destinationStreamKey = ""
                            }
                            settingsButton("Save credentials securely", primary: true) {
                                do {
                                    try publishingManager.saveDestination(
                                        name: destinationName,
                                        serverURL: destinationServerURL,
                                        streamKey: destinationStreamKey
                                    )
                                    destinationStreamKey = ""
                                } catch {
                                    publishingManager.reportConfigurationError(error)
                                }
                            }
                        }
                        if let error = publishingManager.errorMessage {
                            settingsMessage(error, color: .red)
                        }
                    }

                    settingsCard("Permissions & device") {
                        Text("Camera and microphone access are managed by iOS for production and remote camera.")
                            .font(.system(size: 12))
                            .foregroundColor(StudioLaunchPalette.muted)
                        settingsButton("Open device app settings") {
                            guard let url = URL(string: UIApplication.openSettingsURLString) else {
                                accountManager.reportConfigurationError("Unable to open device settings.")
                                return
                            }
                            UIApplication.shared.open(url)
                        }
                    }
                }
                .padding(.bottom, 16)
            }
        }
        .padding(.horizontal, 18)
        .padding(.top, 24)
        .background(StudioLaunchPalette.background.ignoresSafeArea())
        .navigationBarHidden(true)
        .preferredColorScheme(.dark)
        .onAppear {
            accountManager.restoreSession()
            publishingManager.maxDestinationCountProvider = {
                accountManager.entitlements.maxStreamingDestinations
            }
            publishingManager.selectedDestinationID = nil
        }
        .onDisappear { productionAI.stop() }
    }

    private func settingsCard<Content: View>(
        _ title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.system(size: 14, weight: .bold))
                .foregroundColor(StudioLaunchPalette.text)
                .padding(.bottom, 2)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(StudioLaunchPalette.panel)
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(StudioLaunchPalette.border, lineWidth: 1)
        )
    }

    private func settingsButton(
        _ title: String,
        primary: Bool = false,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundColor(StudioLaunchPalette.text)
                .frame(maxWidth: .infinity, minHeight: 40)
                .background(primary ? StudioLaunchPalette.blue : StudioLaunchPalette.panel)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(
                            primary ? StudioLaunchPalette.blue : StudioLaunchPalette.border,
                            lineWidth: 1
                        )
                )
        }
        .buttonStyle(.plain)
    }

    private func settingsMessage(_ value: String, color: Color = StudioLaunchPalette.muted) -> some View {
        Text(value)
            .font(.system(size: 10))
            .foregroundColor(color)
    }
}

private struct IOSPhotographyView: View {
    @StateObject private var accountManager: StudioAccountManager
    @StateObject private var photographyManager: PhotographyManager
    @Environment(\.dismiss) private var dismiss
    @State private var showingFilterPicker = false
    @State private var showingTemplateEditor = false
    @State private var showingGallery = false

    init() {
        let accountManager = StudioAccountManager()
        let photographyManager = PhotographyManager()
        photographyManager.hasPremiumProvider = { [weak accountManager] in
            accountManager?.entitlements.hasPremium ?? false
        }
        _accountManager = StateObject(wrappedValue: accountManager)
        _photographyManager = StateObject(wrappedValue: photographyManager)
    }

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                Color.black
                if accountManager.entitlements.hasPremium {
                    PhotographyPreviewRepresentable(
                        previewView: photographyManager.previewView
                    )
                    .frame(width: geometry.size.width, height: geometry.size.height)
                    .clipped()
                    PhotographyTemplatePreviewOverlay(manager: photographyManager)

                    if let error = photographyManager.errorMessage {
                        Text(error)
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundColor(.white)
                            .padding(10)
                            .background(Color.red.opacity(0.82))
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                            .padding(.top, max(geometry.safeAreaInsets.top, 20) + 68)
                    }
                } else {
                    VStack(spacing: 12) {
                        Image(systemName: "camera")
                            .font(.system(size: 34, weight: .medium))
                            .foregroundColor(StudioLaunchPalette.cyan)
                        Text("Photography is available to Premium users.")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundColor(StudioLaunchPalette.text)
                            .multilineTextAlignment(.center)
                        NavigationLink(destination: IOSStudioSettingsView()) {
                            Text("View premium options")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(StudioLaunchPalette.text)
                                .padding(.horizontal, 18)
                                .frame(height: 44)
                                .background(StudioLaunchPalette.blue)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(24)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(StudioLaunchPalette.background)
                }

                VStack(spacing: 0) {
                    HStack {
                        photographyIconButton(
                            "chevron.left",
                            label: "Back to home",
                            background: false
                        ) {
                            dismiss()
                        }
                        Spacer()
                        if accountManager.entitlements.hasPremium
                            && photographyManager.status != "Photography ready"
                        {
                            Text(photographyManager.status)
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundColor(StudioLaunchPalette.text)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 7)
                                .background(Color.black.opacity(0.65))
                                .clipShape(Capsule())
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.top, max(geometry.safeAreaInsets.top, 20) + 8)

                    Spacer(minLength: 0)

                    HStack(spacing: 0) {
                        HStack(spacing: 8) {
                            Button {
                                showingFilterPicker = true
                            } label: {
                                photographyToolbarIcon(
                                    "camera.aperture",
                                    title: "Photo effect"
                                )
                            }
                            .accessibilityLabel("Photo effect: \(photographyManager.selectedFilter.title)")

                            Button {
                                showingTemplateEditor = true
                            } label: {
                                photographyToolbarIcon(
                                    "rectangle.on.rectangle",
                                    title: "Event template"
                                )
                            }
                        }

                        Spacer(minLength: 4)

                        Button {
                            photographyManager.capture()
                        } label: {
                            ZStack {
                                Circle()
                                    .fill(Color.white)
                                    .frame(width: 64, height: 64)
                                    .overlay(Circle().stroke(StudioLaunchPalette.cyan, lineWidth: 2))
                                Circle()
                                    .fill(Color(red: 0.953, green: 0.961, blue: 0.973))
                                    .frame(width: 52, height: 52)
                                    .overlay(
                                        Circle().stroke(
                                            Color(red: 0.78, green: 0.81, blue: 0.85),
                                            lineWidth: 1
                                        )
                                    )
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Take photo")
                        .disabled(!accountManager.entitlements.hasPremium)

                        Spacer(minLength: 4)

                        HStack(spacing: 6) {
                            Button {
                                showingGallery = true
                            } label: {
                                ZStack(alignment: .bottomTrailing) {
                                    photographyToolbarIcon(
                                        "photo.on.rectangle",
                                        title: "Photo gallery"
                                    )
                                    if let recent = photographyManager.items.first,
                                       let image = UIImage(contentsOfFile: recent.url.path) {
                                        Image(uiImage: image)
                                            .resizable()
                                            .scaledToFill()
                                            .frame(width: 22, height: 22)
                                            .clipShape(RoundedRectangle(cornerRadius: 5))
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 5)
                                                    .stroke(Color.white, lineWidth: 1)
                                            )
                                            .offset(x: 2, y: 2)
                                    }
                                }
                            }
                            .accessibilityLabel("Open photo gallery")

                            Button {
                                photographyManager.switchCamera()
                            } label: {
                                photographyToolbarIcon(
                                    "camera.rotate",
                                    title: "Switch camera"
                                )
                            }
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.bottom, max(geometry.safeAreaInsets.bottom, 16) + 16)
                }
                .frame(width: geometry.size.width, height: geometry.size.height)
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .background(Color.black.ignoresSafeArea())
        .ignoresSafeArea()
        .navigationBarHidden(true)
        .preferredColorScheme(.dark)
        .onAppear {
            accountManager.restoreSession()
            photographyManager.refresh()
            if accountManager.entitlements.hasPremium {
                photographyManager.start()
            }
        }
        .onDisappear { photographyManager.stop() }
        .onChange(of: accountManager.entitlements.hasPremium) { hasPremium in
            if hasPremium {
                photographyManager.start()
            } else {
                photographyManager.stop()
            }
        }
        .sheet(isPresented: $showingFilterPicker) {
            NavigationView {
                List {
                    ForEach(PhotographyFilter.allCases) { filter in
                        Button {
                            photographyManager.selectedFilter = filter
                            showingFilterPicker = false
                        } label: {
                            HStack {
                                Text(filter.title)
                                    .foregroundColor(StudioLaunchPalette.text)
                                Spacer()
                                if photographyManager.selectedFilter == filter {
                                    Image(systemName: "checkmark")
                                        .foregroundColor(StudioLaunchPalette.cyan)
                                }
                            }
                        }
                        .listRowBackground(StudioLaunchPalette.panel)
                    }
                }
                .background(StudioLaunchPalette.background)
                .navigationTitle("Photo FX")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { showingFilterPicker = false }
                    }
                }
            }
            .preferredColorScheme(.dark)
        }
        .sheet(isPresented: $showingTemplateEditor) {
            NavigationView {
                ScrollView {
                    PhotographyTemplateEditor(manager: photographyManager)
                        .padding(16)
                }
                .background(StudioLaunchPalette.background)
                .navigationTitle("Event photo template")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done") { showingTemplateEditor = false }
                    }
                }
            }
            .preferredColorScheme(.dark)
        }
        .sheet(isPresented: $showingGallery) {
            PhotographyGalleryView(manager: photographyManager)
        }
    }

    private func photographyToolbarIcon(_ symbol: String, title: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 18, weight: .semibold))
            .foregroundColor(StudioLaunchPalette.text)
            .frame(width: 48, height: 48)
            .background(Color.black.opacity(0.68))
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(StudioLaunchPalette.border, lineWidth: 1)
            )
            .accessibilityLabel(title)
    }

    private func photographyIconButton(
        _ symbol: String,
        label: String,
        background: Bool = true,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(StudioLaunchPalette.text)
                .frame(width: 52, height: 52)
                .background(background ? Color.black.opacity(0.45) : .clear)
                .clipShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

private struct PhotographyGalleryView: View {
    @ObservedObject var manager: PhotographyManager
    @Environment(\.dismiss) private var dismiss
    @State private var selectedPhoto: PhotographyItem?
    private let columns = [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())]

    var body: some View {
        NavigationView {
            Group {
                if manager.items.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "photo.on.rectangle.angled")
                            .font(.system(size: 36))
                        Text("No photos yet")
                            .font(.system(size: 14, weight: .semibold))
                        Text("Captured photos will appear here.")
                            .font(.system(size: 12))
                    }
                    .foregroundColor(StudioLaunchPalette.muted)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        LazyVGrid(columns: columns, spacing: 8) {
                            ForEach(manager.items.prefix(250)) { item in
                                Button {
                                    selectedPhoto = item
                                } label: {
                                    Group {
                                        if let image = UIImage(contentsOfFile: item.url.path) {
                                            Image(uiImage: image)
                                                .resizable()
                                                .scaledToFill()
                                        } else {
                                            Color.black
                                        }
                                    }
                                    .frame(height: 112)
                                    .frame(maxWidth: .infinity)
                                    .clipped()
                                    .clipShape(RoundedRectangle(cornerRadius: 12))
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("Preview \(item.url.lastPathComponent)")
                            }
                        }
                        .padding(12)
                    }
                }
            }
            .background(StudioLaunchPalette.background)
            .navigationTitle("Photography gallery")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Back to camera") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
        .onAppear { manager.stop() }
        .onDisappear {
            if manager.hasPremiumProvider() {
                manager.start()
            }
        }
        .sheet(item: $selectedPhoto) { item in
            NavigationView {
                Group {
                    if let image = UIImage(contentsOfFile: item.url.path) {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFit()
                    } else {
                        VStack(spacing: 8) {
                            Image(systemName: "photo")
                                .font(.system(size: 32))
                            Text("This image could not be loaded.")
                                .font(.system(size: 13))
                        }
                        .foregroundColor(StudioLaunchPalette.muted)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color.black)
                .navigationTitle(item.url.lastPathComponent)
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Close") { selectedPhoto = nil }
                    }
                    ToolbarItem(placement: .destructiveAction) {
                        Button("Delete", role: .destructive) {
                            manager.delete(item)
                            selectedPhoto = nil
                        }
                    }
                }
            }
            .preferredColorScheme(.dark)
        }
    }
}

private struct PhotographyTemplatePreviewOverlay: View {
    @ObservedObject var manager: PhotographyManager

    var body: some View {
        GeometryReader { geometry in
            let size = geometry.size
            let template = manager.selectedTemplate
            ZStack {
                if template.frame {
                    RoundedRectangle(cornerRadius: 2)
                        .stroke(accentColor(template.accent), lineWidth: max(2, size.width * 0.008))
                        .padding(size.width * 0.035)
                }

                previewText(
                    template.name,
                    size: size.height * 0.034 * CGFloat(template.nameScale),
                    color: .white,
                    opacity: 1,
                    rotation: 0
                )
                .position(
                    x: size.width * CGFloat(template.nameX),
                    y: size.height * CGFloat(template.nameY)
                )

                previewText(
                    template.headline,
                    size: size.height * 0.060 * CGFloat(template.headlineScale),
                    color: accentColor(template.accent),
                    opacity: Double(template.headlineOpacity),
                    rotation: Double(template.headlineRotation)
                )
                .position(
                    x: size.width * CGFloat(template.headlineX),
                    y: size.height * CGFloat(template.headlineY)
                )

                previewText(
                    template.subheadline,
                    size: size.height * 0.034 * CGFloat(template.subheadlineScale),
                    color: .white,
                    opacity: Double(template.subheadlineOpacity),
                    rotation: Double(template.subheadlineRotation)
                )
                .position(
                    x: size.width * CGFloat(template.subheadlineX),
                    y: size.height * CGFloat(template.subheadlineY)
                )

                if let image = manager.logoImage(for: template.logoUri) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .frame(width: size.width * 0.22 * CGFloat(template.logoScale))
                        .rotationEffect(.degrees(Double(template.logoRotation)))
                        .opacity(Double(template.logoOpacity))
                        .position(
                            x: size.width * CGFloat(template.logoX),
                            y: size.height * CGFloat(template.logoY)
                        )
                }

                ForEach(template.additionalLogos) { logo in
                    if let image = manager.logoImage(for: logo.uri) {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFit()
                            .frame(width: size.width * 0.22 * CGFloat(logo.scale))
                            .rotationEffect(.degrees(Double(logo.rotation)))
                            .opacity(Double(logo.opacity))
                            .position(
                                x: size.width * CGFloat(logo.x),
                                y: size.height * CGFloat(logo.y)
                            )
                    }
                }
            }
            .frame(width: size.width, height: size.height)
            .allowsHitTesting(false)
        }
    }

    private func previewText(
        _ value: String,
        size: CGFloat,
        color: Color,
        opacity: Double,
        rotation: Double
    ) -> some View {
        Text(value)
            .font(.system(size: max(14, size), weight: .bold))
            .foregroundColor(color)
            .multilineTextAlignment(.center)
            .lineLimit(3)
            .shadow(color: .black, radius: 5, x: 1, y: 2)
            .opacity(opacity)
            .rotationEffect(.degrees(rotation))
    }

    private func accentColor(_ value: Int) -> Color {
        let bits = UInt32(bitPattern: Int32(truncatingIfNeeded: value))
        return Color(
            red: Double((bits >> 16) & 0xff) / 255,
            green: Double((bits >> 8) & 0xff) / 255,
            blue: Double(bits & 0xff) / 255
        )
    }
}

private struct AudioChannelEffectsControls: View {
    let channel: MasterAudioChannel
    @ObservedObject var productionAudio: MasterProductionAudio

    var body: some View {
        DisclosureGroup("Channel EQ and effects") {
            DisclosureGroup("Tone and graphic EQ") {
                VStack(alignment: .leading) {
                    effectSlider("Bass", keyPath: \.bassGainDb, range: -18...18)
                    effectSlider("Mid", keyPath: \.midGainDb, range: -18...18)
                    effectSlider("Treble", keyPath: \.trebleGainDb, range: -18...18)
                    ForEach(0..<10, id: \.self) { band in
                        VStack(alignment: .leading) {
                            Text(Self.graphicBandLabels[band])
                            Slider(
                                value: graphicGainBinding(band),
                                in: -12...12
                            )
                        }
                    }
                }
            }
            DisclosureGroup("Parametric EQ (up to 4 bands)") {
                ForEach(0..<4, id: \.self) { band in
                    VStack(alignment: .leading) {
                        Text(String(
                            format: "Band %d | %.0f Hz | %.1f dB | Q %.1f",
                            band + 1,
                            parametricBandValue(band, keyPath: \.frequencyHz),
                            parametricBandValue(band, keyPath: \.gainDb),
                            parametricBandValue(band, keyPath: \.q)
                        ))
                        effectSlider(
                            "Frequency",
                            value: parametricBandBinding(band, keyPath: \.frequencyHz),
                            range: 20...20_000
                        )
                        effectSlider(
                            "Gain",
                            value: parametricBandBinding(band, keyPath: \.gainDb),
                            range: -18...18
                        )
                        effectSlider(
                            "Q",
                            value: parametricBandBinding(band, keyPath: \.q),
                            range: 0.1...10
                        )
                    }
                }
            }
            DisclosureGroup("Dynamics") {
                Toggle("Noise gate", isOn: boolBinding(\.noiseGateEnabled))
                effectSlider("Gate threshold (dB)", keyPath: \.gateThresholdDb, range: -96...0)
                effectSlider("Gate floor (dB)", keyPath: \.gateFloorDb, range: -96...0)
                effectSlider("Gate attack (ms)", keyPath: \.gateAttackMs, range: 0.1...500)
                effectSlider("Gate release (ms)", keyPath: \.gateReleaseMs, range: 1...2_000)
                Toggle("Compressor", isOn: boolBinding(\.compressorEnabled))
                effectSlider(
                    "Compressor threshold (dB)",
                    keyPath: \.compressorThresholdDb,
                    range: -60...0
                )
                effectSlider("Compressor ratio", keyPath: \.compressorRatio, range: 1...20)
                effectSlider("Compressor attack (ms)", keyPath: \.compressorAttackMs, range: 0.1...500)
                effectSlider("Compressor release (ms)", keyPath: \.compressorReleaseMs, range: 1...2_000)
            }
        }
    }

    private static let graphicBandLabels = [
        "31 Hz", "62 Hz", "125 Hz", "250 Hz", "500 Hz",
        "1 kHz", "2 kHz", "4 kHz", "8 kHz", "16 kHz"
    ]

    private func boolBinding(
        _ keyPath: WritableKeyPath<AudioChannelEffects, Bool>
    ) -> Binding<Bool> {
        Binding(
            get: { channel.effects[keyPath: keyPath] },
            set: { value in
                productionAudio.updateChannelEffects(id: channel.id) {
                    $0[keyPath: keyPath] = value
                }
            }
        )
    }

    private func effectSlider(
        _ title: String,
        keyPath: WritableKeyPath<AudioChannelEffects, Float>,
        range: ClosedRange<Double>
    ) -> some View {
        effectSlider(title, value: channelBinding(keyPath), range: range)
    }

    private func effectSlider(
        _ title: String,
        value: Binding<Double>,
        range: ClosedRange<Double>
    ) -> some View {
        return VStack(alignment: .leading, spacing: 2) {
            Text("\(title): \(value.wrappedValue, specifier: "%.1f")")
                .font(.caption)
            Slider(value: value, in: range)
        }
    }

    private func channelBinding(
        _ keyPath: WritableKeyPath<AudioChannelEffects, Float>
    ) -> Binding<Double> {
        Binding(
            get: { Double(channel.effects[keyPath: keyPath]) },
            set: { value in
                productionAudio.updateChannelEffects(id: channel.id) {
                    $0[keyPath: keyPath] = Float(value)
                }
            }
        )
    }

    private func graphicGainBinding(_ index: Int) -> Binding<Double> {
        Binding(
            get: { Double(channel.effects.graphicEqGainsDb[index]) },
            set: { value in
                productionAudio.updateChannelEffects(id: channel.id) {
                    $0.graphicEqGainsDb[index] = Float(value)
                }
            }
        )
    }

    private func parametricBandValue(
        _ index: Int,
        keyPath: WritableKeyPath<AudioParametricEqBand, Float>
    ) -> Float {
        guard channel.effects.parametricBands.indices.contains(index) else {
            return AudioParametricEqBand()[keyPath: keyPath]
        }
        return channel.effects.parametricBands[index][keyPath: keyPath]
    }

    private func parametricBandBinding(
        _ index: Int,
        keyPath: WritableKeyPath<AudioParametricEqBand, Float>
    ) -> Binding<Double> {
        Binding(
            get: { Double(parametricBandValue(index, keyPath: keyPath)) },
            set: { value in
                productionAudio.updateChannelEffects(id: channel.id) { effects in
                    while effects.parametricBands.count <= index {
                        effects.parametricBands.append(AudioParametricEqBand())
                    }
                    effects.parametricBands[index][keyPath: keyPath] = Float(value)
                }
            }
        )
    }
}

private enum MasterConsolePanel: String, Identifiable {
    case camera
    case audio
    case publishing
    case graphics
    case effects
    case bible
    case recording
    case clips
    case settings
    case all

    var id: String { rawValue }

    var title: String {
        switch self {
        case .camera: return "Camera controls"
        case .audio: return "Production audio"
        case .publishing: return "Streaming destinations"
        case .graphics: return "Program graphics"
        case .effects: return "Master camera effects"
        case .bible: return "Bible overlay"
        case .recording: return "Recordings and clips"
        case .clips: return "Clips library"
        case .settings: return "Capture settings"
        case .all: return "Master controls"
        }
    }
}

private struct ProductionOverlayGroupBoxStyle: GroupBoxStyle {
    func makeBody(configuration: Configuration) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            configuration.label
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(StudioLaunchPalette.text)
            configuration.content
        }
        .padding(10)
        .background(Color.black.opacity(0.48))
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(StudioLaunchPalette.border.opacity(0.65), lineWidth: 1)
        )
    }
}

private struct IOSHubRoleView: View {
    private static let eqBandLabels = [
        "31 Hz", "62 Hz", "125 Hz", "250 Hz", "500 Hz",
        "1 kHz", "2 kHz", "4 kHz", "8 kHz", "16 kHz"
    ]
    @StateObject private var hub = MasterProductionHub()
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase
    @State private var playbackItem: MasterMediaItem?
    @State private var mediaItemToRename: MasterMediaItem?
    @State private var activeConsolePanel: MasterConsolePanel?
    @State private var consoleChromeVisible = true
    @State private var performanceVisible = false
    @ObservedObject private var cameraManager: RemoteCameraSourceManager
    @ObservedObject private var localCamera: LocalCameraCapture
    @ObservedObject private var masterCameraEffects: MasterCameraEffectsManager
    @ObservedObject private var compositionPipeline: ProgramCompositionPipeline
    @ObservedObject private var productionAudio: MasterProductionAudio
    @ObservedObject private var mediaCaptureManager: MasterMediaCaptureManager
    @ObservedObject private var mediaCatalogManager: MediaCatalogManager
    @ObservedObject private var publishingManager: ProgramPublishingManager
    @ObservedObject private var graphicsManager: GraphicsTemplateManager
    @ObservedObject private var cameraAutopilot: CameraAutopilotManager
    @State private var bibleReference = ""
    @State private var bibleResult: BibleReference?
    @State private var bibleError: String?
    @State private var bibleSpeechEnabled = false
    @State private var lowerThirdText = ""
    @State private var showingTemplateImporter = false
    @State private var showingTemplateRestoreImporter = false
    @State private var showingGraphicsImageImporter = false
    @State private var showingProgramLayoutEditor = false
    @State private var editingGraphicsTemplate: GraphicsTemplate?
    @State private var showFavoriteTemplatesOnly = false
    @State private var templateSearchText = ""
    @State private var selectedTemplateCategory = "all"
    @State private var destinationName = ""
    @State private var destinationServerURL = ""
    @State private var destinationStreamKey = ""
    @State private var showingMusicImporter = false
    @State private var showingWhisperImporter = false
    @State private var whisperImportError: String?
    @ObservedObject private var accountManager: StudioAccountManager
    @ObservedObject private var productionAI: ProductionAIManager
    @ObservedObject private var spokenBible: SpokenBibleManager
    @ObservedObject private var photographyManager: PhotographyManager
    @ObservedObject private var backgroundMusic: BackgroundMusicManager
    @ObservedObject private var localWhisper: LocalWhisperManager
    @ObservedObject private var cameraPresetManager: CameraPresetManager
    @ObservedObject private var productionSettings: ProductionSettingsManager
    @State private var cameraPresetName = ""
    @State private var loginEmail = ""
    @State private var loginPassword = ""
    @State private var feedbackMessage = ""
    @State private var lastAIDirectiveKey = ""
    @State private var lastAIDirectiveUptime: TimeInterval = 0

    private var outputConfigurationLocked: Bool {
        [.starting, .connecting, .publishing, .reconnecting].contains(publishingManager.status)
            || mediaCaptureManager.isRecording
            || mediaCaptureManager.isClipRecording
            || mediaCaptureManager.recordingStatus == .initializing
            || mediaCaptureManager.clipStatus == .initializing
    }

    init() {
        let hub = MasterProductionHub()
        _hub = StateObject(wrappedValue: hub)
        _cameraManager = ObservedObject(wrappedValue: hub.cameraManager)
        _localCamera = ObservedObject(wrappedValue: hub.localCamera)
        _masterCameraEffects = ObservedObject(wrappedValue: hub.masterCameraEffects)
        _compositionPipeline = ObservedObject(wrappedValue: hub.compositionPipeline)
        _productionAudio = ObservedObject(wrappedValue: hub.productionAudio)
        _mediaCaptureManager = ObservedObject(wrappedValue: hub.mediaCaptureManager)
        _mediaCatalogManager = ObservedObject(
            wrappedValue: hub.mediaCaptureManager.catalogManager
        )
        _publishingManager = ObservedObject(wrappedValue: hub.programPublishing)
        _graphicsManager = ObservedObject(wrappedValue: hub.graphicsManager)
        _cameraAutopilot = ObservedObject(wrappedValue: hub.cameraAutopilot)
        _accountManager = ObservedObject(wrappedValue: hub.accountManager)
        _productionAI = ObservedObject(wrappedValue: hub.productionAI)
        _spokenBible = ObservedObject(wrappedValue: hub.spokenBible)
        _photographyManager = ObservedObject(wrappedValue: hub.photographyManager)
        _backgroundMusic = ObservedObject(wrappedValue: hub.backgroundMusic)
        _localWhisper = ObservedObject(wrappedValue: hub.localWhisper)
        _cameraPresetManager = ObservedObject(wrappedValue: hub.cameraPresetManager)
        _productionSettings = ObservedObject(wrappedValue: hub.productionSettings)
    }

    private func showBibleReference(_ result: BibleReference) {
        bibleReference = result.canonicalReference
        bibleResult = result
        bibleError = nil
        graphicsManager.activate(
            GraphicsTemplate(
                id: "bible:\(UUID().uuidString)",
                title: result.canonicalReference,
                elements: [
                    GraphicsElement(
                        type: "panel",
                        x: 0.10,
                        y: 0.74,
                        width: 0.80,
                        height: 0.20,
                        text: "",
                        colorHex: 0xe6000000
                    ),
                    GraphicsElement(
                        type: "text",
                        x: 0.13,
                        y: 0.77,
                        width: 0.74,
                        height: 0.14,
                        text: "\(result.canonicalReference)\n\(result.text)",
                        colorHex: 0xffffffff
                    )
                ]
            )
        )
    }

    private func removeBibleOverlays() {
        graphicsManager.activeTemplates
            .filter { $0.id.hasPrefix("bible:") }
            .forEach { graphicsManager.deactivate($0) }
        bibleReference = ""
        bibleResult = nil
    }

    private func toggleBibleSpeechRecognition() {
        bibleSpeechEnabled.toggle()
        if bibleSpeechEnabled {
            spokenBible.start { transcript in
                handleSpokenBibleTranscript(transcript)
            }
        } else {
            spokenBible.stop()
        }
        bibleError = nil
    }

    private func applyProductionAIDirective(_ directive: ProductionAIDirective) {
        guard hub.isProductionActive else { return }
        let action = directive.action.uppercased()
        guard action != "NONE" else { return }
        let actionKey = [
            action,
            String(directive.reference.prefix(256)),
            directive.points.prefix(8).map { String($0.prefix(180)) }.joined(separator: "|")
        ].joined(separator: ":")
        let now = ProcessInfo.processInfo.systemUptime
        guard actionKey != lastAIDirectiveKey || now - lastAIDirectiveUptime >= 3 else { return }
        lastAIDirectiveKey = actionKey
        lastAIDirectiveUptime = now
        switch action {
        case "DISPLAY_BIBLE":
            guard productionAI.allowsBibleActions else { return }
            do {
                let spokenReference = directive.reference.isEmpty
                    ? directive.transcript
                    : directive.reference
                showBibleReference(try hub.bibleRepository.lookupSpokenReference(spokenReference))
            } catch {
                bibleError = error.localizedDescription
            }
        case "CLEAR_BIBLE":
            guard productionAI.allowsClearActions else { return }
            removeBibleOverlays()
        case "CLEAR_SCREEN":
            guard productionAI.allowsClearActions else { return }
            graphicsManager.clear()
            bibleReference = ""
            bibleResult = nil
            bibleError = nil
        case "SHOW_POINTS":
            guard productionAI.allowsSermonPoints else { return }
            let points = directive.points
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
                .prefix(8)
                .map { String($0.prefix(180)) }
            guard !points.isEmpty else { return }
            graphicsManager.activeTemplates
                .filter { $0.id == "ai:sermon-points" }
                .forEach { graphicsManager.deactivate($0) }
            let elements = [GraphicsElement(
                type: "panel",
                x: 0.08,
                y: 0.18,
                width: 0.84,
                height: 0.66,
                text: "",
                colorHex: 0xe6101723
            ), GraphicsElement(
                type: "text",
                x: 0.13,
                y: 0.22,
                width: 0.74,
                height: 0.08,
                text: "SERMON POINTS",
                colorHex: 0xffffd166
            )] + points.enumerated().map { index, point in
                GraphicsElement(
                    type: "text",
                    x: 0.13,
                    y: 0.33 + Double(index) * 0.065,
                    width: 0.74,
                    height: 0.06,
                    text: "\(index + 1). \(point)",
                    colorHex: 0xffffffff
                )
            }
            graphicsManager.activate(
                GraphicsTemplate(id: "ai:sermon-points",
                                 title: "AI sermon points",
                                 elements: elements)
            )
        case "AUTOCAM_ON":
            guard productionAI.allowsAutocam else { return }
            cameraAutopilot.setMode(.interval)
        case "AUTOCAM_OFF":
            guard productionAI.allowsAutocam else { return }
            cameraAutopilot.setMode(.off)
        default:
            break
        }
    }

    private func handleSpokenBibleTranscript(_ transcript: String) {
        DispatchQueue.main.async {
            do {
                self.showBibleReference(
                    try self.hub.bibleRepository.lookupSpokenReference(transcript)
                )
            } catch {
                self.bibleError = error.localizedDescription
            }
            self.productionAI.processTranscript(transcript)
        }
    }

    private func applyProductionSettings() {
        let preferences = productionSettings.preferences
        compositionPipeline.setOutputConfiguration(
            width: preferences.resolutionWidth,
            height: preferences.resolutionHeight,
            frameRate: preferences.frameRate
        )
        publishingManager.setVideoConfiguration(
            width: preferences.resolutionWidth,
            height: preferences.resolutionHeight,
            frameRate: preferences.frameRate
        )
        mediaCaptureManager.setVideoConfiguration(
            width: preferences.resolutionWidth,
            height: preferences.resolutionHeight,
            frameRate: preferences.frameRate
        )
        productionAudio.setMonitorAudioEnabled(preferences.monitorAudioEnabled)
    }

    var body: some View {
        Group {
            if #available(iOS 16.0, *) {
                dashboardContent.persistentSystemOverlays(.hidden)
            } else {
                dashboardContent
            }
        }
        .ignoresSafeArea(.all)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black.ignoresSafeArea())
        .statusBarHidden()
    }

    private var dashboardContent: some View {
        dashboardSheets(
            dashboardObservers(
                dashboardLifecycle(dashboardLayout)
            )
        )
    }

    private var dashboardLayout: some View {
            GeometryReader { geometry in
                let isPortrait = geometry.size.height > geometry.size.width
                let consoleWidth = isPortrait ? geometry.size.height : geometry.size.width
                let consoleHeight = isPortrait ? geometry.size.width : geometry.size.height

                ZStack {
                    productionPreview
                        .frame(width: geometry.size.width, height: geometry.size.height)
                    productionConsole
                        .frame(width: consoleWidth, height: consoleHeight)
                        .rotationEffect(.degrees(isPortrait ? 90 : 0))
                        .position(x: geometry.size.width / 2, y: geometry.size.height / 2)
                }
                .frame(width: geometry.size.width, height: geometry.size.height)
                .background(Color.black)
                .clipped()
            }
            .ignoresSafeArea()
            .background(StudioLaunchPalette.background)
            .preferredColorScheme(.dark)
    }

    private var productionPreview: some View {
        Group {
            if hub.pairingCode == nil {
                LocalCameraPreviewRepresentable(
                    previewView: localCamera.standbyPreviewView
                )
            } else {
                ProgramOutputPreviewRepresentable(
                    previewView: compositionPipeline.outputPreviewView,
                    videoGravity: .resizeAspectFill
                )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black)
        .clipped()
        .onTapGesture(count: 2) {
            withAnimation(.easeInOut(duration: 0.18)) {
                consoleChromeVisible.toggle()
            }
        }
    }

    private var productionConsole: some View {
            GeometryReader { geometry in
                let cameraStripBottom: CGFloat = compositionPipeline.programTransitionEnabled
                    ? 124
                    : 56
                let audioStatusBottom: CGFloat = compositionPipeline.programTransitionEnabled
                    ? 272
                    : 204
                if consoleChromeVisible {
                  ZStack {
                        if localCamera.status == .failed {
                            Text(localCamera.errorMessage ?? "CAMERA UNAVAILABLE")
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundColor(.white)
                                .padding(9)
                                .background(Color.black.opacity(0.75))
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                                .allowsHitTesting(false)
                        }

        VStack {
          consoleTopBar
          Spacer(minLength: 0)
        }
        .padding(.leading, 10)
        .padding(.trailing, 10)
        .padding(.top, 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)

        consoleCameraStrip
          .padding(.leading, 4)
          .padding(.trailing, 218)
          .padding(.bottom, cameraStripBottom)
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)

        consoleTransitionPanel
          .padding(.leading, 4)
          .padding(.trailing, 218)
          .padding(.bottom, 8)
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)

        Group {
          if let activeConsolePanel {
            if isCenteredConsoleModal(activeConsolePanel) {
              EmptyView()
            } else {
              consoleOverlayPanel(for: activeConsolePanel)
            }
          } else {
            consoleMasterPanel
          }
        }
        .padding(.top, 58)
        .padding(.trailing, 16)
        .padding(.bottom, 86)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)

        VStack {
          Spacer(minLength: 0)
          consoleQuickControls
            .padding(.bottom, 8)
        }
        .padding(.trailing, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)

        if performanceVisible {
          consolePerformancePanel
            .frame(width: max(0, geometry.size.width - 228), height: 210, alignment: .topLeading)
            .padding(.top, 46)
            .padding(.leading, 10)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .allowsHitTesting(false)
        }

        consoleAudioStatus
          .padding(.leading, 6)
          .padding(.bottom, audioStatusBottom)
          .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)

        if let error = hub.errorMessage {
          Text(error)
            .font(.system(size: 10, weight: .semibold))
            .foregroundColor(.white)
            .padding(8)
            .background(Color.red.opacity(0.9))
            .clipShape(RoundedRectangle(cornerRadius: 8))
            .padding(.top, 58)
            .padding(.leading, 10)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }

        if let activeConsolePanel, isCenteredConsoleModal(activeConsolePanel) {
          consoleModalOverlay(for: activeConsolePanel, size: geometry.size)
        }
      }
      .clipped()
      .transition(.opacity)
                }
    }
  }

  private var consoleTopBar: some View {
    let isProductionActive = hub.pairingCode != nil
    return HStack(spacing: 6) {
      HStack(spacing: 5) {
        HStack(spacing: 5) {
          Circle()
            .fill(isProductionActive ? Color.green : Color.white)
            .frame(width: 6, height: 6)
          Text(isProductionActive ? "ACTIVE" : "STANDBY")
            .font(.system(size: 9, weight: .bold))
        }
        .padding(.leading, 6)
        Text("|")
          .foregroundColor(StudioLaunchPalette.muted)
        Text(selectedProgramCameraTitle)
          .font(.system(size: 9, weight: .bold))
          .lineLimit(1)
          .minimumScaleFactor(0.75)

        if isProductionActive {
          if mediaCaptureManager.isRecording {
            Text("REC \(formattedElapsed(mediaCaptureManager.recordingElapsedSeconds))")
              .font(.system(size: 8, weight: .bold, design: .monospaced))
              .foregroundColor(.red)
            consoleActionButton(
              mediaCaptureManager.recordingStatus == .paused ? "RESUME" : "PAUSE",
              height: 36
            ) {
              mediaCaptureManager.setRecordingPaused(
                mediaCaptureManager.recordingStatus != .paused
              )
            }
          } else {
            consoleActionButton("REC", height: 36) {
              mediaCaptureManager.startRecording()
            }
            .disabled(mediaCaptureManager.recordingStatus == .finalizing)
          }

          consoleActionButton(
            mediaCaptureManager.isClipRecording ? "STOP CLIP" : "START CLIP",
            fill: Color(red: 0.62, green: 0.10, blue: 0.13),
            height: 36
          ) {
            if mediaCaptureManager.isClipRecording
              || mediaCaptureManager.clipStatus == .initializing
            {
              mediaCaptureManager.stopClip()
            } else {
              mediaCaptureManager.startClip()
            }
          }
          .disabled(mediaCaptureManager.clipStatus == .finalizing)
        }

        if !isProductionActive {
          Spacer(minLength: 0)
        }
        if !mediaCaptureManager.isClipRecording
          && mediaCaptureManager.clipStatus != .initializing
          && mediaCaptureManager.clipStatus != .finalizing
        {
          consoleActionButton("CLIPS", height: 30) {
            activeConsolePanel = .clips
          }
        }
      }
      .foregroundColor(StudioLaunchPalette.text)
      .padding(.horizontal, 8)
      .frame(width: isProductionActive ? nil : 246, height: 36, alignment: .leading)
      .background(Color(red: 0.133, green: 0.153, blue: 0.169).opacity(0.82))
      .clipShape(RoundedRectangle(cornerRadius: 10))
      .overlay(
        RoundedRectangle(cornerRadius: 10)
          .stroke(StudioLaunchPalette.border.opacity(0.85))
      )

      if isProductionActive {
        consoleActionButton(
          "STOP PRODUCTION",
          fill: Color.red,
          border: .red,
          fillsWidth: true,
          height: 36
        ) {
          hub.stop()
        }
        .frame(maxWidth: .infinity)
        .layoutPriority(1)
        .disabled(hub.status == .stopping)
      } else {
        consoleActionButton(
          "START PRODUCTION",
          fill: StudioLaunchPalette.blue,
          border: StudioLaunchPalette.blue,
          fillsWidth: true,
          height: 36
        ) {
          hub.start()
        }
        .frame(maxWidth: .infinity)
        .layoutPriority(1)
        .disabled(hub.status == .stopping)
      }

      consoleActionButton("FX", fillsWidth: true, height: 36) {
        activeConsolePanel = .effects
      }
      .frame(maxWidth: isProductionActive ? nil : .infinity)
      .frame(width: isProductionActive ? 48 : nil)

      consoleActionButton(
        performanceVisible ? "PERF ON" : "PERF",
        fill: performanceVisible
          ? StudioLaunchPalette.blue
          : StudioLaunchPalette.panel.opacity(0.82),
        fillsWidth: true,
        height: 36
      ) {
        performanceVisible.toggle()
      }
      .frame(maxWidth: isProductionActive ? nil : .infinity)
      .frame(width: isProductionActive ? 54 : nil)

      consoleActionButton(
        "GO LIVE",
        fill: StudioLaunchPalette.panel.opacity(0.82),
        fillsWidth: true,
        height: 36
      ) {
        activeConsolePanel = .publishing
      }
      .frame(maxWidth: isProductionActive ? nil : .infinity)
      .frame(width: isProductionActive ? 82 : nil)

      if !mediaCaptureManager.isRecording {
        consoleActionButton("EXIT", fillsWidth: true, height: 36) {
          dismiss()
        }
        .frame(maxWidth: isProductionActive ? nil : .infinity)
        .frame(width: isProductionActive ? 52 : nil)
      }
    }
    .padding(.horizontal, 12)
    .frame(height: 40)
  }

  private var consoleMasterPanel: some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 7) {
        Text("MASTER CONTROLS")
          .font(.system(size: 9, weight: .bold))
          .tracking(0.5)
          .foregroundColor(StudioLaunchPalette.text)
          .padding(.horizontal, 4)

        consoleSectionLabel("PAIR REMOTE CAMERA")
        Text("PAIRING CODE  \(hub.pairingCode ?? "------")")
          .font(.system(size: 10, weight: .bold, design: .monospaced))
          .tracking(1)
          .foregroundColor(StudioLaunchPalette.text)
          .frame(maxWidth: .infinity)
          .padding(.vertical, 10)
          .background(Color(red: 0.063, green: 0.063, blue: 0.063).opacity(0.76))
          .clipShape(RoundedRectangle(cornerRadius: 8))
          .overlay(
            RoundedRectangle(cornerRadius: 8)
              .stroke(Color(red: 0.204, green: 0.204, blue: 0.204).opacity(0.82))
          )
          .accessibilityLabel(
            hub.pairingCode.map { "Pairing code \($0)" }
              ?? "No active pairing code"
          )
        Text("Enter the code on the remote phone. Both devices must use the same Wi-Fi.")
          .font(.system(size: 8))
          .foregroundColor(StudioLaunchPalette.muted)

        consoleSectionLabel("STREAMING DESTINATIONS")
        consolePanelButton("Manage destinations", symbol: "dot.radiowaves.left.and.right") {
          activeConsolePanel = .publishing
        }

        consoleSectionLabel("BIBLE SPEECH RECOGNITION")
        HStack(spacing: 8) {
          Text("BIBLE SPEECH\nRECOGNITION")
            .font(.system(size: 8, weight: .bold))
            .foregroundColor(StudioLaunchPalette.text)
          Spacer(minLength: 0)
          Button(bibleSpeechEnabled ? "ON" : "OFF") {
            toggleBibleSpeechRecognition()
          }
          .font(.system(size: 9, weight: .bold))
          .foregroundColor(StudioLaunchPalette.text)
          .frame(width: 56, height: 34)
          .background(
            (bibleSpeechEnabled ? StudioLaunchPalette.blue : StudioLaunchPalette.panel)
              .opacity(0.86)
          )
          .clipShape(RoundedRectangle(cornerRadius: 8))
          .overlay(
            RoundedRectangle(cornerRadius: 8)
              .stroke(StudioLaunchPalette.border, lineWidth: 1)
          )
        }
        Text(spokenBible.errorMessage
             ?? "Say a book name or abbreviation, then the chapter and verse.")
          .font(.system(size: 8))
          .foregroundColor(spokenBible.errorMessage == nil
                           ? StudioLaunchPalette.muted : .red)

        consoleSectionLabel("PROGRAM")
        consolePanelButton("Bible overlay", symbol: "text.book.closed") {
          activeConsolePanel = .bible
        }
        consolePanelButton("Graphics and templates", symbol: "rectangle.on.rectangle") {
          activeConsolePanel = .graphics
        }
        consolePanelButton("Capture settings", symbol: "camera.aperture") {
          activeConsolePanel = .settings
        }

        consoleSectionLabel("MONITORING")
        consolePanelButton("Production audio", symbol: "waveform") {
          activeConsolePanel = .audio
        }
        consolePanelButton("Recording library", symbol: "film") {
          activeConsolePanel = .recording
        }
        consolePanelButton("All master controls", symbol: "slider.horizontal.3") {
          activeConsolePanel = .all
        }

        HStack(spacing: 4) {
          Circle()
            .fill(hub.connectedNodeCount > 0 ? Color.green : Color.orange)
            .frame(width: 6, height: 6)
          Text(
            hub.connectedNodeCount == 0
              ? hub.status.title
              : "\(hub.connectedNodeCount) camera node(s) connected"
          )
          .font(.system(size: 8, weight: .medium))
          .foregroundColor(StudioLaunchPalette.muted)
          .lineLimit(2)
        }
        .padding(.top, 3)
        if let error = hub.errorMessage {
          Text(error)
            .font(.system(size: 8))
            .foregroundColor(.red)
        }
      }
      .padding(8)
    }
    .frame(width: 198)
    .background(Color(red: 0.039, green: 0.039, blue: 0.039).opacity(0.82))
    .clipShape(RoundedRectangle(cornerRadius: 14))
    .overlay(
      RoundedRectangle(cornerRadius: 14)
        .stroke(
          Color(red: 0.224, green: 0.224, blue: 0.224).opacity(0.82),
          lineWidth: 1
        )
    )
  }

  private var consoleQuickControls: some View {
    VStack(spacing: 4) {
      HStack {
        Text("WI-FI SIGNAL")
          .font(.system(size: 9, weight: .bold))
          .foregroundColor(StudioLaunchPalette.muted)
        Spacer()
        Text(networkStatusText.uppercased())
          .font(.system(size: 9, weight: .bold))
          .foregroundColor(networkStatusColor)
      }
      HStack(spacing: 6) {
        consoleActionButton(
          cameraAutopilot.mode == .interval ? "AUTO CAM ON" : "AUTO CAM OFF",
          fill: cameraAutopilot.mode == .interval
            ? StudioLaunchPalette.blue
            : StudioLaunchPalette.panel.opacity(0.82)
        ) {
          cameraAutopilot.setMode(
            cameraAutopilot.mode == .off ? .interval : .off
          )
        }
        .frame(maxWidth: .infinity)
        Menu {
          ForEach([5, 10, 15, 30], id: \.self) { seconds in
            Button("\(seconds) sec") {
              cameraAutopilot.setInterval(Double(seconds))
            }
          }
        } label: {
          Text("\(Int(cameraAutopilot.intervalSeconds))s")
            .font(.system(size: 9, weight: .semibold))
            .foregroundColor(StudioLaunchPalette.text)
            .frame(width: 48, height: 30)
            .background(StudioLaunchPalette.panel.opacity(0.82))
            .clipShape(RoundedRectangle(cornerRadius: 7))
            .overlay(
              RoundedRectangle(cornerRadius: 7)
                .stroke(StudioLaunchPalette.border, lineWidth: 1)
            )
        }
      }
    }
    .padding(6)
    .frame(width: 198, height: 68)
    .background(Color(red: 0.039, green: 0.039, blue: 0.039).opacity(0.82))
    .clipShape(RoundedRectangle(cornerRadius: 14))
    .overlay(
      RoundedRectangle(cornerRadius: 14)
        .stroke(
          Color(red: 0.224, green: 0.224, blue: 0.224).opacity(0.82),
          lineWidth: 1
        )
    )
  }

  private var consoleCameraStrip: some View {
    let activeCameraCount = min(5, cameraManager.sources.count + 1)
    return HStack(spacing: 8) {
      Text("\(activeCameraCount)/5 CAMERAS")
        .font(.system(size: 9, weight: .bold))
        .multilineTextAlignment(.center)
        .foregroundColor(StudioLaunchPalette.text)
        .padding(.horizontal, 6)
        .frame(height: 28)
        .background(Color(red: 0.106, green: 0.118, blue: 0.125).opacity(0.855))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(
          RoundedRectangle(cornerRadius: 8)
            .stroke(StudioLaunchPalette.border, lineWidth: 1)
        )

      ScrollView(.horizontal, showsIndicators: false) {
        HStack(spacing: 8) {
          consoleCameraTile(
            title: "CAM 1",
            status: localCamera.status == .running
              ? "• ACTIVE"
              : localCamera.status.title.uppercased(),
            selected: compositionPipeline.selectedProgramSource == .local,
            preview: ZStack(alignment: .bottom) {
              LocalCameraPreviewRepresentable(
                previewView: localCamera.previewView
              )
              Text("MASTER CAMERA")
                .font(.system(size: 7, weight: .bold))
                .foregroundColor(StudioLaunchPalette.text)
                .padding(.horizontal, 4)
                .padding(.vertical, 2)
                .background(Color.black.opacity(0.65))
                .frame(maxWidth: .infinity)
                .multilineTextAlignment(.center)
            },
            width: 112
          ) {
            compositionPipeline.select(.local)
          }

          ForEach(2...5, id: \.self) { cameraNumber in
            let sourceIndex = cameraNumber - 2
            if cameraManager.sources.indices.contains(sourceIndex) {
              let source = cameraManager.sources[sourceIndex]
              consoleCameraTile(
                title: "CAM \(cameraNumber)",
                status: "ROT \(source.rotationDegrees)° • \(source.status.title.uppercased())",
                selected: compositionPipeline.selectedProgramSource == .remote(source.id),
                preview: RemoteCameraPreviewRepresentable(
                  previewView: source.previewView
                )
              ) {
                cameraManager.select(source)
                compositionPipeline.select(.remote(source.id))
              }
            } else {
              consoleCameraTile(
                title: "CAM \(cameraNumber)",
                status: "ROT 0° • UNAVAILABLE",
                selected: false,
                preview: ZStack {
                  Color.black.opacity(0.58)
                  Text("NO SIGNAL")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(StudioLaunchPalette.muted)
                },
                action: {}
              )
            }
          }
        }
      }
    }
    .frame(height: 112)
  }

  private var consoleTransitionPanel: some View {
    VStack(spacing: 2) {
      consoleActionButton(
        compositionPipeline.programTransitionEnabled
          ? "TRANSITIONS ON"
          : "TRANSITIONS OFF · HARD CUT",
        fill: compositionPipeline.programTransitionEnabled
          ? StudioLaunchPalette.blue
          : Color.clear,
        border: compositionPipeline.programTransitionEnabled
          ? StudioLaunchPalette.blue
          : Color.white.opacity(0.5),
        fillsWidth: true,
        height: 34
      ) {
        compositionPipeline.setProgramTransition(
          enabled: !compositionPipeline.programTransitionEnabled,
          type: compositionPipeline.programTransitionType,
          durationMs: compositionPipeline.programTransitionDurationMs
        )
      }

      if compositionPipeline.programTransitionEnabled {
        ScrollView(.horizontal, showsIndicators: false) {
          HStack(spacing: 5) {
            ForEach(0..<8, id: \.self) { index in
              consoleActionButton(
                ProgramCompositionPipeline.transitionNames[index],
                fill: Color.clear,
                border: Color.white.opacity(0.5),
                textColor: index == compositionPipeline.programTransitionType
                  ? StudioLaunchPalette.cyan
                  : StudioLaunchPalette.text,
                height: 34
              ) {
                compositionPipeline.setProgramTransition(
                  enabled: true,
                  type: index,
                  durationMs: compositionPipeline.programTransitionDurationMs
                )
              }
              .fixedSize()
            }
          }
        }
        .frame(height: 38)

        HStack(spacing: 8) {
          Text("DURATION \(compositionPipeline.programTransitionDurationMs) ms")
            .font(.system(size: 9, weight: .medium))
            .foregroundColor(StudioLaunchPalette.text)
            .frame(width: 96, alignment: .leading)
          Slider(
            value: Binding(
              get: { Double(compositionPipeline.programTransitionDurationMs) },
              set: { value in
                compositionPipeline.setProgramTransition(
                  enabled: true,
                  type: compositionPipeline.programTransitionType,
                  durationMs: Int(value.rounded())
                )
              }
            ), in: 100...3000, step: 100)
        }
        .frame(height: 30)
      }
    }
    .padding(.horizontal, 2)
    .frame(height: compositionPipeline.programTransitionEnabled ? 108 : 34)
    .clipShape(RoundedRectangle(cornerRadius: 10))
    .overlay(
      RoundedRectangle(cornerRadius: 10)
        .stroke(StudioLaunchPalette.border.opacity(0.65), lineWidth: 1)
    )
  }

  private var consoleAudioStatus: some View {
    Text(
      "Stream Audio: \(productionAudio.selectedInputName == "No input" ? "Master Microphone" : productionAudio.selectedInputName) · Noise reduction \(productionAudio.noiseReductionEnabled ? "on" : "off")"
    )
      .font(.system(size: 9, weight: .semibold))
    .fixedSize(horizontal: true, vertical: false)
    .foregroundColor(StudioLaunchPalette.text)
    .padding(.horizontal, 8)
    .padding(.vertical, 6)
    .background(Color(red: 0.106, green: 0.118, blue: 0.125).opacity(0.855))
    .clipShape(RoundedRectangle(cornerRadius: 8))
    .overlay(
      RoundedRectangle(cornerRadius: 8)
        .stroke(StudioLaunchPalette.border, lineWidth: 1)
    )
  }

  private var consolePerformancePanel: some View {
    VStack(alignment: .leading, spacing: 5) {
      Text("SMSTUDIO PERFORMANCE · LIVE DIAGNOSTICS")
        .font(.system(size: 10, weight: .bold))
        .foregroundColor(StudioLaunchPalette.text)
      Text("PROGRAM PIPELINE")
        .font(.system(size: 8, weight: .bold))
      Text("Program output: \(publishingManager.currentFPS) fps")
      Text("Program: \(compositionPipeline.status)")
      Text("Publishing: \(publishingManager.statusText)")
      Text("CAMERAS")
      Text("Local camera: \(localCamera.status.title)")
      Text("Remote cameras: \(cameraManager.sources.count)")
      Text("DEVICE")
      Text("Thermal status: \(String(describing: ProcessInfo.processInfo.thermalState))")
      Text(
        "Output: \(productionSettings.preferences.resolutionWidth)x\(productionSettings.preferences.resolutionHeight) @ \(productionSettings.preferences.frameRate) fps"
      )
    }
    .font(.system(size: 9))
    .foregroundColor(StudioLaunchPalette.muted)
    .padding(10)
    .background(Color.black.opacity(0.82))
    .clipShape(RoundedRectangle(cornerRadius: 12))
    .overlay(
      RoundedRectangle(cornerRadius: 12)
        .stroke(StudioLaunchPalette.border, lineWidth: 1)
    )
  }

  private var allProductionControls: some View {
    VStack(spacing: 12) {
      cameraPairingSection
      connectionsSection
      productionAudioSection
      programPublishingSection
      graphicsAndTemplatesSection
      bibleOverlaySection
      programTransitionsSection
      cameraAutopilotSection
      recordingAndClipsSection
      accountAndSubscriptionSection
      aiAssistantSection
      photographySection
      backgroundMusicSection
      productionSettingsSection
      mediaLibrarySection
      localCameraSection
      programOutputSection
      remoteCameraPreviewsSection
    }
  }

  @ViewBuilder
  private func consolePanelContents(_ panel: MasterConsolePanel) -> some View {
    switch panel {
    case .camera:
      localCameraSection
    case .audio:
      productionAudioSection
    case .publishing:
      programPublishingSection
    case .graphics:
      graphicsAndTemplatesSection
    case .effects:
      masterCameraEffectsSection
    case .bible:
      bibleOverlaySection
    case .recording:
      VStack(spacing: 12) {
        recordingAndClipsSection
        mediaLibrarySection
      }
    case .clips:
      clipsLibraryPanel
    case .settings:
      productionSettingsSection
    case .all:
      allProductionControls
    }
  }

  private var selectedProgramCameraTitle: String {
    switch compositionPipeline.selectedProgramSource {
    case .local:
      return "PROGRAM CAM 1"
    case .remote(let id):
      let cameraIndex = cameraManager.sources.firstIndex { $0.id == id }.map { $0 + 2 }
      return cameraIndex.map { "PROGRAM CAM \($0)" } ?? "PROGRAM CAM"
    case nil:
      return "NO PROGRAM CAM"
    }
  }

  private var networkStatusText: String {
    switch hub.status {
    case .stopped: return "Offline"
    case .starting: return "Starting"
    case .waitingForNetwork: return "Unavailable"
    case .waitingForCamera: return "Waiting"
    case .connected: return "Online"
    case .retrying: return "Retrying"
    case .failed: return "Unavailable"
    case .stopping: return "Stopping"
    }
  }

  private var networkStatusColor: Color {
    switch hub.status {
    case .connected, .waitingForCamera: return .green
    case .stopped, .failed, .waitingForNetwork: return .orange
    case .starting, .retrying, .stopping: return StudioLaunchPalette.muted
    }
  }

  private func consoleSectionLabel(_ title: String) -> some View {
    Text(title)
      .font(.system(size: 8, weight: .bold))
      .tracking(0.6)
      .foregroundColor(StudioLaunchPalette.muted)
      .padding(.top, 4)
      .padding(.leading, 3)
  }

  private func consoleActionButton(
    _ title: String,
    fill: Color = StudioLaunchPalette.panel.opacity(0.82),
    border: Color = StudioLaunchPalette.border.opacity(0.82),
    textColor: Color = StudioLaunchPalette.text,
    fillsWidth: Bool = false,
    height: CGFloat = 36,
    action: @escaping () -> Void
  ) -> some View {
    Button(action: action) {
      Text(title)
        .font(.system(size: 9, weight: .semibold))
        .lineLimit(1)
        .minimumScaleFactor(0.65)
        .foregroundColor(textColor)
        .padding(.horizontal, 6)
        .frame(maxWidth: fillsWidth ? .infinity : nil)
        .frame(height: height)
        .background(fill)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .overlay(
          RoundedRectangle(cornerRadius: 8)
            .stroke(border, lineWidth: 1)
        )
    }
    .buttonStyle(.plain)
  }

  private func consolePanelButton(
    _ title: String,
    symbol: String,
    action: @escaping () -> Void
  ) -> some View {
    Button(action: action) {
      HStack(spacing: 5) {
        Image(systemName: symbol)
          .frame(width: 13)
        Text(title)
          .lineLimit(1)
          .minimumScaleFactor(0.7)
        Spacer(minLength: 0)
      }
      .font(.system(size: 9, weight: .semibold))
      .foregroundColor(StudioLaunchPalette.text)
      .padding(.horizontal, 6)
      .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)
      .background(Color(red: 0.153, green: 0.153, blue: 0.153).opacity(0.82))
      .clipShape(RoundedRectangle(cornerRadius: 7))
      .overlay(
        RoundedRectangle(cornerRadius: 7)
          .stroke(
            Color(red: 0.282, green: 0.282, blue: 0.282).opacity(0.82),
            lineWidth: 1
          )
      )
    }
    .buttonStyle(.plain)
  }

  private func consoleCameraTile<Preview: View>(
    title: String,
    status: String,
    selected: Bool,
    preview: Preview,
    width: CGFloat = 152,
    action: @escaping () -> Void
  ) -> some View {
    Button(action: action) {
      VStack(spacing: 4) {
        HStack(spacing: 4) {
          Text(title)
            .font(.system(size: 11, weight: .bold))
            .foregroundColor(StudioLaunchPalette.text)
          Spacer(minLength: 2)
          Text(status.uppercased())
            .font(.system(size: 9, weight: .medium))
            .lineLimit(1)
            .minimumScaleFactor(0.65)
            .foregroundColor(selected ? .white : StudioLaunchPalette.muted)
        }
        .padding(.horizontal, 10)
        preview
          .frame(maxWidth: .infinity)
          .frame(height: 66)
          .background(Color.black)
          .clipShape(RoundedRectangle(cornerRadius: 8))
      }
      .padding(.top, 8)
      .padding(.bottom, 6)
      .frame(width: width, height: 100)
      .background(
        selected
          ? Color(red: 0.090, green: 0.176, blue: 0.314).opacity(0.82)
          : Color(red: 0.035, green: 0.047, blue: 0.071).opacity(0.78)
      )
      .clipShape(RoundedRectangle(cornerRadius: 12))
      .overlay(
        RoundedRectangle(cornerRadius: 12)
          .stroke(
            selected ? StudioLaunchPalette.blue : StudioLaunchPalette.border,
            lineWidth: 1
          )
      )
    }
    .buttonStyle(.plain)
  }

  private func isCenteredConsoleModal(_ panel: MasterConsolePanel) -> Bool {
    switch panel {
    case .clips, .effects:
      return true
    default:
      return false
    }
  }

  private func consoleModalOverlay(for panel: MasterConsolePanel, size: CGSize) -> some View {
    let widthFraction: CGFloat
    let heightFraction: CGFloat
    switch panel {
    case .clips:
      widthFraction = 0.94
      heightFraction = 0.86
    case .effects:
      widthFraction = 0.82
      heightFraction = 0.78
    default:
      widthFraction = 0.82
      heightFraction = 0.78
    }

    return ZStack {
      Color.black.opacity(0.42)
        .contentShape(Rectangle())
        .onTapGesture {
          activeConsolePanel = nil
        }
      consoleOverlayPanel(
        for: panel,
        width: size.width * widthFraction,
        height: size.height * heightFraction,
        isModal: true
      )
    }
    .frame(width: size.width, height: size.height)
  }

  private func consoleOverlayPanel(
    for panel: MasterConsolePanel,
    width: CGFloat = 198,
    height: CGFloat? = nil,
    isModal: Bool = false
  ) -> some View {
    ScrollView {
      VStack(alignment: .leading, spacing: 8) {
        HStack(spacing: 6) {
          Text(panel.title.uppercased())
            .font(.system(size: 9, weight: .bold))
            .foregroundColor(StudioLaunchPalette.text)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
          Spacer(minLength: 0)
          if panel.title == "Master camera effects" {
            Button("RESTORE DEFAULTS") {
              masterCameraEffects.selectLook("WARM")
            }
            .font(.system(size: 8, weight: .bold))
            .foregroundColor(StudioLaunchPalette.text)
            .padding(.horizontal, 8)
            .frame(height: 28)
            .background(StudioLaunchPalette.panel.opacity(0.82))
            .clipShape(RoundedRectangle(cornerRadius: 7))
            .overlay(
              RoundedRectangle(cornerRadius: 7)
                .stroke(StudioLaunchPalette.border.opacity(0.82), lineWidth: 1)
            )
            .buttonStyle(.plain)
          }
          Button(panel.title == "Clips library" ? "CLOSE" : "DONE") {
            activeConsolePanel = nil
          }
          .font(.system(size: 8, weight: .bold))
          .foregroundColor(StudioLaunchPalette.text)
          .padding(.horizontal, 8)
          .frame(height: 28)
          .background(StudioLaunchPalette.panel.opacity(0.82))
          .clipShape(RoundedRectangle(cornerRadius: 7))
          .overlay(
            RoundedRectangle(cornerRadius: 7)
              .stroke(StudioLaunchPalette.border.opacity(0.82), lineWidth: 1)
          )
          .buttonStyle(.plain)
        }
        consolePanelContents(panel)
          .groupBoxStyle(ProductionOverlayGroupBoxStyle())
      }
      .padding(8)
    }
    .frame(width: width, height: height)
    .background(Color.black.opacity(isModal ? 0.92 : 0.78))
    .clipShape(RoundedRectangle(cornerRadius: 14))
    .overlay(
      RoundedRectangle(cornerRadius: 14)
        .stroke(StudioLaunchPalette.border.opacity(0.82), lineWidth: 1)
    )
  }

  private func dashboardLifecycle<V: View>(_ view: V) -> some View {
        view
            .navigationTitle("Production Hub")
            .navigationBarTitleDisplayMode(.inline)
            .navigationBarHidden(true)
            .statusBarHidden()
            .onDisappear {
                productionAI.stop()
                spokenBible.stop()
                bibleSpeechEnabled = false
                hub.stop()
                localCamera.stop()
                cameraAutopilot.setSuspended(true)
            }
            .onAppear {
                productionAI.restoreAPIKey()
                productionAudio.onProductionAudioCaptureBegan = {
                    productionAI.beginAudioInput()
                }
                productionAudio.onProductionAudioSamples = { samples, sampleRate in
                    productionAI.appendAudioSamples(samples, sampleRate: sampleRate)
                    spokenBible.appendAudioSamples(samples, sampleRate: sampleRate)
                }
                productionAudio.onProductionAudioCaptureEnded = {
                    productionAI.endAudioInput()
                    spokenBible.stop()
                }
                accountManager.restoreSession()
                cameraAutopilot.setSuspended(scenePhase != .active)
                cameraAutopilot.setInterval(
                    Double(productionSettings.preferences.autopilotIntervalSeconds)
                )
                cameraAutopilot.setMode(
                    productionSettings.preferences.autopilotEnabled ? .interval : .off
                )
                if let layout = ProgramLayoutPreset(
                    rawValue: productionSettings.preferences.selectedLayout
                ) {
                    compositionPipeline.setLayout(layout)
                }
                compositionPipeline.setLocalMirrorEnabled(
                    productionSettings.preferences.localMirrorEnabled
                )
                compositionPipeline.setGraphicsEnabled(
                    productionSettings.preferences.graphicsEnabled
                )
                applyProductionSettings()
                localCamera.start()
                compositionPipeline.setRemoteSourceOrder(cameraManager.sources.map(\.id))
                compositionPipeline.setLocalCameraAvailable(localCamera.status == .running)
                cameraAutopilot.updateSources(
                    localAvailable: localCamera.status == .running,
                    remoteIDs: cameraManager.sources.map(\.id)
                )
            }
    }

    private func dashboardObservers<V: View>(_ view: V) -> some View {
        view
            .onChange(of: cameraManager.sources.map(\.id)) { remoteIDs in
                compositionPipeline.setRemoteSourceOrder(remoteIDs)
                cameraAutopilot.updateSources(
                    localAvailable: localCamera.status == .running,
                    remoteIDs: remoteIDs
                )
            }
            .onChange(of: localCamera.status) { status in
                compositionPipeline.setLocalCameraAvailable(status == .running)
                cameraAutopilot.updateSources(
                    localAvailable: status == .running,
                    remoteIDs: cameraManager.sources.map(\.id)
                )
            }
            .onChange(of: localCamera.position) { position in
                compositionPipeline.setLocalPosition(position)
            }
            .onChange(of: productionSettings.preferences.autopilotEnabled) { enabled in
                cameraAutopilot.setMode(enabled ? .interval : .off)
            }
            .onChange(of: productionSettings.preferences.localMirrorEnabled) { enabled in
                compositionPipeline.setLocalMirrorEnabled(enabled)
            }
            .onChange(of: productionSettings.preferences.graphicsEnabled) { enabled in
                compositionPipeline.setGraphicsEnabled(enabled)
            }
            .onChange(of: productionSettings.preferences) { _ in
                applyProductionSettings()
            }
            .onChange(of: productionAI.directive) { directive in
                guard let directive else { return }
                applyProductionAIDirective(directive)
            }
            .onChange(of: spokenBible.errorMessage) { error in
                if error != nil {
                    bibleSpeechEnabled = false
                }
            }
            .onChange(of: cameraAutopilot.mode) { mode in
                productionSettings.preferences.autopilotEnabled = mode != .off
            }
            .onChange(of: scenePhase) { phase in
                cameraAutopilot.setSuspended(phase != .active)
                if phase == .active {
                    accountManager.refreshSession()
                }
            }
            .onChange(of: accountManager.entitlements) { _ in
                mediaCaptureManager.refreshDailyRecordingEntitlement()
                publishingManager.enforceCurrentEntitlement()
                if !accountManager.entitlements.hasPremium {
                    photographyManager.stop()
                }
            }
    }

    private func dashboardSheets<V: View>(_ view: V) -> some View {
        view
            .fileImporter(
                isPresented: $showingTemplateImporter,
                allowedContentTypes: [.json, .zip],
                allowsMultipleSelection: false
            ) { result in
                if case .success(let urls) = result,
                   let url = urls.first {
                    do {
                        try graphicsManager.importTemplate(from: url)
                    } catch {
                        graphicsManager.errorMessage = error.localizedDescription
                    }
                }
            }
            .fileImporter(
                isPresented: $showingTemplateRestoreImporter,
                allowedContentTypes: [.json, .zip],
                allowsMultipleSelection: false
            ) { result in
                if case .success(let urls) = result,
                   let url = urls.first {
                    do {
                        try graphicsManager.restoreBackup(from: url)
                    } catch {
                        graphicsManager.errorMessage = error.localizedDescription
                    }
                }
            }
            .fileImporter(
                isPresented: $showingGraphicsImageImporter,
                allowedContentTypes: [.image],
                allowsMultipleSelection: false
            ) { result in
                if case .success(let urls) = result,
                   let url = urls.first {
                    do {
                        _ = try graphicsManager.importImage(from: url)
                    } catch {
                        graphicsManager.errorMessage = error.localizedDescription
                    }
                }
            }
            .fileImporter(
                isPresented: $showingMusicImporter,
                allowedContentTypes: [.audio],
                allowsMultipleSelection: false
            ) { result in
                if case .success(let urls) = result,
                   let url = urls.first {
                    backgroundMusic.load(url: url)
                }
            }
            .fileImporter(
                isPresented: $showingWhisperImporter,
                allowedContentTypes: [.data],
                allowsMultipleSelection: false
            ) { result in
                if case .success(let urls) = result,
                   let url = urls.first {
                    do {
                        try localWhisper.importModel(from: url)
                    } catch {
                        whisperImportError = error.localizedDescription
                    }
                }
            }
            .sheet(item: $playbackItem) { item in
                NavigationView {
                    MediaPlaybackView(item: item)
                        .navigationTitle(item.displayName)
                        .sheet(isPresented: $showingProgramLayoutEditor) {
                            ProgramLayoutEditor(pipeline: compositionPipeline)
                        }
                        .toolbar {
                            ToolbarItem(placement: .navigationBarTrailing) {
                                Button("Share") {
                                    presentMediaShareSheet(item)
                                }
                            }
                            ToolbarItem(placement: .navigationBarLeading) {
                                Button("Done") { playbackItem = nil }
                            }
                        }
                }
            }
            .sheet(item: $mediaItemToRename) { item in
                MediaRenameSheet(item: item) { newName in
                    mediaCaptureManager.rename(item, displayName: newName)
                    mediaItemToRename = nil
                } onCancel: {
                    mediaItemToRename = nil
                }
            }
    }

    private var cameraPairingSection: some View {
        GroupBox("Camera pairing") {
            VStack(spacing: 8) {
                Text(hub.pairingCode ?? "------")
                    .font(.system(.largeTitle, design: .monospaced).bold())
                    .tracking(5)
                    .accessibilityLabel(
                        hub.pairingCode.map { "Pairing code \($0)" }
                            ?? "No active pairing code"
                    )
                Text(hub.pairingCode == nil
                     ? "Start the Hub to create a temporary pairing code."
                     : "Enter this six-digit code on a compatible Remote Camera Node.")
                    .font(.footnote)
                    .foregroundColor(.secondary)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 6)
        }
    }

    private var connectionsSection: some View {
        GroupBox("Connections") {
            VStack(alignment: .leading, spacing: 8) {
                Text(hub.connectedNodeCount == 0
                     ? "No camera nodes connected."
                     : "\(hub.connectedNodeCount) camera node\(hub.connectedNodeCount == 1 ? "" : "s") connected.")
                    .font(.body)
                Text("Remote video preview and basic program-source selection.")
                    .font(.footnote)
                    .foregroundColor(.secondary)
                Text("Desktop SRT: \(hub.desktopOutput.status.title)")
                    .font(.footnote)
                    .foregroundColor(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private var productionAudioSection: some View {
        GroupBox("Production audio") {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(productionAudio.status.title)
                    Spacer()
                    Text(productionAudio.selectedInputName)
                        .foregroundColor(.secondary)
                        .lineLimit(1)
                }
                .font(.caption)
                if let error = productionAudio.errorMessage {
                    Text(error)
                        .foregroundColor(.red)
                        .font(.caption)
                }
                HStack {
                    VStack(alignment: .leading) {
                        Text("Program peak")
                        Text(String(format: "%.2f", productionAudio.programMeter.peak))
                            .monospacedDigit()
                    }
                    Spacer()
                    VStack(alignment: .leading) {
                        Text("Program RMS")
                        Text(String(format: "%.3f", productionAudio.programMeter.rms))
                            .monospacedDigit()
                    }
                    Spacer()
                    Text("\(productionAudio.sharedProgramOutput.encodedPacketCount) AAC packets")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                .font(.caption)
                HStack {
                    Text("Master")
                    Slider(
                        value: $productionAudio.masterVolume,
                        in: 0...2
                    )
                    Toggle("Mute", isOn: $productionAudio.masterMuted)
                }
                Toggle("Limiter", isOn: $productionAudio.limiterEnabled)
                Toggle("Noise suppression", isOn: $productionAudio.noiseReductionEnabled)
                Picker(
                    "Suppression backend",
                    selection: $productionAudio.noiseSuppressionMode
                ) {
                    ForEach(AudioNoiseSuppressionMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                .pickerStyle(.menu)
                .disabled(!productionAudio.noiseReductionEnabled)
                Text(productionAudio.noiseSuppressionStatus.message)
                    .font(.caption2)
                    .foregroundColor(.secondary)
                Toggle("Noise gate", isOn: $productionAudio.noiseGateEnabled)
                Toggle("Compressor", isOn: $productionAudio.compressorEnabled)
                Toggle("Duck during audio interruptions", isOn: $productionAudio.masterDuckingEnabled)
                if productionAudio.availableInputs.isEmpty {
                    Text("No external audio inputs detected.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                } else {
                    Picker("Audio input", selection: Binding(
                        get: { productionAudio.selectedInputUID ?? "" },
                        set: { uid in
                            if uid.isEmpty {
                                productionAudio.preferAutomaticInput()
                            } else {
                                productionAudio.selectInput(uid: uid)
                            }
                        }
                    )) {
                        Text("Automatic").tag("")
                        ForEach(productionAudio.availableInputs, id: \.uid) { input in
                            Text(input.portName).tag(input.uid)
                        }
                    }
                    .pickerStyle(.menu)
                }
                Text("Active: \(productionAudio.selectedInputName) | \(productionAudio.selectedInputFormat)")
                    .font(.caption)
                    .foregroundColor(.secondary)
                Picker(
                    "Preferred input rate",
                    selection: $productionAudio.preferredInputSampleRate
                ) {
                    ForEach(AudioInputSampleRatePreference.allCases) { preference in
                        Text(preference.title).tag(preference)
                    }
                }
                .pickerStyle(.menu)
                Text("The active route may negotiate a different format; verify the reported active rate for USB devices.")
                    .font(.caption2)
                    .foregroundColor(.secondary)
                Toggle("Route output to speaker", isOn: Binding(
                    get: { productionAudio.speakerOutputOverride },
                    set: { productionAudio.setSpeakerOutputOverride($0) }
                ))
                Text("Output: \(productionAudio.activeOutputName)")
                    .font(.caption)
                    .foregroundColor(.secondary)
                if !productionAudio.remotePacketDrops.isEmpty {
                    Text("Remote audio dropped packets:")
                        .font(.caption)
                    ForEach(Array(productionAudio.remotePacketDrops.keys), id: \.self) { id in
                        Text("\(id.uuidString.prefix(8)): \(productionAudio.remotePacketDrops[id] ?? 0)")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                }
                if productionAudio.localProcessingDrops > 0 {
                    Text("Local audio blocks skipped to protect the capture queue: \(productionAudio.localProcessingDrops)")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
                HStack {
                    TextField("EQ preset", text: $productionAudio.eqPresetName)
                        .textFieldStyle(.roundedBorder)
                    Button("Save EQ") {
                        productionAudio.saveEQPreset(name: productionAudio.eqPresetName)
                    }
                    .buttonStyle(.bordered)
                }
                if !productionAudio.eqPresetNames.isEmpty {
                    Picker("EQ preset", selection: $productionAudio.eqPresetName) {
                        ForEach(productionAudio.eqPresetNames, id: \.self) { name in
                            Text(name).tag(name)
                        }
                    }
                    .pickerStyle(.menu)
                    .onChange(of: productionAudio.eqPresetName) { name in
                        if name != "Flat" {
                            productionAudio.loadEQPreset(name: name)
                        } else {
                            productionAudio.eqGainsDb = Array(repeating: 0, count: 10)
                        }
                    }
                }
                DisclosureGroup("10-band EQ") {
                    ForEach(productionAudio.eqGainsDb.indices, id: \.self) { index in
                        VStack(alignment: .leading, spacing: 2) {
                            HStack {
                                Text(Self.eqBandLabels[index])
                                Spacer()
                                Text(String(format: "%.1f dB", productionAudio.eqGainsDb[index]))
                                    .monospacedDigit()
                            }
                            Slider(
                                value: Binding(
                                    get: { Double(productionAudio.eqGainsDb[index]) },
                                    set: { productionAudio.eqGainsDb[index] = Float($0) }
                                ),
                                in: -12...12
                            )
                        }
                    }
                }
                ForEach(productionAudio.channels) { channel in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(channel.isConnected ? channel.name : "\(channel.name) (offline)")
                            Spacer()
                            Toggle("Mute", isOn:
                                Binding(
                                    get: { channel.muted },
                                    set: { productionAudio.updateChannel(id: channel.id, muted: $0) }
                                )
                            )
                            Toggle("Solo", isOn:
                                Binding(
                                    get: { channel.solo },
                                    set: { productionAudio.updateChannel(id: channel.id, solo: $0) }
                                )
                            )
                        }
                        Slider(
                            value: Binding(
                                get: { Double(channel.volume) },
                                set: { productionAudio.updateChannel(id: channel.id, volume: Float($0)) }
                            ),
                            in: 0...2
                        )
                        AudioChannelEffectsControls(
                            channel: channel,
                            productionAudio: productionAudio
                        )
                    }
                }
                HStack {
                    Button(productionAudio.status.isActive ? "Stop audio" : "Start audio") {
                        if productionAudio.status.isActive {
                            productionAudio.stop()
                        } else {
                            productionAudio.start()
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(productionAudio.status == .requestingPermission)
                }
            }
        }
    }

    private var programPublishingSection: some View {
        GroupBox("Program publishing") {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(publishingManager.statusText)
                        .font(.headline)
                    Spacer()
                    Text(publishingManager.status == .publishing
                         ? formattedElapsed(publishingManager.elapsedSeconds)
                         : "")
                        .monospacedDigit()
                }
                Picker("Bitrate profile", selection: $publishingManager.bitrateProfile) {
                    ForEach(PublishingBitrateProfile.allCases) { profile in
                        Text(profile.title).tag(profile)
                    }
                }
                .pickerStyle(.menu)
                Text(String(
                    format: "Active bitrate: %.1f Mbps · %@",
                    Double(publishingManager.currentVideoBitrate) / 1_000_000,
                    publishingManager.networkInterfaceText
                ))
                    .font(.caption)
                    .foregroundColor(.secondary)
                Text(publishingManager.thermalStatusText)
                    .font(.caption)
                    .foregroundColor(.secondary)
                if publishingManager.status == .publishing
                    || publishingManager.status == .reconnecting
                    || publishingManager.status == .starting {
                    HStack {
                        Text("FPS")
                        Text("\(publishingManager.currentFPS)")
                        Spacer()
                        Text("Bytes")
                        Text(ByteCountFormatter.string(
                            fromByteCount: Int64(publishingManager.sentBytes),
                            countStyle: .binary
                        ))
                    }
                    .font(.caption)
                }
                if let error = publishingManager.errorMessage {
                    Text(error)
                        .foregroundColor(.red)
                        .font(.caption)
                }

                if publishingManager.destinations.isEmpty {
                    Text("No RTMP destinations configured.")
                        .foregroundColor(.secondary)
                        .font(.caption)
                } else {
                    Picker("Destination", selection: $publishingManager.selectedDestinationID) {
                        ForEach(publishingManager.destinations) { destination in
                            Text(destination.name).tag(Optional(destination.id))
                        }
                    }
                    .pickerStyle(.menu)
                }

                TextField("Destination name", text: $destinationName)
                    .textContentType(.name)
                    .textFieldStyle(.roundedBorder)
                TextField("RTMP or RTMPS server URL", text: $destinationServerURL)
                    .keyboardType(.URL)
                    .autocapitalization(.none)
                    .disableAutocorrection(true)
                    .textFieldStyle(.roundedBorder)
                SecureField("Stream key", text: $destinationStreamKey)
                    .textFieldStyle(.roundedBorder)

                HStack {
                    Button("Save destination") {
                        do {
                            try publishingManager.saveDestination(
                                name: destinationName,
                                serverURL: destinationServerURL,
                                streamKey: destinationStreamKey
                            )
                            destinationStreamKey = ""
                        } catch {
                            publishingManager.reportConfigurationError(error)
                        }
                    }
                    .buttonStyle(.bordered)

                    if let selectedID = publishingManager.selectedDestinationID,
                       let selected = publishingManager.destinations.first(where: { $0.id == selectedID }) {
                        Button(role: .destructive) {
                            do {
                                try publishingManager.deleteDestination(selected)
                            } catch {
                                publishingManager.reportConfigurationError(error)
                            }
                        } label: {
                            Text("Delete")
                        }
                    }
                }

                HStack {
                    Button(publishingManager.status == .publishing
                           || publishingManager.status == .starting
                           || publishingManager.status == .connecting
                           ? "Stop publishing"
                           : "Start publishing") {
                        if publishingManager.status == .publishing
                            || publishingManager.status == .starting
                            || publishingManager.status == .connecting {
                            publishingManager.stop()
                        } else {
                            publishingManager.start()
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(publishingManager.status == .publishing ? .red : .accentColor)

                    if publishingManager.status == .failed
                        || publishingManager.status == .reconnecting {
                        Button("Retry") {
                            publishingManager.retry()
                        }
                        .buttonStyle(.bordered)
                    }
                }
            }
        }
    }

    private var graphicsAndTemplatesSection: some View {
        GroupBox("Graphics and templates") {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    TextField("Search templates", text: $templateSearchText)
                        .textFieldStyle(.roundedBorder)
                    Menu {
                        Button("All categories") { selectedTemplateCategory = "all" }
                        ForEach(GraphicsTemplateCategory.allCases) { category in
                            Button(category.title) {
                                selectedTemplateCategory = category.rawValue
                            }
                        }
                    } label: {
                        Label(
                            selectedTemplateCategory == "all"
                                ? "Category"
                                : GraphicsTemplateCategory(rawValue: selectedTemplateCategory)?.title
                                    ?? selectedTemplateCategory,
                            systemImage: "line.3.horizontal.decrease"
                        )
                    }
                }
                Toggle("Favorites only", isOn: $showFavoriteTemplatesOnly)
                Button {
                    editingGraphicsTemplate = GraphicsTemplate(
                        id: "builtin:new",
                        title: "New template"
                    )
                } label: {
                    Label("Create template", systemImage: "plus")
                }
                .buttonStyle(.borderedProminent)
                if let preview = graphicsManager.previewTemplate {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Preview only · not included in program output")
                            .font(.caption)
                            .foregroundColor(.secondary)
                        GraphicsTemplateThumbnailView(
                            template: preview,
                            manager: graphicsManager
                        )
                        .frame(maxWidth: 260)
                        Button("Clear preview") {
                            graphicsManager.previewTemplate = nil
                        }
                        .buttonStyle(.bordered)
                    }
                }
                ForEach(filteredGraphicsTemplates) { template in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 10) {
                            GraphicsTemplateThumbnailView(
                                template: template,
                                manager: graphicsManager
                            )
                            .frame(width: 112)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(template.title)
                                    .font(.subheadline.weight(.semibold))
                                    .lineLimit(2)
                                Text("\(template.elements.count) layers · \(template.behavior)")
                                    .font(.caption2)
                                    .foregroundColor(.secondary)
                            }
                            Spacer(minLength: 2)
                            Button {
                                graphicsManager.setFavorite(
                                    template,
                                    isFavorite: !graphicsManager.isFavorite(template)
                                )
                            } label: {
                                Image(systemName: graphicsManager.isFavorite(template)
                                      ? "star.fill" : "star")
                            }
                            .accessibilityLabel(graphicsManager.isFavorite(template)
                                                ? "Remove favorite" : "Add favorite")
                        }
                        HStack {
                            if template.kind == "transition" {
                                Button("Apply transition") {
                                    compositionPipeline.setProgramTransition(
                                        enabled: true,
                                        type: template.transitionType,
                                        durationMs: compositionPipeline.programTransitionDurationMs
                                    )
                                }
                                .buttonStyle(.borderedProminent)
                            } else {
                                Button("Edit") { editingGraphicsTemplate = template }
                                    .buttonStyle(.bordered)
                                Button("Preview") { graphicsManager.preview(template) }
                                    .buttonStyle(.bordered)
                                if graphicsManager.activeTemplates.contains(where: { $0.id == template.id }) {
                                    Button("Deactivate") {
                                        graphicsManager.deactivate(template)
                                    }
                                    .buttonStyle(.bordered)
                                    .tint(.red)
                                } else {
                                    Button("Activate") { graphicsManager.activate(template) }
                                        .buttonStyle(.borderedProminent)
                                }
                            }
                            if !template.id.hasPrefix("builtin:") {
                                Menu {
                                    Button {
                                        exportTemplateShare(template)
                                    } label: {
                                        Label("Share template", systemImage: "square.and.arrow.up")
                                    }
                                    Button(role: .destructive) {
                                        graphicsManager.delete(template)
                                    } label: {
                                        Label("Delete template", systemImage: "trash")
                                    }
                                } label: {
                                    Image(systemName: "ellipsis")
                                }
                                .accessibilityLabel("Template actions")
                            }
                        }
                    }
                    .padding(.vertical, 4)
                }
                HStack {
                    TextField("Lower-third text", text: $lowerThirdText)
                        .textFieldStyle(.roundedBorder)
                    Button("Add") {
                        graphicsManager.create(
                            title: lowerThirdText.isEmpty ? "Custom text" : lowerThirdText,
                            elements: [
                                GraphicsElement(
                                    type: "text",
                                    x: 0.08,
                                    y: 0.82,
                                    width: 0.84,
                                    height: 0.10,
                                    text: lowerThirdText.isEmpty ? "Custom text" : lowerThirdText
                                )
                            ]
                        )
                        lowerThirdText = ""
                    }
                    .buttonStyle(.bordered)
                }
                HStack {
                    Button("Clear graphics") {
                        graphicsManager.clear()
                    }
                    .buttonStyle(.bordered)
                    if graphicsManager.previewTemplate != nil {
                        Button("Clear preview") {
                            graphicsManager.previewTemplate = nil
                        }
                        .buttonStyle(.bordered)
                    }
                    Button("Import") {
                        showingTemplateImporter = true
                    }
                    .buttonStyle(.bordered)
                    Button("Restore backup") {
                        showingTemplateRestoreImporter = true
                    }
                    .buttonStyle(.bordered)
                    Button("Export backup") {
                        exportTemplateBackup()
                    }
                    .buttonStyle(.bordered)
                }
                HStack {
                    Button("Import image / logo") {
                        showingGraphicsImageImporter = true
                    }
                    .buttonStyle(.bordered)
                    Text("\(graphicsManager.imageAssets.count) assets")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                if !graphicsManager.imageAssets.isEmpty {
                    ScrollView(.horizontal) {
                        HStack {
                            ForEach(graphicsManager.imageAssets) { asset in
                                VStack(spacing: 4) {
                                    if let image = UIImage(contentsOfFile: asset.url.path) {
                                        Image(uiImage: image)
                                            .resizable()
                                            .scaledToFit()
                                            .frame(width: 72, height: 48)
                                    }
                                    Text(asset.name)
                                        .font(.caption2)
                                        .lineLimit(1)
                                }
                                .frame(width: 80)
                            }
                        }
                    }
                }
                if let error = graphicsManager.errorMessage {
                    Text(error)
                        .foregroundColor(.red)
                        .font(.caption)
                }
            }
        }
    }

    private var filteredGraphicsTemplates: [GraphicsTemplate] {
        graphicsManager.library.filter { template in
            let matchesFavorite = !showFavoriteTemplatesOnly || graphicsManager.isFavorite(template)
            let matchesCategory = selectedTemplateCategory == "all"
                || template.category == selectedTemplateCategory
            let query = templateSearchText.trimmingCharacters(in: .whitespacesAndNewlines)
            let matchesSearch = query.isEmpty
                || template.title.localizedCaseInsensitiveContains(query)
                || template.category.localizedCaseInsensitiveContains(query)
            return matchesFavorite && matchesCategory && matchesSearch
        }
    }

    private var bibleOverlaySection: some View {
        GroupBox("Bible overlay") {
            VStack(alignment: .leading, spacing: 8) {
                TextField("Reference, for example John 3:16", text: $bibleReference)
                    .textFieldStyle(.roundedBorder)
                    .textInputAutocapitalization(.words)
                Button("Show verse") {
                    do {
                        showBibleReference(try hub.bibleRepository.lookup(bibleReference))
                    } catch {
                        bibleError = error.localizedDescription
                        bibleResult = nil
                    }
                }
                .buttonStyle(.borderedProminent)
                if let bibleError {
                    Text(bibleError)
                        .foregroundColor(.red)
                        .font(.caption)
                } else if let bibleResult {
                    Text(bibleResult.canonicalReference)
                        .font(.headline)
                    Text(bibleResult.text)
                        .font(.caption)
                }
            }
        }
    }

    private var programTransitionsSection: some View {
        GroupBox("Program transitions") {
            VStack(alignment: .leading, spacing: 8) {
                Toggle("Enable transitions", isOn: Binding(
                    get: { compositionPipeline.programTransitionEnabled },
                    set: { enabled in
                        compositionPipeline.setProgramTransition(
                            enabled: enabled,
                            type: compositionPipeline.programTransitionType,
                            durationMs: compositionPipeline.programTransitionDurationMs
                        )
                    }
                ))
                Picker("Effect", selection: Binding(
                    get: { compositionPipeline.programTransitionType },
                    set: { type in
                        compositionPipeline.setProgramTransition(
                            enabled: compositionPipeline.programTransitionEnabled,
                            type: type,
                            durationMs: compositionPipeline.programTransitionDurationMs
                        )
                    }
                )) {
                    ForEach(ProgramCompositionPipeline.transitionNames.indices, id: \.self) { index in
                        Text(ProgramCompositionPipeline.transitionNames[index])
                            .tag(index)
                    }
                }
                .pickerStyle(.menu)
                Stepper(
                    "Duration: \(compositionPipeline.programTransitionDurationMs) ms",
                    value: Binding(
                        get: { compositionPipeline.programTransitionDurationMs },
                        set: { duration in
                            compositionPipeline.setProgramTransition(
                                enabled: compositionPipeline.programTransitionEnabled,
                                type: compositionPipeline.programTransitionType,
                                durationMs: duration
                            )
                        }
                    ),
                    in: 100...3000,
                    step: 100
                )
                Text("Transitions are applied to program source changes and affect the program output.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
    }

    private var cameraAutopilotSection: some View {
        GroupBox("Camera autopilot") {
            VStack(alignment: .leading, spacing: 8) {
                Picker("Autopilot", selection: Binding(
                    get: { cameraAutopilot.mode },
                    set: { cameraAutopilot.setMode($0) }
                )) {
                    ForEach(CameraAutopilotMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                HStack {
                    Button(compositionPipeline.instantReplayActive
                           ? "Stop replay"
                           : "Instant replay") {
                        if compositionPipeline.instantReplayActive {
                            compositionPipeline.stopInstantReplay()
                        } else {
                            compositionPipeline.startInstantReplay(seconds: 10)
                        }
                    }
                    .modifier(ConditionalButtonStyle(
                        isProminent: compositionPipeline.instantReplayActive
                    ))
                    if let replayStatus = compositionPipeline.replayStatus {
                        Text(replayStatus)
                            .font(.caption)
                            .foregroundColor(.secondary)
                    }
                }
                if cameraAutopilot.mode == .interval {
                    Slider(
                        value: $cameraAutopilot.intervalSeconds,
                        in: 5...60,
                        step: 5
                    )
                    .onChange(of: cameraAutopilot.intervalSeconds) { value in
                        cameraAutopilot.setInterval(value)
                    }
                    Text("Switch every \(Int(cameraAutopilot.intervalSeconds)) seconds")
                        .font(.caption)
                }
            }
        }
    }

    private var recordingAndClipsSection: some View {
        GroupBox("Recording and clips") {
            VStack(alignment: .leading, spacing: 10) {
                if let remaining = mediaCaptureManager.dailyRecordingSecondsRemaining {
                    Text("Daily recording time remaining: \(formattedElapsed(TimeInterval(remaining)))")
                        .font(.caption)
                        .foregroundColor(remaining == 0 ? .red : .secondary)
                } else {
                    Text("Daily recording limit: none")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                HStack {
                    VStack(alignment: .leading) {
                        Text("Recording")
                            .font(.headline)
                        Text(mediaCaptureManager.recordingStatus == .idle
                             ? "Stopped"
                             : String(describing: mediaCaptureManager.recordingStatus).capitalized)
                            .font(.caption)
                        Text(formattedElapsed(mediaCaptureManager.recordingElapsedSeconds))
                            .monospacedDigit()
                            .font(.caption)
                    }
                    Spacer()
                    Button(mediaCaptureManager.recordingStatus == .initializing
                           ? "Cancel"
                           : (mediaCaptureManager.isRecording ? "Stop" : "Start")) {
                        if mediaCaptureManager.isRecording
                            || mediaCaptureManager.recordingStatus == .initializing {
                            mediaCaptureManager.stopRecording()
                        } else {
                            mediaCaptureManager.startRecording()
                        }
                    }
                    .disabled(mediaCaptureManager.recordingStatus == .finalizing)
                    .modifier(ConditionalButtonStyle(isProminent: mediaCaptureManager.isRecording))
                    .tint(mediaCaptureManager.isRecording ? .red : .accentColor)
                }
                if mediaCaptureManager.isRecording {
                    Button(mediaCaptureManager.recordingStatus == .paused ? "Resume" : "Pause") {
                        mediaCaptureManager.setRecordingPaused(
                            mediaCaptureManager.recordingStatus != .paused
                        )
                    }
                    .buttonStyle(.bordered)
                }

                Divider()

                HStack {
                    VStack(alignment: .leading) {
                        Text("Manual clip")
                            .font(.headline)
                        Text(mediaCaptureManager.clipStatus == .idle
                             ? "Stopped"
                             : String(describing: mediaCaptureManager.clipStatus).capitalized)
                            .font(.caption)
                        Text(formattedElapsed(mediaCaptureManager.clipElapsedSeconds))
                            .monospacedDigit()
                            .font(.caption)
                    }
                    Spacer()
                    Button(mediaCaptureManager.clipStatus == .initializing
                           ? "Cancel clip"
                           : (mediaCaptureManager.isClipRecording ? "Stop clip" : "Start clip")) {
                        if mediaCaptureManager.isClipRecording
                            || mediaCaptureManager.clipStatus == .initializing {
                            mediaCaptureManager.stopClip()
                        } else {
                            mediaCaptureManager.startClip()
                        }
                    }
                    .disabled(mediaCaptureManager.clipStatus == .finalizing)
                    .modifier(ConditionalButtonStyle(isProminent: mediaCaptureManager.isClipRecording))
                    .tint(mediaCaptureManager.isClipRecording ? .red : .accentColor)
                }
                if mediaCaptureManager.isClipRecording {
                    Button(mediaCaptureManager.clipStatus == .paused ? "Resume clip" : "Pause clip") {
                        mediaCaptureManager.setClipPaused(
                            mediaCaptureManager.clipStatus != .paused
                        )
                    }
                    .buttonStyle(.bordered)
                }
                if let error = mediaCaptureManager.errorMessage {
                    Text(error)
                        .foregroundColor(.red)
                        .font(.caption)
                }
                if let warning = mediaCaptureManager.storageWarning {
                    Label(warning, systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundColor(.orange)
                        .accessibilityLabel(warning)
                }
            }
        }
    }

    private var accountAndSubscriptionSection: some View {
        GroupBox("Account and subscription") {
            VStack(alignment: .leading, spacing: 8) {
                Text(accountManager.status)
                    .font(.headline)
                if accountManager.account == nil {
                    TextField("Email", text: $loginEmail)
                        .textContentType(.emailAddress)
                        .keyboardType(.emailAddress)
                        .textFieldStyle(.roundedBorder)
                    SecureField("Password", text: $loginPassword)
                        .textFieldStyle(.roundedBorder)
                    Button("Sign in") {
                        accountManager.login(email: loginEmail, password: loginPassword)
                    }
                    .buttonStyle(.borderedProminent)
                } else {
                    if let email = accountManager.account?.email {
                        Text(email).foregroundColor(.secondary)
                    }
                    Text(accountManager.entitlements.hasPremium
                         ? "Premium or trial active"
                         : "Free account")
                        .font(.caption)
                    if let expiry = accountManager.accessExpiresAt {
                        Text("Access refreshes at \(expiry.formatted(date: .omitted, time: .shortened)).")
                            .font(.caption2)
                            .foregroundColor(.secondary)
                    }
                    Button("Refresh account status") {
                        accountManager.refreshSession()
                    }
                    .buttonStyle(.bordered)
                    Button("Sign out") {
                        accountManager.logout()
                    }
                    .buttonStyle(.bordered)
                }
                if let error = accountManager.errorMessage {
                    Text(error).foregroundColor(.red).font(.caption)
                }
                if let checkoutStatus = accountManager.checkoutStatus {
                    Text(checkoutStatus)
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                TextField("Feedback", text: $feedbackMessage)
                    .textFieldStyle(.roundedBorder)
                Button("Send feedback") {
                    accountManager.submitFeedback(
                        category: "ios",
                        email: loginEmail,
                        message: feedbackMessage
                    )
                    feedbackMessage = ""
                }
                .buttonStyle(.bordered)
                Button("Load plans") {
                    accountManager.loadPlans()
                }
                .buttonStyle(.bordered)
                ForEach(accountManager.plans) { plan in
                    HStack {
                        Text(plan.name).font(.caption)
                        Spacer()
                        Button("Subscribe") {
                            accountManager.createCheckout(plan: plan) { url in
                                if let url {
                                    UIApplication.shared.open(url, options: [:]) { opened in
                                        if !opened {
                                            accountManager.checkoutLaunchFailed(
                                                "Unable to open the secure checkout page."
                                            )
                                        }
                                    }
                                }
                            }
                        }
                        .buttonStyle(.bordered)
                        .disabled(accountManager.checkoutPending)
                    }
                }
            }
        }
    }

    private var aiAssistantSection: some View {
        GroupBox("AI assistant") {
            VStack(alignment: .leading, spacing: 8) {
                Picker("Provider", selection: $productionAI.provider) {
                    ForEach(ProductionAIProvider.allCases) { provider in
                        Text(provider.title).tag(provider)
                    }
                }
                .pickerStyle(.segmented)
                if productionAI.provider != .off {
                    SecureField("Provider API key", text: $productionAI.apiKey)
                        .textFieldStyle(.roundedBorder)
                }
                HStack {
                    Button(productionAI.status == "AI assistant stopped"
                           ? "Start AI"
                           : "Stop AI") {
                        if productionAI.status == "AI assistant stopped" {
                            productionAI.start()
                        } else {
                            productionAI.stop()
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    Button("Speak Bible reference") {
                        spokenBible.start { transcript in
                            handleSpokenBibleTranscript(transcript)
                        }
                    }
                    .buttonStyle(.bordered)
                    Button("Stop speech") {
                        spokenBible.stop()
                    }
                    .buttonStyle(.bordered)
                }
                Toggle("Analyze live production audio with AI",
                       isOn: $productionAI.audioAnalysisEnabled)
                Text("When enabled, the running AI assistant sends the Master audio mix in short chunks to the selected provider. Master audio must be running; turn this off to keep audio out of live AI analysis.")
                    .font(.caption)
                    .foregroundColor(.secondary)
                Toggle("Allow AI to display Bible passages",
                       isOn: $productionAI.allowsBibleActions)
                Toggle("Allow AI to clear graphics",
                       isOn: $productionAI.allowsClearActions)
                Toggle("Allow AI to display sermon points",
                       isOn: $productionAI.allowsSermonPoints)
                Toggle("Allow AI to control camera autopilot",
                       isOn: $productionAI.allowsAutocam)
                Text(productionAI.status).font(.caption)
                if !spokenBible.transcript.isEmpty {
                    Text(spokenBible.transcript).font(.caption)
                }
                Text(localWhisper.status).font(.caption)
                Button("Import Whisper GGML") {
                    showingWhisperImporter = true
                }
                .buttonStyle(.bordered)
                if let error = productionAI.errorMessage
                    ?? spokenBible.errorMessage
                    ?? whisperImportError {
                    Text(error).foregroundColor(.red).font(.caption)
                }
            }
        }
    }

    private var photographySection: some View {
        GroupBox("Photography") {
            VStack(alignment: .leading, spacing: 8) {
                if !accountManager.entitlements.hasPremium {
                    Text("Photography is available to Premium users. Review plans in Account & subscriptions.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }
                Text(photographyManager.status).font(.headline)
                Picker("Photo filter", selection: $photographyManager.selectedFilter) {
                    ForEach(PhotographyFilter.allCases) { filter in
                        Text(filter.title).tag(filter)
                    }
                }
                .pickerStyle(.menu)
                HStack {
                    Button("Start camera") {
                        photographyManager.start()
                    }
                    .buttonStyle(.bordered)
                    .disabled(!accountManager.entitlements.hasPremium)
                    Button("Switch") {
                        photographyManager.switchCamera()
                    }
                    .buttonStyle(.bordered)
                    .disabled(!accountManager.entitlements.hasPremium)
                    Button("Capture") {
                        photographyManager.capture()
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(!accountManager.entitlements.hasPremium)
                    Button("Stop") {
                        photographyManager.stop()
                    }
                    .buttonStyle(.bordered)
                }
                PhotographyTemplateEditor(manager: photographyManager)
                if let error = photographyManager.errorMessage {
                    Text(error).foregroundColor(.red).font(.caption)
                }
                ForEach(photographyManager.items.prefix(12)) { item in
                    HStack {
                        Text(item.url.lastPathComponent).lineLimit(1)
                        Spacer()
                        Button(role: .destructive) {
                            photographyManager.delete(item)
                        } label: {
                            Image(systemName: "trash")
                        }
                    }
                }
            }
        }
    }

    private var backgroundMusicSection: some View {
        GroupBox("Background music") {
            VStack(alignment: .leading, spacing: 8) {
                Text(backgroundMusic.status).font(.headline)
                Text(backgroundMusic.interruptionStatus)
                    .font(.caption)
                    .foregroundColor(.secondary)
                if let error = backgroundMusic.errorMessage {
                    Text(error).font(.caption).foregroundColor(.red)
                }
                Slider(
                    value: Binding(
                        get: { Double(backgroundMusic.volume) },
                        set: { backgroundMusic.setVolume(Float($0)) }
                    ),
                    in: 0...1
                )
                HStack {
                    Button(backgroundMusic.isPlaying ? "Pause" : "Play") {
                        backgroundMusic.isPlaying
                            ? backgroundMusic.pause()
                            : backgroundMusic.play()
                    }
                    .buttonStyle(.borderedProminent)
                    Button("Stop") {
                        backgroundMusic.stop()
                    }
                    .buttonStyle(.bordered)
                    Button("Choose music") {
                        showingMusicImporter = true
                    }
                    .buttonStyle(.bordered)
                }
                Text("Choose an audio file in device Files.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            }
        }
    }

    private var productionSettingsSection: some View {
        GroupBox("Production settings") {
            VStack(alignment: .leading, spacing: 8) {
                Picker("Resolution", selection:
                    Binding(
                        get: { "\(productionSettings.preferences.resolutionWidth)x\(productionSettings.preferences.resolutionHeight)" },
                        set: { value in
                            if value == "1280x720" {
                                productionSettings.preferences.resolutionWidth = 1280
                                productionSettings.preferences.resolutionHeight = 720
                            } else {
                                productionSettings.preferences.resolutionWidth = 1920
                                productionSettings.preferences.resolutionHeight = 1080
                            }
                        }
                    )
                ) {
                    Text("720p").tag("1280x720")
                    Text("1080p").tag("1920x1080")
                }
                .pickerStyle(.segmented)
                .disabled(outputConfigurationLocked)
                Stepper(
                    "Frame rate: \(productionSettings.preferences.frameRate)",
                    value: Binding(
                        get: { productionSettings.preferences.frameRate },
                        set: { productionSettings.preferences.frameRate = $0 }
                    ),
                    in: 24...30
                )
                .disabled(outputConfigurationLocked)
                Text("Video format applies to the program, recordings, and streaming. Stop active recording or publishing before changing it.")
                    .font(.caption)
                    .foregroundColor(.secondary)
                Toggle("Local camera mirror",
                       isOn: $productionSettings.preferences.localMirrorEnabled)
                Toggle("Graphics by default",
                       isOn: $productionSettings.preferences.graphicsEnabled)
                Toggle("Autopilot",
                       isOn: $productionSettings.preferences.autopilotEnabled)
                Toggle("Monitor audio",
                       isOn: $productionSettings.preferences.monitorAudioEnabled)
                Text("Use headphones while monitoring to avoid acoustic feedback.")
                    .font(.caption)
                    .foregroundColor(.secondary)
                HStack {
                    Button("Save settings") {
                        productionSettings.preferences.selectedLayout =
                            compositionPipeline.layoutPreset.rawValue
                        productionSettings.preferences.autopilotIntervalSeconds =
                            Int(cameraAutopilot.intervalSeconds)
                        productionSettings.save()
                    }
                    .buttonStyle(.borderedProminent)
                    Button("Reset") {
                        productionSettings.reset()
                    }
                    .buttonStyle(.bordered)
                    .disabled(outputConfigurationLocked)
                }
                if let error = productionSettings.errorMessage {
                    Text(error).foregroundColor(.red).font(.caption)
                }
            }
        }
    }

    private var mediaLibrarySection: some View {
        GroupBox("Media library") {
            VStack(alignment: .leading, spacing: 8) {
                if let error = mediaCaptureManager.library.errorMessage
                    ?? mediaCatalogManager.errorMessage {
                    Text(error)
                        .font(.caption)
                        .foregroundColor(.red)
                }
                mediaLibrarySection(
                    title: "Recordings",
                    items: mediaCaptureManager.library.recordings
                )
                Divider()
                mediaLibrarySection(
                    title: "Clips",
                    items: mediaCaptureManager.library.clips
                )
            }
        }
    }

    private var clipsLibraryPanel: some View {
        GroupBox("Clips") {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("\(mediaCaptureManager.library.clips.count) clips")
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                    Button {
                        mediaCaptureManager.library.refresh()
                        mediaCatalogManager.refresh()
                    } label: {
                        Label("Refresh", systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(.bordered)
                }
                if let error = mediaCaptureManager.library.errorMessage
                    ?? mediaCatalogManager.errorMessage {
                    Text(error)
                        .font(.caption)
                        .foregroundColor(.red)
                }
                mediaLibrarySection(
                    title: "Clips",
                    items: mediaCaptureManager.library.clips
                )
            }
        }
    }

    private var masterCameraEffectsSection: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 10) {
                Toggle("Enable effects on Program CAM 1", isOn: $masterCameraEffects.isEnabled)
                Text("Effects are applied to the local Master camera's program feed.")
                    .font(.caption)
                    .foregroundColor(.secondary)
                Text("FILM LOOKS")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(StudioLaunchPalette.muted)
                Text("Apply a balanced starting grade, then refine it with the controls below.")
                    .font(.system(size: 9))
                    .foregroundColor(StudioLaunchPalette.muted)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(["NATURAL", "CINEMA", "WARM", "MONO"], id: \.self) { look in
                            Button(look) {
                                masterCameraEffects.selectLook(look)
                            }
                            .buttonStyle(.bordered)
                        }
                    }
                }
                Text("LOW-LIGHT")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(StudioLaunchPalette.muted)
                Toggle(
                    "Automatic low-light enhancement",
                    isOn: $masterCameraEffects.settings.automaticLowLight
                )
                Text("COLOR & EXPOSURE")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(StudioLaunchPalette.muted)
                masterEffectSlider("Exposure compensation (EV)", keyPath: \.exposureEV, range: -3...3)
                masterEffectSlider("Brightness", keyPath: \.brightness, range: -1...1)
                masterEffectSlider("Contrast", keyPath: \.contrast, range: 0...2)
                masterEffectSlider("Highlights", keyPath: \.highlights, range: -1...1)
                masterEffectSlider("Shadows", keyPath: \.shadows, range: -1...1)
                masterEffectSlider("Whites", keyPath: \.whites, range: -1...1)
                masterEffectSlider("Blacks", keyPath: \.blacks, range: -1...1)
                masterEffectSlider("Temperature", keyPath: \.temperature, range: -1...1)
                masterEffectSlider("Tint", keyPath: \.tint, range: -1...1)
                masterEffectSlider("Saturation", keyPath: \.saturation, range: -1...1)
                masterEffectSlider("Vibrance", keyPath: \.vibrance, range: -1...1)
                Toggle("Monochrome", isOn: $masterCameraEffects.settings.monochrome)
                Text("STYLIZED EFFECTS")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(StudioLaunchPalette.muted)
                masterEffectSlider("Film grain", keyPath: \.filmGrain, range: 0...1)
                masterEffectSlider(
                    "Chromatic aberration",
                    keyPath: \.chromaticAberration,
                    range: 0...0.02
                )
                masterEffectSlider("Vignette", keyPath: \.vignette, range: 0...1)
                if let error = masterCameraEffects.errorMessage {
                    Text(error)
                        .font(.caption)
                        .foregroundColor(.red)
                }
            }
        }
    }

    private func masterEffectSlider(
        _ title: String,
        keyPath: WritableKeyPath<RemoteCameraEffectsSettings, Float>,
        range: ClosedRange<Float>
    ) -> some View {
        let value = Binding<Double>(
            get: { Double(masterCameraEffects.settings[keyPath: keyPath]) },
            set: { masterCameraEffects.settings[keyPath: keyPath] = Float($0) }
        )
        return VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(title)
                Spacer()
                Text(String(format: "%.2f", value.wrappedValue))
                    .monospacedDigit()
                    .foregroundColor(.secondary)
            }
            Slider(value: value, in: Double(range.lowerBound)...Double(range.upperBound))
        }
    }

    private var localCameraSection: some View {
        GroupBox("Local camera") {
            VStack(spacing: 10) {
                GeometryReader { geometry in
                    LocalCameraPreviewRepresentable(previewView: localCamera.previewView)
                        .aspectRatio(16.0 / 9.0, contentMode: .fit)
                        .background(Color.black)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                        .gesture(
                            DragGesture(minimumDistance: 0)
                                .onEnded { value in
                                    localCamera.setFocusAndExposure(
                                        at: CGPoint(
                                            x: min(max(value.location.x / geometry.size.width, 0), 1),
                                            y: min(max(value.location.y / geometry.size.height, 0), 1)
                                        )
                                    )
                                }
                        )
                }
                .aspectRatio(16.0 / 9.0, contentMode: .fit)
                HStack {
                    Text(localCamera.status.title)
                    Spacer()
                    if localCamera.width > 0 {
                        Text("\(localCamera.width)x\(localCamera.height)")
                            .foregroundColor(.secondary)
                    }
                }
                .font(.caption)
                if let error = localCamera.errorMessage {
                    Text(error)
                        .foregroundColor(.red)
                        .font(.caption)
                }
                HStack {
                    Button("Switch camera") {
                        localCamera.switchCamera()
                    }
                    .buttonStyle(.bordered)
                    Button(localCamera.status == .running ? "Stop camera" : "Start camera") {
                        if localCamera.status == .running {
                            localCamera.stop()
                        } else {
                            localCamera.start()
                        }
                    }
                    .buttonStyle(.borderedProminent)
                }
                if localCamera.availableCameras.count > 1 {
                    Picker("Camera device", selection: Binding(
                        get: { localCamera.activeCameraID ?? "" },
                        set: { localCamera.selectCamera(deviceID: $0) }
                    )) {
                        ForEach(localCamera.availableCameras) { camera in
                            Text(camera.name).tag(camera.id)
                        }
                    }
                }
                if localCamera.status == .running {
                    VStack(alignment: .leading) {
                        HStack {
                            Text("Zoom")
                            Spacer()
                            Text(String(format: "%.1fx", localCamera.zoomFactor))
                        }
                        Slider(
                            value: Binding(
                                get: { Double(localCamera.zoomFactor) },
                                set: { localCamera.setZoom(CGFloat($0)) }
                            ),
                            in: Double(localCamera.minZoomFactor)...Double(max(localCamera.maxZoomFactor, localCamera.minZoomFactor))
                        )
                    }
                    VStack(alignment: .leading) {
                        Text("Exposure compensation")
                            .font(.caption)
                        Slider(value: $localCamera.exposureCompensation,
                               in: localCamera.exposureCompensationRange)
                            .disabled(localCamera.manualExposureEnabled)
                        .onChange(of: localCamera.exposureCompensation) { value in
                            localCamera.setExposureCompensation(value)
                        }
                        if localCamera.supportsManualWhiteBalance {
                            Text("White balance Kelvin")
                                .font(.caption)
                            Slider(
                                value: Binding(
                                    get: { Double(localCamera.whiteBalanceKelvin) },
                                    set: { localCamera.setWhiteBalanceKelvin(Int($0)) }
                                ),
                                in: 2800...10000,
                                step: 100
                            )
                        }
                        Text("Manual ISO and shutter")
                            .font(.caption)
                        if localCamera.supportedShutterDenominators.isEmpty {
                            Text("Manual exposure is unavailable for this camera format.")
                                .font(.caption)
                                .foregroundColor(.secondary)
                        } else {
                            Toggle("Enable manual exposure",
                                   isOn: Binding(
                                    get: { localCamera.manualExposureEnabled },
                                    set: { enabled in
                                        if enabled {
                                            localCamera.setISOAndShutter(
                                                iso: localCamera.iso,
                                                denominator: localCamera.shutterDenominator
                                            )
                                        } else {
                                            localCamera.setAutomaticExposure()
                                        }
                                    }
                                   ))
                            if localCamera.manualExposureEnabled {
                                Slider(value: $localCamera.iso,
                                       in: localCamera.isoRange)
                                    .onChange(of: localCamera.iso) { _ in
                                    localCamera.setISOAndShutter(
                                        iso: localCamera.iso,
                                        denominator: localCamera.shutterDenominator
                                    )
                                }
                                Slider(
                                    value: $localCamera.shutterDenominator,
                                    in: localCamera.shutterDenominatorRange,
                                    step: 1
                                )
                                .onChange(of: localCamera.shutterDenominator) { _ in
                                    localCamera.setISOAndShutter(
                                        iso: localCamera.iso,
                                        denominator: localCamera.shutterDenominator
                                    )
                                }
                            }
                        }
                        if localCamera.supportsManualFocus {
                            Text("Manual focus")
                                .font(.caption)
                            Slider(
                                value: Binding(
                                    get: { localCamera.focusPosition },
                                    set: { localCamera.setManualFocus(position: $0) }
                                ),
                                in: 0...1
                            )
                        }
                    }
                    HStack {
                        Toggle("Lock focus/exposure", isOn:
                            Binding(
                                get: { localCamera.focusAndExposureLocked },
                                set: { _ in localCamera.toggleFocusAndExposureLock() }
                            )
                        )
                        Toggle("Lock white balance", isOn:
                            Binding(
                                get: { localCamera.whiteBalanceLocked },
                                set: { _ in localCamera.toggleWhiteBalanceLock() }
                            )
                        )
                    }
                    .toggleStyle(.button)
                    GroupBox("Camera presets") {
                        VStack(alignment: .leading, spacing: 8) {
                            TextField("Preset name", text: $cameraPresetName)
                                .textFieldStyle(.roundedBorder)
                            HStack {
                                Button("Save preset") {
                                    cameraPresetManager.save(
                                        CameraPreset(
                                            name: cameraPresetName,
                                            position: localCamera.position,
                                            zoom: Float(localCamera.zoomFactor),
                                            exposureCompensation: localCamera.exposureCompensation,
                                            whiteBalanceKelvin: localCamera.whiteBalanceKelvin,
                                            iso: localCamera.iso,
                                            shutterDenominator: localCamera.shutterDenominator,
                                            deviceID: localCamera.activeCameraID,
                                            manualExposureEnabled: localCamera.manualExposureEnabled,
                                            manualFocusEnabled: localCamera.manualFocusEnabled,
                                            focusPosition: localCamera.focusPosition,
                                            whiteBalanceManual: localCamera.whiteBalanceLocked
                                        )
                                    )
                                    if cameraPresetManager.errorMessage == nil {
                                        cameraPresetName = ""
                                    }
                                }
                                .buttonStyle(.bordered)
                            }
                            ForEach(cameraPresetManager.presets(
                                forDeviceID: localCamera.activeCameraID
                            )) { preset in
                                HStack {
                                    Text(preset.name)
                                    Spacer()
                                    Button("Apply") {
                                        cameraPresetManager.apply(preset, camera: localCamera)
                                    }
                                    .buttonStyle(.bordered)
                                    Button(role: .destructive) {
                                        cameraPresetManager.delete(preset)
                                    } label: {
                                        Image(systemName: "trash")
                                    }
                                }
                            }
                            if let error = cameraPresetManager.errorMessage {
                                Text(error).foregroundColor(.red).font(.caption)
                            }
                        }
                    }
                }
            }
        }
    }

    private var programOutputSection: some View {
        GroupBox("Program output") {
            VStack(spacing: 10) {
                ProgramOutputPreviewRepresentable(previewView: compositionPipeline.outputPreviewView)
                    .aspectRatio(16.0 / 9.0, contentMode: .fit)
                    .background(Color.black)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                Text(compositionPipeline.status)
                    .font(.caption)
                    .foregroundColor(.secondary)
                Picker("Layout", selection: Binding(
                    get: { compositionPipeline.layoutPreset },
                    set: {
                        compositionPipeline.setLayout($0)
                        productionSettings.preferences.selectedLayout = $0.rawValue
                    }
                )) {
                    ForEach(ProgramLayoutPreset.allCases) { preset in
                        Text(preset.title).tag(preset)
                    }
                }
                .pickerStyle(.segmented)
                if compositionPipeline.layoutPreset == .custom {
                    Button("Edit custom layout positions") {
                        showingProgramLayoutEditor = true
                    }
                    .buttonStyle(.bordered)
                }
                if let error = compositionPipeline.errorMessage {
                    Text(error)
                        .foregroundColor(.red)
                        .font(.caption)
                }
                HStack {
                    Button("Use local camera") {
                        localCamera.status == .running
                            ? compositionPipeline.select(.local)
                            : compositionPipeline.select(nil)
                    }
                    .modifier(ConditionalButtonStyle(
                        isProminent: compositionPipeline.selectedProgramSource == .local
                    ))
                    ForEach(cameraManager.sources) { source in
                        Button(source.name) {
                            compositionPipeline.select(.remote(source.id))
                        }
                        .modifier(ConditionalButtonStyle(
                            isProminent: compositionPipeline.selectedProgramSource == .remote(source.id)
                        ))
                    }
                }
            }
        }
    }

    private var remoteCameraPreviewsSection: some View {
        GroupBox("Remote camera previews") {
            if cameraManager.sources.isEmpty {
                VStack(spacing: 8) {
                    Image(systemName: "video.slash")
                        .font(.title)
                        .foregroundColor(.secondary)
                    Text("No remote cameras connected.")
                        .foregroundColor(.secondary)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 180)
            } else {
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 150), spacing: 12)],
                    spacing: 12
                ) {
                    ForEach(cameraManager.sources) { source in
                        let selected = cameraManager.selectedSourceID == source.id
                        RemoteCameraPreviewCard(
                            source: source,
                            selected: selected,
                            onSelect: { cameraManager.select(source) }
                        )
                    }
                }
            }
        }
    }

    private func formattedElapsed(_ elapsed: TimeInterval) -> String {
        let seconds = Int(elapsed)
        let hours = seconds / 3600
        let minutes = (seconds % 3600) / 60
        let remaining = seconds % 60
        return hours > 0
            ? String(format: "%02d:%02d:%02d", hours, minutes, remaining)
            : String(format: "%02d:%02d", minutes, remaining)
    }

    @ViewBuilder
    private func mediaLibrarySection(title: String, items: [MasterMediaItem]) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.headline)
            if items.isEmpty {
                Text("No \(title.lowercased()) yet.")
                    .font(.caption)
                    .foregroundColor(.secondary)
            } else {
                ForEach(items) { item in
                    let metadata = mediaCatalogManager.entry(for: item.url)
                    HStack {
                        Button {
                            playbackItem = item
                        } label: {
                            VStack(alignment: .leading) {
                                Text(item.displayName)
                                    .lineLimit(1)
                                Text("\(ByteCountFormatter.string(fromByteCount: item.fileSizeBytes, countStyle: .file)) · \(item.createdAt.formatted(date: .abbreviated, time: .shortened))")
                                    .font(.caption2)
                                    .foregroundColor(.secondary)
                                if let metadata {
                                    Text("\(metadata.status.title) · \(formattedMediaDuration(metadata.durationSeconds))")
                                        .font(.caption2)
                                        .foregroundColor(metadata.status == .corrupt
                                                         || metadata.status == .interrupted
                                                         ? .orange : .secondary)
                                }
                            }
                        }
                        Spacer()
                        Button {
                            presentMediaShareSheet(item)
                        } label: {
                            Image(systemName: "square.and.arrow.up")
                        }
                        .accessibilityLabel("Share \(item.displayName) with media metadata")
                        Button {
                            mediaItemToRename = item
                        } label: {
                            Image(systemName: "pencil")
                        }
                        .accessibilityLabel("Rename \(item.displayName)")
                        if let metadata,
                           metadata.status == .orphaned || metadata.status == .interrupted {
                            Button("Recover") {
                                mediaCatalogManager.recover(metadata)
                            }
                            .font(.caption)
                            .accessibilityLabel("Recover \(item.displayName)")
                        }
                        Button(role: .destructive) {
                            mediaCaptureManager.delete(item)
                        } label: {
                            Image(systemName: "trash")
                        }
                    }
                }
            }
        }
    }

    private func presentMediaShareSheet(_ item: MasterMediaItem) {
        let metadata = mediaCatalogManager.entry(for: item.url)
        let source = MediaShareItemSource(item: item, metadata: metadata)
        presentShareSheet(activityItems: [source])
    }

    private func formattedMediaDuration(_ duration: TimeInterval) -> String {
        guard duration.isFinite, duration > 0 else { return "Duration checking" }
        let seconds = Int(duration)
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }

    private func exportTemplateBackup() {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("smstudio-template-backup.zip")
        do {
            try graphicsManager.exportBackup(to: url)
            presentShareSheet(url: url)
        } catch {
            graphicsManager.errorMessage = error.localizedDescription
        }
    }

    private func exportTemplateShare(_ template: GraphicsTemplate) {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("smstudio-template-\(UUID().uuidString).zip")
        do {
            try graphicsManager.exportTemplate(template, to: url)
            presentShareSheet(url: url)
        } catch {
            graphicsManager.errorMessage = error.localizedDescription
        }
    }

    private var statusColor: Color {
        switch hub.status {
        case .stopped, .failed:
            return .red
        case .starting, .waitingForNetwork, .retrying, .stopping:
            return .orange
        case .waitingForCamera:
            return .yellow
        case .connected:
            return .green
        }
    }
}

private struct ConditionalButtonStyle: ViewModifier {
    let isProminent: Bool

    @ViewBuilder
    func body(content: Content) -> some View {
        if isProminent {
            content.buttonStyle(.borderedProminent)
        } else {
            content.buttonStyle(.bordered)
        }
    }
}

private enum PhotographyTemplateElement: Hashable, Identifiable {
    case name
    case headline
    case subheadline
    case logo
    case additionalLogo(String)

    var id: String {
        switch self {
        case .name: return "name"
        case .headline: return "headline"
        case .subheadline: return "subheadline"
        case .logo: return "logo"
        case let .additionalLogo(id): return "logo:\(id)"
        }
    }

    var title: String {
        switch self {
        case .name: return "Name"
        case .headline: return "Headline"
        case .subheadline: return "Subheadline"
        case .logo: return "Logo"
        case .additionalLogo: return "Extra logo"
        }
    }
}

private struct PhotographyTemplateEditor: View {
    @ObservedObject var manager: PhotographyManager
    @State private var draft = PhotographyEventTemplate()
    @State private var selectedElement = PhotographyTemplateElement.headline
    @State private var showingArchiveImporter = false
    @State private var showingLogoImporter = false
    @State private var errorMessage: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Picker("Template", selection: $manager.selectedTemplateID) {
                ForEach(manager.templates) { template in
                    Text(template.name).tag(Optional(template.id))
                }
            }
            .pickerStyle(.menu)
            TextField("Template name", text: $draft.name)
                .textFieldStyle(.roundedBorder)
            TextField("Headline", text: $draft.headline)
                .textFieldStyle(.roundedBorder)
            TextField("Subheadline", text: $draft.subheadline)
                .textFieldStyle(.roundedBorder)

            GeometryReader { geometry in
                let canvasSize = geometry.size
                ZStack {
                    PhotographyPreviewRepresentable(previewView: manager.previewView)
                    if draft.frame {
                        RoundedRectangle(cornerRadius: 2)
                            .stroke(accentColor, lineWidth: max(2, canvasSize.width * 0.008))
                            .padding(canvasSize.width * 0.035)
                            .allowsHitTesting(false)
                    }
                    textOverlay(
                        draft.name,
                        placeholder: "Event",
                        element: .name,
                        color: .white,
                        opacity: 1,
                        rotation: 0,
                        size: canvasSize
                    )
                    textOverlay(
                        draft.headline,
                        placeholder: "Headline",
                        element: .headline,
                        color: accentColor,
                        opacity: Double(draft.headlineOpacity),
                        rotation: Double(draft.headlineRotation),
                        size: canvasSize
                    )
                    textOverlay(
                        draft.subheadline,
                        placeholder: "Subheadline",
                        element: .subheadline,
                        color: .white,
                        opacity: Double(draft.subheadlineOpacity),
                        rotation: Double(draft.subheadlineRotation),
                        size: canvasSize
                    )
                    logoOverlay(
                        element: .logo,
                        uri: draft.logoUri,
                        x: draft.logoX,
                        y: draft.logoY,
                        scale: draft.logoScale,
                        opacity: draft.logoOpacity,
                        rotation: draft.logoRotation,
                        size: canvasSize
                    )
                    ForEach(draft.additionalLogos) { logo in
                        logoOverlay(
                            element: .additionalLogo(logo.id),
                            uri: logo.uri,
                            x: logo.x,
                            y: logo.y,
                            scale: logo.scale,
                            opacity: logo.opacity,
                            rotation: logo.rotation,
                            size: canvasSize
                        )
                    }
                }
                .frame(width: canvasSize.width, height: canvasSize.height)
                .clipped()
            }
            .aspectRatio(16.0 / 9.0, contentMode: .fit)
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(.secondary, lineWidth: 1))

            Picker("Resize overlay", selection: $selectedElement) {
                ForEach(elementOptions) { element in
                    Text(element.title).tag(element)
                }
            }
            .pickerStyle(.segmented)
            Slider(value: scaleBinding, in: 0.5...3) {
                Text("Overlay size")
            }
            Slider(value: opacityBinding, in: 0.1...1) {
                Text("Opacity")
            }
            Slider(value: rotationBinding, in: -180...180) {
                Text("Rotation")
            }
            .disabled(selectedElement == .name)
            Toggle("Accent frame", isOn: $draft.frame)
            ColorPicker(
                "Accent color",
                selection: Binding(
                    get: { accentColor },
                    set: { updateAccentColor($0) }
                ),
                supportsOpacity: false
            )
            HStack {
                Button("New") {
                    var template = manager.createTemplate()
                    template.name = "New template"
                    manager.saveTemplate(template)
                    draft = manager.selectedTemplate
                }
                Button("Save") { saveDraft() }
                Button("Delete", role: .destructive) {
                    manager.deleteSelectedTemplate()
                    draft = manager.selectedTemplate
                }
                .disabled(manager.templates.count <= 1)
            }
            HStack {
                Button("Remove logo", role: .destructive) {
                    removeSelectedLogo()
                }
                .disabled(!isLogoSelected)
                Button("Import template") { showingArchiveImporter = true }
            }
            HStack {
                Button("Export & share") { exportDraft() }
                Button("Import logo") { showingLogoImporter = true }
            }
            if let error = errorMessage ?? manager.errorMessage {
                Text(error).foregroundColor(.red).font(.caption)
            }
        }
        .onAppear { draft = manager.selectedTemplate }
        .onChange(of: manager.selectedTemplateID) { _ in
            draft = manager.selectedTemplate
        }
        .fileImporter(
            isPresented: $showingArchiveImporter,
            allowedContentTypes: [.data],
            allowsMultipleSelection: false
        ) { result in
            do {
                let urls = try result.get()
                guard let url = urls.first else {
                    throw NSError(
                        domain: "PhotographyTemplate",
                        code: 2,
                        userInfo: [NSLocalizedDescriptionKey:
                            "No template archive was selected."]
                    )
                }
                try manager.importTemplateArchive(from: url)
                draft = manager.selectedTemplate
                errorMessage = nil
            } catch {
                errorMessage = error.localizedDescription
            }
        }
        .fileImporter(
            isPresented: $showingLogoImporter,
            allowedContentTypes: [.image],
            allowsMultipleSelection: false
        ) { result in
            do {
                let urls = try result.get()
                guard let url = urls.first else {
                    throw NSError(
                        domain: "PhotographyTemplate",
                        code: 2,
                        userInfo: [NSLocalizedDescriptionKey: "No logo image was selected."]
                    )
                }
                let uri = try manager.importTemplateLogo(from: url)
                if draft.logoUri.isEmpty {
                    draft.logoUri = uri
                } else {
                    draft.additionalLogos.append(PhotographyTemplateLogo(uri: uri))
                }
                saveDraft()
            } catch {
                errorMessage = error.localizedDescription
            }
        }
    }

    private var scaleBinding: Binding<Double> {
        Binding(
            get: { Double(scale(for: selectedElement, in: draft)) },
            set: { updateScale(Float($0), for: selectedElement) }
        )
    }

    private var opacityBinding: Binding<Double> {
        Binding(
            get: { Double(opacity(for: selectedElement, in: draft)) },
            set: { updateOpacity(Float($0), for: selectedElement) }
        )
    }

    private var rotationBinding: Binding<Double> {
        Binding(
            get: { Double(rotation(for: selectedElement, in: draft)) },
            set: { updateRotation(Float($0), for: selectedElement) }
        )
    }

    private var elementOptions: [PhotographyTemplateElement] {
        [.name, .headline, .subheadline, .logo]
            + draft.additionalLogos.map { .additionalLogo($0.id) }
    }

    private var isLogoSelected: Bool {
        switch selectedElement {
        case .logo, .additionalLogo: return true
        default: return false
        }
    }

    private var accentColor: Color {
        let value = UInt32(bitPattern: Int32(truncatingIfNeeded: draft.accent))
        return Color(
            red: Double((value >> 16) & 0xff) / 255,
            green: Double((value >> 8) & 0xff) / 255,
            blue: Double(value & 0xff) / 255
        )
    }

    private func textOverlay(
        _ text: String,
        placeholder: String,
        element: PhotographyTemplateElement,
        color: Color,
        opacity: Double,
        rotation: Double,
        size: CGSize
    ) -> some View {
        Text(text.isEmpty ? placeholder : text)
            .font(.system(
                size: max(12, size.height * CGFloat(scale(for: element, in: draft)) * 0.075),
                weight: .bold
            ))
            .foregroundColor(color)
            .shadow(color: .black.opacity(0.8), radius: 3)
            .opacity(opacity)
            .rotationEffect(.degrees(rotation))
            .position(position(for: element, in: draft, size: size))
            .gesture(
                DragGesture().onEnded { value in
                    move(element, by: value.translation, in: size)
                }
            )
    }

    @ViewBuilder
    private func logoOverlay(
        element: PhotographyTemplateElement,
        uri: String,
        x: Float,
        y: Float,
        scale: Float,
        opacity: Float,
        rotation: Float,
        size: CGSize
    ) -> some View {
        Group {
            if let image = manager.logoImage(for: uri) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
            } else {
                Text("Logo")
                    .font(.caption.bold())
                    .foregroundColor(.white)
                    .padding(8)
                    .background(.black.opacity(0.65))
            }
        }
        .frame(width: max(44, size.width * 0.18 * CGFloat(scale)),
               height: max(30, size.height * 0.22 * CGFloat(scale)))
        .opacity(Double(opacity))
        .rotationEffect(.degrees(Double(rotation)))
        .position(x: CGFloat(x) * size.width, y: CGFloat(y) * size.height)
        .gesture(
            DragGesture().onEnded { value in
                move(element, by: value.translation, in: size)
            }
        )
    }

    private func position(
        for element: PhotographyTemplateElement,
        in template: PhotographyEventTemplate,
        size: CGSize
    ) -> CGPoint {
        let coordinates: (Float, Float)
        switch element {
        case .name: coordinates = (template.nameX, template.nameY)
        case .headline: coordinates = (template.headlineX, template.headlineY)
        case .subheadline: coordinates = (template.subheadlineX, template.subheadlineY)
        case .logo: coordinates = (template.logoX, template.logoY)
        case let .additionalLogo(id):
            guard let logo = template.additionalLogos.first(where: { $0.id == id }) else {
                return .zero
            }
            coordinates = (logo.x, logo.y)
        }
        return CGPoint(x: CGFloat(coordinates.0) * size.width,
                       y: CGFloat(coordinates.1) * size.height)
    }

    private func scale(
        for element: PhotographyTemplateElement,
        in template: PhotographyEventTemplate
    ) -> Float {
        switch element {
        case .name: return template.nameScale
        case .headline: return template.headlineScale
        case .subheadline: return template.subheadlineScale
        case .logo: return template.logoScale
        case let .additionalLogo(id):
            return template.additionalLogos.first(where: { $0.id == id })?.scale ?? 1
        }
    }

    private func updateScale(_ value: Float, for element: PhotographyTemplateElement) {
        switch element {
        case .name: draft.nameScale = value
        case .headline: draft.headlineScale = value
        case .subheadline: draft.subheadlineScale = value
        case .logo: draft.logoScale = value
        case let .additionalLogo(id):
            guard let index = draft.additionalLogos.firstIndex(where: { $0.id == id }) else {
                return
            }
            draft.additionalLogos[index].scale = value
        }
    }

    private func opacity(
        for element: PhotographyTemplateElement,
        in template: PhotographyEventTemplate
    ) -> Float {
        switch element {
        case .name: return 1
        case .headline: return template.headlineOpacity
        case .subheadline: return template.subheadlineOpacity
        case .logo: return template.logoOpacity
        case let .additionalLogo(id):
            return template.additionalLogos.first(where: { $0.id == id })?.opacity ?? 1
        }
    }

    private func updateOpacity(_ value: Float, for element: PhotographyTemplateElement) {
        switch element {
        case .name: break
        case .headline: draft.headlineOpacity = value
        case .subheadline: draft.subheadlineOpacity = value
        case .logo: draft.logoOpacity = value
        case let .additionalLogo(id):
            guard let index = draft.additionalLogos.firstIndex(where: { $0.id == id }) else {
                return
            }
            draft.additionalLogos[index].opacity = value
        }
    }

    private func rotation(
        for element: PhotographyTemplateElement,
        in template: PhotographyEventTemplate
    ) -> Float {
        switch element {
        case .name: return 0
        case .headline: return template.headlineRotation
        case .subheadline: return template.subheadlineRotation
        case .logo: return template.logoRotation
        case let .additionalLogo(id):
            return template.additionalLogos.first(where: { $0.id == id })?.rotation ?? 0
        }
    }

    private func updateRotation(_ value: Float, for element: PhotographyTemplateElement) {
        switch element {
        case .name: break
        case .headline: draft.headlineRotation = value
        case .subheadline: draft.subheadlineRotation = value
        case .logo: draft.logoRotation = value
        case let .additionalLogo(id):
            guard let index = draft.additionalLogos.firstIndex(where: { $0.id == id }) else {
                return
            }
            draft.additionalLogos[index].rotation = value
        }
    }

    private func updateAccentColor(_ color: Color) {
        let value = UIColor(color)
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        guard value.getRed(&red, green: &green, blue: &blue, alpha: nil) else { return }
        let argb = 0xff000000
            | (Int((red * 255).rounded()) << 16)
            | (Int((green * 255).rounded()) << 8)
            | Int((blue * 255).rounded())
        draft.accent = Int(Int32(bitPattern: UInt32(argb)))
    }

    private func move(
        _ element: PhotographyTemplateElement,
        by translation: CGSize,
        in size: CGSize
    ) {
        guard size.width > 0, size.height > 0 else { return }
        let xDelta = Float(translation.width / size.width)
        let yDelta = Float(translation.height / size.height)
        switch element {
        case .name:
            draft.nameX = min(max(draft.nameX + xDelta, 0), 1)
            draft.nameY = min(max(draft.nameY + yDelta, 0), 1)
        case .headline:
            draft.headlineX = min(max(draft.headlineX + xDelta, 0), 1)
            draft.headlineY = min(max(draft.headlineY + yDelta, 0), 1)
        case .subheadline:
            draft.subheadlineX = min(max(draft.subheadlineX + xDelta, 0), 1)
            draft.subheadlineY = min(max(draft.subheadlineY + yDelta, 0), 1)
        case .logo:
            draft.logoX = min(max(draft.logoX + xDelta, 0), 1)
            draft.logoY = min(max(draft.logoY + yDelta, 0), 1)
        case let .additionalLogo(id):
            guard let index = draft.additionalLogos.firstIndex(where: { $0.id == id }) else {
                return
            }
            draft.additionalLogos[index].x = min(max(draft.additionalLogos[index].x + xDelta, 0), 1)
            draft.additionalLogos[index].y = min(max(draft.additionalLogos[index].y + yDelta, 0), 1)
        }
    }

    private func removeSelectedLogo() {
        switch selectedElement {
        case .logo:
            draft.logoUri = ""
        case let .additionalLogo(id):
            draft.additionalLogos.removeAll { $0.id == id }
            selectedElement = .logo
        default:
            break
        }
    }

    private func saveDraft() {
        manager.saveTemplate(draft)
        if manager.errorMessage == nil {
            errorMessage = nil
        }
    }

    private func exportDraft() {
        do {
            let url = try manager.exportTemplate(draft)
            presentShareSheet(url: url)
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

private func presentShareSheet(url: URL) {
    presentShareSheet(activityItems: [url])
}

private func presentShareSheet(activityItems: [Any]) {
    guard let root = UIApplication.shared.connectedScenes
        .compactMap({ $0 as? UIWindowScene })
        .flatMap({ $0.windows })
        .first(where: { $0.isKeyWindow })?.rootViewController else { return }
    let controller = UIActivityViewController(activityItems: activityItems,
                                              applicationActivities: nil)
    root.present(controller, animated: true)
}

private extension MediaCatalogStatus {
    var title: String {
        switch self {
        case .writing: return "Writing"
        case .validating: return "Validating"
        case .saved: return "Saved"
        case .recovered: return "Recovered"
        case .orphaned: return "Uncatalogued"
        case .interrupted: return "Interrupted"
        case .missing: return "Missing"
        case .corrupt: return "Possibly corrupt"
        }
    }
}

private final class MediaShareItemSource: NSObject, UIActivityItemSource {
    private let item: MasterMediaItem
    private let metadata: MediaCatalogEntry?

    init(item: MasterMediaItem, metadata: MediaCatalogEntry?) {
        self.item = item
        self.metadata = metadata
    }

    func activityViewControllerPlaceholderItem(_ activityViewController: UIActivityViewController) -> Any {
        item.url
    }

    func activityViewController(_ activityViewController: UIActivityViewController,
                                itemForActivityType activityType: UIActivity.ActivityType?) -> Any? {
        item.url
    }

    func activityViewController(_ activityViewController: UIActivityViewController,
                                subjectForActivityType activityType: UIActivity.ActivityType?) -> String {
        var details = [item.kind == .clip ? "Clip" : "Recording", item.displayName]
        if let metadata {
            if metadata.durationSeconds > 0 {
                details.append(String(format: "%d:%02d",
                                      Int(metadata.durationSeconds) / 60,
                                      Int(metadata.durationSeconds) % 60))
            }
            details.append(ByteCountFormatter.string(fromByteCount: metadata.fileSizeBytes,
                                                     countStyle: .file))
            details.append(metadata.recordedAt.formatted(date: .abbreviated, time: .shortened))
        }
        return details.joined(separator: " · ")
    }

    func activityViewControllerLinkMetadata(
        _ activityViewController: UIActivityViewController
    ) -> LPLinkMetadata? {
        let link = LPLinkMetadata()
        link.title = self.activityViewController(
            activityViewController,
            subjectForActivityType: nil
        )
        link.originalURL = item.url
        link.url = item.url
        return link
    }
}

private struct MediaRenameSheet: View {
    let item: MasterMediaItem
    let onSave: (String) -> Void
    let onCancel: () -> Void
    @State private var displayName: String

    init(item: MasterMediaItem,
         onSave: @escaping (String) -> Void,
         onCancel: @escaping () -> Void) {
        self.item = item
        self.onSave = onSave
        self.onCancel = onCancel
        _displayName = State(initialValue: item.displayName)
    }

    var body: some View {
        NavigationView {
            Form {
                TextField("Clip name", text: $displayName)
                    .textInputAutocapitalization(.words)
                    .autocorrectionDisabled()
            }
            .navigationTitle("Rename media")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", action: onCancel)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        onSave(displayName)
                    }
                    .disabled(displayName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}

private struct MediaPlaybackView: View {
    let item: MasterMediaItem

    var body: some View {
        VideoPlayer(player: AVPlayer(url: item.url))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.black)
    }
}

private struct RemoteCameraPreviewCard: View {
    @ObservedObject var source: RemoteCameraSource
    let selected: Bool
    let onSelect: () -> Void

    var body: some View {
        Button(action: onSelect) {
            VStack(alignment: .leading, spacing: 6) {
                ZStack(alignment: .topTrailing) {
                    RemoteCameraPreviewRepresentable(previewView: source.previewView)
                        .aspectRatio(16.0 / 9.0, contentMode: .fit)
                        .background(Color.black)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    if selected {
                        Image(systemName: "checkmark.circle.fill")
                            .foregroundColor(.green)
                            .padding(6)
                    }
                }
                HStack {
                    Text(source.name)
                        .lineLimit(1)
                    Spacer()
                    Text(source.status.title)
                        .font(.caption)
                        .foregroundColor(
                            source.status == .decoding ? .green :
                                (source.status == .signalLost || source.status == .decoderError
                                    ? .red : .secondary)
                        )
                }
                Text(source.diagnosticsSummary)
                    .font(.caption2)
                    .foregroundColor(.secondary)
                    .lineLimit(1)
                if let error = source.errorMessage {
                    Text(error)
                        .font(.caption2)
                        .foregroundColor(.red)
                        .lineLimit(2)
                }
                if let width = source.width, let height = source.height {
                    Text("\(width)x\(height)")
                        .font(.caption2)
                        .foregroundColor(.secondary)
                }
                if selected {
                    Text("Selected for program")
                        .font(.caption.bold())
                        .foregroundColor(.accentColor)
                }
            }
            .padding(8)
            .background(Color(.secondarySystemBackground))
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(selected ? Color.accentColor : Color.clear, lineWidth: 2)
            )
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
    }
}

private final class RemoteNodeLivePreviewView: UIView {
    override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }

    var previewLayer: AVCaptureVideoPreviewLayer {
        layer as! AVCaptureVideoPreviewLayer
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        configure()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        configure()
    }

    private func configure() {
        backgroundColor = .black
        previewLayer.videoGravity = .resizeAspectFill
    }
}

private struct RemoteNodeLivePreview: UIViewRepresentable {
    let session: AVCaptureSession?

    func makeUIView(context: Context) -> RemoteNodeLivePreviewView {
        let view = RemoteNodeLivePreviewView()
        view.previewLayer.session = session
        return view
    }

    func updateUIView(_ uiView: RemoteNodeLivePreviewView, context: Context) {
        uiView.previewLayer.session = session
    }
}

private struct RemoteCameraNodeView: View {
    @StateObject private var model = RemoteCameraNodeViewModel()
    @Environment(\.dismiss) private var dismiss
    @State private var pairingCode = ""
    @State private var controlsVisible = true
    @State private var cameraControlsExpanded = false
    @State private var effectsExpanded = false

    var body: some View {
        GeometryReader { geometry in
            let isPortrait = geometry.size.height > geometry.size.width
            let canvasWidth = isPortrait ? geometry.size.height : geometry.size.width
            let canvasHeight = isPortrait ? geometry.size.width : geometry.size.height

            ZStack {
                RemoteNodeLivePreview(session: model.previewSession)
                    .frame(width: geometry.size.width, height: geometry.size.height)
                    .background(Color.black)
                    .onTapGesture(count: 2) { controlsVisible.toggle() }
                    .onTapGesture { model.focusOnce() }

                if model.previewSession == nil {
                    VStack(spacing: 10) {
                        Image(systemName: "video.slash")
                            .font(.system(size: 34))
                        Text("REMOTE CAMERA")
                            .font(.system(size: 13, weight: .bold))
                            .tracking(1.2)
                        Text("Enter the Master pairing code to preview and connect.")
                            .font(.system(size: 11))
                    }
                    .foregroundColor(.white.opacity(0.78))
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .allowsHitTesting(false)
                }

                if controlsVisible {
                    ZStack(alignment: .top) {
                        HStack(alignment: .top) {
                            VStack(alignment: .leading, spacing: 8) {
                                Text(model.stateText.uppercased())
                                    .font(.system(size: 12, weight: .bold))
                                    .foregroundColor(model.isActive ? .green : .white)
                                Text(model.cameraCapabilities?.deviceName ?? "CAMERA NODE")
                                    .font(.system(size: 10, weight: .medium))
                                    .foregroundColor(.white.opacity(0.72))
                                if let error = model.errorText {
                                    Text(error)
                                        .font(.system(size: 10, weight: .medium))
                                        .foregroundColor(.red)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                            }
                            Spacer(minLength: 10)
                            remoteCameraControlPanel
                                .frame(width: 252, height: max(220, canvasHeight * 0.72))
                        }
                        .padding(.horizontal, 12)
                        .padding(.top, 10)
                    }
                    .frame(width: canvasWidth, height: canvasHeight)
                    .rotationEffect(.degrees(isPortrait ? 90 : 0))
                    .position(x: geometry.size.width / 2, y: geometry.size.height / 2)
                }
            }
            .background(Color.black)
            .ignoresSafeArea()
        }
        .background(Color.black)
        .navigationBarHidden(true)
        .statusBarHidden()
        .onDisappear { model.stop() }
        .onChange(of: model.effects) { _ in model.applyEffects() }
        .onChange(of: model.cameraControls) { _ in model.applyCameraControls() }
    }

    private var remoteCameraControlPanel: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("REMOTE CAMERA")
                        .font(.system(size: 12, weight: .bold))
                        .tracking(0.5)
                    Spacer()
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 11, weight: .bold))
                    }
                    .accessibilityLabel("Exit Remote Camera")
                }
                Divider()
                Text("PAIR WITH MASTER")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(.secondary)
                HStack(spacing: 7) {
                    TextField("6-digit code", text: $pairingCode)
                        .keyboardType(.numberPad)
                        .textContentType(.oneTimeCode)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(.body, design: .monospaced))
                        .onChange(of: pairingCode) { value in
                            pairingCode = String(value.filter { $0 >= "0" && $0 <= "9" }.prefix(6))
                        }
                    Button(model.isActive ? "STOP" : "CONNECT") {
                        model.toggle(pairingCode: pairingCode)
                    }
                    .font(.system(size: 9, weight: .bold))
                    .buttonStyle(.borderedProminent)
                    .tint(model.isActive ? .red : StudioLaunchPalette.blue)
                    .disabled(!model.isActive && pairingCode.count != 6)
                }
                HStack {
                    Label("16:9", systemImage: "rectangle")
                    Spacer()
                    Text("1920 × 1080 · 30 FPS")
                }
                .font(.system(size: 9, weight: .semibold))
                .foregroundColor(.secondary)

                if let capabilities = model.cameraCapabilities {
                    Text(capabilities.deviceName.uppercased())
                        .font(.system(size: 9, weight: .bold))
                    effectSlider(
                        "Zoom",
                        value: Binding(
                            get: { model.cameraControls.zoom },
                            set: { model.cameraControls.zoom = $0 }
                        ),
                        range: capabilities.zoomRange
                    )
                    DisclosureGroup("PRO CAMERA CONTROLS", isExpanded: $cameraControlsExpanded) {
                        cameraProfessionalControls(capabilities)
                            .padding(.top, 6)
                    }
                    RemoteCameraPresetPanel(
                        manager: model.cameraPresetManager,
                        deviceID: capabilities.deviceID,
                        presetName: $model.cameraPresetName,
                        onSave: model.saveCameraPreset,
                        onApply: model.applyCameraPreset
                    )
                } else {
                    Text("Camera controls become available after connecting.")
                        .font(.system(size: 10))
                        .foregroundColor(.secondary)
                }

                DisclosureGroup("FX", isExpanded: $effectsExpanded) {
                    VStack(alignment: .leading, spacing: 8) {
                        Toggle("Automatic low-light enhancement", isOn: $model.effects.automaticLowLight)
                        effectSlider("Brightness", value: $model.effects.brightness, range: -1...1)
                        effectSlider("Contrast", value: $model.effects.contrast, range: 0...2)
                        effectSlider("Highlights", value: $model.effects.highlights, range: -1...1)
                        effectSlider("Shadows", value: $model.effects.shadows, range: -1...1)
                        effectSlider("Whites", value: $model.effects.whites, range: -1...1)
                        effectSlider("Blacks", value: $model.effects.blacks, range: -1...1)
                        effectSlider("Temperature", value: $model.effects.temperature, range: -1...1)
                        effectSlider("Tint", value: $model.effects.tint, range: -1...1)
                        effectSlider("Saturation", value: $model.effects.saturation, range: -1...1)
                        effectSlider("Vibrance", value: $model.effects.vibrance, range: -1...1)
                        effectSlider("Film grain", value: $model.effects.filmGrain, range: 0...1)
                        effectSlider("Chromatic aberration", value: $model.effects.chromaticAberration, range: 0...0.02)
                        effectSlider("Vignette", value: $model.effects.vignette, range: 0...1)
                        Toggle("Monochrome", isOn: $model.effects.monochrome)
                    }
                    .font(.system(size: 10))
                    .padding(.top, 6)
                }
            }
            .font(.system(size: 11))
            .padding(12)
        }
        .background(Color.black.opacity(0.88))
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(StudioLaunchPalette.border, lineWidth: 1)
        )
        .preferredColorScheme(.dark)
    }

    @ViewBuilder
    private func cameraProfessionalControls(
        _ capabilities: RemoteCameraNodeCapabilities
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            effectSlider(
                "Exposure compensation",
                value: Binding(
                    get: { model.cameraControls.exposureCompensation },
                    set: { model.cameraControls.exposureCompensation = $0 }
                ),
                range: capabilities.exposureCompensationRange
            )
            Toggle("Manual ISO and shutter", isOn: $model.cameraControls.manualExposureEnabled)
                .disabled(capabilities.shutterDenominators.isEmpty)
            Toggle("Lock exposure", isOn: $model.cameraControls.exposureLocked)
                .disabled(!capabilities.exposureLockAvailable || model.cameraControls.manualExposureEnabled)
            if model.cameraControls.manualExposureEnabled,
               !capabilities.shutterDenominators.isEmpty {
                effectSlider("ISO", value: $model.cameraControls.iso, range: capabilities.isoRange)
                Picker("Shutter speed", selection: $model.cameraControls.shutterDenominator) {
                    ForEach(capabilities.shutterDenominators, id: \.self) { denominator in
                        Text("1/\(denominator) s").tag(denominator)
                    }
                }
            }
            Toggle("Manual focus", isOn: $model.cameraControls.manualFocusEnabled)
                .disabled(!capabilities.manualFocusAvailable)
            Toggle("Lock focus", isOn: $model.cameraControls.focusLocked)
                .disabled(!capabilities.focusLockAvailable || model.cameraControls.manualFocusEnabled)
            Button("Focus once") { model.focusOnce() }
                .buttonStyle(.bordered)
                .disabled(model.cameraControls.manualFocusEnabled || model.cameraControls.focusLocked)
            if model.cameraControls.manualFocusEnabled {
                effectSlider("Focus position", value: $model.cameraControls.focusPosition, range: 0...1)
            }
            Picker("White balance", selection: $model.cameraControls.whiteBalancePreset) {
                ForEach(RemoteCameraWhiteBalancePreset.allCases.filter {
                    $0 == .auto || capabilities.manualWhiteBalanceAvailable
                }) { preset in
                    Text(preset.title).tag(preset)
                }
            }
            if model.cameraControls.whiteBalancePreset == .manualKelvin {
                effectSlider(
                    "White balance (K)",
                    value: Binding(
                        get: { Float(model.cameraControls.whiteBalanceKelvin) },
                        set: { model.cameraControls.whiteBalanceKelvin = Int($0) }
                    ),
                    range: 2000...10000
                )
            }
        }
    }

    private func effectSlider(
        _ title: String,
        value: Binding<Float>,
        range: ClosedRange<Float>
    ) -> some View {
        let sliderRange = Double(range.lowerBound)...Double(range.upperBound)
        let sliderValue = Binding<Double>(
            get: { Double(value.wrappedValue) },
            set: { value.wrappedValue = Float($0) }
        )
        return VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(title)
                Spacer()
                Text(String(format: "%.2f", value.wrappedValue))
                    .foregroundColor(.secondary)
                    .monospacedDigit()
            }
            Slider(value: sliderValue, in: sliderRange)
        }
    }
}

private struct RemoteCameraPresetPanel: View {
    @ObservedObject var manager: CameraPresetManager
    let deviceID: String
    @Binding var presetName: String
    let onSave: () -> Void
    let onApply: (CameraPreset) -> Void

    var body: some View {
        GroupBox("Camera presets") {
            VStack(alignment: .leading, spacing: 8) {
                TextField("Preset name", text: $presetName)
                    .textFieldStyle(.roundedBorder)
                Button("Save preset", action: onSave)
                    .buttonStyle(.bordered)
                ForEach(manager.presets(forDeviceID: deviceID)) { preset in
                    HStack {
                        Text(preset.name)
                        Spacer()
                        Button("Apply") { onApply(preset) }
                            .buttonStyle(.bordered)
                        Button(role: .destructive) {
                            manager.delete(preset)
                        } label: {
                            Image(systemName: "trash")
                        }
                    }
                }
                if let error = manager.errorMessage {
                    Text(error).font(.caption).foregroundColor(.red)
                }
            }
        }
    }
}

private final class RemoteCameraNodeViewModel: NSObject, ObservableObject {
    @Published private(set) var stateText = "Stopped"
    @Published private(set) var errorText: String?
    @Published private(set) var isActive = false
    @Published var effects = RemoteCameraEffectsSettings()
    @Published var cameraControls = RemoteCameraNodeControls()
    @Published private(set) var cameraCapabilities: RemoteCameraNodeCapabilities?
    @Published private(set) var previewSession: AVCaptureSession?
    @Published var cameraPresetName = ""
    let cameraPresetManager = CameraPresetManager()
    private var node: RemoteCameraNode?

    func toggle(pairingCode: String) {
        if isActive {
            stop()
            return
        }
        let cameraNode = RemoteCameraNode()
        cameraNode.delegate = self
        cameraNode.onPreviewSessionChanged = { [weak self] session in
            DispatchQueue.main.async {
                self?.previewSession = session
            }
        }
        cameraNode.updateEffects(effects)
        cameraNode.updateCameraControls(cameraControls)
        node = cameraNode
        isActive = true
        errorText = nil
        stateText = "Starting camera and searching for the Master Hub"
        cameraNode.start(pairingCode: pairingCode)
    }

    func stop() {
        guard let node else { return }
        self.node = nil
        node.stop()
        isActive = false
        previewSession = nil
        stateText = "Stopped"
    }

    func applyEffects() {
        node?.updateEffects(effects)
    }

    func applyCameraControls() {
        node?.updateCameraControls(cameraControls)
    }

    func focusOnce() {
        node?.focusOnce()
    }

    func saveCameraPreset() {
        guard let cameraCapabilities else { return }
        cameraPresetManager.save(
            CameraPreset(
                name: cameraPresetName,
                position: .back,
                zoom: cameraControls.zoom,
                exposureCompensation: cameraControls.exposureCompensation,
                whiteBalanceKelvin: cameraControls.whiteBalanceKelvin,
                iso: cameraControls.iso,
                shutterDenominator: Float(cameraControls.shutterDenominator),
                deviceID: cameraCapabilities.deviceID,
                manualExposureEnabled: cameraControls.manualExposureEnabled,
                exposureLocked: cameraControls.exposureLocked,
                manualFocusEnabled: cameraControls.manualFocusEnabled,
                focusLocked: cameraControls.focusLocked,
                focusPosition: cameraControls.focusPosition,
                whiteBalanceManual: cameraControls.whiteBalancePreset != .auto,
                whiteBalanceMode: cameraControls.whiteBalancePreset.rawValue
            )
        )
        if cameraPresetManager.errorMessage == nil {
            cameraPresetName = ""
        }
    }

    func applyCameraPreset(_ preset: CameraPreset) {
        guard preset.deviceID == cameraCapabilities?.deviceID else { return }
        cameraControls.zoom = preset.zoom
        cameraControls.exposureCompensation = preset.exposureCompensation
        cameraControls.whiteBalanceKelvin = preset.whiteBalanceKelvin
        cameraControls.iso = preset.iso
        cameraControls.shutterDenominator = Int(preset.shutterDenominator)
        cameraControls.manualExposureEnabled = preset.manualExposureEnabled ?? false
        cameraControls.exposureLocked = preset.exposureLocked ?? false
        cameraControls.manualFocusEnabled = preset.manualFocusEnabled ?? false
        cameraControls.focusLocked = preset.focusLocked ?? false
        cameraControls.focusPosition = preset.focusPosition ?? 0.5
        if let mode = preset.whiteBalanceMode,
           let preset = RemoteCameraWhiteBalancePreset(rawValue: mode) {
            cameraControls.whiteBalancePreset = preset
        } else {
            cameraControls.whiteBalancePreset = preset.whiteBalanceManual == true
                ? .manualKelvin : .auto
        }
    }
}

extension RemoteCameraNodeViewModel: RemoteCameraNodeDelegate {
    func remoteCameraNode(_ node: RemoteCameraNode, didChangeState state: RemoteCameraNode.State) {
        stateText = String(describing: state).capitalized
        if state == .stopped {
            isActive = false
        }
    }

    func remoteCameraNode(_ node: RemoteCameraNode, didFail error: Error) {
        errorText = error.localizedDescription
    }

    func remoteCameraNode(
        _ node: RemoteCameraNode,
        didUpdateCameraCapabilities capabilities: RemoteCameraNodeCapabilities
    ) {
        cameraCapabilities = capabilities
        cameraControls.zoom = min(
            max(cameraControls.zoom, capabilities.zoomRange.lowerBound),
            capabilities.zoomRange.upperBound
        )
        cameraControls.iso = min(
            max(cameraControls.iso, capabilities.isoRange.lowerBound),
            capabilities.isoRange.upperBound
        )
    }
}
