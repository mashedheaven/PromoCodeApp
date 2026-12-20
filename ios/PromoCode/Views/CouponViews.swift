import MapKit
import PromoCodeCore
import SwiftUI
import UIKit

// MARK: - List

struct CouponListView: View {
    @Environment(AppModel.self) private var model
    @State private var search = ""
    @State private var sort: CouponSort = .expiry
    @State private var editing: CouponEditTarget?
    @State private var alertsReady = true
    @Environment(\.horizontalSizeClass) private var sizeClass

    var body: some View {
        @Bindable var router = model.router
        if sizeClass == .regular {
            // Wide screens (an open iPhone Duo, iPad): coupons and the chosen one side by side.
            NavigationSplitView {
                couponList(selection: selectedCoupon)
            } detail: {
                NavigationStack {
                    if case .detail(let id) = router.couponPath.last {
                        CouponDetailView(couponId: id).id(id)
                    } else {
                        EmptyStateView(systemImage: "tag", title: "No coupon selected",
                                       message: "Choose a coupon to see its code and where to use it.")
                    }
                }
            }
        } else {
            NavigationStack(path: $router.couponPath) {
                couponList(selection: nil)
                    .navigationDestination(for: CouponRoute.self) { route in
                        switch route {
                        case .detail(let id): CouponDetailView(couponId: id)
                        }
                    }
            }
        }
    }

    /// The split view's selection, kept in the router so links and notifications can open a coupon.
    private var selectedCoupon: Binding<CouponRoute?> {
        Binding(get: { model.router.couponPath.last },
                set: { model.router.couponPath = $0.map { [$0] } ?? [] })
    }

    private func couponList(selection: Binding<CouponRoute?>?) -> some View {
        @Bindable var router = model.router
        let today = model.today
        let query = CouponQuery(text: search, filter: router.couponFilter, sort: sort, placeId: router.placeFilter)
        let rows = query.apply(model.coupons, today: today)
        let placeNames = Dictionary(model.places.map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a })

        let inside = model.insidePlaceIds
        let active = model.coupons.filter { $0.isRedeemable(today) }
        let nearby = model.places
            .filter { inside.contains($0.id) && $0.id != router.placeFilter }
            .map { place in (place, active.filter { $0.placeIds.contains(place.id) }.count) }
            .filter { $0.1 > 0 }
            .max { $0.1 < $1.1 }

