import Foundation
import StoreKit

/// Kıble Bul satın almalarını (StoreKit 2) yönetir.
///
/// Ürünler — App Store Connect'te birebir bu kimliklerle tanımlıdır:
///
/// "Kıble Pro" yetkisi veren ürünler (günlük sınırı ve reklamları kaldırır):
///   - "com.miktat55.kiblebul.pro.lifetime"  → tek seferlik (Non-Consumable)
///   - "com.miktat55.kiblebul.pro.monthly"   → aylık abonelik
///   - "com.miktat55.kiblebul.pro.yearly"    → yıllık abonelik
///
/// Bağış ("Destek ol") ürünleri — hiçbir özellik açmaz, Tüketilebilir (Consumable):
///   - "com.miktat55.kiblebul.tip.small"
///   - "com.miktat55.kiblebul.tip.medium"
///   - "com.miktat55.kiblebul.tip.large"
///
/// Fiyatlar kodda TANIMLANMAZ; App Store Connect'te belirlenir, StoreKit çeker.
@MainActor
final class StoreManager: ObservableObject {

    static let proLifetimeProductID = "com.miktat55.kiblebul.pro.lifetime"
    static let proMonthlyProductID = "com.miktat55.kiblebul.pro.monthly"
    static let proYearlyProductID = "com.miktat55.kiblebul.pro.yearly"

    static let tipProductIDs = [
        "com.miktat55.kiblebul.tip.small",
        "com.miktat55.kiblebul.tip.medium",
        "com.miktat55.kiblebul.tip.large",
    ]

    private static var proProductIDs: [String] {
        [proLifetimeProductID, proMonthlyProductID, proYearlyProductID]
    }

    private static var allProductIDs: [String] { proProductIDs + tipProductIDs }

    @Published private(set) var isProActive = false
    /// Pro yetkisi tek seferlik satın almadan geliyorsa `true` (abonelik yönetimi metni gösterilmez).
    @Published private(set) var hasLifetime = false
    @Published private(set) var lifetimeProduct: Product?
    @Published private(set) var monthlyProduct: Product?
    @Published private(set) var yearlyProduct: Product?
    /// Bağış ürünleri, fiyata göre artan sırada.
    @Published private(set) var tipProducts: [Product] = []
    @Published private(set) var isLoadingProducts = false
    @Published var lastErrorMessage: String?
    /// Bağış başarıyla tamamlandığında teşekkür mesajı göstermek için.
    @Published var showTipThanks = false

    private var transactionListenerTask: Task<Void, Never>?

    init() {
        transactionListenerTask = listenForTransactionUpdates()
        Task {
            await loadProducts()
            await refreshEntitlements()
        }
    }

    deinit {
        transactionListenerTask?.cancel()
    }

    var hasAnyProProduct: Bool {
        lifetimeProduct != nil || monthlyProduct != nil || yearlyProduct != nil
    }

    // MARK: - Ürünleri yükleme

    func loadProducts() async {
        isLoadingProducts = true
        defer { isLoadingProducts = false }
        do {
            let products = try await Product.products(for: Self.allProductIDs)
            lifetimeProduct = products.first(where: { $0.id == Self.proLifetimeProductID })
            monthlyProduct = products.first(where: { $0.id == Self.proMonthlyProductID })
            yearlyProduct = products.first(where: { $0.id == Self.proYearlyProductID })
            tipProducts = products
                .filter { Self.tipProductIDs.contains($0.id) }
                .sorted { $0.price < $1.price }
            lastErrorMessage = nil
        } catch {
            lastErrorMessage = NSLocalizedString(
                "settings.pro.price_unavailable",
                comment: "Ürün bilgisi yüklenemedi hata mesajı"
            )
        }
    }

    // MARK: - Satın alma

    /// Belirtilen ürünü (Pro ya da bağış) satın alır.
    func purchase(_ product: Product) async {
        do {
            let result = try await product.purchase()
            switch result {
            case .success(let verification):
                if case .verified(let transaction) = verification {
                    await transaction.finish()
                    if Self.tipProductIDs.contains(transaction.productID) {
                        showTipThanks = true
                    }
                    await refreshEntitlements()
                }
            case .userCancelled:
                break
            case .pending:
                lastErrorMessage = NSLocalizedString(
                    "settings.pro.purchase_pending",
                    comment: "Satın alma onay bekliyor hata mesajı"
                )
            @unknown default:
                break
            }
        } catch {
            let format = NSLocalizedString(
                "settings.pro.purchase_failed",
                comment: "Satın alma tamamlanamadı hata mesajı, %@ = hata açıklaması"
            )
            lastErrorMessage = String(format: format, error.localizedDescription)
        }
    }

    /// Kullanıcı yeni bir cihaza geçtiğinde veya uygulamayı sildiyse
    /// satın almalarını geri yüklemesi için.
    func restorePurchases() async {
        do {
            try await AppStore.sync()
            await refreshEntitlements()
        } catch {
            let format = NSLocalizedString(
                "settings.pro.restore_failed",
                comment: "Satın almalar geri yüklenemedi hata mesajı, %@ = hata açıklaması"
            )
            lastErrorMessage = String(format: format, error.localizedDescription)
        }
    }

    // MARK: - Yetki (entitlement) kontrolü

    func refreshEntitlements() async {
        var active = false
        var lifetime = false
        for await result in Transaction.currentEntitlements {
            if case .verified(let transaction) = result,
               Self.proProductIDs.contains(transaction.productID),
               transaction.revocationDate == nil {
                active = true
                if transaction.productID == Self.proLifetimeProductID {
                    lifetime = true
                }
            }
        }
        isProActive = active
        hasLifetime = lifetime
    }

    private func listenForTransactionUpdates() -> Task<Void, Never> {
        Task.detached { [weak self] in
            for await result in Transaction.updates {
                guard case .verified(let transaction) = result else { continue }
                await transaction.finish()
                await self?.refreshEntitlements()
            }
        }
    }
}
