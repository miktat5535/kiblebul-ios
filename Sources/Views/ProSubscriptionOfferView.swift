import StoreKit
import SwiftUI

/// Kıble Pro teklifi: tek seferlik (ömür boyu) / yıllık / aylık plan seçimi,
/// satın alma butonu, yasal uyarı metni, EULA/Gizlilik bağlantıları ve
/// satın almaları geri yükleme.
///
/// App Store İnceleme Kılavuzu 3.1.2 gereği, otomatik yenilenen
/// aboneliklerin satın alma NOKTASINDA adı, süresi, fiyatı/dönemi, otomatik
/// yenileme açıklaması, EULA ve Gizlilik Politikası bağlantıları gösterilir.
/// Bu bileşen hem Ayarlar'da hem de günlük hak dolduğunda gösterilen
/// paywall'da (`UsagePaywallView`) kullanılır.
struct ProSubscriptionOfferView: View {
    @EnvironmentObject private var storeManager: StoreManager

    @State private var isPurchasing = false
    @State private var selectedPlan: PlanOption = .lifetime

    private enum PlanOption: Equatable {
        case lifetime
        case yearly
        case monthly
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("settings.pro.description")
                .font(.subheadline)

            planPicker

            Button {
                Task {
                    isPurchasing = true
                    await purchaseSelectedPlan()
                    isPurchasing = false
                }
            } label: {
                Group {
                    if isPurchasing {
                        ProgressView()
                    } else {
                        Text(buyButtonTitle)
                            .fontWeight(.semibold)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
            }
            .buttonStyle(.borderedProminent)
            .disabled(selectedProduct == nil || isPurchasing)

            if !storeManager.hasAnyProProduct, !storeManager.isLoadingProducts {
                Button("settings.pro.retry") {
                    Task { await storeManager.loadProducts() }
                }
                .font(.footnote)
            }

            if selectedPlan != .lifetime {
                Text("settings.pro.legal_disclaimer")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                Text("settings.pro.lifetime_note")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Link("settings.pro.eula", destination: URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!)
            Link("settings.pro.privacy", destination: URL(string: "https://miktat5535.github.io/kiblebul-privacy-policy/")!)

            Button("settings.pro.restore") {
                Task { await storeManager.restorePurchases() }
            }

            if let errorMessage = storeManager.lastErrorMessage {
                Text(errorMessage)
                    .font(.footnote)
                    .foregroundStyle(.red)
            }
        }
        .padding(.vertical, 4)
        // Ürün bilgisi çekilemediyse (ağ yok vb.) bu görünüm her göründüğünde
        // tekrar denenir — aksi halde satın alma butonu kalıcı pasif kalabilir.
        .task {
            if !storeManager.hasAnyProProduct {
                await storeManager.loadProducts()
            }
            selectDefaultPlanIfNeeded()
        }
        .onChange(of: storeManager.lifetimeProduct?.id) { _, _ in selectDefaultPlanIfNeeded() }
    }

    private var selectedProduct: Product? {
        switch selectedPlan {
        case .lifetime: return storeManager.lifetimeProduct
        case .yearly: return storeManager.yearlyProduct
        case .monthly: return storeManager.monthlyProduct
        }
    }

    private var buyButtonTitle: LocalizedStringKey {
        switch selectedPlan {
        case .lifetime: return "settings.pro.buy_lifetime"
        case .yearly: return "settings.pro.subscribe_yearly"
        case .monthly: return "settings.pro.subscribe_monthly"
        }
    }

    private func purchaseSelectedPlan() async {
        guard let product = selectedProduct else { return }
        await storeManager.purchase(product)
    }

    /// Seçili plan mağazada yoksa mevcut ilk plana geçer (öncelik: ömür boyu → yıllık → aylık).
    private func selectDefaultPlanIfNeeded() {
        guard selectedProduct == nil else { return }
        if storeManager.lifetimeProduct != nil {
            selectedPlan = .lifetime
        } else if storeManager.yearlyProduct != nil {
            selectedPlan = .yearly
        } else if storeManager.monthlyProduct != nil {
            selectedPlan = .monthly
        }
    }

    @ViewBuilder
    private var planPicker: some View {
        VStack(spacing: 10) {
            if let lifetime = storeManager.lifetimeProduct {
                planRow(
                    title: "settings.pro.lifetime_title",
                    priceText: String(format: NSLocalizedString("settings.pro.one_time", comment: "%@ · tek seferlik"), lifetime.displayPrice),
                    isSelected: selectedPlan == .lifetime,
                    badge: "settings.pro.lifetime_badge"
                ) {
                    selectedPlan = .lifetime
                }
            }
            if let yearly = storeManager.yearlyProduct {
                planRow(
                    title: "settings.pro.yearly_title",
                    priceText: String(format: NSLocalizedString("settings.pro.per_year", comment: "%@ / yıl"), yearly.displayPrice),
                    isSelected: selectedPlan == .yearly,
                    badge: nil
                ) {
                    selectedPlan = .yearly
                }
            }
            if let monthly = storeManager.monthlyProduct {
                planRow(
                    title: "settings.pro.monthly_title",
                    priceText: String(format: NSLocalizedString("settings.pro.per_month", comment: "%@ / ay"), monthly.displayPrice),
                    isSelected: selectedPlan == .monthly,
                    badge: nil
                ) {
                    selectedPlan = .monthly
                }
            }
            if !storeManager.hasAnyProProduct {
                if storeManager.isLoadingProducts {
                    Text("settings.pro.price_loading")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } else {
                    Text("settings.pro.price_unavailable")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private func planRow(
        title: LocalizedStringKey,
        priceText: String,
        isSelected: Bool,
        badge: LocalizedStringKey?,
        onSelect: @escaping () -> Void
    ) -> some View {
        Button(action: onSelect) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(title)
                            .font(.subheadline.weight(.semibold))
                        if let badge {
                            Text(badge)
                                .font(.caption2.weight(.bold))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.accentColor.opacity(0.15), in: Capsule())
                                .foregroundStyle(Color.accentColor)
                        }
                    }
                    Text(priceText)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(isSelected ? Color.accentColor : Color.secondary)
            }
            .padding(10)
            .background(isSelected ? Color.accentColor.opacity(0.08) : Color.clear, in: RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
    }
}

#Preview {
    ProSubscriptionOfferView()
        .environmentObject(StoreManager())
}