        return List(selection: selection) {
            Group {
                if !model.coupons.isEmpty {
                    Text(summary(active: active, today: today))
                        .font(.subheadline)
                        .foregroundStyle(Brand.muted)
                        .listRowInsets(EdgeInsets(top: 0, leading: 20, bottom: 0, trailing: 20))
                }
                filterBar(placeName: router.placeFilter.flatMap { placeNames[$0] })
                    .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 0))
                if let nearby {
                    NearbyBanner(placeName: nearby.0.name, coupons: nearby.1) { router.placeFilter = nearby.0.id }
                        .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                }
                if !alertsReady && !model.places.isEmpty {
                    AlertsBanner { router.tab = .settings }
                        .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                }
            }
            .listRowSeparator(.hidden)
            .listRowBackground(Color.clear)

            ForEach(rows) { coupon in
                CouponRowView(coupon: coupon, today: today, placeNames: coupon.placeIds.compactMap { placeNames[$0] },
                              hereNow: coupon.isRedeemable(today) && coupon.placeIds.contains(where: inside.contains)) {
                    model.library.setFavorite(coupon.id, !coupon.isFavorite)
                }
                // A hidden link keeps the ticket free of the list's chevron.
                .background { NavigationLink(value: CouponRoute.detail(coupon.id)) { EmptyView() }.opacity(0) }
                .tag(CouponRoute.detail(coupon.id))
                .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
                .swipeActions(edge: .leading) {
                    Button { model.library.setFavorite(coupon.id, !coupon.isFavorite) } label: {
                        Label(coupon.isFavorite ? "Unfavorite" : "Favorite", systemImage: coupon.isFavorite ? "heart.slash" : "heart")
                    }
                    .tint(.pink)
                }
                .swipeActions(edge: .trailing) {
                    Button { model.library.setUsed(coupon.id, !coupon.isUsed) } label: {
                        Label(coupon.isUsed ? "Unused" : "Used", systemImage: "checkmark.circle")
                    }
                    .tint(.green)
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Brand.ground)
        .contentMargins(.bottom, 24, for: .scrollContent)
        .overlay {
            if rows.isEmpty {
                if model.coupons.isEmpty {
                    EmptyStateView(systemImage: "tag", title: "No coupons yet",
                                   message: "Add a promo code and the stores where it works. You'll get a reminder when you're nearby.")
                } else if !search.trimmingCharacters(in: .whitespaces).isEmpty {
                    EmptyStateView(systemImage: "magnifyingglass", title: "No results", message: "No coupons match \"\(search)\".")
                } else {
                    EmptyStateView(systemImage: "tray", title: "Nothing here", message: router.couponFilter.emptyMessage)
                }
            }
        }
        // In the split view the automatic placement hides the field; pin it under the title.
        .searchable(text: $search,
                    placement: selection == nil ? .automatic : .navigationBarDrawer(displayMode: .always),
                    prompt: "Store, code or notes")
        .navigationTitle("Coupons")
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Menu {
                    Picker("Sort", selection: $sort) {
                        ForEach(CouponSort.allCases, id: \.self) { Text($0.label).tag($0) }
                    }
                } label: { Label("Sort", systemImage: "arrow.up.arrow.down") }
            }
            ToolbarItem(placement: .primaryAction) {
                Button { editing = .new } label: { Label("Add coupon", systemImage: "plus") }
                    .buttonStyle(.borderedProminent)
                    .buttonBorderShape(.circle)
            }
        }
        .sheet(item: $editing) { target in CouponEditView(target: target) }
        .task(id: model.permissionsRevision) { alertsReady = await alertsAreReady() }
    }

    private func filterBar(placeName: String?) -> some View {
        let router = model.router
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                if let placeName {
                    Chip(title: placeName, selected: true, systemImage: "xmark.circle.fill") { router.placeFilter = nil }
                        .accessibilityHint("Show coupons for all places")
                }
                ForEach(CouponFilter.allCases, id: \.self) { filter in
                    Chip(title: filter.label, selected: router.couponFilter == filter) { router.couponFilter = filter }
                }
            }
            .padding(.vertical, 4)
        }
    }

    private func summary(active: [Coupon], today: Day) -> String {
        let soon = active.filter {
            switch $0.expiry(today) {
            case .today: return true
            case .inDays(let d): return d <= 7
            default: return false
            }
        }.count
        return soon == 0 ? "\(active.count) active" : "\(active.count) active · \(soon) expire this week"
    }

    private func alertsAreReady() async -> Bool {
        let notifications = await model.notifications.status()
        return model.regions.canMonitor && (notifications == .authorized || notifications == .provisional)
    }
}

enum CouponEditTarget: Identifiable, Hashable {
    case new
    case existing(String)
    var id: String { if case .existing(let id) = self { return id } else { return "new" } }
}

