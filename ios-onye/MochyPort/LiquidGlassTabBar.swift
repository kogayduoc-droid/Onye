// Onye iOS is a port of Mochy Music by realidkroo: https://github.com/realidkroo/Mochy-Music
import SwiftUI

struct LiquidGlassTabBar: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @Binding var selection: OnyeTab
    let style: OnyeTabBarStyle
    let accent: Color

    @Namespace private var lensNamespace

    private var mainTabs: [OnyeTab] {
        style == .detachedSearch ? [.home, .library, .profile] : [.home, .library, .profile, .search]
    }

    var body: some View {
        HStack(spacing: 10) {
            HStack(spacing: 4) {
                ForEach(mainTabs) { tab in
                    tabButton(tab)
                }
            }
            .padding(5)
            .frame(height: 58)
            .liquidGlass(in: Capsule(), tint: accent, elevation: 14)

            if style == .detachedSearch {
                Button {
                    select(.search)
                } label: {
                    Image(systemName: "magnifyingglass")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(selection == .search ? accent : Color.primary)
                        .frame(width: 58, height: 58)
                        .background {
                            if selection == .search {
                                Circle()
                                    .fill(accent.opacity(scheme == .dark ? 0.24 : 0.16))
                                    .padding(5)
                            }
                        }
                        .liquidGlass(in: Circle(), tint: selection == .search ? accent : .clear, elevation: 14)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Tìm kiếm")
                .accessibilityAddTraits(selection == .search ? [.isSelected] : [])
            }
        }
        .frame(maxWidth: 520)
    }

    private func tabButton(_ tab: OnyeTab) -> some View {
        let isSelected = selection == tab
        return Button {
            select(tab)
        } label: {
            VStack(spacing: 3) {
                Image(systemName: tab.icon)
                    .font(.system(size: 17, weight: isSelected ? .semibold : .medium))
                Text(tab.title)
                    .font(.system(size: 10.5, weight: isSelected ? .semibold : .medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(isSelected ? accent : Color.primary.opacity(0.72))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background {
                if isSelected {
                    Capsule()
                        .fill(accent.opacity(scheme == .dark ? 0.22 : 0.15))
                        .overlay {
                            Capsule()
                                .strokeBorder(Color.white.opacity(scheme == .dark ? 0.24 : 0.65), lineWidth: 0.7)
                        }
                        .matchedGeometryEffect(id: "onyeTabLens", in: lensNamespace)
                }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tab.title)
        .accessibilityAddTraits(isSelected ? [.isSelected] : [])
    }

    private func select(_ tab: OnyeTab) {
        if reduceMotion {
            selection = tab
        } else {
            withAnimation(OnyeDesign.spring) {
                selection = tab
            }
        }
    }
}
