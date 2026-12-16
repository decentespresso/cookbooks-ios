import Foundation

/// One recipe, as the website's dish page (lib/cookbooks.tcl cb_dish): its masalas (each a card of
/// weighed spices), everything else, Decent's method (each step naming the rows it mentions), the
/// substitutes and meat swaps, similar dishes, the book's other versions, and the facts panel's
/// numbers (cb_nut_json).
struct Dish {
	let id: Int
	let name, subtitle, chapter, kind, origin, prepTime, cookTime, serves, makes, description, book: String
	let heat: Int
	let veg: Bool
	let page: Int?
	let photo: Picture?
	let steps: [Step]
	let masalas: [Masala]
	/// the rows on no masala card
	let others: [Step]
	let method: [MethodStep]
	let versions: [(name: String, sub: String, page: Int)]
	let similar: [Similar]
	/// "Make it vegan" (or vegetarian): each meat's swaps
	let vegan: Bool
	let vegSwaps: [VegSwap]
	/// "Don't have something?": each ingredient with substitutes
	let subsFor: [(iid: Int, name: String, pic: Picture?, subs: [Store.Sub])]
	let nut: [NutRow]
	let feedsMain: Double, feedsSide: Double

	var dk: String { Section.dk(name) }
	var isDish: Bool { kind == "dish" }
	var source: Section.Source { Section.source(book) }
	/// the serves box of a spice mixture (a dish has the facts panel instead)
	var servesBase: Int? {
		guard !serves.isEmpty, let n = Int(serves.prefix { $0.isNumber }), n > 0 else { return nil }
		return n
	}

	struct Step: Identifiable, Hashable {
		let so: Int
		let iid: Int?
		let stage: String
		let masalaNo: Int?
		let ing: String
		let indian: String
		let pic: Picture?
		let kind: String
		let grams: Double?
		let gmax: Double?
		let estimate: Bool
		let qty: Double?
		let qmax: Double?
		let unit: String
		let prep: String
		let uses: String
		let gslug: String
		let gterm: String
		var id: Int { so }
		var label: (en: String, indian: String?) { Store.label(ing.isEmpty ? uses : ing, ing.isEmpty ? "" : indian) }
		var bookQty: String { Store.bookQty(qty, qmax, unit, ing.isEmpty ? uses : ing) }
	}
	struct Masala: Identifiable {
		let no: Int
		let name, when, finish: String
		let rows: [Step]
		let total: Double
		/// the method steps (1-based) it is made for
		let forSteps: [Int]
		var id: Int { no }
	}
	struct MethodStep: Identifiable {
		let n: Int
		let text: String
		/// the recipe rows (step sortorders) it mentions
		let sos: Set<Int>
		var id: Int { n }
	}
	struct Similar: Identifiable {
		let name, sub, same, different, taste: String
		let pic: Picture?
		var id: String { name }
	}
	struct VegSwap: Identifiable {
		let iid: Int
		let name: String
		/// the choices, each with "Use"; or the diet's own swap (no button)
		let subs: [Store.Sub]
		let auto: Swap?
		var id: Int { iid }
	}

	/// a row of the facts panel (cb_nut_json): per gram nutrition, heat, spice share, diet, diet swaps
	struct NutRow {
		let so: Int
		let iid: Int?
		let y: Double
		let adj: Bool
		let masala: Bool
		let g: Double
		let kc, fa, ca, pr, shu, spice: Double
		let diet: String
		let swaps: [String: Swap]
	}
	/// what a row becomes: a diet's swap (diet_swap) or a substitute picked with "Use"
	struct Swap: Hashable {
		let name: String
		let ratio: Double
		let kc: Double?
		let fa, ca, pr: Double
		let tip: String
		let link: String?
		let pic: Picture?
		/// the substitute whose "Use" picked it (nil for a diet's own swap)
		var fromSub: String? = nil
	}

	// MARK: loading

