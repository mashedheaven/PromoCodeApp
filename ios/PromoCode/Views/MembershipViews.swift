import PromoCodeCore
import SwiftUI

struct MembershipListView: View {
    @Environment(AppModel.self) private var model
    @State private var editing: MembershipTarget?

    var body: some View {
        @Bindable var router = model.router
        let today = model.today
        let all = model.memberships.sorted { a, b in
            if a.isActive != b.isActive { return a.isActive }
            return (a.nextRenewal(today)?.epochDay ?? .max) < (b.nextRenewal(today)?.epochDay ?? .max)
        }
        let yearly = Dictionary(grouping: all.filter { $0.isActive && $0.annualCost > 0 }, by: \.currency)
            .mapValues { $0.reduce(0) { $0 + $1.annualCost } }

        NavigationStack {
            List {
                if !yearly.isEmpty {
                    Text(summary(yearly: yearly, all: all, today: today))
                        .font(.subheadline)
                        .foregroundStyle(Brand.muted)
                        .listRowInsets(EdgeInsets(top: 0, leading: 20, bottom: 4, trailing: 20))
                        .listRowSeparator(.hidden)
                        .listRowBackground(Color.clear)
                }
                ForEach(Array(all.enumerated()), id: \.element.id) { index, m in
                    Button { editing = MembershipTarget(id: m.id) } label: {
                        // The card you'll need next is the one with the barcode out.
                        MembershipCardView(membership: m, today: today, showsBarcode: index == 0 && m.isActive)
                    }
                    .buttonStyle(.plain)
                    .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(Brand.ground)
            .readableContentWidth()
            .overlay {
                if all.isEmpty {
                    EmptyStateView(systemImage: "creditcard", title: "No memberships yet",
                                   message: "Track gym memberships, subscriptions and loyalty cards, and get reminded before they renew.")
                }
            }
            .navigationTitle("Memberships")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button { editing = MembershipTarget(id: nil) } label: { Label("Add membership", systemImage: "plus") }
                        .buttonStyle(.borderedProminent)
                        .buttonBorderShape(.circle)
                }
            }
            .sheet(item: $editing) { MembershipEditView(membershipId: $0.id) }
            .onChange(of: router.editingMembership, initial: true) { _, id in
                // Opened from a reminder notification.
                if let id {
                    editing = MembershipTarget(id: id)
                    router.editingMembership = nil
                }
            }
        }
    }

    /// "S$1,319.76 a year · next renewal 2 Jan"
    private func summary(yearly: [String: Double], all: [Membership], today: Day) -> String {
        let total = yearly.sorted { $0.key < $1.key }.map { Money.format($0.value, currency: $0.key) }.joined(separator: " + ")
        let next = all.filter(\.isActive).compactMap { $0.nextRenewal(today) }.min { $0.epochDay < $1.epochDay }
        guard let next else { return "\(total) a year" }
        return "\(total) a year · next renewal \(next.noonDate.formatted(.dateTime.day().month(.abbreviated)))"
    }
}

struct MembershipTarget: Identifiable, Hashable { let id: String? }

extension MembershipType {
    var cardColor: Color {
        switch self {
        case .GYM: return Brand.ink
        case .SUBSCRIPTION: return Color(hex: 0x0F6E68)
        case .LOYALTY: return Color(hex: 0x8A5300)
        case .CLUB: return Brand.violet
        case .OTHER: return Brand.muted
        }
    }
}

/// A membership as a wallet card in its type's colour.
private struct MembershipCardView: View {
    let membership: Membership
    let today: Day
    var showsBarcode = false

    var body: some View {
        let m = membership
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(m.organization).font(.display(20)).lineLimit(1)
                    Text(details).font(.footnote).foregroundStyle(.white.opacity(0.78)).lineLimit(1)
                }
                Spacer(minLength: 8)
                Text(status)
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 10).padding(.vertical, 4)
                    .glassSurface(in: Capsule(), tint: Color.white.opacity(0.16))
            }
            if showsBarcode && !m.memberNumber.isEmpty {
                VStack(spacing: 4) {
                    BarcodeView(content: m.memberNumber, format: .CODE_128)
                    Text(m.memberNumber).font(.code(15)).tracking(1.5).foregroundStyle(Brand.ink).padding(.bottom, 10)
                }
                .background(Color.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            } else if !m.memberNumber.isEmpty {
                Text("No. \(m.memberNumber)").font(.code(14)).foregroundStyle(.white.opacity(0.85))
            }
        }
        .foregroundStyle(.white)
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(m.isActive ? m.type.cardColor : Brand.muted.opacity(0.7), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private var details: String {
        var parts = [membership.type.label]
        if let fee = membership.fee, fee > 0, membership.billingCycle != .NONE {
            parts.append("\(Money.format(fee, currency: membership.currency)) \(membership.billingCycle.label.lowercased())")
        }
        return parts.joined(separator: " · ")
    }

    private var status: String {
        guard membership.isActive else { return "Inactive" }
        guard let next = membership.nextRenewal(today) else { return (membership.fee ?? 0) > 0 ? "Active" : "Free" }
        switch Expiry.of(next, today: today) {
        case .expired: return "Ended \(next.mediumText)"
        case .today: return "Renews today"
        case .inDays(1): return "Renews tomorrow"
        default: return "Renews \(next.noonDate.formatted(.dateTime.day().month(.abbreviated)))"
        }
    }
}

