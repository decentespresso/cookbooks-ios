import Foundation

/// The cookbook's queries: each runs the SQL of the website's page (lib/cookbooks.tcl), so the app
/// lists the same recipes in the same order. Read-only, on the bundled india_cookbook.db.
enum Store {
	static var db: SQLiteDB { Section.db }

	static func clearCaches() {
		lock.lock(); defer { lock.unlock() }
		cards = [:]; mainsCache = [:]; pairsCache = [:]; needs = [:]
	}
	private static let lock = NSLock()

	// MARK: names and amounts

	/// an ingredient's name to show (cb_en): its English name when the name is an Indian word, capitalised
	static func en(_ name: String) -> String {
		let e = english[name].flatMap { $0.isEmpty ? nil : $0 } ?? name
		return e.prefix(1).uppercased() + e.dropFirst()
	}
	private static let english: [String: String] = Dictionary(db.rows("SELECT name, coalesce(english, '') FROM ingredient").map { ($0.s(0), $0.s(1)) }, uniquingKeysWith: { a, _ in a })
	/// "Ground turmeric · Haldi" (cb_ing_label): the English name, and the Indian one when it differs
	static func label(_ name: String, _ indian: String) -> (en: String, indian: String?) {
		let e = en(name)
		let i = indian.prefix(1).uppercased() + indian.dropFirst()
		return (e, i.isEmpty || i.lowercased() == e.lowercased() ? nil : i)
	}
	static func labelText(_ name: String, _ indian: String) -> String {
		let l = label(name, indian)
		return l.indian.map { "\(l.en) · \($0)" } ?? l.en
	}
	/// grams for display (cb_g): one decimal under 5 g, whole grams above
	static func g(_ g: Double) -> String {
		// as the site's cb_g: printf rounding (6.5 -> "6"), so the app and the site show the same grams
		if g >= 5 { return String(format: "%.0f", g) }
		var t = String(format: "%.1f", g)
		if t.hasSuffix(".0") { t.removeLast(2) }
		return t
	}
	/// 1.5 -> 1½, 0.25 -> ¼ (cb_bookqty's fractions)
	private static func frac(_ x: Double) -> String {
		let w = Int(x), fr = String(format: "%.2f", x - Double(w))
		let m = ["0.00": "", "0.12": "⅛", "0.13": "⅛", "0.25": "¼", "0.33": "⅓", "0.50": "½", "0.67": "⅔", "0.75": "¾"]
		guard let f = m[fr] else {
			var s = String(format: "%.2f", x)
			while s.hasSuffix("0") { s.removeLast() }
			if s.hasSuffix(".") { s.removeLast() }
			return s
		}
		return w == 0 && !f.isEmpty ? f : "\(w)\(f)"
	}
	private static let countUnits: [String: (String, String)] = Dictionary(
		db.rows("SELECT name, count_unit, count_units FROM ingredient WHERE count_unit IS NOT NULL AND count_unit <> ''").map { ($0.s(0), ($0.s(1), $0.s(2))) },
		uniquingKeysWith: { a, _ in a })
	/// the book's amount as it reads (cb_bookqty): "1½ teaspoons", "250 g", "2 pods"
	static func bookQty(_ qty: Double?, _ qmax: Double?, _ unit: String, _ ing: String = "") -> String {
		if qty == nil && unit.isEmpty { return "" }
		var unit = unit, counted = false
		if unit.isEmpty, !ing.isEmpty, let cu = countUnits[ing] {
			unit = (qty ?? 0) > 1 || qmax != nil ? cu.1 : cu.0; counted = true
		}
		var s = qty.map(frac) ?? ""
		if let qmax { s += "–" + frac(qmax) }
		if !unit.isEmpty && !["g", "kg", "ml", "l"].contains(unit) {
			var u = unit
			if !counted, let q = qty, q > 1 || qmax != nil, ["teaspoon", "tablespoon", "cup", "pinch", "piece", "clove", "sprig", "bunch", "handful", "drop"].contains(unit) {
				u += ["pinch", "bunch"].contains(unit) ? "es" : "s"
			}
			s = (s + " " + T(u)).trimmingCharacters(in: .whitespaces)
		} else if !unit.isEmpty { s += " " + unit }
		return s
	}
	/// 12,345 (cb_num)
	static func num(_ n: Double) -> String {
		let f = NumberFormatter(); f.numberStyle = .decimal; f.maximumFractionDigits = 0; f.locale = Locale(identifier: "en_US")
		return f.string(from: NSNumber(value: n)) ?? String(Int(n))
	}
	static func cap(_ s: String) -> String { s.prefix(1).uppercased() + s.dropFirst() }

