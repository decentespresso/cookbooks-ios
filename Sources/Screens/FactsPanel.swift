import SwiftUI

/// #dfacts (dish_facts.js): feeds and portion weight, calories and macros per portion, heat and
/// fragrance, the diet pills, and "Back to the book's recipe". Each number can be typed over: the
/// recipe follows (scaled whole, or a macro's ingredients moved, keeping the calories).
struct FactsPanel: View {
	@ObservedObject var facts: Facts
	@State private var editing: String?
	@State private var text = ""
	@FocusState private var focus: Bool
	private static let heatNames = ["Not hot", "Mild", "Medium", "Hot", "Very hot", "Fiery"]
	private static let fragNames = ["Gentle", "Fragrant", "Aromatic", "Intensely aromatic"]
	private static let dietNames = ["omnivore": "Meat", "pescatarian": "Fish", "vegetarian": "Dairy", "vegan": "Vegan"]
	var body: some View {
		let t = facts.totals, portions = facts.portions
		let pp = { (x: Double) in Int((x / portions).rounded()) }
		let pct = { (x: Double) in t.macro > 0 ? Int((100 * x / t.macro).rounded()) : 0 }
		VStack(alignment: .leading, spacing: 14) {
			HStack(spacing: 22) {
				HStack(spacing: 8) { key(T("Feeds")); num("side", Int((facts.dish.feedsSide * facts.p).rounded())) }
				HStack(spacing: 8) { key(T("Portion")); num("pside", t.gy > 0 ? Int((t.gy / portions).rounded()) : 0, " g") }
			}
			Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 10) {
				GridRow {
					cell {
						key(T("Calories"))
						HStack(alignment: .firstTextBaseline, spacing: 3) { num("kcal", pp(t.kcal)); small("kcal") }
						small(T("Total: {n} kcal", ["n": Int(t.kcal.rounded())]))
					}
					macro("fat", T("Fat"), pp(t.fat), pct(t.fat))
				}
				GridRow {
					macro("carb", T("Carbs"), pp(t.carb), pct(t.carb))
					macro("protein", T("Protein"), pp(t.protein), pct(t.protein))
				}
				GridRow {
					cell {
						key(T("Heat"))
						HStack(spacing: 6) { dots(5, facts.heatLevel); Text(T(Self.heatNames[facts.heatLevel])).font(Theme.sans(14, .semibold)) }
						small(T("about {n} Scoville", ["n": Store.num(facts.shu.rounded())]))
					}
					cell {
						key(T("Fragrance"))
						HStack(spacing: 6) { dots(3, facts.fragLevel); Text(T(Self.fragNames[facts.fragLevel])).font(Theme.sans(14, .semibold)).lineLimit(2) }
						small("\(Store.g(facts.gkg)) " + T("g of spice per kg"))
					}
				}
			}
			VStack(alignment: .leading, spacing: 8) {
				key(T("This dish is"))
				FlowLayout(spacing: 6, lineSpacing: 6) {
					ForEach(Array(facts.dietPills.enumerated()), id: \.element) { i, d in
						HStack(spacing: 6) {
							if i > 0 { Text("→").font(Theme.mono(12)).foregroundStyle(Theme.faint) }
							Button { facts.setDiet(d) } label: {
								Text(T(Self.dietNames[d] ?? d)).font(Theme.mono(12)).foregroundStyle(facts.diet == d ? Theme.paper : Theme.soft)
									.padding(.horizontal, 11).padding(.vertical, 5)
									.background(facts.diet == d ? Theme.ink : Color.clear, in: Capsule())
									.overlay(Capsule().stroke(Theme.line2))
							}.buttonStyle(.plain)
						}
					}
				}
				let missing = facts.missing
				if !missing.isEmpty {
					Text(missing.map { T("no swap for {name}", ["name": $0.label.en]) }.joined(separator: "; ")).font(Theme.sans(12.5)).foregroundStyle(Theme.acc)
				}
			}
			if !facts.note.isEmpty { Text(facts.note).font(Theme.sans(12.5)).foregroundStyle(Theme.acc).fixedSize(horizontal: false, vertical: true) }
			if facts.changed {
				Button { editing = nil; facts.reset() } label: {
					Text(T("Back to the book's recipe")).font(Theme.mono(12)).foregroundStyle(Theme.acc).underline()
				}.buttonStyle(.plain)
			}
		}
		.padding(16)
		.background(Theme.panel, in: RoundedRectangle(cornerRadius: 14))
		.overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.line))
	}
	private func key(_ s: String) -> some View { Text(s.uppercased()).font(Theme.mono(10.9)).kerning(0.5).foregroundStyle(Theme.faint) }
	private func small(_ s: String) -> some View { Text(s).font(Theme.mono(11)).foregroundStyle(Theme.faint) }
	private func cell<C: View>(@ViewBuilder _ c: () -> C) -> some View {
		VStack(alignment: .leading, spacing: 4) { c() }
			.padding(10).frame(maxWidth: .infinity, alignment: .topLeading)
			.background(Theme.paper, in: RoundedRectangle(cornerRadius: 10))
			.overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.line))
	}
	private func macro(_ k: String, _ label: String, _ kcal: Int, _ pct: Int) -> some View {
		cell {
			key(label)
			HStack(alignment: .firstTextBaseline, spacing: 3) { num(k, kcal); small("kcal") }
			num(k + "pct", pct, "%")
		}
	}
	private func dots(_ n: Int, _ on: Int) -> some View {
		HStack(spacing: 3) { ForEach(1...n, id: \.self) { i in Circle().fill(i <= on ? Theme.acc : Theme.line2).frame(width: 8, height: 8) } }
	}
	/// a number you can tap and type over (dish_facts.js num / commit)
	@ViewBuilder private func num(_ k: String, _ v: Int, _ unit: String = "") -> some View {
		if editing == k {
			HStack(spacing: 2) {
				TextField("", text: $text).keyboardType(.numberPad).focused($focus)
					.font(Theme.mono(17, .semibold)).frame(width: 64)
					.padding(.horizontal, 4).background(Theme.paper).overlay(RoundedRectangle(cornerRadius: 5).stroke(Theme.acc))
					.onSubmit { commit(k) }
				if !unit.isEmpty { Text(unit.trimmingCharacters(in: .whitespaces)).font(Theme.mono(13)).foregroundStyle(Theme.soft) }
				Button { commit(k) } label: { Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.acc) }.buttonStyle(.plain)
			}
			.onChange(of: focus) { _, f in if !f && editing == k { commit(k) } }
		} else {
			Button { text = String(v); editing = k; DispatchQueue.main.async { focus = true } } label: {
				Text("\(v)\(unit)").font(Theme.mono(17, .semibold)).foregroundStyle(Theme.ink)
					.overlay(alignment: .bottom) { Rectangle().fill(Theme.line2).frame(height: 1).offset(y: 2) }
			}.buttonStyle(.plain)
		}
	}
	private func commit(_ k: String) {
		guard editing == k else { return }
		editing = nil
		if let v = Double(text.replacingOccurrences(of: ",", with: ".")) { facts.apply(k, v) }
	}
}
