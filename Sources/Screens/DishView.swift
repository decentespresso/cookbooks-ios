import SwiftUI

/// /cookbooks/indian/dishes/<name> (cb_dish): title, Like / Made, facts, the facts panel (a dish) or
/// serves box (a spice mixture), the masala cards, everything else, the method with "Make on scale" and
/// "Make this", the meat swaps and substitutes, similar dishes, other versions and the book's credit.
struct DishView: View {
	let name: String
	@State private var dish: Dish?
	var body: some View {
		Group {
			if let dish { DishPage(dish: dish) } else { Color.clear }
		}
		.background(Theme.paper)
		.task { if dish == nil { dish = await Task.detached { Dish.load(name) }.value } }
	}
}

private struct DishPage: View {
	let dish: Dish
	@StateObject private var facts: Facts
	@ObservedObject private var member = Member.shared
	@ObservedObject private var account = Account.shared
	@State private var cooking = false
	@State private var making = false
	@State private var serves: Int
	init(dish: Dish) {
		self.dish = dish
		_facts = StateObject(wrappedValue: Facts(dish: dish))
		_serves = State(initialValue: dish.servesBase ?? 1)
	}
	var body: some View {
		PageScroll {
			Crumb(items: [(T(Section.title), .home), dish.isDish ? (T("Dishes"), .dishes) : (T("Spice mixtures"), .blends), (T(dish.name), nil)]).padding(.top, 10)
			VW { vw in
				if Theme.narrow(vw) {
					VStack(alignment: .leading, spacing: 0) {
						titleBlock(mini: true)
						intro
						if dish.isDish { FactsPanel(facts: facts).padding(.top, 22) }
						ingredients
						method.padding(.top, 34)
						extras
						versions
					}
				} else {
					HStack(alignment: .top, spacing: min(56, max(28, vw * 0.04))) {
						VStack(alignment: .leading, spacing: 0) {
							titleBlock(mini: false)
							intro
							ingredients
							extras
						}
						.frame(maxWidth: .infinity, alignment: .leading)
						VStack(alignment: .leading, spacing: 0) {
							photo
							if dish.isDish { FactsPanel(facts: facts).padding(.top, 20) }
							method.padding(.top, 30)
							versions
						}
						.frame(width: min(440, max(320, vw * 0.36)))
					}
				}
			}
			credit.padding(.top, 40)
		}
		.fullScreenCover(isPresented: $cooking) { CookView(dish: dish, facts: facts) }
		.navigationDestination(isPresented: $making) { MakerView(dish: dish, facts: facts) }
		.onChange(of: serves) { _, n in if let b = dish.servesBase { facts.setServes(n, base: b) } }
	}

	// MARK: head

