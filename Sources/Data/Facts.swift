import Foundation
import SwiftUI

/// The dish page's facts panel and the recipe it changes: a port of cookbooks/js/dish_facts.js.
///   portion weight = estimated cooked weight (listed grams, dry pulses and rice x2.5) / portions
///   f scales every ingredient (the whole recipe), p the portion count; feeds = base * p
///   adj[so]  a row's own factor, set by a macro edit (spices and masala rows are never adjusted)
///   heat = Scoville of the cooked dish; fragrance = grams of spice per kg of cooked dish
///   diet  the chosen diet: rows that break it are swapped (the row's diet swaps) at the swap's ratio
/// A spice mixture has no panel: its serves box sets f, and its substitutes' "Use" swaps a row.
@MainActor
final class Facts: ObservableObject {
	let dish: Dish
	@Published private(set) var f = 1.0
	@Published private(set) var p = 1.0
	@Published private(set) var adj: [Int: Double] = [:]
	@Published private(set) var diet: String
	/// ingredient id -> the substitute picked with its "Use" button
	@Published private(set) var use: [Int: Dish.Swap] = [:]
	@Published var note = ""

	static let diets = ["omnivore", "pescatarian", "vegetarian", "vegan"]
	private static let allow = ["omnivore": 3, "pescatarian": 2, "vegetarian": 1, "vegan": 0]
	let baseDiet: String
	/// the diets the dish can be made for (dish_facts.js possible())
	private(set) var doable: [String: Bool] = [:]
	private let known: Set<Int>

	init(dish: Dish) {
		self.dish = dish
		let maxRank = dish.nut.reduce(0) { max($0, Dish.rank($1.diet)) }
		baseDiet = ["vegan", "vegetarian", "pescatarian", "omnivore"][maxRank]
		diet = baseDiet
		known = Set(dish.nut.map(\.so))
		for r in dish.nut { adj[r.so] = 1 }
		for d in Self.diets { doable[d] = possible(d) }
	}

	// MARK: swaps

	private func autoSwap(_ r: Dish.NutRow, _ d: String) -> Dish.Swap? {
		r.swaps[d] ?? (d == "pescatarian" ? r.swaps["vegetarian"] : nil) ?? (d == "vegetarian" ? r.swaps["vegan"] : nil)
	}
	enum RowSwap { case none, swap(Dish.Swap), missing }
	private func swapOf(_ r: Dish.NutRow) -> RowSwap {
		if let i = r.iid, let u = use[i] { return .swap(u) }
		if Dish.rank(r.diet) <= Self.allow[diet]! { return .none }
		return autoSwap(r, diet).map { .swap($0) } ?? .missing
	}
	private func vegChoices(_ iid: Int?) -> [Store.Sub] { dish.vegSwaps.first { $0.iid == iid }?.subs ?? [] }
	private func possible(_ d: String) -> Bool {
		if d == "vegan" {
			let dairy = Set(dish.nut.filter { $0.diet == "dairy" }.map { $0.iid.map(String.init) ?? "so\($0.so)" })
			if dairy.count > 2 { return false }
		}
		return dish.nut.allSatisfy { r in
			Dish.rank(r.diet) <= Self.allow[d]! || autoSwap(r, d) != nil || vegChoices(r.iid).contains { Dish.rank($0.diet) <= Self.allow[d]! }
		}
	}
	/// a substitute choice the chosen diet allows
	func fits(_ s: Store.Sub) -> Bool { Dish.rank(s.diet) <= Self.allow[diet]! }

	/// what a recipe row shows now: nil = the book's ingredient
	func swap(for step: Dish.Step) -> Dish.Swap? {
		if let i = step.iid, let u = use[i] { return u }
		guard let r = dish.nut.first(where: { $0.so == step.so }), case .swap(let w) = swapOf(r) else { return nil }
		return w
	}
	/// the grams a row shows now
	func grams(_ step: Dish.Step, _ g: Double) -> Double {
		if let r = dish.nut.first(where: { $0.so == step.so }) { return g * f * (adj[r.so] ?? 1) * ratio(r) }
		if let i = step.iid, let u = use[i] { return g * f * u.ratio }
		return g * f
	}
	private func ratio(_ r: Dish.NutRow) -> Double { if case .swap(let w) = swapOf(r) { return w.ratio }; return 1 }
	private func gramsOf(_ r: Dish.NutRow) -> Double { r.g * f * (adj[r.so] ?? 1) * ratio(r) }
	private func per(_ r: Dish.NutRow) -> (kc: Double, fa: Double, ca: Double, pr: Double) {
		if case .swap(let w) = swapOf(r), let kc = w.kc { return (kc, w.fa, w.ca, w.pr) }
		return (r.kc, r.fa, r.ca, r.pr)
	}

	// MARK: totals