	// MARK: courses and main ingredients

	/// the course toggle (cb_courses): key -> label
	static let courses: [(key: String, label: String)] = [("", "All"), ("dish", "Dishes"), ("bread", "Breads"), ("rice", "Rice"), ("pulse", "Pulses"),
		("soup", "Soups"), ("snack", "Snacks"), ("chutney", "Chutneys"), ("sweet", "Sweets"), ("drink", "Drinks")]

	struct Main: Hashable { let name: String; let n: Int; let img: Picture? }
	private static var mainsCache: [String: [Main]] = [:]
	/// the main ingredients (cb_mains), most dishes first, each with its picture: the ingredient its dishes
	/// use most whose name has the main's word, else its most popular dish's photo
	static func mains(_ course: String = "") -> [Main] {
		lock.lock(); if let m = mainsCache[course] { lock.unlock(); return m }; lock.unlock()
		var out: [Main] = []
		for r in db.rows("SELECT main, count(DISTINCT m.dish_id) AS n FROM dish_main m JOIN dish d USING(dish_id) WHERE d.kind='dish' AND (?1 = '' OR d.course = ?1) GROUP BY main ORDER BY n DESC, main", course) {
			let main = r.s(0)
			var w = main.lowercased()
			if w.hasSuffix("s") && !w.hasSuffix("ss") { w.removeLast() }
			if w == "mutton" { w = "lamb" }
			var img = db.one("""
				SELECT i.image FROM dish_main dm JOIN step s ON s.dish_id = dm.dish_id JOIN ingredient i USING(ingredient_id)
				WHERE dm.main = ?1 AND i.image IS NOT NULL AND lower(i.name) LIKE '%' || ?2 || '%'
				AND lower(i.name) NOT LIKE '%oil%' AND lower(i.name) NOT LIKE '%paste%' AND lower(i.name) NOT LIKE '%powder%'
				AND (lower(i.name) NOT LIKE '%flour%' OR ?2 = 'flour')
				GROUP BY i.ingredient_id ORDER BY count(*) DESC LIMIT 1
				""", main, w).string
			if img.isEmpty {
				img = db.one("SELECT d.image FROM dish_main dm JOIN dish d USING(dish_id) WHERE dm.main = ?1 AND d.image <> '' AND (?2 = '' OR d.course = ?2) ORDER BY d.popularity DESC LIMIT 1", main, course).string
			}
			out.append(Main(name: main, n: r.i(1), img: Picture(img)))
		}
		lock.lock(); mainsCache[course] = out; lock.unlock()
		return out
	}
	static func main(_ name: String) -> Main? { mains().first { $0.name == name } }
	private static var pairsCache: [String: [String: [(String, Int)]]] = [:]
	/// each main's pairs (cb_main_pairs): the other mains in the same dishes, most dishes first
	static func mainPairs(_ course: String = "") -> [String: [(String, Int)]] {
		lock.lock(); if let m = pairsCache[course] { lock.unlock(); return m }; lock.unlock()
		var out: [String: [(String, Int)]] = [:]
		for r in db.rows("""
			SELECT a.main AS x, b.main AS y, count(*) AS c FROM dish_main a JOIN dish_main b ON a.dish_id = b.dish_id AND a.main <> b.main
			JOIN dish d ON d.dish_id = a.dish_id WHERE d.kind='dish' AND (?1 = '' OR d.course = ?1) GROUP BY a.main, b.main ORDER BY c DESC, y
			""", course) { out[r.s(0), default: []].append((r.s(1), r.i(2))) }
		lock.lock(); pairsCache[course] = out; lock.unlock()
		return out
	}
	static func mainDishes(_ a: String, _ b: String, course: String) -> [Int] {
		if b.isEmpty {
			return db.column("SELECT d.dish_id FROM dish_main m JOIN dish d USING(dish_id) WHERE m.main=?1 AND d.kind='dish' AND (?2 = '' OR d.course = ?2) ORDER BY d.popularity DESC, d.name", a, course).map(\.int)
		}
		return db.column("""
			SELECT d.dish_id FROM dish_main m JOIN dish_main n ON n.dish_id = m.dish_id JOIN dish d ON d.dish_id = m.dish_id
			WHERE m.main=?1 AND n.main=?2 AND d.kind='dish' AND (?3 = '' OR d.course = ?3) ORDER BY d.popularity DESC, d.name
			""", a, b, course).map(\.int)
	}