	@ViewBuilder private func titleBlock(mini: Bool) -> some View {
		HStack(alignment: .center, spacing: 14) {
			if mini, let p = dish.photo {
				Pic(pic: p).frame(width: 92, height: 92).clipShape(RoundedRectangle(cornerRadius: 10))
			}
			VStack(alignment: .leading, spacing: 6) {
				H1(T(dish.name))
				HStack(alignment: .center, spacing: 12) {
					if !dish.subtitle.isEmpty && dish.subtitle.lowercased() != dish.name.lowercased() {
						Text(T(dish.subtitle)).font(Theme.sans(17.6)).foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true)
					}
					Spacer(minLength: 0)
					if account.signedIn { marks }
				}
			}
		}
		.padding(.top, 4)
	}
	/// .rmarks: Like and Made
	/// side by side when they fit, else one under the other (a phone: John, 2026-12-18); a label never wraps
	private var marks: some View {
		ViewThatFits(in: .horizontal) {
			HStack(spacing: 8) { markButtons }
			VStack(alignment: .leading, spacing: 8) { markButtons }
		}
	}
	@ViewBuilder private var markButtons: some View {
		markButton(T("Like"), icon: member.isLiked(dish.dk) ? "heart.fill" : "heart", on: member.isLiked(dish.dk)) { member.toggleLiked(dish.dk) }
		markButton(T("Made"), icon: "checkmark", on: member.isMade(dish.dk)) { member.toggleMade(dish.dk) }
	}
	private func markButton(_ label: String, icon: String, on: Bool, _ act: @escaping () -> Void) -> some View {
		Button(action: act) {
			HStack(spacing: 6) { Image(systemName: icon).font(.system(size: 12, weight: .bold)); Text(label).lineLimit(1).fixedSize() }
				.font(Theme.sans(13.5, .medium)).foregroundStyle(on ? .white : Theme.soft)
				.padding(.horizontal, 11).padding(.vertical, 6)
				.background(on ? Theme.acc : Color.clear, in: Capsule())
				.overlay(Capsule().stroke(on ? Theme.acc : Theme.line2))
		}.buttonStyle(.plain)
		.accessibilityAddTraits(on ? .isSelected : [])
	}
	/// .facts: veg mark, heat, origin, prep, cook, makes; the description; a spice mixture's serves box
	private var intro: some View {
		VStack(alignment: .leading, spacing: 0) {
			FlowLayout(spacing: 16, lineSpacing: 6) {
				HStack(spacing: 6) { VegMark(veg: dish.veg); Text(T(dish.veg ? "Vegetarian" : "Non-vegetarian")) }
				if dish.heat > 0 {
					HStack(spacing: 1) {
						ForEach(0..<3, id: \.self) { i in Text("●").foregroundStyle(i < min(dish.heat, 3) ? Theme.acc : Theme.line2) }
					}.accessibilityLabel(T("Heat {n} of 3", ["n": dish.heat]))
				}
				fact(T("Origin"), dish.origin)
				fact(T("Prep"), dish.prepTime)
				fact(T("Cook"), dish.cookTime)
				fact(T("Makes"), dish.makes)
			}
			.font(Theme.mono(12.5)).foregroundStyle(Theme.soft)
			.padding(.top, 16)
			if !dish.description.isEmpty {
				Text(T(dish.description)).font(Theme.sans(17)).foregroundStyle(Theme.ink).lineSpacing(4)
					.padding(.top, 16).fixedSize(horizontal: false, vertical: true)
			}
			if !dish.isDish, let base = dish.servesBase {
				HStack(spacing: 10) {
					Text(T("Serves")).font(Theme.mono(12.5)).foregroundStyle(Theme.soft)
					Stepper(value: $serves, in: 1...40) { Text("\(serves)").font(Theme.mono(16, .semibold)).foregroundStyle(Theme.ink) }.fixedSize()
					Text(T("(the book: {n})", ["n": dish.serves])).font(Theme.mono(12.5)).foregroundStyle(Theme.faint)
				}
				.padding(.top, 18)
				.id(base)
			}
		}
	}
	@ViewBuilder private func fact(_ k: String, _ v: String) -> some View {
		if !v.isEmpty { (Text(k + " ") + Text(T(v)).fontWeight(.semibold).foregroundColor(Theme.ink)) }
	}
	@ViewBuilder private var photo: some View {
		if let p = dish.photo {
			Pic(pic: p).aspectRatio(1, contentMode: .fit).clipShape(RoundedRectangle(cornerRadius: 14))
				.accessibilityLabel("\(dish.name) (\(dish.subtitle))")
		} else if dish.isDish {
			Text(T("Photo of the dish to come")).font(Theme.mono(12)).foregroundStyle(Theme.faint)
				.frame(maxWidth: .infinity).aspectRatio(1.4, contentMode: .fit)
				.background(Theme.panel, in: RoundedRectangle(cornerRadius: 14))
		}
	}

	// MARK: ingredients

	private var ingredients: some View {
		// one list in the method's order: each spice-mix card where the method first uses it, the other rows between
		VStack(alignment: .leading, spacing: 0) {
			H2(T("Ingredients")).padding(.top, 34)
			ForEach(dish.blocks) { b in
				switch b {
				case .card(let m): MasalaCard(masala: m, facts: facts).padding(.vertical, 14)
				case .rows(let r):
					VStack(alignment: .leading, spacing: 0) {
						ForEach(r, id: \.step.so) { x in RecipeRow(n: x.n, step: x.step, facts: facts) }
					}
				}
			}
		}
	}

	// MARK: method

	private var method: some View {
		VStack(alignment: .leading, spacing: 0) {
			ViewThatFits(in: .horizontal) {
				HStack(spacing: 10) { H2(T("Method"), bottom: 0); Spacer(); methodButtons }
				VStack(alignment: .leading, spacing: 10) { H2(T("Method"), bottom: 0); HStack(spacing: 10) { methodButtons } }
			}
			.padding(.bottom, 14)
			VStack(alignment: .leading, spacing: 12) {
				ForEach(dish.method) { m in
					HStack(alignment: .firstTextBaseline, spacing: 10) {
						Text("\(m.n)").font(Theme.mono(12.5, .medium)).foregroundStyle(Theme.acc).frame(minWidth: 18, alignment: .trailing)
						Text(facts.methodText(m)).font(Theme.sans(16)).foregroundStyle(Theme.ink).lineSpacing(4).fixedSize(horizontal: false, vertical: true)
					}
				}
			}
		}
	}
	@ViewBuilder private var methodButtons: some View {
		if !dish.makerSteps.isEmpty {
			Button { making = true } label: {
				HStack(spacing: 7) { ScaleIcon().frame(width: 22, height: 14); Text(T("Make on scale")) }
					.font(Theme.sans(14, .semibold)).foregroundStyle(.white)
					.padding(.horizontal, 13).padding(.vertical, 8)
					.background(Theme.acc, in: RoundedRectangle(cornerRadius: 9))
			}.buttonStyle(.plain)
		}
		Button { cooking = true } label: {
			Text(T("Make this")).font(Theme.sans(14, .semibold)).foregroundStyle(Theme.acc)
				.padding(.horizontal, 13).padding(.vertical, 8)
				.overlay(RoundedRectangle(cornerRadius: 9).stroke(Theme.acc))
		}.buttonStyle(.plain)
	}

	// MARK: swaps, similar, versions, credit

	@ViewBuilder private var extras: some View {
		// a dish shows its meat swaps once Vegetarian or Vegan is picked in the facts panel; a spice mixture always
		if !dish.vegSwaps.isEmpty && (!dish.isDish || facts.showVegSwaps) {
			VStack(alignment: .leading, spacing: 18) {
				H2(dish.vegan ? T("Make it vegan") : T("Make it vegetarian"), bottom: 0)
				ForEach(dish.vegSwaps) { v in
					VStack(alignment: .leading, spacing: 10) {
						Text(T("Instead of {name}", ["name": T(v.name)])).font(Theme.sans(16.8, .semibold)).foregroundStyle(Theme.ink)
						if !v.subs.isEmpty {
							SubsList(subs: v.subs.filter { !dish.isDish || facts.fits($0) }, facts: facts)
						} else if let a = v.auto {
							SwapLine(swap: a)
						}
					}
				}
			}.padding(.top, 34)
		}
		if !facts.autoSwaps.isEmpty {
			VStack(alignment: .leading, spacing: 14) {
				ForEach(Array(facts.autoSwaps.enumerated()), id: \.offset) { _, a in
					VStack(alignment: .leading, spacing: 8) {
						Text(T("Instead of {name}", ["name": a.from])).font(Theme.sans(16.8, .semibold)).foregroundStyle(Theme.ink)
						SwapLine(swap: a.swap)
					}
				}
			}.padding(.top, 24)
		}
		if !dish.subsFor.isEmpty { SubsDisclosure(dish: dish, facts: facts).padding(.top, 34) }
		if !dish.similar.isEmpty {
			VStack(alignment: .leading, spacing: 0) {
				H2(dish.isDish ? T("Similar dishes") : T("Similar spice mixtures"))
				VStack(alignment: .leading, spacing: 14) { ForEach(dish.similar) { SimilarRow(s: $0) } }
			}.padding(.top, 34)
		}
	}
	@ViewBuilder private var versions: some View {
		if !dish.versions.isEmpty {
			VStack(alignment: .leading, spacing: 0) {
				H2(T("Other versions"))
				ForEach(dish.versions, id: \.name) { v in
					NavigationLink(value: Route.dish(v.name)) {
						HStack(alignment: .firstTextBaseline) {
							Text(T(v.name) + (v.sub.isEmpty ? "" : " · " + T(v.sub))).font(Theme.sans(15.5)).foregroundStyle(Theme.ink).multilineTextAlignment(.leading)
							Spacer()
							Text("p.\(v.page)").font(Theme.mono(12)).foregroundStyle(Theme.faint)
						}
						.padding(.vertical, 8)
						.overlay(alignment: .top) { Rectangle().fill(Theme.line).frame(height: 1) }
					}.buttonStyle(.plain)
				}
			}.padding(.top, 34)
		}
	}
	private var credit: some View {
		let s = dish.source
		let args: [String: Any] = ["title": s.title, "author": s.author, "publisher": s.publisher, "year": s.year, "page": dish.page ?? 0]
		let text = dish.page != nil
			? T("From {title} by {author} ({publisher} {year}), page {page}. The ingredients and amounts are from the book. Everything else is ours.", args)
			: T("From {title} by {author} ({publisher} {year}). The ingredients and amounts are from the book. Everything else is ours.", args)
		return VStack(alignment: .leading, spacing: 0) {
			Rectangle().fill(Theme.line).frame(height: 1).padding(.bottom, 14)
			Text(text).font(Theme.sans(13.5)).foregroundStyle(Theme.soft).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
		}
	}
}

