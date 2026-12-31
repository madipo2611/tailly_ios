import SwiftUI

struct MainTabView: View {
    @EnvironmentObject private var session: SessionStore
    @EnvironmentObject private var pushSync: PushTokenCoordinator
    @Environment(\.graphQLClient) private var api
    @State private var me: Me?
    @State private var loadError: String?

    var body: some View {
        Group {
            if let current = me {
                MainShell(me: Binding(
                    get: { me ?? current },
                    set: { me = $0 }
                ))
            } else if let loadError {
                TaillyScreen {
                    VStack(spacing: 16) {
                        TaillyLoader()
                        Text("Не удалось загрузить профиль")
                            .font(.headline)
                        TaillyErrorBanner(message: loadError)
                        Button("Повторить") { Task { await loadMe() } }
                            .buttonStyle(.taillyPrimary)
                        Button("Выйти", role: .destructive) {
                            Task { await pushSync.logOut() }
                        }
                        .buttonStyle(.taillySecondary)
                    }
                    .padding(24)
                }
            } else {
                TaillyScreen { TaillyLoader() }
            }
        }
        .task {
            if me == nil { await loadMe() }
        }
    }

    private func loadMe() async {
        do {
            me = try await api.me()
            loadError = nil
        } catch let error as GraphQLError where error.isAuthenticationFailure {
            session.signOut()
        } catch {
            loadError = error.localizedDescription
        }
    }
}

private struct MainShell: View {
    @Binding var me: Me
    @EnvironmentObject private var session: SessionStore
    @EnvironmentObject private var push: PushNotificationManager
    @StateObject private var router = AppRouter()

    var body: some View {
        NavigationStack(path: $router.path) {
            TabView(selection: $router.selectedTab) {
                FeedView(me: me)
                    .tag(MainTab.home)
                    .toolbar(.hidden, for: .tabBar)
                ExploreView(currentUserId: me.id)
                    .tag(MainTab.explore)
                    .toolbar(.hidden, for: .tabBar)
                ClipsView(currentUserId: me.id)
                    .tag(MainTab.clips)
                    .toolbar(.hidden, for: .tabBar)
                MessagesView(currentUserId: me.id)
                    .tag(MainTab.messages)
                    .toolbar(.hidden, for: .tabBar)
                ProfileView(me: $me, isPushed: false)
                    .tag(MainTab.profile)
                    .toolbar(.hidden, for: .tabBar)
            }
            .toolbar(.hidden, for: .tabBar)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                TaillyTabBar(selected: $router.selectedTab)
            }
            .overlay(alignment: .bottomTrailing) {
                CreateFAB {
                    router.startCreate(.post)
                }
                .padding(.trailing, 16)
                .padding(.bottom, 78)
            }
            .navigationDestination(for: AppRoute.self) { route in
                destination(for: route)
            }
            .navigationBarBackButtonHidden(true)
            .toolbar(.hidden, for: .navigationBar)
        }
        .environmentObject(router)
        .fullScreenCover(isPresented: $router.showCreate) {
            CreateContentFlow(initialMode: router.createInitialMode) { mode in
                router.finishCreate(mode)
            }
        }
        .onAppear {
            consumePendingRoute()
        }
        .onChange(of: push.pendingRoute) { _, _ in
            consumePendingRoute()
        }
        .onChange(of: session.isAuthenticated) { _, authenticated in
            if !authenticated {
                router.reset()
                push.clearPendingRoute()
            }
        }
    }

    private func consumePendingRoute() {
        guard let route = push.takePendingRoute() else { return }
        router.push(route)
    }

    @ViewBuilder
    private func destination(for route: AppRoute) -> some View {
        switch route {
        case .notifications:
            NotificationsView()
        case .settings:
            SettingsView(me: $me)
        case .user(let userId):
            if userId == me.id {
                ProfileView(me: $me, isPushed: true)
            } else {
                UserProfileView(userId: userId, currentUser: me)
            }
        case .followers(let userId):
            FollowListView(userId: userId, mode: .followers)
        case .following(let userId):
            FollowListView(userId: userId, mode: .following)
        case .chat(let route):
            ChatView(route: route, currentUserId: me.id)
        }
    }
}

private struct TaillyTabBar: View {
    @Binding var selected: MainTab

    var body: some View {
        HStack(spacing: 0) {
            ForEach(MainTab.allCases) { tab in
                Button {
                    selected = tab
                } label: {
                    Image(systemName: tab.icon)
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(selected == tab ? TaillyTheme.accent : TaillyTheme.muted)
                        .padding(10)
                        .background(
                            Circle()
                                .fill(selected == tab ? TaillyTheme.accent.opacity(0.22) : .clear)
                        )
                        .frame(maxWidth: .infinity)
                        .frame(height: 48)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(tab.title)
                .accessibilityValue(selected == tab ? "Выбрано" : "")
            }
        }
        .padding(.horizontal, 8)
        .padding(.top, 8)
        .padding(.bottom, 4)
        .background(
            TaillyTheme.navBackground
                .ignoresSafeArea(edges: .bottom)
        )
    }
}

private struct CreateFAB: View {
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: "plus")
                .font(.system(size: 24, weight: .bold))
                .foregroundStyle(.white)
                .frame(width: 58, height: 58)
                .background(TaillyTheme.accentGradient, in: Circle())
                .shadow(color: TaillyTheme.accent.opacity(0.45), radius: 16, x: 0, y: 8)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Создать")
    }
}
