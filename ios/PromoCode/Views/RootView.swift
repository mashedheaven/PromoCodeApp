import PromoCodeCore
import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var router = model.router
        TabView(selection: $router.tab) {
            CouponListView()
                .tabItem { Label("Coupons", systemImage: "ticket") }
                .tag(AppTab.coupons)
            PlaceListView()
                .tabItem { Label("Places", systemImage: "mappin.and.ellipse") }
                .tag(AppTab.places)
            MembershipListView()
                .tabItem { Label("Memberships", systemImage: "creditcard") }
                .tag(AppTab.memberships)
            SettingsView()
                .tabItem { Label("Settings", systemImage: "gearshape") }
                .tag(AppTab.settings)
        }
        .tint(Brand.violet)
        // The ticket design is light only for now.
        .preferredColorScheme(.light)
    }
}
