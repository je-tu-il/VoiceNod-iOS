import StoreKit
import SwiftUI

@MainActor
final class VoiceNodStore: ObservableObject {
    static let lifetimeID = "com.jetuil.voicenod.pro.lifetime"
    static let monthlyID = "com.jetuil.voicenod.pro.monthly"

    @Published private(set) var products: [Product] = []
    @Published private(set) var isPro = false
    @Published private(set) var busy = false
    @Published var statusMessage: String?

    private var updatesTask: Task<Void, Never>?

    init() {
        updatesTask = Task { [weak self] in
            for await result in Transaction.updates {
                guard let self else { return }
                if case .verified(let transaction) = result {
                    await transaction.finish()
                    await self.refreshEntitlements()
                }
            }
        }
        Task { await load() }
    }

    deinit {
        updatesTask?.cancel()
    }

    func product(for id: String) -> Product? {
        products.first { $0.id == id }
    }

    func load() async {
        do {
            let fetched = try await Product.products(for: [Self.lifetimeID, Self.monthlyID])
            products = fetched.sorted { $0.id < $1.id }
        } catch {
            // Products may be unavailable offline or prior to App Store Connect setup.
        }
        await refreshEntitlements()
    }

    func refreshEntitlements() async {
        var unlocked = false
        for await result in Transaction.currentEntitlements {
            if case .verified(let transaction) = result,
               transaction.revocationDate == nil,
               (transaction.productID == Self.lifetimeID || transaction.productID == Self.monthlyID) {
                unlocked = true
            }
        }
        isPro = unlocked
    }

    func purchase(id: String) async {
        guard !busy else { return }
        busy = true
        statusMessage = nil
        defer { busy = false }

        if product(for: id) == nil {
            await load()
        }
        guard let target = product(for: id) else {
            statusMessage = "Achats intégrés indisponibles pour le moment. Vérifiez votre connexion App Store."
            return
        }

        do {
            let result = try await target.purchase()
            switch result {
            case .success(let verification):
                switch verification {
                case .verified(let transaction):
                    await transaction.finish()
                    await refreshEntitlements()
                    statusMessage = "Merci ! VoiceNod Pro est actif."
                case .unverified:
                    statusMessage = "Impossible de vérifier l'achat."
                }
            case .userCancelled:
                break
            case .pending:
                statusMessage = "Achat en attente de validation."
            @unknown default:
                break
            }
        } catch {
            statusMessage = error.localizedDescription
        }
    }

    func restore() async {
        guard !busy else { return }
        busy = true
        statusMessage = nil
        defer { busy = false }

        do {
            try await AppStore.sync()
            await refreshEntitlements()
            statusMessage = isPro
                ? "Achats restaurés. VoiceNod Pro est actif."
                : "Aucun achat VoiceNod Pro trouvé pour ce compte Apple."
        } catch {
            statusMessage = error.localizedDescription
        }
    }
}
