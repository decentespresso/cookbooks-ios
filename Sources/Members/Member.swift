import Foundation
import SwiftUI

/// The signed-in member's cookbook data, the same rows the website uses (lib/cookbooks_member.tcl,
/// through /cookbooks/api/me), so the app and the site stay one: Liked and Made (dish keys
/// "india_cookbook/<name>"; Made with when it was last made), My Kitchen (one cupboard per location:
/// ingredient names, and "@<spice mixture>" for one made), and sharing. A copy is kept on the device
/// so the lists show offline; each change is its own request (one dish, one cupboard item), as
/// kitchen.js does, so the app and the site can't undo each other's changes.
@MainActor
final class Member: ObservableObject {
	static let shared = Member()

	@Published private(set) var liked: [String] = []
	@Published private(set) var made: [String] = []
	@Published private(set) var madeOn: [String: Int] = [:]
	@Published private(set) var kitchen = Kitchen()
	@Published private(set) var hideUnmakeable = false
	@Published private(set) var loaded = false
	@Published private(set) var userid = 0
	@Published private(set) var shareName = ""
	@Published private(set) var share: Share?
	@Published private(set) var following: [Person] = []
	struct Share: Codable, Equatable { var made: Bool; var liked: Bool }
	struct Person: Codable, Hashable, Identifiable { let u: Int; var name: String; var id: Int { u } }

	/// My Kitchen's locations (kitchen.js normKit): each a cupboard; cur is the one shown
	struct Kitchen: Codable, Equatable {
		struct Loc: Codable, Equatable, Identifiable { var id: String; var name: String; var have: [String] }
		var cur = ""
		var locs: [Loc] = []
		var current: Loc { locs.first { $0.id == cur } ?? locs.first ?? Loc(id: "", name: T("Home"), have: []) }
		var curIndex: Int? { locs.firstIndex { $0.id == cur } ?? (locs.isEmpty ? nil : 0) }
		mutating func normalize() {
			if locs.isEmpty { locs = [Loc(id: Self.newId(), name: T("Home"), have: [])] }
			for i in locs.indices { if locs[i].id.isEmpty { locs[i].id = Self.newId() }; if locs[i].name.isEmpty { locs[i].name = T("Home") } }
			if !locs.contains(where: { $0.id == cur }) { cur = locs[0].id }
		}
		static func newId() -> String { "l" + String((0..<6).map { _ in "abcdefghijklmnopqrstuvwxyz0123456789".randomElement()! }) }
		func json() -> String {
			let o: [String: Any] = ["v": 2, "cur": cur, "locs": locs.map { ["id": $0.id, "name": $0.name, "have": $0.have.sorted()] }, "have": current.have.sorted()]
			return (try? JSONSerialization.data(withJSONObject: o)).map { String(decoding: $0, as: UTF8.self) } ?? "{}"
		}
	}

	private let cacheKey = "member.cache"
	private var account: Account { Account.shared }

	init() { restore() }

	// MARK: load / clear

	func load() async {
		guard account.signedIn, let me = await account.me() else { return }
		let lk = me["liked"] as? [[String: Any]] ?? [], md = me["made"] as? [[String: Any]] ?? []
		func key(_ m: [String: Any]) -> String? { (m["book"] as? String).flatMap { b in (m["dish"] as? String).map { "\(b)/\($0)" } } }
		liked = lk.compactMap(key)
		made = md.compactMap(key)
		madeOn = Dictionary(md.compactMap { m in key(m).flatMap { k in Self.int(m["last_made_at"]).map { (k, $0) } } }, uniquingKeysWith: { a, _ in a })
		var k = Kitchen()
		if let kj = me["kitchen"] as? [String: Any] {
			k.cur = kj["cur"] as? String ?? ""
			k.locs = (kj["locs"] as? [[String: Any]] ?? []).map { Kitchen.Loc(id: $0["id"] as? String ?? "", name: $0["name"] as? String ?? "", have: $0["have"] as? [String] ?? []) }
			if k.locs.isEmpty, let have = kj["have"] as? [String] { k.locs = [Kitchen.Loc(id: Kitchen.newId(), name: T("Home"), have: have)] }
		}
		k.normalize()
		kitchen = k
		hideUnmakeable = (me["prefs"] as? [String: Any])?["hide_unmakeable"] as? Bool ?? false
		userid = Self.int(me["userid"]) ?? 0
		shareName = me["name"] as? String ?? ""
		share = (me["share"] as? [String: Any]).map { Share(made: $0["made"] as? Bool ?? false, liked: $0["liked"] as? Bool ?? false) }
		following = (me["following"] as? [[String: Any]] ?? []).compactMap { f in Self.int(f["u"]).map { Person(u: $0, name: f["name"] as? String ?? "") } }
		loaded = true
		save()
	}
	func clear() {
		liked = []; made = []; madeOn = [:]; kitchen = Kitchen(); hideUnmakeable = false; loaded = false
		userid = 0; shareName = ""; share = nil; following = []
		UserDefaults.standard.removeObject(forKey: cacheKey)
	}

