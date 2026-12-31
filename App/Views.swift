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
                    Text(model.transcript.isEmpty ? "Hochez la tête avec vos écouteurs compatibles, utilisez Siri / le bouton Action, ou touchez Dicter." : model.transcript)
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
        guard model.handsFree else { return "Hochement de tête (AirPods / écouteurs compatibles)" }
        return link.motion == "actif" ? "Hochement prêt (\(link.device))" : "Session \(link.session) · \(link.device)"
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

struct HandsFreeView: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var link: GlassesLink
    @State private var showDiagnostics = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("Détection du hochement", isOn: Binding(get: { model.handsFree }, set: { model.setHandsFree($0) }))
                    LabeledContent("Accessoire audio", value: link.device)
                    LabeledContent("Session", value: link.session)
                    LabeledContent("Capteur CoreMotion", value: link.motion)
                    Button("Actualiser l'accessoire") { link.refreshDevice() }
                } header: {
                    Text("1. Accessoire mains libres")
                } footer: {
                    Text("Fonctionne avec les AirPods (Pro, Max, 3e et 4e gén.) via Apple CoreMotion, ainsi qu'avec les écouteurs ou lunettes connectées compatibles pour la dictée audio Bluetooth. Vous pouvez aussi déclencher VoiceNod via Siri ou le bouton Action de l'iPhone.")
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
                } header: {
                    Text("2. Réglage du hochement")
                } footer: {
                    Text("Hochez franchement la tête, lisez la vitesse maximale, puis placez le seuil à environ la moitié. En cas de déclenchements involontaires en marchant, augmentez le seuil ou exigez 2 hochements.")
                }

                Section {
                    DisclosureGroup("Diagnostics", isExpanded: $showDiagnostics) {
                        if link.log.isEmpty {
                            Text("Aucun événement enregistré.").font(.caption).foregroundStyle(.secondary)
                        } else {
                            ForEach(Array(link.log.enumerated()), id: \.offset) {
                                Text($0.element).font(.caption.monospaced())
                            }
                            Button("Partager le journal") {
                                model.share = SharePayload(items: [link.log.joined(separator: "\n")])
                            }
                        }
                    }
                }
            }
            .navigationTitle("Mains libres")
        }
    }
}

