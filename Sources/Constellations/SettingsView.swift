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
                        case .words: WordsPane(model: model)
                        case .glow: GlowPane(model: model)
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
        case .words: return "textformat"
        case .glow: return "rays"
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
        demo.typeface = model.typeface
        demo.textSize = model.textSize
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

private struct WordsPane: View {
    @ObservedObject var model: Model

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Preview(model: model)
            VStack(alignment: .leading, spacing: 12) {
                Text("Typeface").font(.headline)
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 5), spacing: 8) {
                    ForEach(Typeface.allCases, id: \.self) { face($0) }
                }
                HStack(spacing: 12) {
                    Text("Size").font(.system(size: 13, weight: .medium))
                    Text("Small").font(.system(size: 11)).foregroundStyle(.secondary)
                    Slider(value: $model.textSize, in: 0.7...1.6) { Text("Text size") }.labelsHidden()
                    Text("Huge").font(.system(size: 11)).foregroundStyle(.secondary)
                }
                HStack {
                    Text("Show other scripts in English letters").font(.system(size: 13, weight: .medium))
                    Spacer()
                    toggle("Show other scripts in English letters", $model.romanise)
                }
            }
            .panel()
        }
    }

    private func face(_ face: Typeface) -> some View {
        let on = model.typeface == face
        return Button { model.typeface = face } label: {
            VStack(spacing: 4) {
                Text("Aa").font(face.font(22, heavy: false)).frame(height: 30)
                Text(face.rawValue).font(.system(size: 10)).foregroundStyle(on ? .primary : .secondary).lineLimit(1)
            }
            .frame(maxWidth: .infinity).padding(.vertical, 6)
            .background(.black.opacity(0.3), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(on ? accent : .clear, lineWidth: 2))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(face.rawValue)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

private struct GlowPane: View {
    @ObservedObject var model: Model
    private static let pictures = Dictionary(uniqueKeysWithValues: Traveller.allCases.map { ($0, $0.thumbnail) })
    private static let swatches: [(Int, String)] = [
        (0xff4d4d, "Red"), (0xff9f43, "Orange"), (0xffd23f, "Yellow"), (0x4ade80, "Green"), (0x22d3ee, "Cyan"),
        (0x38bdf8, "Blue"), (0x6366f1, "Indigo"), (0xc084fc, "Violet"), (0xff5c8a, "Pink"), (0xffffff, "White"),
    ]
    private var shapes: [Traveller] { Traveller.allCases.filter { $0.outline != nil } }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Edge glow").font(.title2.weight(.semibold))
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 30), GridItem(.flexible())], spacing: 10) {
                    labelled("Edge glow", $model.glowOn)
                    labelled("Rotating", $model.glowRotates)
                    labelled("Pulse with the beat", $model.glowBeat)
                    labelled("Above all apps", $model.glowAbove)
                }
                .panel()
                VStack(spacing: 10) {
                    slider("Thickness", $model.glowThickness, 4...90, "Thin", "Thick")
                    slider("Edge", $model.glowSoftness, 0...1, "Solid", "Hazy")
                    HStack(spacing: 12) {
                        Text("Colour").font(.system(size: 13, weight: .medium)).frame(width: 70, alignment: .leading)
                        SlidingPicker(options: GlowColours.allCases, selection: $model.glowColours)
                    }
                    if model.glowColours == .mine { palette }
                }
                .panel()
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 8) {
                        ForEach(Traveller.allCases.filter { $0.outline == nil }, id: \.self) { traveller in
                            card(traveller.rawValue, on: model.traveller == traveller) { pick(traveller) } picture: {
                                Image(decorative: Self.pictures[traveller]!, scale: 1).resizable().scaledToFit()
                            }
                        }
                        card("Shapes", on: model.traveller.outline != nil) { pick(model.traveller.outline == nil ? .circle : model.traveller) } picture: {
                            Image(systemName: "square.on.circle").font(.system(size: 24)).foregroundStyle(accent)
                        }
                    }
                    if model.traveller.outline != nil {
                        HStack(spacing: 8) {
                            ForEach(shapes, id: \.self) { traveller in
                                card(traveller.rawValue, on: model.traveller == traveller) { pick(traveller) } picture: {
                                    Image(decorative: Self.pictures[traveller]!, scale: 1).resizable().scaledToFit()
                                }
                            }
                        }
                    }
                    slider("Size", $model.glowSize, 0.3...0.8, "Small", "Big")
                }
                .panel()
                Text("The glow only shows while music plays. Pulsing needs audio permission; nothing is recorded.")
                    .font(.system(size: 11)).foregroundStyle(.secondary)
            }
        }
    }

    private func pick(_ traveller: Traveller) {  // picking one shows it
        model.traveller = traveller
        model.glowOn = true
        model.glowRotates = true
    }

    private func labelled(_ title: String, _ value: Binding<Bool>) -> some View {
        HStack {
            Text(title).font(.system(size: 13, weight: .medium))
            Spacer()
            toggle(title, value)
        }
    }

    private func slider(_ title: String, _ value: Binding<Double>, _ range: ClosedRange<Double>, _ low: String, _ high: String) -> some View {
        HStack(spacing: 12) {
            Text(title).font(.system(size: 13, weight: .medium)).frame(width: 70, alignment: .leading)
            Text(low).font(.system(size: 11)).foregroundStyle(.secondary)
            Slider(value: value, in: range) { Text(title) }.labelsHidden()
            Text(high).font(.system(size: 11)).foregroundStyle(.secondary)
        }
    }

    private func card(_ title: String, on: Bool, action: @escaping () -> Void, @ViewBuilder picture: () -> some View) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                picture().frame(height: 34)
                Text(title).font(.system(size: 10)).foregroundStyle(on ? .primary : .secondary).lineLimit(1)
            }
            .frame(maxWidth: .infinity).padding(.vertical, 6)
            .background(.black.opacity(0.3), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(on ? accent : .clear, lineWidth: 2))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    /// The chosen colours in their order round the screen, then the ones left to add.
    private var palette: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                ForEach(model.glowPalette, id: \.self) { colour in
                    swatch(colour, size: 26, hint: "remove") { model.glowPalette.removeAll { $0 == colour } }
                        .draggable(String(colour))
                        .dropDestination(for: String.self) { items, _ in
                            guard let moved = items.first.flatMap(Int.init), let from = model.glowPalette.firstIndex(of: moved),
                                  let to = model.glowPalette.firstIndex(of: colour) else { return false }
                            var order = model.glowPalette
                            order.remove(at: from)
                            order.insert(moved, at: to)
                            model.glowPalette = order
                            return true
                        }
                }
                Text("Drag to sort, click to remove").font(.system(size: 11)).foregroundStyle(.secondary)
                Spacer()
            }
            HStack(spacing: 8) {
                Text("Add").font(.system(size: 11)).foregroundStyle(.secondary)
                ForEach(Self.swatches.map(\.0).filter { !model.glowPalette.contains($0) }, id: \.self) { colour in
                    swatch(colour, size: 18, hint: "add") { model.glowPalette.append(colour) }
                }
                Spacer()
            }
        }
    }

    private func swatch(_ colour: Int, size: CGFloat, hint: String, action: @escaping () -> Void) -> some View {
        let name = Self.swatches.first { $0.0 == colour }?.1 ?? "Colour"
        return Circle()
            .fill(Color(cgColor: hex(colour)))
            .frame(width: size, height: size)
            .contentShape(Circle())
            .onTapGesture(perform: action)
            .help("\(name): click to \(hint)")
            .accessibilityLabel("\(name), \(hint)")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction(.default, action)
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
                if NSScreen.screens.count > 1 {
                    Divider()
                    SettingRow(symbol: "display.2", title: "Screen", detail: "Where the sky and glow are drawn.") {
                        Picker("Screen", selection: $model.screen) {
                            ForEach(Screens.choices, id: \.1) { Text($0.0).tag($0.1) }
                        }
                        .labelsHidden().frame(width: 190)
                    }
                }
                Divider()
                SettingRow(symbol: "keyboard", title: "Keyboard shortcuts",
                           detail: "Hold Control, Option and Command: S sky, G glow, [ delay words, ] hurry words.") {
                    EmptyView()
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
                    SettingRow(symbol: "music.note", title: "Your music", detail: playerHint) { playerControl }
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

    private var playerHint: String {
        switch model.player {
        case .connected: return "Connected."
        case .denied: return "Allow Constellations to control Spotify in System Settings."
        case .waiting: return "Play a song. Click OK if macOS asks."
        case .unknown: return "Spotify, Apple Music or YouTube Music."
        }
    }

    @ViewBuilder private var playerControl: some View {
        switch model.player {
        case .connected:
            Image(systemName: "checkmark.circle.fill").font(.system(size: 20)).foregroundStyle(.green).accessibilityLabel("Connected")
        case .denied:
            Button("Open Settings") {
                NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation")!)
            }
        default:
            Button("Connect") {
                model.connectRequested = true
            }
        }
    }
}