private struct AlertsBanner: View {
    let onSetUp: () -> Void
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "bell.badge").foregroundStyle(Brand.sunDeep)
            Text("Nearby alerts are off").font(.subheadline.weight(.medium)).foregroundStyle(Brand.sunDeep)
            Spacer()
            Button("Turn on", action: onSetUp).font(.subheadline.weight(.semibold)).buttonStyle(.borderless).tint(Brand.violetDeep)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(Brand.sunSoft, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

/// "You're at Jurong Point": the store you're in, and how many coupons work there.
private struct NearbyBanner: View {
    let placeName: String
    let coupons: Int
    let onShow: () -> Void

    var body: some View {
        Button(action: onShow) {
            HStack(spacing: 12) {
                IconTile(systemImage: "mappin", background: Brand.sun, tint: Brand.ink, size: 42)
                VStack(alignment: .leading, spacing: 2) {
                    Text("You're at \(placeName)").font(.subheadline.weight(.semibold)).lineLimit(1)
                    Text(coupons == 1 ? "1 coupon works here" : "\(coupons) coupons work here")
                        .font(.footnote).foregroundStyle(Color(hex: 0xEAE4FF))
                }
                Spacer()
                Image(systemName: "chevron.right").font(.subheadline.weight(.bold))
            }
            .foregroundStyle(.white)
            .padding(14)
            .background(Brand.violet, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
        .buttonStyle(.borderless)
        .accessibilityHint("Shows only the coupons for this place")
    }
}

struct CouponRowView: View {
    let coupon: Coupon
    let today: Day
    let placeNames: [String]
    var hereNow = false
    var onToggleFavorite: (() -> Void)?

    var body: some View {
        let expiry = coupon.expiry(today)
        let retired = coupon.isUsed || coupon.isArchived
        TicketCard(discount: coupon.discount, dimmed: retired || expiry.isExpired) {
            HStack(spacing: 8) {
                Text(coupon.merchant).font(.headline).foregroundStyle(Brand.ink).lineLimit(1)
                Spacer(minLength: 4)
                if hereNow { StatusChip("Here now", .ok) }
                if let onToggleFavorite {
                    Button(action: onToggleFavorite) {
                        Image(systemName: coupon.isFavorite ? "heart.fill" : "heart")
                            .foregroundStyle(coupon.isFavorite ? Brand.violet : Brand.muted)
                            .frame(width: 32, height: 32)
                    }
                    .buttonStyle(.borderless)
                    .accessibilityLabel(coupon.isFavorite ? "Remove from favorites" : "Add to favorites")
                } else if coupon.isFavorite {
                    Image(systemName: "heart.fill").foregroundStyle(Brand.violet).font(.caption)
                }
            }
            if !coupon.code.isEmpty { CodePill(code: coupon.code) }
            HStack(spacing: 10) {
                if coupon.isUsed {
                    StatusChip("Used", .neutral)
                } else if coupon.isArchived {
                    StatusChip("Archived", .neutral)
                } else {
                    StatusChip(expiry.shortText(coupon.expiresOn), expiry.tone)
                }
                if let meta = meta {
                    Text(meta).font(.footnote).foregroundStyle(Brand.muted).lineLimit(1)
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAction(named: coupon.isFavorite ? "Remove from favorites" : "Add to favorites") { onToggleFavorite?() }
    }

    /// "min. S$60 · 3 places": the two things you check at the till.
    private var meta: String? {
        var parts: [String] = []
        if let min = coupon.minPurchase {
            let currency: String
            if case .fixedAmount(_, let cur) = coupon.discount { currency = cur } else { currency = Money.defaultCurrency() }
            parts.append("min. \(Money.format(min, currency: currency))")
        }
        switch placeNames.count {
        case 0: break
        case 1: parts.append(placeNames[0])
        default: parts.append("\(placeNames.count) places")
        }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }
}

// MARK: - Detail

struct CouponDetailView: View {
    let couponId: String
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var editing: CouponEditTarget?
    @State private var confirmDelete = false
    @State private var copied = false

    var body: some View {
        if let coupon = model.coupon(couponId) {
            content(coupon)
        } else {
            // Deleted here or on another device.
            EmptyStateView(systemImage: "tag.slash", title: "Coupon removed", message: "This coupon no longer exists.")
        }
    }

    private func content(_ coupon: Coupon) -> some View {
        let today = model.today
        let expiry = coupon.expiry(today)
        let inside = model.insidePlaceIds
        // The store you're standing in goes first.
        let places = model.places.filter { coupon.placeIds.contains($0.id) }
            .sorted { inside.contains($0.id) && !inside.contains($1.id) }
        return ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                ticket(coupon, expiry: expiry)

                if !places.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        SectionLabel("Works at")
                        CardSection {
                            ForEach(Array(places.enumerated()), id: \.element.id) { index, place in
                                let here = inside.contains(place.id)
                                Button { openInMaps(place) } label: {
                                    HStack(spacing: 12) {
                                        Image(systemName: "mappin.circle.fill").font(.title3)
                                            .foregroundStyle(here ? Brand.here : Brand.muted)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(place.name).font(.body.weight(.medium)).foregroundStyle(Brand.ink)
                                            Text(here ? "You're here" : (place.address ?? "Open in Maps"))
                                                .font(.footnote.weight(here ? .semibold : .regular))
                                                .foregroundStyle(here ? Brand.here : Brand.muted)
                                                .lineLimit(1)
                                        }
                                        Spacer()
                                    }
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 12)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                                if index < places.count - 1 { Divider().padding(.leading, 48) }
                            }
                        }
                    }
                }

                CardSection {
                    fact("Expires", coupon.expiresOn.map { "\($0.mediumText) · \(expiry.text)" } ?? "No expiry date", color: expiry.color)
                    if let min = coupon.minPurchase {
                        Divider().padding(.leading, 16)
                        fact("Minimum purchase", Money.format(min, currency: currency(coupon)))
                    }
                    if let category = coupon.category {
                        Divider().padding(.leading, 16)
                        fact("Category", category)
                    }
                    if coupon.isUsed {
                        Divider().padding(.leading, 16)
                        fact("Status", "Used")
                    }
                    if coupon.isArchived {
                        Divider().padding(.leading, 16)
                        fact("Status", "Archived")
                    }
                    if let notes = coupon.notes {
                        Divider().padding(.leading, 16)
                        Text(notes).padding(16)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 24)
            .frame(maxWidth: 680)
            .frame(maxWidth: .infinity)
        }
        .background(Brand.ground)
        .safeAreaInset(edge: .bottom) { actionBar(coupon) }
        .navigationTitle(coupon.merchant)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button { model.library.setFavorite(coupon.id, !coupon.isFavorite) } label: {
                    Label(coupon.isFavorite ? "Remove from favorites" : "Add to favorites", systemImage: coupon.isFavorite ? "heart.fill" : "heart")
                }
                ShareLink(item: shareText(coupon)) { Label("Share", systemImage: "square.and.arrow.up") }
                Menu {
                    Button(coupon.isArchived ? "Unarchive" : "Archive", systemImage: "archivebox") {
                        model.library.setArchived(coupon.id, !coupon.isArchived)
                    }
                } label: { Label("More", systemImage: "ellipsis") }
            }
        }
        .sheet(item: $editing) { CouponEditView(target: $0) }
    }

    /// The coupon as the cashier sees it: violet top, tear line, then the code.
    private func ticket(_ coupon: Coupon, expiry: Expiry) -> some View {
        let retired = coupon.isUsed || coupon.isArchived
        return VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(coupon.merchant.uppercased())
                        .font(.footnote.weight(.bold)).tracking(1).foregroundStyle(Brand.onVioletMuted).lineLimit(1)
                    Spacer()
                    if coupon.isUsed {
                        StatusChip("Used", .neutral)
                    } else if coupon.isArchived {
                        StatusChip("Archived", .neutral)
                    } else {
                        // The yellow highlight: how long you have left.
                        Text(expiry.shortText(coupon.expiresOn))
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(expiry.isExpired ? .white : Brand.ink)
                            .padding(.horizontal, 8).padding(.vertical, 3)
                            .background(expiry.isExpired ? Color(hex: 0xB3261E) : Brand.sun, in: RoundedRectangle(cornerRadius: 6))
                    }
                }
                Text(coupon.discount.label())
                    .font(.display(40))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .minimumScaleFactor(0.6)
                if let min = coupon.minPurchase {
                    Text("Min. spend \(Money.format(min, currency: currency(coupon)))")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12).padding(.vertical, 6)
                        .glassSurface(in: Capsule(), tint: Color.white.opacity(0.18))
                        .padding(.top, 4)
                }
            }
            .padding(.horizontal, 22)
            .padding(.top, 20)
            .padding(.bottom, 22)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background {
                ZStack(alignment: .topTrailing) {
                    retired ? Brand.muted : Brand.violet
                    Circle()
                        .strokeBorder(Brand.sun.opacity(retired ? 0.3 : 0.9), lineWidth: 30)
                        .frame(width: 180, height: 180)
                        .offset(x: 70, y: -40)
                        .accessibilityHidden(true)
                }
                .clipped()
            }

            Perforation(background: Brand.ground)
                .background(Color.white)

            VStack(spacing: 12) {
                if let barcode = coupon.barcode, let format = coupon.barcodeFormat {
                    BarcodeView(content: barcode, format: format)
                }
                if !coupon.code.isEmpty {
                    Text(coupon.code)
                        .font(.code(22))
                        .tracking(2.6)
                        .foregroundStyle(Brand.ink)
                        .textSelection(.enabled)
                    Button {
                        UIPasteboard.general.string = coupon.code
                        copied = true
                    } label: {
                        Label(copied ? "Copied" : "Copy code", systemImage: copied ? "checkmark" : "doc.on.doc")
                            .font(.body.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .frame(height: 50)
                    }
                    .buttonStyle(.borderedProminent)
                    .buttonBorderShape(.capsule)
                    .tint(Brand.violet)
                } else {
                    Text("No code needed. Show this at the till.")
                        .font(.subheadline).foregroundStyle(Brand.muted).multilineTextAlignment(.center)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 4)
            .padding(.bottom, 20)
            .frame(maxWidth: .infinity)
            .background(Color.white)
        }
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .shadow(color: Brand.ink.opacity(0.12), radius: 18, y: 10)
    }

    private func fact(_ label: String, _ value: String, color: Color = Brand.ink) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(label).foregroundStyle(Brand.muted)
            Spacer()
            Text(value).fontWeight(.semibold).foregroundStyle(color).multilineTextAlignment(.trailing)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
    }

    /// Floating glass bar with the three things you do at the till.
    private func actionBar(_ coupon: Coupon) -> some View {
        HStack(spacing: 10) {
            Button { model.library.setUsed(coupon.id, !coupon.isUsed) } label: {
                Label(coupon.isUsed ? "Mark as unused" : "Mark as used", systemImage: coupon.isUsed ? "arrow.uturn.backward" : "checkmark")
                    .font(.body.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .frame(height: 52)
                    .foregroundStyle(Color(hex: 0x1F5E24))
                    .background(Color(hex: 0x2E7D32).opacity(0.12), in: Capsule())
            }
            Button { editing = .existing(coupon.id) } label: {
                Image(systemName: "pencil")
                    .font(.body.weight(.semibold))
                    .frame(width: 52, height: 52)
                    .foregroundStyle(Brand.ink)
                    .background(Brand.ink.opacity(0.06), in: Circle())
            }
            .accessibilityLabel("Edit coupon")
            Button { confirmDelete = true } label: {
                Image(systemName: "trash")
                    .font(.body.weight(.semibold))
                    .frame(width: 52, height: 52)
                    .foregroundStyle(Color(hex: 0xB3261E))
                    .background(Color(hex: 0xB3261E).opacity(0.1), in: Circle())
            }
            .accessibilityLabel("Delete coupon")
            .confirmationDialog("Delete coupon?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete", role: .destructive) {
                    model.library.deleteCoupon(coupon.id)
                    // In the split view there's nothing to dismiss; clear the selection instead.
                    model.router.couponPath.removeAll()
                    dismiss()
                }
            } message: {
                Text("The \(coupon.merchant) coupon will be removed from all your devices.")
            }
        }
        .buttonStyle(.plain)
        .padding(6)
        .glassSurface(in: Capsule())
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
    }

    private func currency(_ c: Coupon) -> String {
        if case .fixedAmount(_, let cur) = c.discount { return cur }
        return Money.defaultCurrency()
    }

    private func shareText(_ c: Coupon) -> String {
        var text = "\(c.merchant): \(c.discount.label())"
        if !c.code.isEmpty { text += " with code \(c.code)" }
        if let e = c.expiresOn { text += " (expires \(e.mediumText))" }
        return text
    }

    private func openInMaps(_ place: Place) {
        let item = MKMapItem(placemark: MKPlacemark(coordinate: CLLocationCoordinate2D(latitude: place.latitude, longitude: place.longitude)))
        item.name = place.name
        item.openInMaps()
    }
}

