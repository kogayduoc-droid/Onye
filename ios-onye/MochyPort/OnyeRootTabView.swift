// Onye iOS is a port of Mochy Music by realidkroo: https://github.com/realidkroo/Mochy-Music
import SwiftUI

struct OnyeRootTabView: View {
    @EnvironmentObject private var library: LocalLibrary
    @EnvironmentObject private var audioLab: AudioLabController

    @AppStorage("onye.ui.appearance") private var appearanceRaw = OnyeAppearanceMode.system.rawValue
    @AppStorage("onye.ui.tabBarStyle") private var tabBarStyleRaw = OnyeTabBarStyle.detachedSearch.rawValue
    @AppStorage("onye.ui.nowPlayingStyle") private var nowPlayingStyleRaw = OnyeNowPlayingStyle.arcVinyl.rawValue

    @State private var selectedTab: OnyeTab = .home
    @State private var showNowPlaying = false

    private var appearance: OnyeAppearanceMode {
        OnyeAppearanceMode(rawValue: appearanceRaw) ?? .system
    }

    private var tabBarStyle: OnyeTabBarStyle {
        OnyeTabBarStyle(rawValue: tabBarStyleRaw) ?? .detachedSearch
    }

    private var ambientAccent: Color {
        guard let id = library.current?.id else { return OnyeDesign.mochyAccent }
        return ArtworkColorExtractor.averageRGB(from: library.artwork(for: id)).color
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            Group {
                switch selectedTab {
                case .home:
                    HomeTabView(
                        accent: ambientAccent,
                        onOpenPlayer: { showNowPlaying = true },
                        onOpenAudioLab: {
                            nowPlayingStyleRaw = OnyeNowPlayingStyle.audioLab.rawValue
                            showNowPlaying = true
                        }
                    )
                case .library:
                    LibraryView(
                        showLegacyMiniPlayer: false,
                        onOpenPlayer: { showNowPlaying = true }
                    )
                case .profile:
                    ProfileTabView(
                        accent: ambientAccent,
                        onOpenAudioLab: {
                            nowPlayingStyleRaw = OnyeNowPlayingStyle.audioLab.rawValue
                            showNowPlaying = true
                        }
                    )
                case .search:
                    SearchTabView(
                        accent: ambientAccent,
                        onOpenPlayer: { showNowPlaying = true }
                    )
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            // Mini Player nổi phía trên thanh tab, cách đúng 10pt
            VStack(spacing: 10) {
                FloatingMiniPlayer(accent: ambientAccent) {
                    showNowPlaying = true
                }
                LiquidGlassTabBar(
                    selection: $selectedTab,
                    style: tabBarStyle,
                    accent: ambientAccent
                )
            }
            .padding(.horizontal, 14)
            .padding(.bottom, 8)
        }
        .preferredColorScheme(appearance.colorScheme)
        .tint(ambientAccent)
        .sheet(isPresented: $showNowPlaying) {
            NowPlayingSheet()
                .environmentObject(library)
                .environmentObject(audioLab)
                .preferredColorScheme(appearance.colorScheme)
        }
    }
}