	static func load(_ name: String) -> Dish? {
		let db = Store.db
		guard let id = Store.dishId(name),
			  let d = db.rows("SELECT subtitle, chapter, kind, origin, prep_time, cook_time, serves, makes, book_heat, veg, page, description, image, book, feeds_main, feeds_side FROM dish WHERE dish_id=?1", id).first
		else { return nil }
		let steps = db.rows("""
			SELECT s.sortorder, s.ingredient_id, s.stage, s.masala_no, i.name, i.indian, i.image, i.kind, s.grams, s.grams_max, s.estimate,
			s.qty, s.qty_max, s.unit, s.prep, u.name, gl.slug, gl.term FROM step s LEFT JOIN ingredient i USING(ingredient_id)
			LEFT JOIN glossary gl ON gl.glossary_id = s.glossary_id
			LEFT JOIN dish u ON u.dish_id=s.uses_dish WHERE s.dish_id=?1 ORDER BY s.sortorder
			""", id).map { r in
			Step(so: r.i(0), iid: r[1].isNull ? nil : r.i(1), stage: r.s(2), masalaNo: r[3].isNull ? nil : r.i(3), ing: r.s(4), indian: r.s(5), pic: Picture(r.s(6)),
				kind: r.s(7), grams: r.d(8), gmax: r.d(9), estimate: r.i(10) != 0, qty: r.d(11), qmax: r.d(12), unit: r.s(13), prep: r.s(14), uses: r.s(15),
				gslug: r.s(16), gterm: r.s(17))
		}
		var masalas: [Masala] = []
		for m in db.rows("SELECT masala_no, name, coalesce(when_text,''), coalesce(finish,'') FROM masala WHERE dish_id=?1 ORDER BY masala_no", id) {
			let rows = steps.filter { $0.stage == "masala" && $0.masalaNo == m.i(0) }
			let when = m.s(2)
			var forSteps: [Int] = []
			if let r = when.range(of: "steps?\\s[\\d ,and&]+", options: [.regularExpression, .caseInsensitive]) {
				forSteps = when[r].split { !$0.isNumber }.compactMap { Int($0) }
			}
			masalas.append(Masala(no: m.i(0), name: m.s(1), when: Store.cap(when), finish: m.s(3), rows: rows, total: rows.reduce(0) { $0 + ($1.grams ?? 0) }, forSteps: forSteps))
		}
		let mnos = Set(masalas.map(\.no))
		let others = steps.filter { !($0.stage == "masala" && $0.masalaNo.map { mnos.contains($0) } == true) }
		// each method step names the rows it mentions (cb_step_mentions)
		let names = steps.compactMap { s -> (Int, String)? in let n = s.ing.isEmpty ? s.uses : s.ing; return n.isEmpty ? nil : (s.so, n) }
		let method = db.rows("SELECT text FROM howto WHERE dish_id=?1 ORDER BY sortorder", id).enumerated().map { i, r in
			MethodStep(n: i + 1, text: r.s(0), sos: Set(names.filter { mentions(r.s(0), $0.1) }.map(\.0)))
		}
		let versions = db.rows("""
			SELECT DISTINCT d.name, coalesce(d.subtitle,''), d.page FROM dish_variant v JOIN dish_variant w USING(variant_group)
			JOIN dish d ON d.dish_id=w.dish_id WHERE v.dish_id=?1 AND w.dish_id<>?1 ORDER BY d.page
			""", id).map { (name: $0.s(0), sub: $0.s(1), page: $0.i(2)) }
		let similar = db.rows("""
			SELECT d.name, coalesce(d.subtitle,''), d.image, coalesce(x.similar,''), coalesce(x.different,''), coalesce(x.taste,'')
			FROM dish_similar x JOIN dish d ON d.dish_id = x.similar_id WHERE x.dish_id=?1 ORDER BY x.rank
			""", id).map { Similar(name: $0.s(0), sub: $0.s(1), same: $0.s(3), different: $0.s(4), taste: $0.s(5), pic: Picture($0.s(2))) }

		// "Make it vegan" when, with the meat swapped for plants, the rest is vegan too or has a vegan swap
		let ings = db.rows("""
			SELECT DISTINCT i.ingredient_id, i.name, coalesce(i.image, ''), coalesce(i.diet, 'plant'),
			(SELECT count(*) FROM substitute x WHERE x.ingredient_id = i.ingredient_id AND x.veg = 1),
			(SELECT count(*) FROM diet_swap w WHERE w.ingredient_id = i.ingredient_id AND w.diet = 'vegan')
			FROM step s JOIN ingredient i USING(ingredient_id) WHERE s.dish_id=?1 AND i.kind != 'salt' ORDER BY s.sortorder
			""", id)
		var vegan = true, nveg = 0, nfix = 0
		for r in ings {
			if r.i(4) > 0 { nveg += 1; if Store.subs(r.i(0), veg: true, plantOnly: true).isEmpty { vegan = false } }
			else if r.s(3) != "plant" { if r.i(5) > 0 { if r.s(3) == "dairy" { nfix += 1 } } else { vegan = false } }
		}
		if nfix > 2 { vegan = false }
		var vegSwaps: [VegSwap] = [], subsFor: [(Int, String, Picture?, [Store.Sub])] = [], seen = Set<Int>()
		for r in ings where !seen.contains(r.i(0)) {
			seen.insert(r.i(0))
			let iid = r.i(0), en = Store.cap(r.s(1))
			let vl = r.i(4) > 0 ? Store.subs(iid, veg: true, plantOnly: vegan) : []
			var auto: Swap? = nil
			if vl.isEmpty && vegan && nveg > 0 && r.s(3) != "plant" && r.i(5) > 0 { auto = dietSwaps(iid)["vegan"] }
			if !vl.isEmpty || auto != nil { vegSwaps.append(VegSwap(iid: iid, name: en, subs: vl, auto: auto)) }
			let sl = Store.subs(iid, veg: false)
			if !sl.isEmpty { subsFor.append((iid, en, Picture(r.s(2)), sl)) }
		}
		return Dish(id: id, name: name, subtitle: d.s(0), chapter: d.s(1), kind: d.s(2), origin: d.s(3), prepTime: d.s(4), cookTime: d.s(5),
			serves: d.s(6), makes: d.s(7), description: d.s(11), book: d.s(13), heat: d.i(8), veg: d.i(9) != 0, page: d[10].isNull ? nil : d.i(10),
			photo: Picture(d.s(12), thumb: false), steps: steps, masalas: masalas, others: others, method: method, versions: versions, similar: similar,
			vegan: vegan, vegSwaps: vegSwaps, subsFor: subsFor.map { (iid: $0.0, name: $0.1, pic: $0.2, subs: $0.3) },
			nut: d.s(2) == "dish" ? nutRows(id) : [], feedsMain: d.d(14) ?? 4, feedsSide: d.d(15) ?? 6)
	}

