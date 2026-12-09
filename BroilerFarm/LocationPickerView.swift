import SwiftUI
import MapKit
import CoreLocation

/// Android: PickLocationActivity. Search field with suggestions (Photon), map with a marker
/// (tap to move it), the current location on start and a "Select this place" button that
/// returns the street address of the marker.

// MARK: - Current location

final class LocationFetcher: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published var coordinate: CLLocationCoordinate2D?
    @Published var denied = false
    @Published var failed = false

    private let manager = CLLocationManager()

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
    }

    func request() {
        switch manager.authorizationStatus {
        case .notDetermined:
            manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways:
            manager.requestLocation()
        default:
            denied = true
        }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        switch manager.authorizationStatus {
        case .authorizedWhenInUse, .authorizedAlways:
            manager.requestLocation()
        case .denied, .restricted:
            DispatchQueue.main.async { self.denied = true }
        default:
            break
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let last = locations.last else { return }
        DispatchQueue.main.async { self.coordinate = last.coordinate }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        DispatchQueue.main.async { self.failed = true }
    }
}

// MARK: - Search (Photon, same service as Android)

struct PlaceSuggestion: Identifiable {
    let id = UUID()
    let name: String
    let coordinate: CLLocationCoordinate2D
}

enum PlaceSearch {
    static func suggestions(_ query: String) async throws -> [PlaceSuggestion] {
        var comps = URLComponents(string: "https://photon.komoot.io/api/")!
        comps.queryItems = [URLQueryItem(name: "q", value: query), URLQueryItem(name: "limit", value: "10")]
        var request = URLRequest(url: comps.url!)
        request.setValue("com.broilerfarmmanager.ios", forHTTPHeaderField: "User-Agent")
        let (data, _) = try await URLSession.shared.data(for: request)
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
              let features = root["features"] as? [[String: Any]] else { return [] }

        var result: [PlaceSuggestion] = []
        for item in features {
            guard let props = item["properties"] as? [String: Any],
                  let geometry = item["geometry"] as? [String: Any],
                  let coords = geometry["coordinates"] as? [Double], coords.count >= 2 else { continue }
            var parts: [String] = []
            for key in ["name", "street", "city", "country"] {
                if let v = props[key] as? String, !v.isEmpty { parts.append(v) }
            }
            let name = parts.joined(separator: ", ")
            if name.isEmpty { continue }
            result.append(PlaceSuggestion(name: name, coordinate: CLLocationCoordinate2D(latitude: coords[1], longitude: coords[0])))
        }
        return result
    }

    /// Android: Geocoder.getFromLocation(...).getAddressLine(0), or "lat, lon" when nothing is found.
    static func address(for coordinate: CLLocationCoordinate2D) async -> String {
        let fallback = String(format: "%.6f, %.6f", coordinate.latitude, coordinate.longitude)
        let location = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        guard let marks = try? await CLGeocoder().reverseGeocodeLocation(location), let p = marks.first else { return fallback }

        var street = [p.thoroughfare, p.subThoroughfare].compactMap { $0 }.joined(separator: " ")
        if street.isEmpty, let name = p.name { street = name }
        var city = [p.postalCode, p.locality].compactMap { $0 }.joined(separator: " ")
        if city.isEmpty, let area = p.administrativeArea { city = area }
        let line = [street, city, p.country ?? ""].filter { !$0.isEmpty }.joined(separator: ", ")
        return line.isEmpty ? fallback : line
    }
}

// MARK: - Screen

struct LocationPickerView: View {
    let onPick: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    private static let kyiv = CLLocationCoordinate2D(latitude: 50.4501, longitude: 30.5234)