	// MARK: Like and Made (kitchen_marks.js)

	func isLiked(_ dk: String) -> Bool { liked.contains(dk) }
	func isMade(_ dk: String) -> Bool { made.contains(dk) }
	/// "india_cookbook/Mattha%2FChaas": the book, then the name as one segment
	private func dkPath(_ dk: String) -> String {
		guard let i = dk.firstIndex(of: "/") else { return Account.seg(dk) }
		return String(dk[..<i]) + "/" + Account.seg(String(dk[dk.index(after: i)...]))
	}
	func toggleLiked(_ dk: String) {
		let adding = !liked.contains(dk)
		if adding { liked.append(dk) } else { liked.removeAll { $0 == dk } }
		send(adding ? "PUT" : "DELETE", "liked/" + dkPath(dk))
	}
	func toggleMade(_ dk: String) {
		let adding = !made.contains(dk)
		if adding { made.append(dk); madeOn[dk] = Self.now } else { made.removeAll { $0 == dk }; madeOn.removeValue(forKey: dk) }
		send(adding ? "PUT" : "DELETE", "made/" + dkPath(dk), query: adding ? ["source": "app"] : [:])
	}
	/// "Done" in the cooking view, or the scale walk reaching the end: made, and made again today if it was already
	func addMade(_ dk: String, source: String = "done") {
		if !made.contains(dk) { made.append(dk) }
		madeOn[dk] = Self.now
		send("PUT", "made/" + dkPath(dk), query: ["source": source])
	}

	// MARK: My Kitchen (kitchen.js)

	var have: Set<String> { Set(kitchen.current.have) }
	/// having the ingredient, or the whole spice a ground one is made from
	func hasIng(_ n: String, _ have: Set<String>? = nil) -> Bool {
		let h = have ?? self.have
		return h.contains(n) || (Store.groundFrom[n].map { h.contains($0) } ?? false)
	}
	/// a need token covered: an ingredient, or "@Recipe=a,b" (made it, or have a and b)
	func covered(_ t: String, _ h: Set<String>) -> Bool {
		guard t.hasPrefix("@") else { return hasIng(t, h) }
		let body = t.dropFirst()
		let parts = body.split(separator: "=", maxSplits: 1)
		let nm = "@" + (parts.first.map(String.init) ?? "")
		let subs = parts.count > 1 ? parts[1].split(separator: ",").map(String.init).filter { !$0.isEmpty } : []
		return h.contains(nm) || (!subs.isEmpty && subs.allSatisfy { hasIng($0, h) })
	}
	static func label(_ t: String) -> String { t.hasPrefix("@") ? String(t.dropFirst().split(separator: "=").first ?? "") : t }
	func missing(_ need: [String], _ h: Set<String>? = nil) -> [String] {
		let h = h ?? have
		return need.filter { !covered($0, h) }
	}
	func toggleHave(_ n: String) {
		guard let i = kitchen.curIndex else { return }
		let on = !kitchen.locs[i].have.contains(n)
		if on { kitchen.locs[i].have.append(n) } else { kitchen.locs[i].have.removeAll { $0 == n } }
		send(on ? "PUT" : "DELETE", "kitchen/items/" + Account.seg(n))
	}
	func setLocation(_ id: String) { kitchen.cur = id; saveKitchen() }
	func renameLocation(_ name: String) {
		let n = String(name.trimmingCharacters(in: .whitespaces).prefix(40))
		guard !n.isEmpty, let i = kitchen.curIndex else { return }
		kitchen.locs[i].name = n; saveKitchen()
	}
	func newLocation(_ name: String) {
		let n = String(name.trimmingCharacters(in: .whitespaces).prefix(40))
		guard !n.isEmpty else { return }
		let l = Kitchen.Loc(id: Kitchen.newId(), name: n, have: [])
		kitchen.locs.append(l); kitchen.cur = l.id; saveKitchen()
	}
	func deleteLocation() {
		guard kitchen.locs.count > 1 else { return }
		let c = kitchen.cur
		kitchen.locs.removeAll { $0.id == c }; kitchen.cur = kitchen.locs[0].id; saveKitchen()
	}
	/// the whole kitchen: when a location is added, renamed, removed or switched to
	private func saveKitchen() { kitchen.normalize(); send("PUT", "kitchen", fields: ["kitchen": kitchen.json()]) }
	func setHideUnmakeable(_ v: Bool) { hideUnmakeable = v; send("PUT", "prefs", fields: ["hide_unmakeable": v ? "1" : "0"]) }

