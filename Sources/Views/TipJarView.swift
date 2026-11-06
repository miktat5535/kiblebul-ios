import StoreKit
import SwiftUI

/// "Geliştiriciyi destekle" bölümü: küçük, isteğe bağlı bağışlar
/// (tüketilebilir uygulama içi satın alma). Hiçbir özellik açmaz;
/// açıklama metninde bu açıkça belirtilir.
struct TipJarView: View {
    @EnvironmentObject private var storeManager: StoreManager
    @State private var purchasingID: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("tip.explanation")
                .font(.footnote)
                .foregroundStyle(.secondary)

            if storeManager.tipProducts.isEmpty {
                Text(storeManager.isLoadingProducts
                     ? LocalizedStringKey("settings.pro.price_loading")
                     : LocalizedStringKey("settings.pro.price_unavailable"))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } else {
                HStack(spacing: 10) {
                    ForEach(Array(storeManager.tipProducts.enumerated()), id: \.element.id) { index, product in
                        Button {
                            Task {
                                purchasingID = product.id
                                await storeManager.purchase(product)
                                purchasingID = nil
                            }
                        } label: {
                            VStack(spacing: 4) {
                                Text(Self.emoji(for: index))
                                    .font(.title2)
                                if purchasingID == product.id {
                                    ProgressView()
                                } else {
                                    Text(product.displayPrice)
                                        .font(.footnote.weight(.semibold))
                                }
                            }
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(Color.accentColor.opacity(0.10), in: RoundedRectangle(cornerRadius: 12))
                        }
                        .buttonStyle(.plain)
                        .disabled(purchasingID != nil)
                    }
                }
            }
        }
        .padding(.vertical, 4)
        .alert(Text("tip.thanks.title"), isPresented: $storeManager.showTipThanks) {
            Button("tip.thanks.ok", role: .cancel) {}
        } message: {
            Text("tip.thanks.message")
        }
    }

    private static func emoji(for index: Int) -> String {
        ["🤲", "🌙", "🕌"][min(index, 2)]
    }
}

#Preview {
    Form { TipJarView() }
        .environmentObject(StoreManager())
}