// MARK: - Editor

enum DiscountKind: String, CaseIterable, Identifiable {
    case percent = "Percent off", amount = "Amount off", bogo = "Buy one, get one", freeShipping = "Free shipping"
    var id: String { rawValue }
    var needsValue: Bool { self == .percent || self == .amount }

    /// Segment label: "%", "S$", "1+1", "Free ship".
    var short: String {
        switch self {
        case .percent: return "%"
        case .amount:
            let f = NumberFormatter()
            f.numberStyle = .currency
            f.currencyCode = Money.defaultCurrency()
            return f.currencySymbol ?? "$"
        case .bogo: return "1+1"
        case .freeShipping: return "Free ship"
        }
    }
}

let couponCategories = ["Groceries", "Restaurants", "Fashion", "Electronics", "Home", "Beauty", "Travel", "Entertainment", "Other"]

struct CouponEditView: View {
    let target: CouponEditTarget
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    @State private var loaded = false
    @State private var original: Coupon?
    @State private var merchant = ""
    @State private var code = ""
    @State private var kind: DiscountKind = .percent
    @State private var value = ""
    @State private var hasExpiry = false
    @State private var expiresOn = Date()
    @State private var minPurchase = ""
    @State private var category: String?
    @State private var notes = ""
    @State private var barcode: ScannedCode?
    @State private var placeIds: [String] = []
    @State private var showErrors = false
    /// A second tap on Save while the sheet closes must not create a duplicate.
    @State private var saved = false
    @State private var scanning = false
    @State private var pickingPlaces = false

