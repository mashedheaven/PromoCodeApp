import CoreLocation
import MapKit
import PromoCodeCore
import SwiftUI

struct PlaceListView: View {
    @Environment(AppModel.self) private var model
    @State private var editing: PlaceTarget?

    var body: some View {
        let today = model.today
        let active = model.coupons.filter { $0.isRedeemable(today) }
        let memberships = model.memberships.filter(\.isActive)
        let inside = model.insidePlaceIds
        NavigationStack {
            List {
                if !model.places.isEmpty {
                    let watched = model.places.filter { place in
                        active.contains { $0.placeIds.contains(place.id) } || memberships.contains { $0.placeIds.contains(place.id) }
                    }
                    Text("\(watched.count) of \(model.places.count) watched for alerts")
                        .font(.subheadline)
                        .foregroundStyle(Brand.muted)
                        .listRowInsets(EdgeInsets(top: 0, leading: 20, bottom: 4, trailing: 20))
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                    PlacesMap(places: model.places, watched: Set(watched.map(\.id)))
                        .frame(height: 260)
                        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
                        .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 10, trailing: 16))
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                }
                Section {
                    ForEach(model.places) { place in
                        let coupons = active.filter { $0.placeIds.contains(place.id) }.count
                        let members = memberships.filter { $0.placeIds.contains(place.id) }.count
                        let on = coupons + members > 0
                        Button { editing = PlaceTarget(id: place.id) } label: {
                            HStack(spacing: 12) {
                                IconTile(systemImage: "mappin",
                                         background: on ? Brand.violetSoft : Color(hex: 0xF0EEF6),
                                         tint: on ? Brand.violetDeep : Brand.muted, size: 38)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(place.name).font(.body.weight(.semibold)).foregroundStyle(Brand.ink)
                                    Text("\(place.radiusMeters) m · \(summary(coupons: coupons, memberships: members))")
                                        .font(.footnote).foregroundStyle(Brand.muted).lineLimit(1)
                                    if let address = place.address {
                                        Text(address).font(.footnote).foregroundStyle(Brand.muted).lineLimit(1)
                                    }
                                }
                                Spacer()
                                if inside.contains(place.id) { StatusChip("You're here", .ok) }
                            }
                        }
                        .tint(.primary)
                        .listRowBackground(Color.white)
                    }
                }
            }
            .listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .background(Brand.ground)
            .readableContentWidth()
            .overlay {
                if model.places.isEmpty {
                    EmptyStateView(systemImage: "mappin.and.ellipse", title: "No places yet",
                                   message: "Save the stores you visit, then attach coupons to them to be reminded when you're nearby.")
                }
            }
            .navigationTitle("Places")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button { editing = PlaceTarget(id: nil) } label: { Label("Add place", systemImage: "plus") }
                        .buttonStyle(.borderedProminent)
                        .buttonBorderShape(.circle)
                }
            }
            .sheet(item: $editing) { target in PlaceEditView(placeId: target.id, suggestedName: "") { _ in } }
        }
    }

    private func summary(coupons: Int, memberships: Int) -> String {
        var parts: [String] = []
        if coupons > 0 { parts.append(coupons == 1 ? "1 coupon" : "\(coupons) coupons") }
        if memberships > 0 { parts.append(memberships == 1 ? "1 membership" : "\(memberships) memberships") }
        return parts.isEmpty ? "Nothing attached, so no alerts" : parts.joined(separator: " · ")
    }
}

/// A still map of every saved place with its alert circle; violet when it's watched.
private struct PlacesMap: View {
    let places: [Place]
    let watched: Set<String>

    var body: some View {
        Map(initialPosition: .automatic, interactionModes: []) {
            ForEach(places) { place in
                let center = CLLocationCoordinate2D(latitude: place.latitude, longitude: place.longitude)
                let tint = watched.contains(place.id) ? Brand.violet : Brand.muted
                MapCircle(center: center, radius: CLLocationDistance(place.radiusMeters))
                    .foregroundStyle(tint.opacity(0.14))
                    .stroke(tint.opacity(0.5), lineWidth: 1.5)
                Marker(place.name, systemImage: "mappin", coordinate: center).tint(tint)
            }
            UserAnnotation()
        }
        .accessibilityLabel("Map of your saved places")
    }
}

struct PlaceTarget: Identifiable {
    let id: String?
    var identity: String { id ?? "new" }
}

extension PlaceTarget: Hashable {}

