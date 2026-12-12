import Foundation

// MARK: - PointConfig

struct PointConfig: Codable {
    var gold:         Int = 4
    var silver:       Int = 3
    var bronze:       Int = 2
    var iron:         Int = 1
    var diamond:      Int = 5
    var saoichiBonus: Int = 3
    var neapin:       Int = 2
    var birdie:       Int = 3
    var sunaichi:     Int = 3

    init(gold: Int = 4, silver: Int = 3, bronze: Int = 2, iron: Int = 1,
         diamond: Int = 5, saoichiBonus: Int = 3, neapin: Int = 2, birdie: Int = 3,
         sunaichi: Int = 3) {
        self.gold = gold; self.silver = silver; self.bronze = bronze; self.iron = iron
        self.diamond = diamond; self.saoichiBonus = saoichiBonus
        self.neapin = neapin; self.birdie = birdie; self.sunaichi = sunaichi
    }

    // 砂イチ追加前に保存された点数設定・進行中ゲームは、sunaichi を初期値3ptとして読む
    // （欠けたキーで全体のデコードが失敗し、ユーザーの点数設定が初期化されるのを防ぐ）
    init(from decoder: Decoder) throws {
        let c        = try decoder.container(keyedBy: CodingKeys.self)
        gold         = try c.decode(Int.self, forKey: .gold)
        silver       = try c.decode(Int.self, forKey: .silver)
        bronze       = try c.decode(Int.self, forKey: .bronze)
        iron         = try c.decode(Int.self, forKey: .iron)
        diamond      = try c.decode(Int.self, forKey: .diamond)
        saoichiBonus = try c.decode(Int.self, forKey: .saoichiBonus)
        neapin       = try c.decode(Int.self, forKey: .neapin)
        birdie       = try c.decode(Int.self, forKey: .birdie)
        sunaichi     = try c.decodeIfPresent(Int.self, forKey: .sunaichi) ?? 3
    }

    func medalPoints(_ medal: Medal) -> Int {
        switch medal {
        case .gold:   return gold
        case .silver: return silver
        case .bronze: return bronze
        case .iron:   return iron
        }
    }
}

// MARK: - AppSettings

enum AppSettings {
    private static let defaults = UserDefaults.standard

    static var userName: String {
        get { defaults.string(forKey: "userName") ?? "" }
        set { defaults.set(newValue, forKey: "userName") }
    }

    static var defaultRate: Int {
        get {
            let stored = defaults.integer(forKey: "defaultRate")
            return stored == 0 ? 100 : stored
        }
        set { defaults.set(newValue, forKey: "defaultRate") }
    }

    static var currencyUnit: String {
        get { defaults.string(forKey: "currencyUnit") ?? "円" }
        set { defaults.set(newValue, forKey: "currencyUnit") }
    }

    static var pointConfig: PointConfig {
        get {
            guard let data = defaults.data(forKey: "pointConfig"),
                  let config = try? JSONDecoder().decode(PointConfig.self, from: data)
            else { return PointConfig() }
            return config
        }
        set {
            if let data = try? JSONEncoder().encode(newValue) {
                defaults.set(data, forKey: "pointConfig")
            }
        }
    }

    static var activeSession: GameSession? {
        get {
            guard let data = defaults.data(forKey: "activeSession") else { return nil }
            guard let session = try? JSONDecoder().decode(GameSession.self, from: data),
                  session.canResume else {
                defaults.removeObject(forKey: "activeSession")
                return nil
            }
            return session
        }
        set {
            guard let session = newValue else {
                defaults.removeObject(forKey: "activeSession")
                return
            }
            guard let data = try? JSONEncoder().encode(session) else { return }
            defaults.set(data, forKey: "activeSession")
        }
    }
}