    private var merchantError: String? { merchant.trimmingCharacters(in: .whitespaces).isEmpty ? "Enter the store name" : nil }
    private var valueError: String? {
        guard kind.needsValue else { return nil }
        guard let v = Money.parse(value), v > 0 else { return "Enter the discount" }
        return kind == .percent && v > 100 ? "Can't be more than 100%" : nil
    }
    private var minPurchaseError: String? { !minPurchase.isEmpty && Money.parse(minPurchase) == nil ? "Enter an amount" : nil }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    let scannedNow = barcode != nil && barcode?.value == code.trimmingCharacters(in: .whitespaces)
                    Button { scanning = true } label: {
                        HStack(spacing: 14) {
                            IconTile(systemImage: scannedNow ? "checkmark" : "barcode.viewfinder", size: 44)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(scannedNow ? "Barcode scanned" : "Scan barcode or QR code")
                                    .font(.body.weight(.semibold)).foregroundStyle(Brand.ink)
                                Text(scannedNow ? "The till can scan it from your phone" : "Point your camera at the coupon")
                                    .font(.footnote).foregroundStyle(Brand.muted)
                            }
                            Spacer()
                            Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(Brand.muted)
                        }
                    }
                }
                Section {
                    TextField("Store", text: $merchant).textInputAutocapitalization(.words)
                    if showErrors, let e = merchantError { ErrorText(e) }
                    HStack {
                        TextField("Promo code", text: $code)
                            .textInputAutocapitalization(.characters)
                            .autocorrectionDisabled()
                            .font(.code(17))
                        Button { scanning = true } label: { Image(systemName: "barcode.viewfinder") }
                            .accessibilityLabel("Scan barcode")
                    }
                }
                Section("Discount") {
                    Picker("Type", selection: $kind) {
                        ForEach(DiscountKind.allCases) { Text($0.short).tag($0).accessibilityLabel($0.rawValue) }
                    }
                    .pickerStyle(.segmented)
                    if kind.needsValue {
                        HStack {
                            TextField(kind == .percent ? "Percent" : "Amount", text: $value).keyboardType(.decimalPad)
                            if kind == .percent { Text("%").foregroundStyle(.secondary) }
                        }
                        .alignmentGuide(.listRowSeparatorLeading) { $0[.leading] }
                        if showErrors, let e = valueError { ErrorText(e) }
                    }
                    TextField("Minimum purchase (optional)", text: $minPurchase).keyboardType(.decimalPad)
                    if let e = minPurchaseError { ErrorText(e) }
                }
                Section {
                    Toggle("Expires", isOn: $hasExpiry)
                    if hasExpiry { DatePicker("Expiry date", selection: $expiresOn, displayedComponents: .date) }
                    Picker("Category", selection: $category) {
                        Text("None").tag(String?.none)
                        ForEach(couponCategories, id: \.self) { Text($0).tag(String?.some($0)) }
                    }
                }
                Section {
                    ForEach(model.places.filter { placeIds.contains($0.id) }) { place in
                        Label(place.name, systemImage: "mappin")
                    }
                    .onDelete { offsets in
                        let shown = model.places.filter { placeIds.contains($0.id) }
                        let removed = Set(offsets.map { shown[$0].id })
                        placeIds.removeAll { removed.contains($0) }
                    }
                    Button { pickingPlaces = true } label: { Label("Add place", systemImage: "plus") }
                } header: {
                    Text("Where can you use it?")
                } footer: {
                    Text("You'll get a notification when you're near one of these places.")
                }
                Section("Notes") {
                    TextField("Notes (optional)", text: $notes, axis: .vertical).lineLimit(2...6)
                }
            }
            .keyboardDismissable()
            .navigationTitle(target == .new ? "New coupon" : "Edit coupon")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save", action: save) }
            }
            .sheet(isPresented: $scanning) {
                ScannerSheet { scan in
                    let format = scan.format
                    let value = format?.normalized(scan.value) ?? scan.value
                    code = value
                    barcode = ScannedCode(value: value, format: format)
                }
            }
            .sheet(isPresented: $pickingPlaces) {
                PlacePicker(selected: $placeIds, suggestedName: merchant)
            }
            .onAppear(perform: load)
        }
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        guard case .existing(let id) = target, let c = model.coupon(id) else { return }
        original = c
        merchant = c.merchant
        code = c.code
        switch c.discount {
        case .percentage(let p): kind = .percent; value = Self.number(p)
        case .fixedAmount(let a, _): kind = .amount; value = Self.number(a)
        case .buyOneGetOne: kind = .bogo
        case .freeShipping: kind = .freeShipping
        }
        minPurchase = c.minPurchase.map(Self.number) ?? ""
        category = c.category
        notes = c.notes ?? ""
        hasExpiry = c.expiresOn != nil
        expiresOn = c.expiresOn?.noonDate ?? Date()
        if let b = c.barcode { barcode = ScannedCode(value: b, format: c.barcodeFormat) }
        placeIds = c.placeIds
    }

    private func save() {
        guard !saved else { return }
        showErrors = true
        guard merchantError == nil, valueError == nil, minPurchaseError == nil else { return }
        let amount = Money.parse(value) ?? 0
        let currency: String = {
            if case .fixedAmount(_, let cur) = original?.discount { return cur }
            return Money.defaultCurrency()
        }()
        let trimmedCode = code.trimmingCharacters(in: .whitespaces)
        var c = original ?? Coupon(code: "", merchant: "", discount: .freeShipping)
        c.merchant = merchant.trimmingCharacters(in: .whitespaces)
        c.code = trimmedCode
        switch kind {
        case .percent: c.discount = .percentage(amount)
        case .amount: c.discount = .fixedAmount(amount, currency: currency)
        case .bogo: c.discount = .buyOneGetOne
        case .freeShipping: c.discount = .freeShipping
        }
        c.minPurchase = Money.parse(minPurchase)
        c.category = category
        c.notes = notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : notes.trimmingCharacters(in: .whitespacesAndNewlines)
        c.expiresOn = hasExpiry ? Day(date: expiresOn) : nil
        // A scanned barcode stops being valid once the code is retyped.
        let keep = barcode?.value == trimmedCode
        c.barcode = keep ? barcode?.value : nil
        c.barcodeFormat = keep ? barcode?.format : nil
        c.placeIds = placeIds
        saved = true
        model.library.save(c)
        dismiss()
    }

    private static func number(_ v: Double) -> String {
        v.truncatingRemainder(dividingBy: 1) == 0 ? String(Int(v)) : String(v)
    }
}

