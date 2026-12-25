import SwiftUI
import UniformTypeIdentifiers

struct DictateView: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var link: GlassesLink

    private var label: String {
        switch model.phase {
        case .idle: "Dicter"
        case .starting: "Ouverture…"
        case .listening: "Terminer"
        case .working: "Envoi…"
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                Toggle(isOn: Binding(get: { model.handsFree }, set: { model.setHandsFree($0) })) {
                    VStack(alignment: .leading) {
                        Text("Mains libres").font(.headline)
                        Text(handsFreeText).font(.footnote).foregroundStyle(.secondary)
                    }
                }
                Picker("Envoyer vers", selection: $model.settings.destination) {
                    ForEach(Destination.allCases) { Label($0.title, systemImage: $0.icon).tag($0) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                if model.settings.destination == .obsidian, !ObsidianVault.isChosen {
                    Button("Choisir mon coffre Obsidian") { model.tab = .settings }.buttonStyle(.bordered)
                }
                ScrollView {
                    Text(model.transcript.isEmpty ? "Hochez la tête ou touchez le bouton, puis parlez." : model.transcript)
                        .font(.title3)
                        .foregroundStyle(model.transcript.isEmpty ? .secondary : .primary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .textSelection(.enabled)
                }
                Text(model.status).font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                Button { model.toggle() } label: {
                    Label(label, systemImage: model.phase == .listening ? "stop.fill" : "mic.fill")
                        .font(.title2.bold()).frame(maxWidth: .infinity, minHeight: 64)
                }
                .buttonStyle(.borderedProminent)
                .tint(model.phase == .listening ? .red : .accentColor)
                .disabled(model.phase == .starting || model.phase == .working)
            }
            .padding()
            .navigationTitle("VoiceNod")
        }
    }

    private var handsFreeText: String {
        guard model.handsFree else { return "Hochement ou tap pour démarrer et terminer" }
        return link.motion == "actif" ? "Hochement prêt" : "Session \(link.session), capteur \(link.motion)"
    }
}

struct NotesView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        NavigationStack {
            List {
                ForEach(model.notes) { note in
                    VStack(alignment: .leading, spacing: 6) {
                        Text(note.text).textSelection(.enabled)
                        HStack {
                            Image(systemName: note.done ? note.destination.icon : "exclamationmark.triangle")
                                .foregroundStyle(note.done ? Color.secondary : Color.orange)
                            Text("\(note.date.formatted(date: .abbreviated, time: .shortened)) · \(note.detail)")
                            Spacer()
                            Menu("Envoyer") {
                                ForEach(Destination.allCases) { d in
                                    Button(d.title, systemImage: d.icon) { Task { await model.deliver(note.id, to: d) } }
                                }
                            }
                        }
                        .font(.caption).foregroundStyle(.secondary)
                    }
                }
                .onDelete { model.delete($0) }
            }
            .overlay {
                if model.notes.isEmpty {
                    ContentUnavailableView("Aucune dictée", systemImage: "mic", description: Text("Vos dictées restent ici, même si un envoi échoue."))
                }
            }
            .navigationTitle("Notes")
        }
    }
}

struct GlassesView: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var link: GlassesLink

    var body: some View {
        NavigationStack {
            Form {
                Section("1. Association") {
                    LabeledContent("Meta AI", value: link.registration)
                    LabeledContent("Lunettes", value: link.device)
                    if link.isRegistered {
                        Button("Dissocier", role: .destructive) { link.unregister() }
                    } else {
                        Button("Associer dans Meta AI") { link.register() }
                    }
                }
                Section {
                    Toggle("Mains libres", isOn: Binding(get: { model.handsFree }, set: { model.setHandsFree($0) }))
                    LabeledContent("Session", value: link.session)
                    LabeledContent("Capteur de mouvement", value: link.motion)
                    LabeledContent("Pavé tactile", value: link.inputs)
                } header: { Text("2. Connexion") } footer: {
                    Text("Si le capteur reste refusé, activez « Tap Bluetooth de secours » dans Réglages.")
                }
                Section {
                    ProgressView(value: min(abs(link.pitch), 4), total: 4)
                    LabeledContent("Vitesse maximale", value: String(format: "%.2f rad/s", link.peak))
                    LabeledContent("Mesures reçues", value: "\(link.samples)")
                    LabeledContent("Hochements détectés", value: "\(link.nods)")
                    Button("Remettre le maximum à zéro") { link.resetPeak() }
                    VStack(alignment: .leading) {
                        Text("Seuil : \(String(format: "%.1f", model.settings.nodThreshold)) rad/s")
                        Slider(value: $model.settings.nodThreshold, in: 0.4...3, step: 0.1)
                    }
                    Stepper("Hochements exigés : \(model.settings.requiredNods)", value: $model.settings.requiredNods, in: 1...3)
                } header: { Text("3. Réglage du hochement") } footer: {
                    Text("Hochez franchement la tête, lisez la vitesse maximale, puis mettez le seuil à environ la moitié. Trop de déclenchements en marchant : montez le seuil ou exigez 2 hochements.")
                }
                Section("Journal") {
                    ForEach(Array(link.log.enumerated()), id: \.offset) { Text($0.element).font(.caption.monospaced()) }
                    Button("Partager le journal") { model.share = SharePayload(items: [link.log.joined(separator: "\n")]) }
                }
            }
            .navigationTitle("Lunettes")
        }
    }
}