/// .others h2
struct H2: View {
	let text: String
	var bottom: CGFloat = 14
	init(_ t: String, bottom: CGFloat = 14) { text = t; self.bottom = bottom }
	var body: some View {
		Text(text).font(Theme.sans(22, .semibold)).kerning(-0.3).foregroundStyle(Theme.ink).padding(.bottom, bottom)
			.fixedSize(horizontal: false, vertical: true)
	}
}

/// a diet's own swap: its picture, name and tip (no button)
struct SwapLine: View {
	let swap: Dish.Swap
	var body: some View {
		HStack(alignment: .top, spacing: 12) {
			Pic(pic: swap.pic).frame(width: 44, height: 44).clipShape(RoundedRectangle(cornerRadius: 6)).opacity(swap.pic == nil ? 0 : 1)
			VStack(alignment: .leading, spacing: 3) {
				if let l = swap.link {
					NavigationLink(value: Route.ingredient(l)) { Text(Store.cap(swap.name)).font(Theme.sans(16, .semibold)).foregroundStyle(Theme.ink).underline(color: Theme.line2) }.buttonStyle(.plain)
				} else {
					Text(Store.cap(swap.name)).font(Theme.sans(16, .semibold)).foregroundStyle(Theme.ink)
				}
				if !swap.tip.isEmpty { Text(swap.tip).font(Theme.sans(14.7)).foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true) }
			}
		}
	}
}

