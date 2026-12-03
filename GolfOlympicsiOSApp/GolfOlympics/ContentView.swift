import SwiftUI

enum AppScreen: Equatable {
    case home, roundSetup, hole, result, rate, observe, settings
}

struct ContentView: View {
    @State private var screen: AppScreen = .home
    @State private var session = GameSession()
    @State private var savedSession = AppSettings.activeSession
    @State private var sync    = FirebaseSync()

    var body: some View {
        ZStack {
            AppBackground()
                .ignoresSafeArea()

            switch screen {
            // ── ホーム ─────────────────────────────────────────
            case .home:
                HomeView(
                    onStartRound: { screen = .roundSetup },
                    onSettings:   { screen = .settings },
                    onJoin: { roomId in
                        sync.startObserving(roomId: roomId)
                        screen = .observe
                    },
                    onContinue: savedSession == nil ? nil : { resumeSession() }
                )

            // ── ラウンド設定 ────────────────────────────────────
            case .roundSetup:
                RoundSetupView(
                    onStart: { players in
                        clearSavedSession()
                        session = GameSession()
                        session.setup(players: players)
                        saveSession()
                        let _ = sync.startHosting(session: session)
                        sync.push(session: session)
                        screen = .hole
                    },
                    onBack: { screen = .home }
                )

            // ── ホール入力 ──────────────────────────────────────
            case .hole:
                HoleInputView(
                    session:  session,
                    roomId:   sync.roomId,
                    onFinish: {
                        sync.push(session: session, finished: true)
                        clearSavedSession()
                        screen = .result
                    },
                    onHoleSaved: {
                        saveSession()
                        sync.push(session: session)
                    },
                    onDraftChanged: { draft in
                        saveSession()
                        sync.pushWithDraft(draft, session: session)
                    },
                    onQuit: {
                        clearSavedSession()
                        sync.stopHosting()
                        screen = .home
                    }
                )

            // ── 結果 ───────────────────────────────────────────
            case .result:
                ResultView(
                    session: session,
                    onShowRate: { screen = .rate },
                    onEdit: {
                        session.currentHole = 18
                        saveSession()
                        sync.push(session: session)
                        screen = .hole
                    },
                    onNewGame: {
                        clearSavedSession()
                        sync.stopHosting()
                        screen = .home
                    }
                )

            // ── レート計算 ──────────────────────────────────────
            case .rate:
                RateView(
                    session: session,
                    onBack: { screen = .result },
                    onNewGame: {
                        clearSavedSession()
                        sync.stopHosting()
                        screen = .home
                    }
                )

            // ── 観戦 ───────────────────────────────────────────
            case .observe:
                ObserverView(
                    roomId:   sync.roomId ?? "",
                    snapshot: sync.snapshot,
                    onLeave:  {
                        sync.stopObserving()
                        screen = .home
                    }
                )

            // ── 設定 ───────────────────────────────────────────
            case .settings:
                SettingsView(onBack: { screen = .home })
            }
        }
        .animation(.easeInOut(duration: 0.25), value: screen)
        // 画面下部に常設するバナー広告（全画面共通）
        .safeAreaInset(edge: .bottom) {
            BannerAdView()
                .frame(height: 50)
                .frame(maxWidth: .infinity)
                .background(.black.opacity(0.18))
                .overlay(alignment: .top) {
                    Divider().overlay(Color.white.opacity(0.15))
                }
        }
    }

    private func saveSession() {
        AppSettings.activeSession = session
        savedSession = session
    }

    private func clearSavedSession() {
        AppSettings.activeSession = nil
        savedSession = nil
    }

    private func resumeSession() {
        guard let savedSession else { return }
        session = savedSession
        // 再起動後は新しいルームを作り、保存済みのスコアを共有する。
        let _ = sync.startHosting(session: session)
        sync.push(session: session)
        screen = .hole
    }
}