	struct Totals { var kcal = 0.0, fat = 0.0, carb = 0.0, protein = 0.0, g = 0.0, gy = 0.0, shu = 0.0, sp = 0.0; var macro: Double { fat + carb + protein } }
	var totals: Totals {
		var t = Totals()
		for r in dish.nut {
			let g = gramsOf(r), n = per(r)
			t.g += g; t.gy += g * r.y; t.kcal += g * n.kc; t.fat += g * n.fa * 9; t.carb += g * n.ca * 4; t.protein += g * n.pr * 4
			t.shu += g * r.shu; t.sp += g * r.spice
		}
		return t
	}
	var portions: Double { dish.feedsSide * p }
	var shu: Double { let t = totals; return t.gy > 0 ? t.shu / t.gy : 0 }
	var gkg: Double { let t = totals; return t.gy > 0 ? 1000 * t.sp / t.gy : 0 }
	var heatLevel: Int { let s = shu; return s < 25 ? 0 : s < 100 ? 1 : s < 300 ? 2 : s < 600 ? 3 : s < 1200 ? 4 : 5 }
	var fragLevel: Int { let g = gkg; return g < 4 ? 0 : g < 10 ? 1 : g < 22 ? 2 : 3 }
	/// the rows that break the chosen diet with no swap
	var missing: [Dish.Step] {
		dish.nut.filter { if case .missing = swapOf($0) { return true }; return false }.compactMap { r in dish.steps.first { $0.so == r.so } }
	}
	var changed: Bool {
		f != 1 || p != 1 || diet != baseDiet || !use.isEmpty || adj.values.contains { abs($0 - 1) > 1e-6 }
	}
	/// the diet pills: the book's diet and each stricter one the dish can be made for
	var dietPills: [String] { Array(Self.diets[Self.diets.firstIndex(of: baseDiet)!...]).filter { $0 == baseDiet || doable[$0] == true } }
	/// the meat swaps (Make it vegetarian / vegan) show once a diet of Vegetarian or stricter is picked
	var showVegSwaps: Bool { diet != baseDiet && Self.allow[diet]! <= 1 }
	/// the swaps a diet made on its own, listed under the pills (Pescatarian's, and meats with no choice left)
	var autoSwaps: [(from: String, swap: Dish.Swap)] {
		guard diet != baseDiet else { return [] }
		var out: [(String, Dish.Swap)] = [], seen = Set<String>()
		for r in dish.nut {
			guard case .swap(let w) = swapOf(r), w.fromSub == nil else { continue }
			if showVegSwaps && !(Dish.rank(r.diet) >= 2 && !vegChoices(r.iid).contains(where: fits)) { continue }
			let from = dish.steps.first { $0.so == r.so }?.label.en ?? ""
			if seen.insert(from + "|" + w.name).inserted { out.append((from, w)) }
		}
		return out
	}

	// MARK: changes

	func setDiet(_ d: String) {
		diet = d
		// a choice in use that the new diet forbids (paneer, picked under Vegetarian, then Vegan) is dropped
		use = use.filter { _, w in subDiet(w).map { Dish.rank($0) <= Self.allow[d]! } ?? true }
	}
	private func subDiet(_ w: Dish.Swap) -> String? {
		guard let id = w.fromSub else { return nil }
		for v in dish.vegSwaps { if let s = v.subs.first(where: { $0.id == id }) { return s.diet } }
		for v in dish.subsFor { if let s = v.subs.first(where: { $0.id == id }) { return s.diet } }
		return nil
	}
	/// "Use" a substitute (or "Undo" it)
	func toggleUse(_ s: Store.Sub) {
		if use[s.iid]?.fromSub == s.id { use.removeValue(forKey: s.iid); return }
		use[s.iid] = Dish.Swap(name: T(s.en), ratio: s.ratio, kc: s.kc, fa: s.fa, ca: s.ca, pr: s.pr, tip: T(s.tip), link: s.link, pic: s.pic, fromSub: s.id)
	}
	func inUse(_ s: Store.Sub) -> Bool { use[s.iid]?.fromSub == s.id }
	func reset() { note = ""; f = 1; p = 1; diet = baseDiet; use = [:]; for k in adj.keys { adj[k] = 1 } }
	/// a spice mixture's serves box
	func setServes(_ n: Int, base: Int) { f = Double(n) / Double(base) }

