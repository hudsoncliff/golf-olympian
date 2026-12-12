import Foundation

struct HoleResult: Codable, Equatable {
    let holeNumber: Int
    var medals:   [UUID: Medal]
    var diamonds: Set<UUID>
    var saoichi:  Set<UUID>
    var neapin:   UUID?
    var birdie:   Set<UUID>
    var sunaichi: Set<UUID>

    init(holeNumber: Int) {
        self.holeNumber = holeNumber
        self.medals   = [:]
        self.diamonds = []
        self.saoichi  = []
        self.neapin   = nil
        self.birdie   = []
        self.sunaichi = []
    }

    // MARK: - Codable
    // 砂イチ追加前に保存された進行中ゲームも復元できるよう、sunaichi は欠けていても空として読む

    enum CodingKeys: String, CodingKey {
        case holeNumber, medals, diamonds, saoichi, neapin, birdie, sunaichi
    }

    init(from decoder: Decoder) throws {
        let c      = try decoder.container(keyedBy: CodingKeys.self)
        holeNumber = try c.decode(Int.self,           forKey: .holeNumber)
        medals     = try c.decode([UUID: Medal].self, forKey: .medals)
        diamonds   = try c.decode(Set<UUID>.self,     forKey: .diamonds)
        saoichi    = try c.decode(Set<UUID>.self,     forKey: .saoichi)
        neapin     = try c.decodeIfPresent(UUID.self, forKey: .neapin)
        birdie     = try c.decode(Set<UUID>.self,     forKey: .birdie)
        sunaichi   = try c.decodeIfPresent(Set<UUID>.self, forKey: .sunaichi) ?? []
    }

    // MARK: - Score

    func points(for playerID: UUID, config: PointConfig = PointConfig()) -> Int {
        var pts = 0
        if diamonds.contains(playerID) {
            pts += config.diamond
        } else if let medal = medals[playerID] {
            pts += config.medalPoints(medal)
            if saoichi.contains(playerID) { pts += config.saoichiBonus }
        }
        if neapin == playerID { pts += config.neapin }
        if birdie.contains(playerID) { pts += config.birdie }
        if sunaichi.contains(playerID) { pts += config.sunaichi }
        return pts
    }

    // ダイヤモンド取得者を除いた残りプレイヤー数に応じて使用可能メダルを決定
    func availableMedals(playerCount: Int) -> [Medal] {
        Medal.keys(for: playerCount - diamonds.count)
    }

    // MARK: - Mutations

    mutating func selectMedal(_ medal: Medal, for playerID: UUID) {
        let hadThis = medals[playerID] == medal
        // 同じメダルを持つ全プレイヤーから除去（排他制御）
        medals = medals.filter { $0.value != medal }
        if !hadThis {
            medals[playerID] = medal  // 再タップで解除、そうでなければ付与（既存メダルを上書き）
        }
    }

    mutating func toggleDiamond(for playerID: UUID, playerCount: Int) {
        if diamonds.contains(playerID) {
            diamonds.remove(playerID)
        } else {
            diamonds.insert(playerID)
            medals.removeValue(forKey: playerID)
            // ダイヤモンド追加で使用可能メダルが1つ減るため、範囲外になったメダルを他プレイヤーからも除去
            let valid = Set(availableMedals(playerCount: playerCount))
            medals = medals.filter { valid.contains($0.value) }
        }
    }

    mutating func toggleSaoichi(for playerID: UUID) {
        if saoichi.contains(playerID) {
            saoichi.remove(playerID)
        } else {
            saoichi.insert(playerID)
        }
    }

    mutating func selectNeapin(for playerID: UUID) {
        neapin = (neapin == playerID) ? nil : playerID  // ラジオ選択（1人のみ）
    }

    mutating func toggleBirdie(for playerID: UUID) {
        if birdie.contains(playerID) { birdie.remove(playerID) }
        else { birdie.insert(playerID) }
    }

    mutating func toggleSunaichi(for playerID: UUID) {
        if sunaichi.contains(playerID) { sunaichi.remove(playerID) }
        else { sunaichi.insert(playerID) }
    }
}