	// MARK: cards

	/// a recipe card (cb_card): its photo, or a strip of its main ingredients' and spices' pictures
	struct Card: Hashable, Identifiable {
		let id: Int
		let name: String
		let subtitle: String
		let veg: Bool
		let kind: String
		let photo: Picture?
		let pics: [Picture]
		let noMasala: Bool
		let mains: [String]
		var dk: String { Section.dk(name) }
	}
	private static var cards: [Int: Card] = [:]
	static func card(_ id: Int) -> Card {
		lock.lock(); if let c = cards[id] { lock.unlock(); return c }; lock.unlock()
		let r = db.rows("SELECT name, subtitle, veg, kind, image FROM dish WHERE dish_id=?1", id).first
		let name = r?.s(0) ?? "", subtitle = r?.s(1) ?? "", kind = r?.s(3) ?? ""
		let photo = kind == "dish" || blendGroup(subtitle) != "spices" ? Picture(r?.s(4)) : nil
		var pics: [Picture] = []
		if photo == nil {
			let mains = kind == "dish" ? db.column("""
				SELECT i.image FROM step s JOIN ingredient i ON i.ingredient_id = coalesce(s.ingredient_id, (SELECT j.ingredient_id FROM dish u JOIN ingredient j
					ON lower(j.name) = lower(u.name) WHERE u.dish_id = s.uses_dish))
				WHERE s.dish_id=?1 AND s.stage IN ('main', 'marinade') AND i.image IS NOT NULL
				AND i.kind NOT IN ('oil/fat', 'liquid', 'salt', 'aromatic', 'spice', 'souring agent', 'sweetener')
				AND i.name NOT LIKE 'tomato%' AND i.name NOT LIKE '%onion%' AND i.name NOT LIKE '%chilli%'
				GROUP BY i.ingredient_id ORDER BY max(s.grams) DESC LIMIT 2
				""", id).map(\.string) : []
			let spices = db.column("SELECT i.image FROM step s JOIN ingredient i USING(ingredient_id) WHERE s.dish_id=?1 AND s.stage='masala' AND i.image IS NOT NULL ORDER BY s.grams DESC LIMIT 5", id).map(\.string)
			pics = (mains + spices).prefix(5).compactMap { Picture($0) }
		}
		let nm = db.one("SELECT count(*) FROM masala WHERE dish_id=?1", id).int
		let c = Card(id: id, name: name, subtitle: subtitle, veg: (r?.i(2) ?? 0) != 0, kind: kind, photo: photo, pics: pics,
			noMasala: photo == nil && pics.isEmpty && nm == 0,
			mains: db.column("SELECT main FROM dish_main WHERE dish_id=?1 ORDER BY sortorder", id).map(\.string))
		lock.lock(); cards[id] = c; lock.unlock()
		return c
	}
	static func dishId(_ name: String) -> Int? {
		let v = db.one("SELECT dish_id FROM dish WHERE name=?1 ORDER BY dish_id LIMIT 1", name)
		return v.isNull ? nil : v.int
	}
	static func popular(course: String, limit: Int = 100) -> [Int] {
		db.column("SELECT dish_id FROM dish WHERE kind='dish' AND (?1 = '' OR course = ?1) ORDER BY popularity DESC, name LIMIT ?2", course, limit).map(\.int)
	}
	static func count(kind: String = "", course: String = "") -> Int {
		db.one("SELECT count(*) FROM dish WHERE (?1 = '' OR kind = ?1) AND (?2 = '' OR course = ?2)", kind, course).int
	}