	// MARK: sharing (My Kitchen > Settings, other people's kitchens)

	/// the first visit to Settings saves the prechecked choice (kitchen.js settingsTab)
	func openedSettings() { if share == nil && loaded { setShare(Share(made: true, liked: true)) } }
	func setShare(_ s: Share) {
		share = s
		send("PUT", "prefs", fields: ["share_made": s.made ? "1" : "0", "share_liked": s.liked ? "1" : "0"])
	}
	/// the name others see; "" goes back to the account's name. Returns the site's error, if any
	func setShareName(_ name: String) async -> String? {
		let (code, j) = await account.apiReply("PUT", "prefs", fields: ["share_name": name.trimmingCharacters(in: .whitespaces)])
		if code != 200 { return j["error"] as? String ?? T("Something went wrong.") }
		await load()
		return nil
	}
	/// the shareable Made / Liked page: /cookbooks/indian/made|liked/<userid>
	func shareURL(_ kind: String) -> URL? {
		userid > 0 ? account.server.appendingPathComponent("cookbooks/\(Section.slug)/\(kind)/\(userid)") : nil
	}
	struct Sharer: Identifiable { let u: Int; let name: String; let made: Int; let wish: Int; var id: Int { u } }
	func sharers() async -> [Sharer]? {
		guard let j = await account.getJSON("cookbooks/\(Section.slug)/kitchen/sharers.json") as? [String: Any] else { return nil }
		return (j["people"] as? [[String: Any]] ?? []).compactMap { p in
			Self.int(p["u"]).map { Sharer(u: $0, name: p["name"] as? String ?? "", made: Self.int(p["made"]) ?? -1, wish: Self.int(p["wish"]) ?? -1) }
		}
	}
	struct Shared { let u: Int; let name: String; let made: [String]?; let wish: [String]?; let madeOn: [String: Int]; let gone: Bool }
	func shared(_ u: Int) async -> Shared? {
		guard let (d, code) = await account.fetch("cookbooks/\(Section.slug)/kitchen/shared.json", query: ["u": String(u)]) else { return nil }
		if code == 404 || code == 403 { return Shared(u: u, name: following.first { $0.u == u }?.name ?? "", made: nil, wish: nil, madeOn: [:], gone: true) }
		guard code == 200, let j = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { return nil }
		let s = Shared(u: u, name: j["name"] as? String ?? "", made: j["made"] as? [String], wish: j["wish"] as? [String],
			madeOn: (j["made_on"] as? [String: Any] ?? [:]).compactMapValues { Self.int($0) }, gone: false)
		if let i = following.firstIndex(where: { $0.u == u }), !s.name.isEmpty { following[i].name = s.name }
		return s
	}
	func follow(_ p: Person) {
		if !following.contains(where: { $0.u == p.u }) { following.append(p) }
		send("PUT", "following/\(p.u)")
	}
	func unfollow(_ u: Int) {
		following.removeAll { $0.u == u }
		send("DELETE", "following/\(u)")
	}

	// MARK: plumbing