	/// does a method step mention this ingredient (cb_step_mentions): its name or plural, else its last
	/// word unless that word is too general to say which ingredient it is
	static func mentions(_ text: String, _ name: String) -> Bool {
		let t = text.lowercased()
		func forms(_ n: String) -> [String] {
			[n, n + "s", n + "es", n.replacingOccurrences(of: "y$", with: "ies", options: .regularExpression), n.replacingOccurrences(of: "f$", with: "ves", options: .regularExpression)]
		}
		func has(_ f: String) -> Bool { t.range(of: "\\b" + NSRegularExpression.escapedPattern(for: f) + "\\b", options: .regularExpression) != nil }
		for n in [name.lowercased(), Store.en(name).lowercased()] { for f in forms(n) where has(f) { return true } }
		let head = name.lowercased().split(separator: " ").last.map(String.init) ?? ""
		if head.count < 4 || ["powder", "paste", "seed", "seeds", "leaf", "leaves", "juice", "sauce", "stock", "water", "flour", "masala"].contains(head) { return false }
		return forms(head).contains(where: has)
	}

	// MARK: the facts panel's rows (cb_nut_json, cb_recipe_nut)

	private static let dietRank = ["plant": 0, "honey": 1, "egg": 1, "dairy": 1, "fish": 2, "meat": 3]
	static func rank(_ d: String) -> Int { dietRank[d] ?? 0 }