	/// every dish by chapter (cb_dishes): main dishes, pulses and breads first, then the book's order
	static func chapters() -> [(chapter: String, ids: [Int])] {
		let first = ["Main Dishes", "Pulses", "Breads and Rice"]
		let chs = db.column("SELECT chapter FROM dish WHERE kind='dish' GROUP BY chapter ORDER BY min(page)").map(\.string)
		let ordered = first.filter { chs.contains($0) } + chs.filter { !first.contains($0) }
		return ordered.map { ch in (ch, db.column("SELECT dish_id FROM dish WHERE kind='dish' AND chapter=?1 ORDER BY popularity DESC, name", ch).map(\.int)) }
	}
	/// the main ingredient pills on the dishes page, most used first
	static func mainCounts() -> [(String, Int)] {
		db.rows("SELECT main, count(*) AS n FROM dish_main JOIN dish USING(dish_id) WHERE kind='dish' GROUP BY main ORDER BY n DESC, main").map { ($0.s(0), $0.i(1)) }
	}

	/// what a spice-mixture chapter recipe is (cb_blend_group): a paste, a basic (khoya, paneer...) or spices
	static func blendGroup(_ subtitle: String) -> String {
		let s = subtitle.lowercased()
		if s.range(of: "paste|extract", options: .regularExpression) != nil { return "pastes" }
		if s.range(of: "khoya|paneer|chhena|syrup", options: .regularExpression) != nil { return "basics" }
		return "spices"
	}
	/// the spice mixtures page (cb_blends): spice mixtures, then pastes (the basics are left off)
	static func blends() -> [(group: String, ids: [Int])] {
		var g: [String: [Int]] = [:]
		for r in db.rows("SELECT dish_id, subtitle FROM dish WHERE kind='blend' ORDER BY popularity DESC, name") { g[blendGroup(r.s(1)), default: []].append(r.i(0)) }
		return [("spices", g["spices"] ?? []), ("pastes", g["pastes"] ?? [])].filter { !$0.1.isEmpty }
	}

	// MARK: ingredients

	struct IngChip: Hashable, Identifiable {
		let name: String
		let indian: String
		let pic: Picture?
		let n: Int
		var id: String { name }
		var en: String { Store.en(name) }
	}
	/// the kinds in the ingredients page's order (cb_ingredients)
	static let kindOrder = ["spice", "spice blend", "aromatic", "herb", "vegetable", "fruit", "legume", "grain", "flour", "nut/seed", "dairy", "egg",
		"meat", "poultry", "fish", "seafood", "oil/fat", "liquid", "sweetener", "souring agent", "salt", "other"]
	static func ingredientsByKind() -> [(kind: String, ings: [IngChip])] {
		let kinds = kindOrder + db.column("SELECT DISTINCT kind FROM ingredient").map(\.string).filter { !kindOrder.contains($0) }
		return kinds.compactMap { k in
			let ings = db.rows("""
				SELECT i.name, coalesce(i.indian, ''), i.image, count(DISTINCT s.dish_id) AS n FROM ingredient i JOIN step s USING(ingredient_id)
				WHERE i.kind=?1 GROUP BY i.ingredient_id ORDER BY n DESC, i.name
				""", k).map { IngChip(name: $0.s(0), indian: $0.s(1), pic: Picture($0.s(2)), n: $0.i(3)) }
			return ings.isEmpty ? nil : (k, ings)
		}
	}
	/// a name since folded into another (ingredient_alias): the kept one
	static func ingredientName(_ name: String) -> String? {
		if !db.one("SELECT 1 FROM ingredient WHERE name=?1", name).isNull { return name }
		let to = db.one("SELECT i.name FROM ingredient_alias a JOIN ingredient i USING(ingredient_id) WHERE a.alias=?1", name).string
		return to.isEmpty ? nil : to
	}
	/// the ingredient for an English or Indian name, or a slug (deep links, search)
	static func ingredientNamed(_ s: String) -> String? {
		if let n = ingredientName(s) { return n }
		let v = db.one("SELECT name FROM ingredient WHERE slug=?1 OR lower(indian)=lower(?1) OR lower(english)=lower(?1) LIMIT 1", s).string
		return v.isEmpty ? nil : v
	}