struct ErrorText: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View { Text(text).font(.caption).foregroundStyle(.red) }
}

/// Multi-select list of saved places, with a shortcut to create one.
struct PlacePicker: View {
    @Binding var selected: [String]
    let suggestedName: String
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var creating = false

    var body: some View {
        NavigationStack {
            List {
                if model.places.isEmpty {
                    Text("You haven't saved any places yet. Add a store location to get an alert when you're nearby.")
                        .foregroundStyle(.secondary)
                }
                ForEach(model.places) { place in
                    Button {
                        if let i = selected.firstIndex(of: place.id) { selected.remove(at: i) } else { selected.append(place.id) }
                    } label: {
                        HStack {
                            VStack(alignment: .leading) {
                                Text(place.name).foregroundStyle(.primary)
                                if let address = place.address { Text(address).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
                            }
                            Spacer()
                            if selected.contains(place.id) { Image(systemName: "checkmark").foregroundStyle(Color.accentColor) }
                        }
                    }
                    .tint(.primary)
                }
                Button { creating = true } label: { Label("New place", systemImage: "plus") }
            }
            .navigationTitle("Where can you use it?")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
            .sheet(isPresented: $creating) {
                PlaceEditView(placeId: nil, suggestedName: suggestedName) { newId in selected.append(newId) }
            }
        }
    }
}