    @StateObject private var fetcher = LocationFetcher()
    @State private var camera: MapCameraPosition = .region(
        MKCoordinateRegion(center: LocationPickerView.kyiv, latitudinalMeters: 1200, longitudinalMeters: 1200)
    )
    @State private var point: CLLocationCoordinate2D?
    @State private var query = ""
    @State private var suggestions: [PlaceSuggestion] = []
    @State private var searchTask: Task<Void, Never>?
    @State private var toastMessage: String?
    @State private var busy = false
    @FocusState private var searchFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                Button { dismiss() } label: {
                    AIcon(name: "ic_back", size: 28).frame(width: 48, height: 48)
                }
                Spacer()
            }
            .padding(.horizontal, 6)

            TextField(AL.t("hint_search_location"), text: $query)
                .focused($searchFocused)
                .submitLabel(.search)
                .autocorrectionDisabled()
                .font(.system(size: 16))
                .foregroundColor(MC.text)
                .padding(.horizontal, 14)
                .frame(height: 48)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(searchFocused ? MC.teal : MC.stroke, lineWidth: searchFocused ? 2 : 1))
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
                .onChange(of: query) { _, text in search(text) }

            ZStack(alignment: .top) {
                MapReader { proxy in
                    Map(position: $camera) {
                        if let point {
                            Marker(AL.t("marker_selected_place"), coordinate: point)
                                .tint(MC.save)
                        }
                    }
                    .onTapGesture { screenPoint in
                        if let c = proxy.convert(screenPoint, from: .local) {
                            searchFocused = false
                            suggestions = []
                            move(to: c)
                        }
                    }
                }

                if !suggestions.isEmpty {
                    ScrollView {
                        VStack(spacing: 0) {
                            ForEach(suggestions) { s in
                                Button {
                                    searchFocused = false
                                    suggestions = []
                                    move(to: s.coordinate)
                                } label: {
                                    Text(s.name)
                                        .font(.system(size: 15))
                                        .foregroundColor(MC.text)
                                        .multilineTextAlignment(.leading)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                        .padding(.horizontal, 16)
                                        .padding(.vertical, 12)
                                }
                                Divider()
                            }
                        }
                    }
                    .frame(maxHeight: 200)
                    .background(Color.white)
                }
            }

            Button { confirm() } label: {
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous).fill(MC.save)
                    if busy {
                        ProgressView().tint(.white)
                    } else {
                        Text(AL.t("btn_select_place"))
                            .font(.system(size: 17, weight: .bold))
                            .foregroundColor(.white)
                    }
                }
                .frame(width: 250, height: 54)
            }
            .disabled(point == nil || busy)
            .opacity(point == nil ? 0.55 : 1)
            .padding(.top, 12)
            .padding(.bottom, 16)
        }
        .background(Color.white.ignoresSafeArea())
        .toast($toastMessage)
        .onAppear { fetcher.request() }
        .onChange(of: fetcher.coordinate?.latitude) { _, _ in
            if let c = fetcher.coordinate, point == nil { move(to: c) }
        }
        .onChange(of: fetcher.denied) { _, denied in
            if denied {
                move(to: LocationPickerView.kyiv)
                toastMessage = AL.t("toast_location_permission_denied").trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
        .onChange(of: fetcher.failed) { _, failed in
            if failed && point == nil {
                move(to: LocationPickerView.kyiv)
                toastMessage = AL.t("toast_current_location_error").trimmingCharacters(in: .whitespacesAndNewlines)
            }
        }
    }

    private func move(to coordinate: CLLocationCoordinate2D) {
        point = coordinate
        withAnimation {
            camera = .region(MKCoordinateRegion(center: coordinate, latitudinalMeters: 1200, longitudinalMeters: 1200))
        }
    }

    private func search(_ text: String) {
        searchTask?.cancel()
        let q = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if q.count < 3 {
            suggestions = []
            return
        }
        searchTask = Task {
            try? await Task.sleep(nanoseconds: 400_000_000)
            if Task.isCancelled { return }
            do {
                let found = try await PlaceSearch.suggestions(q)
                if Task.isCancelled { return }
                await MainActor.run {
                    if found.isEmpty {
                        suggestions = []
                        toastMessage = AL.t("toast_nothing_found").trimmingCharacters(in: .whitespacesAndNewlines)
                    } else {
                        suggestions = found
                    }
                }
            } catch {
                if Task.isCancelled { return }
                await MainActor.run {
                    toastMessage = AL.t("toast_search_error").trimmingCharacters(in: .whitespacesAndNewlines)
                }
            }
        }
    }

    private func confirm() {
        guard let point else { return }
        busy = true
        Task {
            let address = await PlaceSearch.address(for: point)
            await MainActor.run {
                busy = false
                onPick(address)
                dismiss()
            }
        }
    }
}