struct SettingsView: View {
    @EnvironmentObject var model: AppModel
    @State private var picking = false
    @State private var message = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("Coffre", value: ObsidianVault.isChosen ? model.settings.obsidian.vaultName : "non choisi")
                    Button("Choisir le dossier du coffre") { picking = true }
                    Picker("Ranger dans", selection: $model.settings.obsidian.mode) {
                        ForEach(ObsidianSettings.Mode.allCases) { Text($0.title).tag($0) }
                    }
                    switch model.settings.obsidian.mode {
                    case .daily: EmptyView()
                    case .single: TextField("Fichier", text: $model.settings.obsidian.singleFile)
                    case .separate: TextField("Dossier", text: $model.settings.obsidian.separateFolder)
                    }
                    if model.settings.obsidian.mode != .separate {
                        TextField("Modèle", text: $model.settings.obsidian.template)
                    }
                    if !message.isEmpty { Text(message).font(.footnote) }
                } header: { Text("Obsidian") } footer: {
                    Text("Choisissez le dossier qui porte le nom du coffre, dans « Sur mon iPhone › Obsidian » ou « iCloud Drive › Obsidian ». La note du jour suit le dossier et le format réglés dans Obsidian. Modèle : {heure}, {date}, {texte}. Pour une tâche : - [ ] {texte}")
                }
                .autocorrectionDisabled().textInputAutocapitalization(.never)

                Section {
                    Toggle("Choisir la destination à la voix", isOn: $model.settings.voiceRouting)
                    TextField("Numéro WhatsApp / SMS (ex. 33612345678)", text: $model.settings.phone).keyboardType(.phonePad)
                } header: { Text("Envoi") } footer: {
                    Text("Commencez par « rappel », « obsidian », « WhatsApp », « SMS » ou « par mail ». Exemple : « rappel appeler Paul demain à 10 h ».")
                }
                Section {
                    Picker("Langue", selection: $model.settings.locale) {
                        Text("Français").tag("fr-FR"); Text("Anglais").tag("en-US"); Text("Espagnol").tag("es-ES")
                    }
                    Toggle("Arrêt automatique après un silence", isOn: $model.settings.stopOnSilence)
                    if model.settings.stopOnSilence {
                        Stepper("Silence : \(String(format: "%.0f", model.settings.silence)) s", value: $model.settings.silence, in: 1...10)
                    }
                    Toggle("Confirmer à voix haute", isOn: $model.settings.speakResult)
                } header: { Text("Dictée") }

                Section {
                    Toggle("Tap sur les lunettes (SDK Meta)", isOn: $model.settings.touchpad)
                    Toggle("Tap Bluetooth de secours", isOn: $model.settings.bluetoothTap)
                    Toggle("Fonctionner écran verrouillé", isOn: $model.settings.lockedScreen)
                } header: { Text("Mains libres") } footer: {
                    Text("Le tap de secours met votre musique en pause. « Écran verrouillé » garde le micro ouvert en permanence (point orange, plus de batterie) : rien n'est transcrit hors dictée. Il remplace alors le tap de secours.")
                }
            }
            .navigationTitle("Réglages")
            .fileImporter(isPresented: $picking, allowedContentTypes: [.folder]) { result in
                do {
                    let url = try result.get()
                    try ObsidianVault.choose(url)
                    model.settings.obsidian.vaultName = url.lastPathComponent
                    let scoped = url.startAccessingSecurityScopedResource()
                    defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                    let isVault = FileManager.default.fileExists(atPath: url.appendingPathComponent(".obsidian").path)
                    message = isVault ? "Coffre reconnu." : "Dossier enregistré, mais sans réglages Obsidian : vérifiez que c'est bien la racine du coffre."
                } catch { message = error.localizedDescription }
            }
        }
    }
}