	private func send(_ method: String, _ path: String, query: [String: String] = [:], fields: [String: String] = [:]) {
		save()
		Task { await account.api(method, path, query: query, fields: fields) }
	}
	private static var now: Int { Int(Date().timeIntervalSince1970) }
	static func int(_ v: Any?) -> Int? { (v as? Int) ?? (v as? Double).map { Int($0) } ?? (v as? String).flatMap { Int($0) } }
	private struct Cache: Codable {
		var liked, made: [String]; var madeOn: [String: Int]; var kitchen: Kitchen; var hide: Bool
		var userid: Int; var shareName: String; var share: Share?; var following: [Person]
	}
	private func save() {
		let c = Cache(liked: liked, made: made, madeOn: madeOn, kitchen: kitchen, hide: hideUnmakeable, userid: userid, shareName: shareName, share: share, following: following)
		if let d = try? JSONEncoder().encode(c) { UserDefaults.standard.set(d, forKey: cacheKey) }
	}
	private func restore() {
		guard Account.shared.signedIn, let d = UserDefaults.standard.data(forKey: cacheKey), let c = try? JSONDecoder().decode(Cache.self, from: d) else { return }
		liked = c.liked; made = c.made; madeOn = c.madeOn; kitchen = c.kitchen; hideUnmakeable = c.hide
		userid = c.userid; shareName = c.shareName; share = c.share; following = c.following
	}
}

/// Every recipe as My Kitchen sees it (cb_kitchen_page's recs): its key, card picture, cupboard needs
/// and shopping list. Worked out once, off the main thread.
final class KitchenIndex: @unchecked Sendable {
	struct Rec: Identifiable, Hashable {
		let id: Int
		let dk: String
		let name: String
		let sub: String
		let kind: String
		let veg: Bool
		let pic: Picture?
		let need: [String]
		let fresh: [String]
	}
	struct Ing: Identifiable, Hashable {
		let name: String
		let en: String
		let indian: String
		let kind: String
		let pantry: Bool
		let from: String
		let pic: Picture?
		let n: Int
		var id: String { name }
	}
	let recs: [Rec]
	let ings: [Ing]
	private let byKey: [String: Rec]
	func rec(_ dk: String) -> Rec? { byKey[dk] }

	/// the cupboard's kinds in order (cb_kitchen_page kinds)
	static let kinds = Array(["spice", "spice blend", "legume", "grain", "flour", "nut/seed", "oil/fat", "sweetener", "souring agent", "liquid"]) +
		["aromatic", "herb", "vegetable", "fruit", "dairy", "meat", "poultry", "fish", "seafood", "other"]

	private init() {
		let db = Store.db
		var recs: [Rec] = []
		for r in db.rows("SELECT dish_id, name, coalesce(subtitle,''), kind, veg, image FROM dish ORDER BY kind DESC, popularity DESC, name") {
			let id = r.i(0), name = r.s(1), sub = r.s(2), kind = r.s(3)
			var pic = Picture(r.s(5))
			if pic == nil && kind != "dish" && Store.blendGroup(sub) == "spices" {
				// no photo: a spice mixture shows its first spice
				pic = Picture(db.one("SELECT i.image FROM step s JOIN ingredient i USING(ingredient_id) WHERE s.dish_id=?1 AND i.image IS NOT NULL ORDER BY s.stage='masala' DESC, s.grams DESC LIMIT 1", id).string)
			}
			recs.append(Rec(id: id, dk: Section.dk(name), name: name, sub: sub.lowercased() == name.lowercased() ? "" : sub, kind: kind, veg: r.i(4) != 0,
				pic: pic, need: Store.need(id), fresh: Store.fresh(id)))
		}
		self.recs = recs
		byKey = Dictionary(recs.map { ($0.dk, $0) }, uniquingKeysWith: { a, _ in a })
		ings = db.rows("""
			SELECT i.name, coalesce(i.indian,''), i.kind, i.image, i.parent_id, count(DISTINCT s.dish_id) AS n FROM ingredient i LEFT JOIN step s USING(ingredient_id)
			GROUP BY i.ingredient_id ORDER BY n DESC, i.name
			""").map { r in
			Ing(name: r.s(0), en: T(Store.en(r.s(0))), indian: r.s(1), kind: r.s(2), pantry: r[4].isNull && Store.pantry(r.s(2), r.s(0)),
				from: Store.groundFrom[r.s(0)] ?? "", pic: Picture(r.s(3)), n: r.i(5))
		}
	}
	private static var built: KitchenIndex?
	private static let lock = NSLock()
	static var shared: KitchenIndex {
		lock.lock(); defer { lock.unlock() }
		if let b = built { return b }
		let b = KitchenIndex(); built = b
		return b
	}
	/// built in the background at launch, so My Kitchen and the cards' marks open at once
	static func warm() { Task.detached(priority: .utility) { _ = KitchenIndex.shared } }
}