/// .masala: its name, total grams and when it's added, its spice rows, how it's finished
struct MasalaCard: View {
	let masala: Dish.Masala
	@ObservedObject var facts: Facts
	var highlight = false
	var hlRows: Set<Int> = []
	var body: some View {
		let total = masala.rows.reduce(0.0) { $0 + facts.grams($1, $1.grams ?? 0) }
		VStack(alignment: .leading, spacing: 0) {
			VStack(alignment: .leading, spacing: 4) {
				HStack(alignment: .firstTextBaseline, spacing: 12) {
					Text(T(masala.name)).font(Theme.sans(19.2, .semibold)).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
					Spacer()
					Text("\(Store.g(total)) g").font(Theme.mono(14, .medium)).foregroundStyle(Theme.acc)
				}
				if !masala.when.isEmpty { Text(masala.when).font(Theme.sans(14)).foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true) }
				// a mix that can be bought ready-made (the scale plan's "ready")
				if let own = masala.own {
					Text(T("Or use {g} of your own {name}.", ["g": Store.g(total) + " g", "name": T(own)]))
						.font(Theme.sans(14, .medium)).foregroundStyle(Theme.acc).fixedSize(horizontal: false, vertical: true)
				}
			}
			.padding(14)
			ForEach(Array(masala.rows.enumerated()), id: \.element.so) { i, s in
				RecipeRow(n: i + 1, step: s, facts: facts, highlight: hlRows.contains(s.so)).padding(.horizontal, 14)
			}
			if !masala.finish.isEmpty {
				Text(masala.finish).font(Theme.sans(14)).foregroundStyle(Theme.soft).padding(14).fixedSize(horizontal: false, vertical: true)
			}
		}
		.background(Theme.panel, in: RoundedRectangle(cornerRadius: 14))
		.overlay(RoundedRectangle(cornerRadius: 14).stroke(highlight ? Theme.acc : Theme.line, lineWidth: highlight ? 2 : 1))
	}
}