struct SettingsView: View {
    @EnvironmentObject var model: AppModel
    @EnvironmentObject var store: VoiceNodStore
    @State private var picking = false
    @State private var message = ""
    @State private var showLegal = false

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
                    Text("FR : commencez par « rappel », « obsidian », « WhatsApp », « SMS » ou « par mail ». EN : start with “remind me”, “obsidian”, “email”, or “text”.")
                }

                Section {
                    Picker("Langue", selection: $model.settings.locale) {
                        Text("Français").tag("fr-FR"); Text("English").tag("en-US"); Text("Español").tag("es-ES")
                    }
                    Toggle("Arrêt automatique après un silence", isOn: $model.settings.stopOnSilence)
                    if model.settings.stopOnSilence {
                        Stepper("Silence : \(String(format: "%.0f", model.settings.silence)) s", value: $model.settings.silence, in: 1...10)
                    }
                    Toggle("Confirmer à voix haute", isOn: $model.settings.speakResult)
                } header: { Text("Dictée") }

                Section {
                    if store.isPro {
                        Label("VoiceNod Pro actif — merci pour votre soutien !", systemImage: "checkmark.seal.fill")
                            .foregroundStyle(.tint)
                    } else {
                        Button {
                            Task { await store.purchase(id: VoiceNodStore.lifetimeID) }
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("VoiceNod Pro — À vie").font(.headline)
                                    Text("Achat unique, sans abonnement").font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text(store.product(for: VoiceNodStore.lifetimeID)?.displayPrice ?? "4,99 €")
                                    .font(.headline).foregroundStyle(.tint)
                            }
                        }
                        .disabled(store.busy)

                        Button {
                            Task { await store.purchase(id: VoiceNodStore.monthlyID) }
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("VoiceNod Pro — Mensuel").font(.headline)
                                    Text("Abonnement mensuel résiliable à tout moment").font(.caption).foregroundStyle(.secondary)
                                }
                                Spacer()
                                Text((store.product(for: VoiceNodStore.monthlyID)?.displayPrice ?? "2,99 €") + "/mois")
                                    .font(.headline).foregroundStyle(.tint)
                            }
                        }
                        .disabled(store.busy)
                    }

                    Button {
                        Task { await store.restore() }
                    } label: {
                        Label("Restaurer les achats", systemImage: "arrow.clockwise")
                    }
                    .disabled(store.busy)

                    if store.busy {
                        HStack {
                            ProgressView()
                            Text("Connexion à l'App Store…").font(.footnote).foregroundStyle(.secondary)
                        }
                    }

                    if let statusMessage = store.statusMessage {
                        Text(statusMessage).font(.footnote).foregroundStyle(.secondary)
                    }
                } header: {
                    Text("VoiceNod Pro")
                } footer: {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Le paiement est débité de votre compte Apple lors de la confirmation. L'abonnement mensuel se renouvelle automatiquement sauf résiliation au moins 24 h avant la fin de la période en cours dans les réglages de votre compte App Store.")
                        Button("Politique de confidentialité et conditions d'utilisation") {
                            showLegal = true
                        }
                        .font(.footnote)
                    }
                }

                Section("Confidentialité et mentions légales") {
                    Button {
                        showLegal = true
                    } label: {
                        Label("Politique de confidentialité et conditions", systemImage: "hand.raised.fill")
                    }
                    LabeledContent("Version", value: "1.1.0")
                }
            }
            .navigationTitle("Réglages")
            .sheet(isPresented: $showLegal) {
                VoiceNodLegalSheet()
            }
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

private struct VoiceNodLegalSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("Politique de confidentialité / Privacy Policy")
                        .font(.title2.bold())

                    Text("VoiceNod ne collecte, ne vend et ne transmet aucune donnée personnelle à des serveurs tiers. Aucun SDK d'analyse ni aucun traceur publicitaire n'est intégré.")

                    VStack(alignment: .leading, spacing: 8) {
                        Text("• Micro & Reconnaissance vocale : utilisés uniquement pendant la dictée active, avec reconnaissance sur l'appareil (on-device) privilégiée par iOS.")
                        Text("• Mouvement (CoreMotion) : la vitesse de rotation de vos écouteurs compatibles est analysée en mémoire en temps réel uniquement pour détecter un hochement de tête ; aucune donnée de mouvement n'est enregistrée ni envoyée.")
                        Text("• Rappels & Fichiers Obsidian : accessibles uniquement sur votre action explicite pour enregistrer vos notes.")
                        Text("• No data collection (EN): VoiceNod collects zero personal data, runs speech recognition on-device whenever supported by iOS, and processes headphone motion strictly locally in RAM.")
                    }
                    .font(.subheadline)
                    .foregroundStyle(.secondary)

                    Divider()

                    Text("Conditions d'utilisation / Terms of Use")
                        .font(.title2.bold())

                    Text("VoiceNod est régi par le contrat de licence d'utilisateur final standard d'Apple (Standard EULA). VoiceNod Pro propose un achat unique à vie (com.jetuil.voicenod.pro.lifetime) ainsi qu'un abonnement mensuel à renouvellement automatique (com.jetuil.voicenod.pro.monthly), facturé via votre compte Apple et résiliable à tout moment au moins 24 heures avant la fin de la période en cours dans les réglages de votre compte Apple.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)

                    Text("Contact : support@jetuil.app")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .padding(.top, 6)
                }
                .padding(20)
            }
            .navigationTitle("Confidentialité & Conditions")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Fermer") { dismiss() }
                }
            }
        }
    }
}