	/// a used recipe's totals per gram (the book's paneer, a garam masala)
	private static func recipeNut(_ dishId: Int, depth: Int = 0) -> (kc: Double, fa: Double, ca: Double, pr: Double, shu: Double, spice: Double, diet: String) {
		let db = Store.db
		var g = 0.0, kc = 0.0, fa = 0.0, ca = 0.0, pr = 0.0, shu = 0.0, sp = 0.0, diet = "plant"
		for r in db.rows("""
			SELECT s.grams, s.uses_dish, i.kind, i.kcal, i.fat, i.carb, i.protein, i.shu, i.diet, u.name
			FROM step s LEFT JOIN ingredient i USING(ingredient_id) LEFT JOIN dish u ON u.dish_id = s.uses_dish WHERE s.dish_id=?1
			""", dishId) {
			guard let grams = r.d(0) else { continue }
			var uses: Int? = r[1].isNull ? nil : r.i(1)
			var kind = r.s(2), kcal = r.d(3), fat = r.d(4) ?? 0, carb = r.d(5) ?? 0, prot = r.d(6) ?? 0, ishu = r.d(7), idiet = r.s(8)
			if uses != nil && kcal == nil, let j = db.rows("SELECT j.kind, j.kcal, j.fat, j.carb, j.protein, j.shu, j.diet FROM dish u JOIN ingredient j ON lower(j.name) = lower(u.name) WHERE u.dish_id=?1 AND j.kcal IS NOT NULL", uses!).first {
				kind = j.s(0); kcal = j.d(1); fat = j.d(2) ?? 0; carb = j.d(3) ?? 0; prot = j.d(4) ?? 0; ishu = j.d(5); idiet = j.s(6); uses = nil
			}
			if let u = uses, depth < 2 {
				let n = recipeNut(u, depth: depth + 1)
				kc += grams * n.kc; fa += grams * n.fa; ca += grams * n.ca; pr += grams * n.pr; shu += grams * n.shu; sp += grams * n.spice
				idiet = n.diet
			} else if let kcal {
				kc += grams * kcal / 100; fa += grams * fat / 100; ca += grams * carb / 100; pr += grams * prot / 100
				if let ishu { shu += grams * ishu }
				if kind == "spice" || kind == "spice blend" { sp += grams }
			}
			if !idiet.isEmpty && rank(idiet) > rank(diet) { diet = idiet }
			g += grams
		}
		guard g > 0 else { return (0, 0, 0, 0, 0, 0, "plant") }
		return (kc / g, fa / g, ca / g, pr / g, shu / g, sp / g, diet)
	}
	/// an ingredient's diet swaps (diet_swap): diet -> swap
	static func dietSwaps(_ iid: Int) -> [String: Swap] {
		var out: [String: Swap] = [:]
		for w in Store.db.rows("""
			SELECT w.diet, w.name, w.ratio, w.kcal, w.fat, w.carb, w.protein, coalesce(w.tip,''), j.name, coalesce(j.image, si.image)
			FROM diet_swap w LEFT JOIN swap_image si ON si.name = lower(w.name) LEFT JOIN ingredient j ON j.ingredient_id = si.ingredient_id
			WHERE w.ingredient_id=?1
			""", iid) {
			out[w.s(0)] = Swap(name: w.s(1), ratio: w.d(2) ?? 1, kc: (w.d(3) ?? 0) / 100, fa: (w.d(4) ?? 0) / 100, ca: (w.d(5) ?? 0) / 100, pr: (w.d(6) ?? 0) / 100,
				tip: w.s(7), link: w[8].isNull ? nil : w.s(8), pic: Picture(w.s(9)))
		}
		return out
	}
	static func nutRows(_ dishId: Int) -> [NutRow] {
		let db = Store.db
		var out: [NutRow] = []
		for r in db.rows("""
			SELECT s.sortorder, s.stage, s.grams, s.uses_dish, i.ingredient_id, i.name, i.kind, i.kcal, i.fat, i.carb, i.protein, i.shu, i.diet, u.name
			FROM step s LEFT JOIN ingredient i USING(ingredient_id) LEFT JOIN dish u ON u.dish_id = s.uses_dish WHERE s.dish_id=?1 ORDER BY s.sortorder
			""", dishId) {
			guard let grams = r.d(2) else { continue }
			var uses: Int? = r[3].isNull ? nil : r.i(3)
			var iid: Int? = r[4].isNull ? nil : r.i(4)
			var kind = r.s(6), kcal = r.d(7), fat = r.d(8) ?? 0, carb = r.d(9) ?? 0, prot = r.d(10) ?? 0, ishu = r.d(11), idiet = r.s(12)
			let iname = r.s(5), uname = r.s(13)
			if kcal == nil && uses == nil { continue }
			var spice = kind == "spice" || kind == "spice blend" ? 1.0 : 0
			// a used recipe that is also an ingredient (the book's paneer) counts as that ingredient
			if uses != nil && kcal == nil, let j = db.rows("SELECT ingredient_id, kind, kcal, fat, carb, protein, shu, diet FROM ingredient WHERE lower(name) = lower(?1) AND kcal IS NOT NULL", uname).first {
				iid = j.i(0); kind = j.s(1); kcal = j.d(2); fat = j.d(3) ?? 0; carb = j.d(4) ?? 0; prot = j.d(5) ?? 0; ishu = j.d(6); idiet = j.s(7); uses = nil
			}
			var kc: Double, fa: Double, ca: Double, pr: Double, sh: Double, dt: String
			if let u = uses {
				let n = recipeNut(u)
				(kc, fa, ca, pr, sh, spice, dt) = (n.kc, n.fa, n.ca, n.pr, n.shu, n.spice, n.diet)
				if iid == nil { let v = db.one("SELECT ingredient_id FROM ingredient WHERE lower(name) = lower(?1)", uname); iid = v.isNull ? nil : v.int }
			} else {
				(kc, fa, ca, pr, sh, dt) = ((kcal ?? 0) / 100, fat / 100, carb / 100, prot / 100, ishu ?? 0, idiet.isEmpty ? "plant" : idiet)
			}
			let y = ["legume", "grain"].contains(kind) && iname.range(of: "cooked|boiled|steamed|soaked", options: [.regularExpression, .caseInsensitive]) == nil ? 2.5 : 1
			let ak = kind.isEmpty ? db.one("SELECT kind FROM ingredient WHERE lower(name) = lower(?1)", uname).string : kind
			let adj = ["meat", "poultry", "fish", "seafood", "vegetable", "fruit", "legume", "grain", "flour", "dairy", "egg", "oil/fat", "nut/seed", "sweetener"].contains(ak)
			out.append(NutRow(so: r.i(0), iid: iid, y: y, adj: adj, masala: r.s(1) == "masala", g: grams, kc: kc, fa: fa, ca: ca, pr: pr, shu: sh, spice: spice,
				diet: dt, swaps: iid.map(dietSwaps) ?? [:]))
		}
		return out
	}

