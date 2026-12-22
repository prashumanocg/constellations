import ServiceManagement
import SwiftUI

private let ink = Color(red: 0.055, green: 0.055, blue: 0.075)

/// The one window: welcome screen on first launch, settings afterwards.
struct RootView: View {
    @ObservedObject var model: Model
    let listener: BeatListener

    var body: some View {
        Group {
            if model.welcomed {
                HStack(spacing: 0) {
                    Sidebar(model: model)
                    Divider()
                    Group {
                        switch model.pane {
                        case .look: LookPane(model: model)
                        case .timing: TimingPane(model: model)
                        case .general: GeneralPane(model: model, listener: listener)
                        }
                    }
                    .padding(.horizontal, 22).padding(.bottom, 22).padding(.top, 36)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                }
            } else {
                WelcomeView(model: model)
            }
        }
        .frame(width: 880, height: 640)
        .background(ink)
        .ignoresSafeArea()
        .preferredColorScheme(.dark)
        .tint(accent)
    }
}

private struct Sidebar: View {
    @ObservedObject var model: Model

    private func icon(_ pane: Pane) -> String {
        switch pane {
        case .look: return "sparkles"
        case .timing: return "metronome"
        case .general: return "gearshape"
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Constellations").font(.system(size: 15, weight: .semibold, design: .serif)).padding(.horizontal, 10).padding(.bottom, 14)
            ForEach(Pane.allCases, id: \.self) { pane in
                let on = model.pane == pane
                Button { model.pane = pane } label: {
                    Label(pane.rawValue, systemImage: icon(pane))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 10).padding(.vertical, 7)
                        .background(on ? .white.opacity(0.1) : .clear, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
            Spacer()
            HStack(spacing: 9) {
                Group {
                    if let cover = model.cover {
                        Image(decorative: cover, scale: 1).resizable()
                    } else {
                        Image(systemName: "music.note").frame(maxWidth: .infinity, maxHeight: .infinity).background(.white.opacity(0.08))
                    }
                }
                .frame(width: 34, height: 34).clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                Text(model.title).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(3)
            }
        }
        .padding(.horizontal, 12).padding(.top, 48).padding(.bottom, 16)
        .frame(width: 188)
        .background(.white.opacity(0.03))
    }
}

/// The desktop sky in miniature, singing a made-up line with the current choices.
private struct Preview: View {
    @ObservedObject var model: Model
    private let demo: Model = {
        let demo = Model()
        demo.lines = Lyrics.parseLRC("[00:00.40] we drift where starlight finds us\n[00:05.60]")
        demo.title = ""
        demo.seed = 21
        return demo
    }()

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30)) { context in
            let _ = update(context.date)
            SkyCanvas(model: demo, date: context.date, scale: 0.72)
        }
        .frame(maxWidth: .infinity).frame(height: 260)
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(.white.opacity(0.1)))
        .accessibilityLabel("Preview of the sky")
    }

    private func update(_ date: Date) {
        demo.background = model.background
        demo.colour = model.colour
        demo.lineStyle = model.lineStyle
        demo.coverTint = model.coverTint
        demo.coverImage = model.coverImage
        demo.boosts = model.beatOn ? [3: 1] : [:]  // "starlight" lands on a pretend drop
        demo.sync(position: date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 7), playing: false, at: date)
    }
}