/// .r.cbr: number, thumbnail, name (with prep, "Make it: …", the glossary), grams and the book's
/// amount, kind. A swapped row shows the swap, "instead of …" and its tip.
struct RecipeRow: View {
	let n: Int
	let step: Dish.Step
	@ObservedObject var facts: Facts
	var highlight = false
	@Environment(\.vw) private var vw
	var body: some View {
		let swap = facts.swap(for: step)
		let ing = step.ing.isEmpty ? step.uses : step.ing
		let small = Theme.small(vw)
		VStack(spacing: 0) {
			Rectangle().fill(Theme.line).frame(height: 1)
			HStack(alignment: .top, spacing: 10) {
				if !small { Text(String(format: "%02d", n)).font(Theme.mono(11.5)).foregroundStyle(Theme.faint).frame(width: 20, alignment: .leading).padding(.top, 3) }
				thumb(swap)
				VStack(alignment: .leading, spacing: 3) {
					if let swap {
						Text(Store.cap(swap.name)).font(Theme.sans(15.5, .semibold)).foregroundStyle(Theme.acc)
						Text(T("instead of {name}", ["name": step.label.en]) + (swap.tip.isEmpty ? "" : ". " + swap.tip))
							.font(Theme.sans(13)).foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true)
					} else {
						nameLink(ing)
						if !step.prep.isEmpty { Text(T(step.prep)).font(Theme.sans(13)).foregroundStyle(Theme.soft).fixedSize(horizontal: false, vertical: true) }
					}
					if !step.uses.isEmpty {
						NavigationLink(value: Route.dish(step.uses)) { Text(T("Make it: {name}", ["name": T(step.uses)]) + " →").font(Theme.sans(13)).foregroundStyle(Theme.acc) }.buttonStyle(.plain)
					}
					if !step.gslug.isEmpty {
						NavigationLink(value: Route.glossary(step.gslug)) { Text(T("See the glossary: {term}", ["term": T(step.gterm)]) + " →").font(Theme.sans(13)).foregroundStyle(Theme.acc) }.buttonStyle(.plain)
					}
				}
				Spacer(minLength: 6)
				VStack(alignment: .trailing, spacing: 2) {
					amount
					if !small && !step.kind.isEmpty { Text(T(step.kind)).font(Theme.mono(10.5)).foregroundStyle(Theme.faint).textCase(.uppercase) }
				}
			}
			.padding(.vertical, 10)
		}
		.background(highlight ? Theme.acc.opacity(0.08) : Color.clear)
	}
	@ViewBuilder private func thumb(_ swap: Dish.Swap?) -> some View {
		let p = swap?.pic ?? (swap == nil ? step.pic : nil)
		let box = Pic(pic: p).frame(width: 36, height: 36).clipShape(RoundedRectangle(cornerRadius: 6)).opacity(p == nil ? 0 : 1)
		if swap == nil, !step.ing.isEmpty, p != nil {
			NavigationLink(value: Route.ingredient(step.ing)) { box }.buttonStyle(.plain)
		} else { box }
	}
	@ViewBuilder private func nameLink(_ ing: String) -> some View {
		let l = step.label
		let t = Text(T(l.en)).font(Theme.sans(15.5, .semibold)).foregroundColor(Theme.ink) + Text(l.indian.map { " · \($0)" } ?? "").font(Theme.sans(14)).foregroundColor(Theme.soft)
		if !step.ing.isEmpty {
			NavigationLink(value: Route.ingredient(step.ing)) { t.multilineTextAlignment(.leading) }.buttonStyle(.plain)
		} else { t }
	}
	@ViewBuilder private var amount: some View {
		if let g = step.grams {
			let gg = facts.grams(step, g)
			let mx = step.gmax.map { "–" + Store.g(facts.grams(step, $0)) } ?? ""
			Text((step.estimate ? "~" : "") + Store.g(gg) + mx + " g").font(Theme.mono(14.5, .medium)).foregroundStyle(Theme.ink)
			if !["g", "kg"].contains(step.unit) && !step.bookQty.isEmpty {
				Text(step.bookQty).font(Theme.mono(11.5)).foregroundStyle(Theme.faint)
			}
		} else {
			Text(step.bookQty.isEmpty ? T("to taste") : step.bookQty).font(Theme.mono(13)).foregroundStyle(Theme.soft)
		}
	}
}

