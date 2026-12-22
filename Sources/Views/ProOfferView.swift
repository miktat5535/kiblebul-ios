import StoreKit
import SwiftUI

/// Kıble Pro teklifi: widget + renk temaları, tek seferlik ödeme.
struct ProOfferView: View {
    @EnvironmentObject private var storeManager: StoreManager
    @State private var isPurchasing = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("settings.pro.description")
                .font(.subheadline)

            Label("settings.pro.feature_widget", systemImage: "square.grid.2x2")
            Label("settings.pro.feature_themes", systemImage: "paintpalette")

            Button {
                guard let product = storeManager.lifetimeProduct else { return }
                Task {
                    isPurchasing = true
                    await storeManager.purchase(product)
                    isPurchasing = false
                }
            } label: {
                Group {
                    if isPurchasing {
                        ProgressView()
                    } else if let product = storeManager.lifetimeProduct {
                        Text(String(format: NSLocalizedString("settings.pro.one_time", comment: ""), product.displayPrice))
                    } else if storeManager.isLoadingProducts {
                        Text("settings.pro.price_loading")
                    } else {
                        Text("settings.pro.buy_lifetime")
                    }
                }
                .fontWeight(.semibold)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
            }
            .buttonStyle(.borderedProminent)
            .disabled(storeManager.lifetimeProduct == nil || isPurchasing)

            if storeManager.lifetimeProduct == nil, !storeManager.isLoadingProducts {
                Text("settings.pro.price_unavailable")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                Button("settings.pro.retry") {
                    Task { await storeManager.loadProducts() }
                }
                .buttonStyle(.borderless)
            }

            Text("settings.pro.lifetime_note")
                .font(.footnote)
                .foregroundStyle(.secondary)

            Button("settings.pro.restore") {
                Task { await storeManager.restorePurchases() }
            }
            .buttonStyle(.borderless)

            if let errorMessage = storeManager.lastErrorMessage, storeManager.lifetimeProduct != nil {
                Text(errorMessage)
                    .font(.footnote)
                    .foregroundStyle(.red)
            }
        }
        .padding(.vertical, 4)
        .task {
            if storeManager.lifetimeProduct == nil, !storeManager.isLoadingProducts {
                await storeManager.loadProducts()
            }
        }
    }
}

#Preview {
    Form { ProOfferView() }.environmentObject(StoreManager())
}