	struct Ingredient {
		let id: Int
		let name: String
		let indian: String
		let pic: Picture?
		let kind: String
		let gPerTsp: Double?
		let gPerPiece: Double?
		let piece: String
		let note: String
		/// what "I have this" ticks: the ingredient itself, or what it is cut from (lemon for a lemon wedge)
		let have: String
		let haveKind: String
		let dishes: [Int]
		let noSubWhy: String
		let subs: [Sub]
		let vegSubs: [Sub]
		var en: String { Store.en(name) }
		var pantry: Bool { Store.pantry(haveKind, have) }
	}
	static func ingredient(_ name: String) -> Ingredient? {
		guard let r = db.rows("SELECT ingredient_id, coalesce(indian,''), image, kind, g_per_tsp, g_per_piece, coalesce(piece,''), coalesce(note,'') FROM ingredient WHERE name=?1", name).first else { return nil }
		let iid = r.i(0)
		let p = db.rows("SELECT p.name, p.kind FROM ingredient i JOIN ingredient p ON p.ingredient_id = i.parent_id WHERE i.ingredient_id=?1", iid).first
		return Ingredient(id: iid, name: name, indian: r.s(1), pic: Picture(r.s(2), thumb: false), kind: r.s(3), gPerTsp: r.d(4), gPerPiece: r.d(5), piece: r.s(6), note: r.s(7),
			have: p?.s(0) ?? name, haveKind: p?.s(1) ?? r.s(3),
			dishes: db.column("SELECT DISTINCT d.dish_id FROM step s JOIN dish d USING(dish_id) WHERE s.ingredient_id=?1 ORDER BY d.kind DESC, d.name", iid).map(\.int),
			noSubWhy: db.one("SELECT why FROM ingredient_nosub WHERE ingredient_id=?1", iid).string,
			subs: subs(iid, veg: false), vegSubs: subs(iid, veg: true))
	}

	/// one substitute (cb_subs): its name, tip, the ingredient page it links to, its picture, its diet,
	/// and for "Use" on the dish page its weight ratio and nutrition per gram
	struct Sub: Hashable, Identifiable {
		let iid: Int
		let name: String
		let tip: String
		let link: String?
		let pic: Picture?
		let diet: String
		let ratio: Double
		let kc: Double?, fa: Double, ca: Double, pr: Double
		var id: String { "\(iid)|\(name)" }
		var en: String { Store.en(name) }
	}
	static func subs(_ iid: Int, veg: Bool, plantOnly: Bool = false) -> [Sub] {
		db.rows("""
			SELECT s.name, coalesce(s.tip,''), j.name AS jname, coalesce(j.image, si.image) AS image, j.diet AS jdiet, j.kcal, j.fat, j.carb, j.protein
			FROM substitute s LEFT JOIN ingredient j ON j.ingredient_id = s.sub_id LEFT JOIN swap_image si ON si.name = lower(s.name)
			WHERE s.ingredient_id=?1 AND s.veg=?2 ORDER BY s.sortorder
			""", iid, veg ? 1 : 0).compactMap { r in
			let name = r.s(0), jdiet = r.s(4)
			let diet = !["", "plant"].contains(jdiet) ? jdiet
				: name.range(of: "paneer|cheese|egg|yog|curd|cream|butter|ghee|milk|khoya|honey", options: [.regularExpression, .caseInsensitive]) != nil ? "dairy" : "plant"
			if plantOnly && diet != "plant" { return nil }
			let kc = r.d(5)
			return Sub(iid: iid, name: name, tip: r.s(1), link: r[2].isNull ? nil : r.s(2), pic: Picture(r.s(3)), diet: diet, ratio: subRatio(r.s(1)),
				kc: kc.map { $0 / 100 }, fa: (r.d(6) ?? 0) / 100, ca: (r.d(7) ?? 0) / 100, pr: (r.d(8) ?? 0) / 100)
		}
	}
	/// the share of the original's weight a substitute's tip asks for (cb_sub_ratio)
	static func subRatio(_ tip: String) -> Double {
		func m(_ p: String) -> [String]? {
			guard let re = try? NSRegularExpression(pattern: p, options: .caseInsensitive),
				  let x = re.firstMatch(in: tip, range: NSRange(tip.startIndex..., in: tip)) else { return nil }
			return (1..<x.numberOfRanges).map { Range(x.range(at: $0), in: tip).map { String(tip[$0]) } ?? "" }
		}
		if let g = m("(\\d+)\\s*%?\\s*(?:to|–|-)\\s*(\\d+)\\s*%"), let a = Double(g[0]), let b = Double(g[1]) { return (a + b) / 200 }
		if let g = m("(\\d+)\\s*%"), let a = Double(g[0]) { return a / 100 }
		if m("\\bhalf\\b") != nil { return 0.5 }
		if m("\\b(double|twice)\\b") != nil { return 2 }
		return 1
	}