	/// an edited number (dish_facts.js apply): side = portions, pside = portion weight, kcal per
	/// portion, a macro's kcal per portion, or its pct of the macro calories
	func apply(_ k: String, _ v: Double) {
		let macroKeys = ["fat", "carb", "protein", "fatpct", "carbpct", "proteinpct"]
		guard v >= 0, v > 0 || macroKeys.contains(k) else { return }
		note = ""
		let t = totals, portions = self.portions
		switch k {
		case "side": let r = v / portions; if r > 0 { f *= r; p *= r }
		case "kcal": if t.kcal > 0 { f *= v * portions / t.kcal }
		case "pside": if t.gy > 0 { f *= v * portions / t.gy }
		default:
			let m = k.replacingOccurrences(of: "pct", with: "")
			let target = k == m ? v * portions : min(95, v) / 100 * t.macro
			let got = setMacro(m, target)
			if abs(got - target) > max(5, 0.05 * target) {
				note = T("That's as far as the recipe can go and still be this dish: {name} {n} kcal per portion.", ["name": T(["fat": "Fat", "carb": "Carbs", "protein": "Protein"][m] ?? m), "n": Int((got / portions).rounded())])
			}
		}
	}
	private func macro(_ t: Totals, _ m: String) -> Double { m == "fat" ? t.fat : m == "carb" ? t.carb : t.protein }
	private func dom(_ r: Dish.NutRow) -> String { let n = per(r), fa = n.fa * 9, c = n.ca * 4, p = n.pr * 4; return fa >= c && fa >= p ? "fat" : c >= p ? "carb" : "protein" }
	private func rowMacro(_ r: Dish.NutRow, _ m: String) -> Double { let n = per(r), g = gramsOf(r); return g * (m == "fat" ? n.fa * 9 : m == "carb" ? n.ca * 4 : n.pr * 4) }
	private func bound(_ r: Dish.NutRow, _ x: Double) { adj[r.so] = max(0.25, min(4, (adj[r.so] ?? 1) * x)) }
	/// set macro m's calories (whole dish) to target, keeping total calories (dish_facts.js setMacro)
	private func setMacro(_ m: String, _ target: Double) -> Double {
		let k0 = totals.kcal
		for _ in 0..<8 {
			let mine = dish.nut.filter { $0.adj && dom($0) == m && rowMacro($0, m) > 0 }
			let a = mine.reduce(0) { $0 + rowMacro($1, m) }, cur = macro(totals, m)
			if a <= 0 { break }
			let x = max(0, (target - (cur - a)) / a)
			for r in mine { bound(r, x) }
			let others = dish.nut.filter { $0.adj && dom($0) != m && gramsOf($0) * per($0).kc > 0 }
			let ko = others.reduce(0) { $0 + gramsOf($1) * per($1).kc }, k = totals.kcal
			if ko > 0 { let b = max(0, (k0 - (k - ko)) / ko); for r in others { bound(r, b) } }
			if abs(macro(totals, m) - target) < 1 { break }
		}
		return macro(totals, m)
	}

	// MARK: the method follows the swaps (cookbooks.tcl cookjs cbMethodSwap)

	/// a method step with each swapped ingredient renamed (bold) and the grams before it scaled
	func methodText(_ m: Dish.MethodStep) -> AttributedString {
		var text = m.text
		var marks: [String] = []
		let gen = ["powder", "paste", "seed", "seeds", "leaf", "leaves", "juice", "sauce", "stock", "water", "flour", "masala"]
		for s in dish.steps where m.sos.contains(s.so) {
			guard let w = swap(for: s) else { continue }
			let from = s.label.en
			func forms(_ n: String) -> [String] { let n = n.lowercased(); return [n, n + "s", n + "es", n.replacingOccurrences(of: "y$", with: "ies", options: .regularExpression)] }
			let head = from.lowercased().split(separator: " ").last.map(String.init) ?? ""
			var tries = [forms(from)]
			if head.count >= 4 && !gen.contains(head) && head != from.lowercased() { tries.append(forms(head)) }
			for f in tries {
				let alt = f.map(NSRegularExpression.escapedPattern(for:)).sorted { $0.count > $1.count }.joined(separator: "|")
				guard let re = try? NSRegularExpression(pattern: "(?:(\\d+(?:\\.\\d+)?)(\\s*g\\s+(?:[\\w-]+\\s+){0,3}?))?\\b(" + alt + ")\\b", options: .caseInsensitive) else { continue }
				let ns = text as NSString
				let ms = re.matches(in: text, range: NSRange(location: 0, length: ns.length))
				if ms.isEmpty { continue }
				var out = "", pos = 0
				for x in ms {
					out += ns.substring(with: NSRange(location: pos, length: x.range.location - pos))
					if x.range(at: 1).location != NSNotFound, let n = Double(ns.substring(with: x.range(at: 1))) {
						out += Store.g(n * w.ratio) + ns.substring(with: x.range(at: 2))
					}
					let token = "\u{1}\(marks.count)\u{2}"
					marks.append(w.name.lowercased())
					out += token
					pos = x.range.location + x.range.length
				}
				out += ns.substring(from: pos)
				text = out
				break
			}
		}
		var a = AttributedString()
		var rest = Substring(text)
		while let r = rest.range(of: "\u{1}") {
			a += AttributedString(String(rest[..<r.lowerBound]))
			let after = rest[r.upperBound...]
			guard let e = after.range(of: "\u{2}"), let i = Int(after[..<e.lowerBound]) else { rest = after; continue }
			var b = AttributedString(marks[i]); b.inlinePresentationIntent = .stronglyEmphasized; b.foregroundColor = Theme.acc
			a += b
			rest = after[e.upperBound...]
		}
		a += AttributedString(String(rest))
		return a
	}
	/// does a method step carry a swap now
	func methodSwapped(_ m: Dish.MethodStep) -> Bool { dish.steps.contains { m.sos.contains($0.so) && swap(for: $0) != nil } }
}