	// MARK: the scale

	/// the scale walk (cb_dish's mksteps): every line in the book's order; a line with grams is weighed,
	/// the rest (salt to taste, 2 green chillies) is "add, then Next"
	struct MakerStep: Identifiable {
		let n: Int
		let so: Int
		let label: String
		let labelPrep: String
		let qty: String
		let grams: Double
		let pic: Picture?
		let part: String
		var id: Int { n }
	}
	var makerSteps: [MakerStep] {
		let mnames = Dictionary(uniqueKeysWithValues: masalas.map { ($0.no, $0.name) })
		var out: [MakerStep] = []
		for s in steps {
			let ing = s.ing.isEmpty ? s.uses : s.ing
			if ing.isEmpty { continue }
			let lbl = Store.labelText(ing, s.ing.isEmpty ? "" : s.indian)
			let g = s.grams ?? 0
			var qty = ["g", "kg"].contains(s.unit) ? "" : s.bookQty
			if g <= 0 && qty.isEmpty { qty = T("to taste") }
			let part: String
			switch s.stage {
			case "masala": part = s.masalaNo.flatMap { mnames[$0] } ?? T(s.kind)
			case "marinade": part = T("Marinade")
			case "garnish": part = T("Garnish")
			default: part = T(s.kind)
			}
			out.append(MakerStep(n: out.count, so: s.so, label: lbl, labelPrep: s.prep.isEmpty ? lbl : "\(lbl), \(T(s.prep))", qty: qty, grams: g, pic: s.pic, part: part))
		}
		return out
	}
}