private struct LookPane: View {
    @ObservedObject var model: Model

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Preview(model: model)
            VStack(alignment: .leading, spacing: 10) {
                Text("Background").font(.headline)
                HStack(spacing: 10) {
                    ForEach(Background.allCases, id: \.self) { card($0) }
                }
            }
            .panel()
            VStack(alignment: .leading, spacing: 10) {
                Text("Star colour").font(.headline)
                HStack(spacing: 0) {
                    ForEach(StarColour.allCases, id: \.self) { swatch($0) }
                }
                HStack(spacing: 14) {
                    Text("Lines").font(.headline)
                    SlidingPicker(options: LineStyle.allCases, selection: $model.lineStyle)
                }
                .padding(.top, 4)
            }
            .panel()
        }
    }

    private func card(_ background: Background) -> some View {
        let on = model.background == background
        let thumbnail: Model = {
            let m = Model()
            m.background = background
            m.title = ""
            m.coverImage = model.coverImage
            return m
        }()
        return Button { model.background = background } label: {
            VStack(spacing: 6) {
                SkyCanvas(model: thumbnail, date: Date(timeIntervalSinceReferenceDate: 40), scale: 0.09)
                    .frame(height: 58)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(.white.opacity(0.12)))
                    .spotlight()
                    .borderBeam(on)
                Text(background.rawValue).font(.system(size: 11)).foregroundStyle(on ? .primary : .secondary).lineLimit(1)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(background.rawValue)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func swatch(_ colour: StarColour) -> some View {
        let on = model.colour == colour
        let fill: AnyShapeStyle
        if let fixed = colour.fixed {
            fill = AnyShapeStyle(fixed)
        } else if colour == .rainbow {
            fill = AnyShapeStyle(AngularGradient(colors: [.pink, .yellow, .green, .cyan, .purple, .pink], center: .center))
        } else {
            let tint = model.coverTint ?? accent
            fill = AnyShapeStyle(AngularGradient(colors: [tint, .black.opacity(0.6), tint], center: .center))
        }
        return Button { model.colour = colour } label: {
            VStack(spacing: 6) {
                Circle().fill(fill).frame(width: 26, height: 26)
                    .padding(3)
                    .overlay(Circle().stroke(on ? accent : .clear, lineWidth: 2))
                Text(colour == .cover ? "Album" : colour.rawValue).font(.system(size: 11)).foregroundStyle(on ? .primary : .secondary)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(colour.rawValue)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

private struct TimingPane: View {
    @ObservedObject var model: Model

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Preview(model: model)
            VStack(spacing: 14) {
                Text(String(format: "%+.1f s", model.offset)).font(.system(size: 44, weight: .light, design: .rounded)).monospacedDigit()
                HStack(spacing: 10) {
                    Button("Words are early: delay them") { model.offset += 0.1 }
                    Button("Words are late: hurry them") { model.offset -= 0.1 }
                    Button("Reset") { model.offset = 0 }.disabled(model.offset == 0)
                }
                .controlSize(.large)
                Text("Each press moves the words by a tenth of a second. Songs marked \u{201C}word timing estimated\u{201D} only have timing for whole lines, so they stay less exact.")
                    .font(.system(size: 12)).foregroundStyle(.secondary).multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .panel()
        }
    }
}

private struct SettingRow<Control: View>: View {
    let symbol: String, title: String, detail: String
    @ViewBuilder let control: Control

    var body: some View {
        HStack(spacing: 14) {
            Image(systemName: symbol).font(.system(size: 17)).foregroundStyle(accent).frame(width: 26)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 13, weight: .medium))
                Text(detail).font(.system(size: 11)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            control
        }
        .padding(.vertical, 6)
    }
}

private func toggle(_ title: String, _ value: Binding<Bool>) -> some View {
    Toggle(title, isOn: value).labelsHidden().toggleStyle(.switch)
}

private func openAtLogin(_ model: Model) -> Binding<Bool> {
    Binding(get: { SMAppService.mainApp.status == .enabled }, set: { on in
        do { try on ? SMAppService.mainApp.register() : SMAppService.mainApp.unregister() }
        catch { NSAlert(error: error).runModal() }
        model.objectWillChange.send()
    })
}

private struct GeneralPane: View {
    @ObservedObject var model: Model
    let listener: BeatListener

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("General").font(.title2.weight(.semibold))
            VStack(spacing: 4) {
                SettingRow(symbol: "power", title: "Open at login", detail: "Start Constellations when you log in.") {
                    toggle("Open at login", openAtLogin(model))
                }
                Divider()
                TimelineView(.periodic(from: .now, by: 1)) { _ in
                    SettingRow(symbol: "waveform", title: "Beat drops",
                               detail: !model.beatOn ? "Words grow when the bass jumps. Needs audio permission; nothing is recorded."
                                   : listener.hasAudio ? "Listening. Nothing is recorded."
                                   : "No audio yet. Play a song, or allow audio recording in System Settings.") {
                        toggle("Beat drops", $model.beatOn)
                    }
                }
                Divider()
                SettingRow(symbol: "eye.slash", title: "Hide when nothing is playing", detail: "Your own wallpaper shows until a song starts.") {
                    toggle("Hide when nothing is playing", $model.hideWhenIdle)
                }
                Divider()
                SettingRow(symbol: "sparkles.tv", title: "Show the sky", detail: "Turn off to hide it without quitting.") {
                    toggle("Show the sky", $model.skyOn)
                }
            }
            .panel()
            Button("Quit Constellations") { NSApp.terminate(nil) }.controlSize(.large)
        }
    }
}

private struct WelcomeView: View {
    @ObservedObject var model: Model

    var body: some View {
        ZStack {
            Meteors()
            VStack(spacing: 18) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 92, height: 92).accessibilityHidden(true)
                Text("Welcome to Constellations").font(.system(size: 28, weight: .semibold, design: .serif))
                Text("Your song's lyrics, drawn as stars on your desktop.").foregroundStyle(.secondary)
                VStack(spacing: 4) {
                    SettingRow(symbol: "music.note", title: "Connect Spotify", detail: spotifyHint) { spotifyControl }
                    Divider()
                    SettingRow(symbol: "waveform", title: "Beat drops (optional)",
                               detail: "Words grow when the bass jumps. Nothing is recorded.") {
                        toggle("Beat drops", $model.beatOn)
                    }
                    Divider()
                    SettingRow(symbol: "power", title: "Open at login", detail: "Start with your Mac.") {
                        toggle("Open at login", openAtLogin(model))
                    }
                }
                .panel()
                ShimmerButton(title: "Start") { model.welcomed = true }
            }
            .frame(width: 440)
        }
    }

    private var spotifyHint: String {
        switch model.spotify {
        case .connected: return "Connected."
        case .denied: return "Allow Constellations to control Spotify in System Settings."
        case .waiting: return "Play a song in Spotify. Click OK if macOS asks."
        case .unknown: return "Reads the current song. macOS will ask you to allow it."
        }
    }

    @ViewBuilder private var spotifyControl: some View {
        switch model.spotify {
        case .connected:
            Image(systemName: "checkmark.circle.fill").font(.system(size: 20)).foregroundStyle(.green).accessibilityLabel("Connected")
        case .denied:
            Button("Open Settings") {
                NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation")!)
            }
        default:
            Button("Connect") {
                model.connectRequested = true
                if let spotify = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.spotify.client") {
                    NSWorkspace.shared.openApplication(at: spotify, configuration: .init())
                }
            }
        }
    }
}