struct PlaceEditView: View {
    let placeId: String?
    let suggestedName: String
    let onSaved: (String) -> Void
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    @State private var loaded = false
    @State private var original: Place?
    @State private var name = ""
    @State private var address = ""
    @State private var coordinate: CLLocationCoordinate2D?
    @State private var radius = Double(Place.defaultRadius)
    @State private var results: [MKMapItem] = []
    @State private var busy = false
    @State private var message: String?
    @State private var showErrors = false
    /// A second tap on Save while the sheet closes must not create a duplicate.
    @State private var saved = false
    @State private var confirmDelete = false
    @State private var camera: MapCameraPosition = .automatic
    /// Set while the location prompt is up, so granting it finishes the job.
    @State private var awaitingPermission = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name, e.g. Target – Downtown", text: $name).textInputAutocapitalization(.words)
                    if showErrors && name.trimmingCharacters(in: .whitespaces).isEmpty { ErrorText("Give this place a name") }
                }
                Section("Location") {
                    HStack {
                        TextField("Search for an address or store", text: $address)
                            .textInputAutocapitalization(.words)
                            .submitLabel(.search)
                            .onSubmit(search)
                        Button(action: search) { Image(systemName: "magnifyingglass") }.accessibilityLabel("Find address")
                    }
                    ForEach(results, id: \.self) { item in
                        Button { choose(item) } label: {
                            VStack(alignment: .leading) {
                                Text(item.name ?? "Result").foregroundStyle(.primary)
                                Text(item.placemark.title ?? "").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                    Button(action: useCurrentLocation) {
                        HStack {
                            Label("Use my current location", systemImage: "location")
                            if busy { Spacer(); ProgressView() }
                        }
                    }
                    .disabled(busy)
                    if let message { Text(message).font(.caption).foregroundStyle(.red) }
                    map
                        .frame(height: 260)
                        .listRowInsets(EdgeInsets())
                }
                Section {
                    VStack(alignment: .leading) {
                        Text("Alert radius: \(Int(radius)) m")
                        Slider(value: $radius, in: Double(Place.minRadius)...1000, step: 50)
                    }
                } footer: {
                    Text("A larger radius is more reliable but alerts you earlier. 150 m suits most stores.")
                }
                if original != nil {
                    Section {
                        Button("Delete place", role: .destructive) { confirmDelete = true }
                            .confirmationDialog("Delete place?", isPresented: $confirmDelete, titleVisibility: .visible) {
                                Button("Delete", role: .destructive) {
                                    if let id = original?.id { model.library.deletePlace(id) }
                                    dismiss()
                                }
                            } message: {
                                Text("Coupons and memberships linked to \(name) are kept, but you'll no longer be alerted here.")
                            }
                    }
                }
            }
            .keyboardDismissable()
            .navigationTitle(original == nil ? "New place" : "Edit place")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save", action: save) }
            }
            .onAppear(perform: load)
            .onChange(of: model.permissionsRevision) {
                guard awaitingPermission, model.regions.authorization != .notDetermined else { return }
                awaitingPermission = false
                useCurrentLocation()
            }
        }
    }

    /// Tap to pin; the circle previews the alert radius.
    private var map: some View {
        MapReader { proxy in
            Map(position: $camera) {
                if let coordinate {
                    Marker(name.isEmpty ? "Place" : name, coordinate: coordinate)
                    MapCircle(center: coordinate, radius: radius)
                        .foregroundStyle(Color.accentColor.opacity(0.2))
                        .stroke(Color.accentColor, lineWidth: 2)
                }
                UserAnnotation()
            }
            .onTapGesture { point in
                if let tapped = proxy.convert(point, from: .local) { pin(tapped, lookUpAddress: true) }
            }
        }
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        radius = Double(model.settings.defaultRadiusMeters)
        name = suggestedName
        guard let id = placeId, let p = model.place(id) else { return }
        original = p
        name = p.name
        address = p.address ?? ""
        radius = Double(p.radiusMeters)
        pin(CLLocationCoordinate2D(latitude: p.latitude, longitude: p.longitude), lookUpAddress: false)
    }

    private func pin(_ c: CLLocationCoordinate2D, lookUpAddress: Bool) {
        coordinate = c
        results = []
        message = nil
        camera = .region(MKCoordinateRegion(center: c, latitudinalMeters: max(radius * 4, 600), longitudinalMeters: max(radius * 4, 600)))
        guard lookUpAddress else { return }
        Task {
            let placemark = try? await CLGeocoder().reverseGeocodeLocation(CLLocation(latitude: c.latitude, longitude: c.longitude)).first
            if let placemark, coordinate?.latitude == c.latitude {
                address = [placemark.name, placemark.locality].compactMap { $0 }.joined(separator: ", ")
            }
        }
    }

    private func search() {
        let query = address.trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return }
        busy = true
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = query
        if let c = coordinate {
            request.region = MKCoordinateRegion(center: c, latitudinalMeters: 50_000, longitudinalMeters: 50_000)
        }
        Task {
            let items = (try? await MKLocalSearch(request: request).start().mapItems) ?? []
            busy = false
            results = Array(items.prefix(5))
            if items.isEmpty { message = "No match found. Check the address or your connection." }
            if items.count == 1 { choose(items[0]) }
        }
    }

    private func choose(_ item: MKMapItem) {
        if name.trimmingCharacters(in: .whitespaces).isEmpty, let n = item.name { name = n }
        address = item.placemark.title ?? item.name ?? address
        pin(item.placemark.coordinate, lookUpAddress: false)
    }

    private func useCurrentLocation() {
        let status = model.regions.authorization
        if status == .notDetermined {
            awaitingPermission = true
            model.regions.requestWhenInUse()
            return
        }
        guard status == .authorizedAlways || status == .authorizedWhenInUse else {
            message = "Location access is off. You can turn it on in Settings, or search for the address."
            return
        }
        busy = true
        Task {
            let location = await model.regions.currentLocation()
            busy = false
            if let location { pin(location.coordinate, lookUpAddress: true) } else { message = "Couldn't get your location. Try again outdoors or search for the address." }
        }
    }

    private func save() {
        guard !saved else { return }
        showErrors = true
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        guard let c = coordinate, Place.isValid(latitude: c.latitude, longitude: c.longitude) else {
            message = "Set the location first: search for an address, use your current location, or tap the map."
            return
        }
        var place = original ?? Place(name: trimmed, latitude: c.latitude, longitude: c.longitude)
        place.name = trimmed
        place.address = address.trimmingCharacters(in: .whitespaces).isEmpty ? nil : address.trimmingCharacters(in: .whitespaces)
        place.latitude = c.latitude
        place.longitude = c.longitude
        place.radiusMeters = Int(radius)
        saved = true
        model.library.save(place)
        onSaved(place.id)
        dismiss()
    }
}