/// "Don't have something?": collapsed; each ingredient opens to its substitutes, with "Use"
struct SubsDisclosure: View {
	let dish: Dish
	@ObservedObject var facts: Facts
	@State private var open = false
	@State private var openIng: Set<Int> = []
	var body: some View {
		VStack(alignment: .leading, spacing: 0) {
			Button { withAnimation(.easeOut(duration: 0.15)) { open.toggle() } } label: {
				HStack {
					H2(T("Don't have something?"), bottom: 0)
					Spacer()
					Image(systemName: "chevron.down").rotationEffect(.degrees(open ? 0 : -90)).foregroundStyle(Theme.faint)
				}.contentShape(Rectangle())
			}.buttonStyle(.plain)
			if open {
				VStack(alignment: .leading, spacing: 0) {
					ForEach(dish.subsFor, id: \.iid) { s in
						VStack(alignment: .leading, spacing: 0) {
							Rectangle().fill(Theme.line).frame(height: 1)
							Button {
								if openIng.contains(s.iid) { openIng.remove(s.iid) } else { openIng.insert(s.iid) }
							} label: {
								HStack(spacing: 10) {
									Pic(pic: s.pic).frame(width: 30, height: 30).clipShape(RoundedRectangle(cornerRadius: 5)).opacity(s.pic == nil ? 0 : 1)
									Text(T(s.name)).font(Theme.sans(15.5, .semibold)).foregroundStyle(Theme.ink)
									Spacer()
									Image(systemName: "chevron.down").font(.system(size: 12)).rotationEffect(.degrees(openIng.contains(s.iid) ? 0 : -90)).foregroundStyle(Theme.faint)
								}.padding(.vertical, 10).contentShape(Rectangle())
							}.buttonStyle(.plain)
							if openIng.contains(s.iid) {
								SubsList(subs: s.subs.filter { !dish.isDish || facts.fits($0) || facts.inUse($0) }, facts: facts).padding(.bottom, 12)
							}
						}
					}
				}.padding(.top, 12)
			}
		}
	}
}

/// .sim: a similar dish: photo, name, subtitle, taste, same / different
struct SimilarRow: View {
	let s: Dish.Similar
	var body: some View {
		NavigationLink(value: Route.dish(s.name)) {
			HStack(alignment: .top, spacing: 14) {
				Pic(pic: s.pic).frame(width: 84, height: 84).clipShape(RoundedRectangle(cornerRadius: 10))
				VStack(alignment: .leading, spacing: 3) {
					Text(T(s.name)).font(Theme.sans(16.5, .semibold)).foregroundStyle(Theme.ink)
					if !s.sub.isEmpty && s.sub.lowercased() != s.name.lowercased() { Text(T(s.sub)).font(Theme.sans(14)).foregroundStyle(Theme.soft) }
					if !s.taste.isEmpty { Text(T(s.taste)).font(Theme.sans(14)).foregroundStyle(Theme.ink).padding(.top, 2) }
					if !s.same.isEmpty { (Text(T("Same") + ": ").italic() + Text(T(s.same))).font(Theme.sans(13.5)).foregroundStyle(Theme.soft) }
					if !s.different.isEmpty { (Text(T("Different") + ": ").italic() + Text(T(s.different))).font(Theme.sans(13.5)).foregroundStyle(Theme.soft) }
				}
				.multilineTextAlignment(.leading)
				.fixedSize(horizontal: false, vertical: true)
				Spacer(minLength: 0)
			}
			.contentShape(Rectangle())
		}.buttonStyle(.plain)
	}
}

/// cb_scale_icon: a Half Decent Scale seen from above
struct ScaleIcon: View {
	var body: some View {
		Canvas { c, size in
			let sx = size.width / 32, sy = size.height / 20
			let r = { (x: CGFloat, y: CGFloat, w: CGFloat, h: CGFloat) in CGRect(x: x * sx, y: y * sy, width: w * sx, height: h * sy) }
			c.stroke(Path(roundedRect: r(1, 1, 30, 18), cornerRadius: 9 * sy), with: .foreground, lineWidth: 1.8 * sy)
			c.fill(Path(roundedRect: r(12, 11.5, 8, 4.2), cornerRadius: sy), with: .foreground)
			c.fill(Path(ellipseIn: r(7.3, 12.3, 2.6, 2.6)), with: .foreground)
			c.fill(Path(roundedRect: r(22.2, 12.3, 2.7, 2.7), cornerRadius: 0.6 * sy), with: .foreground)
		}
	}
}