struct MembershipEditView: View {
    let membershipId: String?
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    @State private var loaded = false
    @State private var original: Membership?
    @State private var organization = ""
    @State private var memberNumber = ""
    @State private var type: MembershipType = .OTHER
    @State private var billing: BillingCycle = .NONE
    @State private var fee = ""
    @State private var hasRenewal = false
    @State private var renewsOn = Date()
    @State private var reminderDays = 7
    @State private var notes = ""
    @State private var isActive = true
    @State private var placeIds: [String] = []
    @State private var showErrors = false
    /// A second tap on Save while the sheet closes must not create a duplicate.
    @State private var saved = false
    @State private var scanning = false
    @State private var pickingPlaces = false
    @State private var confirmDelete = false

    private var feeError: String? { billing != .NONE && !fee.isEmpty && Money.parse(fee) == nil ? "Enter an amount" : nil }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Organization", text: $organization).textInputAutocapitalization(.words)
                    if showErrors && organization.trimmingCharacters(in: .whitespaces).isEmpty { ErrorText("Enter the organization") }
                    Picker("Type", selection: $type) { ForEach(MembershipType.allCases, id: \.self) { Text($0.label).tag($0) } }
                    HStack {
                        TextField("Member number (optional)", text: $memberNumber)
                            .font(.body.monospaced())
                            .textInputAutocapitalization(.characters)
                            .autocorrectionDisabled()
                        Button { scanning = true } label: { Image(systemName: "barcode.viewfinder") }.accessibilityLabel("Scan card")
                    }
                }
                Section("Billing") {
                    Picker("Billing", selection: $billing) { ForEach(BillingCycle.allCases, id: \.self) { Text($0.label).tag($0) } }
                    if billing != .NONE {
                        TextField("Fee", text: $fee).keyboardType(.decimalPad)
                        if let e = feeError { ErrorText(e) }
                    }
                    Toggle(billing == .NONE ? "Has an end date" : "Next renewal", isOn: $hasRenewal)
                    if hasRenewal {
                        DatePicker(billing == .NONE ? "Valid until" : "Renews on", selection: $renewsOn, displayedComponents: .date)
                        // Only meaningful when there's a date to remind about.
                        Picker("Remind me", selection: $reminderDays) {
                            ForEach([0, 1, 3, 7, 14, 30], id: \.self) { d in
                                Text(d == 0 ? "Never" : d == 1 ? "1 day before" : "\(d) days before").tag(d)
                            }
                        }
                    }
                    Toggle("Active", isOn: $isActive)
                }
                Section {
                    ForEach(model.places.filter { placeIds.contains($0.id) }) { Label($0.name, systemImage: "mappin") }
                        .onDelete { offsets in
                            let shown = model.places.filter { placeIds.contains($0.id) }
                            let removed = Set(offsets.map { shown[$0].id })
                            placeIds.removeAll { removed.contains($0) }
                        }
                    Button { pickingPlaces = true } label: { Label("Add place", systemImage: "plus") }
                } header: {
                    Text("Locations")
                } footer: {
                    Text("Get a reminder to use this membership when you're nearby.")
                }
                Section("Benefits and notes") {
                    TextField("Optional", text: $notes, axis: .vertical).lineLimit(2...6)
                }
                if original != nil {
                    Section {
                        Button("Delete membership", role: .destructive) { confirmDelete = true }
                            .confirmationDialog("Delete membership?", isPresented: $confirmDelete, titleVisibility: .visible) {
                                Button("Delete", role: .destructive) {
                                    if let id = original?.id { model.library.deleteMembership(id) }
                                    dismiss()
                                }
                            } message: {
                                Text("\(organization) will be removed from all your devices.")
                            }
                    }
                }
            }
            .keyboardDismissable()
            .navigationTitle(original == nil ? "New membership" : "Edit membership")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Save", action: save) }
            }
            .sheet(isPresented: $scanning) { ScannerSheet { memberNumber = $0.value } }
            .sheet(isPresented: $pickingPlaces) { PlacePicker(selected: $placeIds, suggestedName: organization) }
            .onAppear(perform: load)
        }
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        guard let id = membershipId, let m = model.membership(id) else { return }
        original = m
        organization = m.organization
        memberNumber = m.memberNumber
        type = m.type
        billing = m.billingCycle
        fee = m.fee.map { $0.truncatingRemainder(dividingBy: 1) == 0 ? String(Int($0)) : String($0) } ?? ""
        hasRenewal = m.renewsOn != nil
        renewsOn = m.renewsOn?.noonDate ?? Date()
        reminderDays = m.reminderDays
        notes = m.notes ?? ""
        isActive = m.isActive
        placeIds = m.placeIds
    }

    private func save() {
        guard !saved else { return }
        showErrors = true
        let org = organization.trimmingCharacters(in: .whitespaces)
        guard !org.isEmpty, feeError == nil else { return }
        var m = original ?? Membership(organization: org, startedOn: model.today, currency: Money.defaultCurrency())
        m.organization = org
        m.memberNumber = memberNumber.trimmingCharacters(in: .whitespaces)
        m.type = type
        m.billingCycle = billing
        m.fee = billing == .NONE ? nil : Money.parse(fee)
        m.renewsOn = hasRenewal ? Day(date: renewsOn) : nil
        m.reminderDays = reminderDays
        m.notes = notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : notes.trimmingCharacters(in: .whitespacesAndNewlines)
        m.isActive = isActive
        m.placeIds = placeIds
        saved = true
        model.library.save(m)
        dismiss()
    }
}
