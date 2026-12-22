import CoreLocation
import MapKit
import SwiftUI

/// Yakındaki camileri harita üzerinde gösterir. Veri, ücretsiz ve herkese
/// açık OpenStreetMap Overpass API'sinden gelir (bkz. Mosque.swift) —
/// Android sürümüyle aynı veri kaynağı.
struct MosqueMapView: View {
    @EnvironmentObject private var locationManager: LocationManager

    @State private var mosques: [Mosque] = []
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var cameraPosition: MapCameraPosition = .automatic
    @State private var didCenterOnUser = false
    @State private var selectedID: Int64?

    private var selectedMosque: Mosque? { mosques.first { $0.id == selectedID } }

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                Map(position: $cameraPosition, selection: $selectedID) {
                    UserAnnotation()
                    ForEach(mosques) { mosque in
                        Marker(mosque.name, systemImage: "building.columns.fill", coordinate: mosque.coordinate)
                            .tint(.green)
                            .tag(mosque.id)
                    }
                }
                .mapControls {
                    MapUserLocationButton()
                    MapCompass()
                }

                if isLoading {
                    ProgressView(NSLocalizedString("mosques.loading", comment: "Camiler aranıyor…"))
                        .padding()
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
                        .padding(.bottom, 24)
                } else if let errorMessage {
                    Text(errorMessage)
                        .font(.footnote)
                        .padding()
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
                        .padding(.bottom, 24)
                } else if let selectedMosque {
                    directionsCard(selectedMosque)
                } else if !mosques.isEmpty {
                    Text(String(format: NSLocalizedString("mosques.count", comment: "%d cami bulundu"), mosques.count))
                        .font(.footnote)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(.regularMaterial, in: Capsule())
                        .padding(.bottom, 24)
                }
            }
            // Cami verisi OpenStreetMap'ten (Overpass API) gelir. ODbL lisansı
            // verinin gösterildiği yerde kaynak belirtmeyi zorunlu kılar.
            //
            // Not: Bilerek `safeAreaInset` KULLANILMIYOR — bu değiştirici alt
            // sekme çubuğunun üzerine bindirip dokunuşları yutabiliyor.
            // `overlay` yalnızca bu görünümün kendi sınırları içinde çizer.
            .overlay(alignment: .bottomLeading) {
                Text("mosques.attribution")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(.regularMaterial, in: Capsule())
                    .padding(.leading, 8)
                    .padding(.bottom, 4)
                    .allowsHitTesting(false)
            }
            .navigationTitle(Text("mosques.title"))
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        guard let location = locationManager.location else { return }
                        Task { await searchNearbyMosques(around: location) }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .disabled(locationManager.location == nil || isLoading)
                }
            }
            // Sekmeye geçildiğinde konum ZATEN biliniyorsa `onChange` bir daha
            // tetiklenmez; bu yüzden ilk aramayı burada da başlatıyoruz.
            // (Kullanıcı Pusula sekmesinde beklerken konum gelir, sonra
            // Camiler sekmesine geçerdi ve harita hiç arama yapmazdı.)
            .task {
                guard mosques.isEmpty, !isLoading, let location = locationManager.location else { return }
                didCenterOnUser = true
                cameraPosition = .region(
                    MKCoordinateRegion(center: location, span: MKCoordinateSpan(latitudeDelta: 0.05, longitudeDelta: 0.05))
                )
                await searchNearbyMosques(around: location)
            }
            // Not: CLLocationCoordinate2D'nin Equatable uygunluğu SDK'ya göre
            // değişebildiği için onChange anahtarı olarak sade bir Double?
            // (enlem) kullanıyoruz — belirsizlik veya "redundant conformance"
            // derleme hatası riskini tamamen ortadan kaldırır.
            .onChange(of: locationManager.location?.latitude) { _, _ in
                guard let newLocation = locationManager.location, !didCenterOnUser else { return }
                didCenterOnUser = true
                cameraPosition = .region(
                    MKCoordinateRegion(center: newLocation, span: MKCoordinateSpan(latitudeDelta: 0.05, longitudeDelta: 0.05))
                )
                Task { await searchNearbyMosques(around: newLocation) }
            }
        }
    }

    private func directionsCard(_ mosque: Mosque) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(mosque.name).font(.headline).lineLimit(2)
                Text(verbatim: String(format: "%.1f km", mosque.distanceKm))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button {
                let item = MKMapItem(placemark: MKPlacemark(coordinate: mosque.coordinate))
                item.name = mosque.name
                item.openInMaps(launchOptions: [MKLaunchOptionsDirectionsModeKey: MKLaunchOptionsDirectionsModeWalking])
            } label: {
                Label("mosques.directions", systemImage: "figure.walk")
            }
            .buttonStyle(.borderedProminent)
        }
        .padding()
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
        .padding(.horizontal)
        .padding(.bottom, 30)
    }

    private func searchNearbyMosques(around coordinate: CLLocationCoordinate2D) async {
        isLoading = true
        errorMessage = nil
        selectedID = nil
        defer { isLoading = false }

        do {
            mosques = try await OverpassMosqueService.fetchNearbyMosques(center: coordinate)
        } catch {
            errorMessage = NSLocalizedString("mosques.error", comment: "Camiler yüklenemedi. İnternet bağlantınızı kontrol edip tekrar deneyin.")
        }
    }
}

#Preview {
    MosqueMapView()
        .environmentObject(LocationManager())
}