	// MARK: search (cb_search)

	struct SearchResult { let ings: [IngChip]; let books: [(source: Section.Source, ids: [Int])] }
	static func search(_ q: String) -> SearchResult {
		let q = q.trimmingCharacters(in: .whitespaces)
		guard q.count >= 2 else { return SearchResult(ings: [], books: []) }
		let like = "%" + q.lowercased().replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "%", with: "\\%").replacingOccurrences(of: "_", with: "\\_") + "%"
		var ids = db.column("""
			SELECT dish_id FROM dish WHERE lower(name) LIKE ?1 ESCAPE '\\' OR lower(subtitle) LIKE ?1 ESCAPE '\\'
				OR lower(origin) LIKE ?1 ESCAPE '\\' OR lower(description) LIKE ?1 ESCAPE '\\'
			ORDER BY (lower(name) LIKE ?1 ESCAPE '\\' OR lower(subtitle) LIKE ?1 ESCAPE '\\') DESC, kind DESC, popularity DESC, name
			""", like).map(\.int)
		let iids = db.column("SELECT ingredient_id FROM ingredient WHERE lower(name) LIKE ?1 ESCAPE '\\' OR lower(indian) LIKE ?1 ESCAPE '\\' ORDER BY name", like).map(\.int)
		var seen = Set(ids)
		for iid in iids {
			for d in db.column("SELECT DISTINCT s.dish_id FROM step s JOIN dish d USING(dish_id) WHERE s.ingredient_id=?1 ORDER BY d.popularity DESC", iid).map(\.int) where !seen.contains(d) {
				ids.append(d); seen.insert(d)
			}
		}
		let ings = iids.compactMap { iid in
			db.rows("SELECT name, coalesce(indian,''), image FROM ingredient WHERE ingredient_id=?1", iid).first.map { IngChip(name: $0.s(0), indian: $0.s(1), pic: Picture($0.s(2)), n: 0) }
		}
		var byBook: [String: [Int]] = [:]
		for id in ids { byBook[db.one("SELECT book FROM dish WHERE dish_id=?1", id).string, default: []].append(id) }
		var books: [(Section.Source, [Int])] = []
		for s in Section.sources { if let b = byBook[s.key] { books.append((s, b)) } }
		return SearchResult(ings: ings, books: books)
	}

	// MARK: glossary (cb_glossary)

	struct GlossaryEntry: Identifiable {
		let slug, term, indian, kind, body: String
		let steps: [String]
		let shuLow, shuHigh: Double?
		let ingredient: String?
		let pic: Picture?
		var id: String { slug }
		var letter: String { term.prefix(1).uppercased() }
	}
	static func glossary() -> [GlossaryEntry] {
		db.rows("SELECT slug, term, coalesce(indian,''), coalesce(kind,''), coalesce(body,''), coalesce(steps,'[]'), shu_low, shu_high, ingredient_id FROM glossary ORDER BY lower(term)").map { r in
			let term = r.s(1)
			let ing = r[8].isNull ? db.one("SELECT name FROM ingredient WHERE lower(name)=lower(?1) OR lower(english)=lower(?1) LIMIT 1", term).string
				: db.one("SELECT name FROM ingredient WHERE ingredient_id=?1", r.i(8)).string
			let steps = (try? JSONSerialization.jsonObject(with: Data(r.s(5).utf8)) as? [String]) ?? []
			return GlossaryEntry(slug: r.s(0), term: term, indian: r.s(2), kind: r.s(3), body: r.s(4), steps: steps, shuLow: r.d(6), shuHigh: r.d(7),
				ingredient: ing.isEmpty ? nil : ing, pic: Picture(Img.glossary[r.s(0)]))
		}
	}

	// MARK: My Kitchen (cb_need, cb_fresh)

	/// cupboard kinds (cb_pantry_kinds): what My Kitchen counts; fresh things are bought for the day
	static let pantryKinds: Set<String> = ["spice", "spice blend", "legume", "grain", "flour", "nut/seed", "oil/fat", "sweetener", "souring agent", "liquid"]
	static func pantry(_ kind: String, _ name: String) -> Bool {
		pantryKinds.contains(kind) && name.range(of: "^(hot )?water\\b", options: [.regularExpression, .caseInsensitive]) == nil
	}
	private static var needs: [Int: [String]] = [:]
	/// a recipe's needs as tokens: "name" = a cupboard ingredient, "@Recipe=a,b" = a book recipe it uses
	static func need(_ dishId: Int, depth: Int = 0) -> [String] {
		if depth == 0 { lock.lock(); if let n = needs[dishId] { lock.unlock(); return n }; lock.unlock() }
		var out = Set<String>()
		for r in db.rows("""
			SELECT coalesce(p.name, i.name) AS name, coalesce(p.kind, i.kind) AS kind, u.name AS uname, s.uses_dish
			FROM step s LEFT JOIN ingredient i USING(ingredient_id) LEFT JOIN ingredient p ON p.ingredient_id = i.parent_id
			LEFT JOIN dish u ON u.dish_id = s.uses_dish WHERE s.dish_id=?1 AND s.optional = 0
			""", dishId) {
			if !r[3].isNull && depth < 2 {
				let sub = need(r.i(3), depth: depth + 1).filter { !$0.hasPrefix("@") }
				out.insert("@" + r.s(2) + "=" + sub.joined(separator: ","))
			} else if !r[0].isNull && pantry(r.s(1), r.s(0)) { out.insert(r.s(0)) }
		}
		let n = out.sorted()
		if depth == 0 { lock.lock(); needs[dishId] = n; lock.unlock() }
		return n
	}
	/// a recipe's fresh ingredients: the shopping list
	static func fresh(_ dishId: Int) -> [String] {
		var out: [String] = []
		for r in db.rows("""
			SELECT DISTINCT coalesce(p.name, i.name) AS name, coalesce(p.kind, i.kind) AS kind FROM step s JOIN ingredient i USING(ingredient_id)
			LEFT JOIN ingredient p ON p.ingredient_id = i.parent_id WHERE s.dish_id=?1 AND s.optional = 0
			""", dishId) where !pantry(r.s(1), r.s(0)) && r.s(1) != "salt" && r.s(0).range(of: "^(hot )?water\\b", options: [.regularExpression, .caseInsensitive]) == nil {
			out.append(r.s(0))
		}
		return out
	}
	/// ground spice -> the whole spice it's ground from (cb_ground_from): having the whole covers it
	static let groundFrom: [String: String] = Dictionary(db.rows("SELECT i.name, w.name FROM ingredient i JOIN ingredient w ON w.ingredient_id = i.ground_from_id").map { ($0.s(0), $0.s(1)) }, uniquingKeysWith: { a, _ in a })
}
