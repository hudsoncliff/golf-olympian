import Foundation

// Xcode のアプリターゲットとは別に、実際のモデル・保存処理を使って実行する。
@main
struct ActiveSessionPersistenceTests {
    static func expect(_ condition: @autoclosure () -> Bool, _ message: String) {
        precondition(condition(), message)
    }

    static func configValues(_ config: PointConfig) -> [Int] {
        [config.gold, config.silver, config.bronze, config.iron,
         config.diamond, config.saoichiBonus, config.neapin, config.birdie]
    }

    static func main() throws {
        let defaults = UserDefaults.standard
        let previousSession = defaults.object(forKey: "activeSession")
        let settingsKeys = ["userName", "defaultRate", "currencyUnit", "pointConfig"]
        let previousSettings = defaults.dictionaryRepresentation().filter { settingsKeys.contains($0.key) }
        defer {
            if let previousSession {
                defaults.set(previousSession, forKey: "activeSession")
            } else {
                defaults.removeObject(forKey: "activeSession")
            }
        }

        AppSettings.activeSession = nil
        expect(AppSettings.activeSession == nil, "保存なしでは再開できないこと")

        for playerCount in 2...4 {
            let session = GameSession()
            session.setup(
                players: (1...playerCount).map { Player(name: "プレイヤー\($0)") },
                config: PointConfig(gold: 8, silver: 6, bronze: 4, iron: 2,
                                    diamond: 10, saoichiBonus: 7, neapin: 9, birdie: 11)
            )
            let first = session.players[0].id
            let second = session.players[1].id
            session.holeResults[0].selectMedal(.gold, for: first)
            session.holeResults[0].toggleSaoichi(for: first)
            session.holeResults[0].toggleBirdie(for: first)
            session.currentHole = 9
            session.holeResults[8].toggleDiamond(for: second, playerCount: playerCount)
            session.holeResults[8].selectNeapin(for: second)
            AppSettings.activeSession = session

            guard let restored = AppSettings.activeSession else {
                fatalError("\(playerCount)人のゲームを復元できること")
            }
            expect(restored !== session, "メモリ上の参照ではなく保存データから復元すること")
            expect(restored.players == session.players, "名前・UUIDを復元すること")
            expect(restored.currentHole == 9, "現在ホールを復元すること")
            expect(restored.holeResults == session.holeResults, "現在ホールを含む全入力を復元すること")
            expect(configValues(restored.pointConfig) == configValues(session.pointConfig), "全点数設定を復元すること")
            expect(restored.totalScore(for: first) == 26, "カスタム設定で集計できること")
            expect(restored.totalScore(for: second) == 19, "特殊オプションを復元すること")

            // 再開後の選択解除と前のホールへの移動も保存される。
            restored.holeResults[8].toggleDiamond(for: second, playerCount: playerCount)
            restored.holeResults[8].selectNeapin(for: second)
            restored.currentHole = 8
            AppSettings.activeSession = restored
            expect(AppSettings.activeSession?.currentHole == 8, "ホール移動後の位置を保存すること")
            expect(AppSettings.activeSession?.totalScore(for: second) == 0, "選択解除も保存すること")
        }

        let replacement = GameSession()
        replacement.setup(players: [Player(name: "新規A"), Player(name: "新規B")])
        AppSettings.activeSession = replacement
        expect(AppSettings.activeSession?.players == replacement.players, "新規ゲームが以前のゲームを置き換えること")
        expect(AppSettings.activeSession?.currentHole == 1, "新規ゲームは1ホール目から始まること")
        expect(AppSettings.activeSession?.holeResults.allSatisfy { $0.medals.isEmpty && $0.diamonds.isEmpty } == true,
               "以前の入力を持ち越さないこと")

        AppSettings.activeSession = nil
        expect(defaults.object(forKey: "activeSession") == nil, "終了時にキー自体を削除すること")
        expect(AppSettings.activeSession == nil, "削除後に再開できないこと")

        // JSONとしては読めても、画面表示時に範囲外アクセスするデータは破棄する。
        for invalidCase in 0...4 {
            let invalid = GameSession()
            invalid.setup(players: replacement.players)
            switch invalidCase {
            case 0: invalid.currentHole = 0
            case 1: invalid.currentHole = 19
            case 2: invalid.holeResults.removeLast()
            case 3: invalid.holeResults[0] = HoleResult(holeNumber: 2)
            default: invalid.players[1] = invalid.players[0]
            }
            defaults.set(try JSONEncoder().encode(invalid), forKey: "activeSession")
            expect(AppSettings.activeSession == nil, "不正なゲーム構造は再開しないこと")
            expect(defaults.object(forKey: "activeSession") == nil, "不正な保存データを削除すること")
        }
        defaults.set(Data("broken json".utf8), forKey: "activeSession")
        expect(AppSettings.activeSession == nil, "壊れたJSONでクラッシュしないこと")

        let currentSettings = defaults.dictionaryRepresentation().filter { settingsKeys.contains($0.key) }
        expect(NSDictionary(dictionary: previousSettings).isEqual(NSDictionary(dictionary: currentSettings)),
               "ゲームの保存・削除でユーザー設定を変更しないこと")
        print("Active session persistence tests passed")
    }
}
