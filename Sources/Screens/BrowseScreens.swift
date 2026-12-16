import SwiftUI

// MARK: home (cb_home)

/// /cookbooks/indian/: the hero and search, by main ingredient, main ingredient + …?, pairs, most popular
struct HomeView: View {
	@State private var course = ""
	@State private var q = ""
	@State private var mixA = ""
	@State private var mixB = ""
	@Environment(\.navPush) private var push
	var body: some View {
		let mains = Store.mains(course)
		let pairs = Store.mainPairs(course)
		PageScroll {
			hero
			Block(rule: true, top: 30) {
				SectionHead(title: T("By main ingredient")) { CourseToggle(course: $course) }
				let top = Array(mains.prefix(12))
				VStack(spacing: 0) { ForEach(top, id: \.name) { m in MainRow(main: m, max: top.first?.n ?? 1, route: .main(m.name, and: "", course: course)) } }
				MoreLink(label: T("All {n} main ingredients", ["n": mains.count]), route: .mains(course: course))
			}
			Block {
				SectionHead(title: T("Main ingredient +") + " …?")
				mixPicker(mains: mains, pairs: pairs)
			}
			Block {
				SectionHead(title: T("By ingredient pairs")) { CourseToggle(course: $course) }
				PairGroups(mains: mains, pairs: pairs, course: course)
			}
			Block {
				SectionHead(title: T("Most popular dishes")) { CourseToggle(course: $course) }
				CardGrid(ids: Store.popular(course: course), limit: 12).id(course)
				MoreLink(label: T("Browse all {n}", ["n": Store.count(kind: "dish")]), route: .dishes)
			}
		}
		.onChange(of: course) { _, _ in mixA = ""; mixB = "" }
	}
	/// .hero: the headline, lede and search beside the wide photo (grid 1fr 1.25fr); stacked on a phone
	private var hero: some View {
		VW { vw in
			CW { cw in
				let wide = vw > 760
				let textW = wide ? (cw - 40) / 2.25 : cw
				let size = wide ? min(56, max(33.6, vw * 0.046)) : min(70, max(38.4, vw * 0.06))
				let text = VStack(alignment: .leading, spacing: 0) {
					(Text(T(Section.title)) + Text(", ") + Text(T("easier with a scale")).foregroundColor(Theme.acc))
						.font(Theme.sans(size, .semibold)).kerning(-size * 0.03).foregroundStyle(Theme.ink)
						.fixedSize(horizontal: false, vertical: true)
					Text(T("We've digitized the recipes from classic Indian cookbooks to help you find and make them easily."))
						.font(Theme.sans(17.3)).foregroundStyle(Theme.soft).lineSpacing(3).padding(.top, 20)
						.fixedSize(horizontal: false, vertical: true)
					searchBox.padding(.top, 28)
				}.frame(width: textW, alignment: .leading)
				Group {
					if wide {
						HStack(alignment: .top, spacing: 40) { text; heroImage.frame(width: cw - 40 - textW) }
					} else {
						VStack(alignment: .leading, spacing: 26) { text; heroImage }
					}
				}
				.padding(.top, min(64, max(36, vw * 0.06))).padding(.bottom, 40)
			}
		}
	}
	private var searchBox: some View {
		HStack(spacing: 8) {
			TextField(T("Butter chicken, dal, paneer…"), text: $q)
				.font(Theme.sans(16.8)).textInputAutocapitalization(.never).autocorrectionDisabled()
				.submitLabel(.search).onSubmit { go() }
			Button { go() } label: {
				Text(T("Search") + " →").font(Theme.mono(13)).foregroundStyle(Theme.acc).textCase(.uppercase)
					.padding(.horizontal, 15).padding(.vertical, 9)
					.overlay(RoundedRectangle(cornerRadius: 8).stroke(Theme.line2))
			}.buttonStyle(.plain)
		}
		.padding(.leading, 16).padding(.trailing, 5).padding(.vertical, 4)
		.overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.line))
		.frame(maxWidth: 480)
	}
	@ViewBuilder private var heroImage: some View {
		if let u = Img.hero, let img = PicCache.image(u) {
			Image(uiImage: img).resizable().aspectRatio(contentMode: .fit)
				.clipShape(RoundedRectangle(cornerRadius: 14))
				.overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.line))
				.accessibilityLabel(T("Spices weighed on a Half Decent Scale beside a spice tin, rice, chapatis, tadka dal, butter chicken and palak paneer"))
		}
	}
	private func go() {
		let s = q.trimmingCharacters(in: .whitespaces)
		if !s.isEmpty { push(.search(s)) }
	}
	/// "Type / Main ingredient + With": choosing With opens the pair's page
	private func mixPicker(mains: [Store.Main], pairs: [String: [(String, Int)]]) -> some View {
		let withPairs = mains.filter { pairs[$0.name] != nil }
		let a = mixA.isEmpty ? (withPairs.first?.name ?? "") : mixA
		return FlowLayout(spacing: 14, lineSpacing: 12) {
			picker(T("Type"), Menu {
				ForEach(Store.courses, id: \.key) { c in Button(T(c.label)) { course = c.key } }
			} label: { pickLabel(T(Store.courses.first { $0.key == course }?.label ?? "All")) })
			picker(T("Main ingredient"), Menu {
				ForEach(withPairs, id: \.name) { m in Button("\(T(m.name)) (\(m.n))") { mixA = m.name; mixB = "" } }
			} label: { pickLabel(withPairs.first { $0.name == a }.map { "\(T($0.name)) (\($0.n))" } ?? "") })
			Text("+").font(Theme.sans(22)).foregroundStyle(Theme.faint).padding(.top, 18)
			picker(T("With"), Menu {
				Button(T("anything")) { push(.main(a, and: "", course: course)) }
				ForEach(pairs[a] ?? [], id: \.0) { p in Button("\(T(p.0)) (\(p.1))") { push(.main(a, and: p.0, course: course)) } }
			} label: { pickLabel(T("anything")) })
		}
	}
	private func picker(_ label: String, _ menu: some View) -> some View {
		VStack(alignment: .leading, spacing: 6) { Eye(label); menu }
	}
	private func pickLabel(_ s: String) -> some View {
		HStack(spacing: 8) {
			Text(s).font(Theme.sans(15.5)).foregroundStyle(Theme.ink).lineLimit(1)
			Image(systemName: "chevron.up.chevron.down").font(.system(size: 11)).foregroundStyle(Theme.faint)
		}
		.padding(.horizontal, 12).padding(.vertical, 9)
		.frame(minWidth: 150, alignment: .leading)
		.overlay(RoundedRectangle(cornerRadius: 9).stroke(Theme.line2))
	}
}

/// .pairs2: each of the top ten mains with its three commonest pairs
struct PairGroups: View {
	let mains: [Store.Main]
	let pairs: [String: [(String, Int)]]
	let course: String
	@Environment(\.vw) private var vw
	var body: some View {
		let groups = mains.prefix(10).filter { pairs[$0.name] != nil }
		LazyVGrid(columns: Theme.phone(vw) ? [GridItem(.flexible())] : [GridItem(.flexible(), spacing: 34, alignment: .top), GridItem(.flexible(), spacing: 34, alignment: .top)],
				  alignment: .leading, spacing: 14) {
			ForEach(groups, id: \.name) { m in
				VStack(alignment: .leading, spacing: 0) {
					NavigationLink(value: Route.main(m.name, and: "", course: course)) {
						HStack(spacing: 8) {
							Pic(pic: m.img).frame(width: 22, height: 22).clipShape(RoundedRectangle(cornerRadius: 5))
							Text(T(m.name)).font(Theme.sans(16.3, .bold)).foregroundStyle(Theme.ink)
							Spacer()
							Text("\(m.n)").font(Theme.mono(12.5)).foregroundStyle(Theme.faint)
						}.padding(.top, 9).padding(.bottom, 3).padding(.horizontal, 4).contentShape(Rectangle())
					}.buttonStyle(.plain)
					ForEach(Array((pairs[m.name] ?? []).prefix(3)), id: \.0) { p in
						LinkRow(label: T(p.0), image: Store.main(p.0)?.img, count: p.1, route: .main(m.name, and: p.0, course: course), indent: 18, sub: true)
					}
				}
			}
		}
	}
}

// MARK: main ingredients (cb_mains_page, cb_main_page)

struct MainsView: View {
	@State var course: String
	var body: some View {
		let mains = Store.mains(course).isEmpty ? Store.mains() : Store.mains(course)
		PageScroll {
			PageHead(crumb: [(T(Section.title), .home), (T("Main ingredients"), nil)], title: T("Dishes by main ingredient"))
			CourseToggle(course: $course).padding(.bottom, 16)
			VStack(spacing: 0) { ForEach(mains, id: \.name) { m in MainRow(main: m, max: mains.first?.n ?? 1, route: .main(m.name, and: "", course: course)) } }
		}
	}
}

struct MainView: View {
	let a: String
	let b: String
	@State var course: String
	var body: some View {
		let ids = Store.mainDishes(a, b, course: course)
		let label = Store.courses.first { $0.key == course }.map { " · " + T($0.label) } ?? ""
		let title = (b.isEmpty ? T("{main} dishes", ["main": T(a)]) : T("{a} and {b} dishes", ["a": T(a), "b": T(b).lowercased()])) + (course.isEmpty ? "" : label)
		var crumb: [(String, Route?)] = [(T(Section.title), .home), (T("Main ingredients"), .mains(course: "")), (T(a), b.isEmpty ? nil : .main(a, and: "", course: ""))]
		if !b.isEmpty { crumb.append((T(b), nil)) }
		return PageScroll {
			PageHead(crumb: crumb, title: title)
			Lede(T("{n} dishes, most popular first.", ["n": ids.count]))
			CourseToggle(course: $course).padding(.bottom, 18)
			if b.isEmpty, let ps = Store.mainPairs(course)[a], !ps.isEmpty {
				Eye(T("Paired with")).padding(.bottom, 10)
				FlowLayout(spacing: 8, lineSpacing: 8) {
					ForEach(ps, id: \.0) { p in
						NavigationLink(value: Route.main(a, and: p.0, course: course)) {
							HStack(spacing: 7) {
								Pic(pic: Store.main(p.0)?.img).frame(width: 20, height: 20).clipShape(RoundedRectangle(cornerRadius: 4))
								Text("+ " + T(p.0)).font(Theme.sans(14)).foregroundStyle(Theme.ink)
								Text("\(p.1)").font(Theme.mono(11.8)).foregroundStyle(Theme.faint)
							}
							.padding(.horizontal, 12).padding(.vertical, 6)
							.overlay(Capsule().stroke(Theme.line2))
						}.buttonStyle(.plain)
					}
				}.padding(.bottom, 28)
			}
			HideToggle().padding(.bottom, 12)
			CardGrid(ids: ids, empty: T("No dishes found.")).id(course)
		}
	}
}

// MARK: every recipe (cb_dishes)

struct DishesView: View {
	@State private var veg = "all"
	@State private var main = ""
	var body: some View {
		PageScroll {
			PageHead(crumb: [(T(Section.title), .home), (T("Dishes"), nil)], title: T("Every recipe"))
			FlowLayout(spacing: 8, lineSpacing: 8) {
				pill(T("All"), veg == "all") { veg = "all" }
				pill(T("Vegetarian"), veg == "1", mark: true) { veg = "1" }
				pill(T("Non-vegetarian"), veg == "0", mark: false) { veg = "0" }
			}
			Text(T("Each main ingredient lists the dishes where it is the star, not every dish that uses it."))
				.font(Theme.sans(13.5)).foregroundStyle(Theme.faint).padding(.vertical, 10).fixedSize(horizontal: false, vertical: true)
			ScrollView(.horizontal, showsIndicators: false) {
				HStack(spacing: 8) {
					pill(T("Any main ingredient"), main.isEmpty) { main = "" }
					ForEach(Store.mainCounts(), id: \.0) { m in
						pill(T(m.0), main == m.0, count: m.1) { main = main == m.0 ? "" : m.0 }
					}
				}
			}
			HideToggle().padding(.top, 14)
			CW { cw in
				VW { vw in
					ForEach(Store.chapters(), id: \.chapter) { ch in
						let ids = ch.ids.filter { id in
							let c = Store.card(id)
							return (veg == "all" || c.veg == (veg == "1")) && (main.isEmpty || c.mains.contains(main))
						}
						if !ids.isEmpty {
							VStack(alignment: .leading, spacing: 0) {
								SectionHead(title: T(ch.chapter), count: ids.count)
								CardGrid(ids: ids, limit: CardGrid.twoRows(vw, cw)).id("\(veg)|\(main)")
							}.padding(.top, 34)
						}
					}
				}
			}
		}
	}
	private func pill(_ s: String, _ on: Bool, mark: Bool? = nil, count: Int? = nil, _ act: @escaping () -> Void) -> some View {
		Button(action: act) {
			HStack(spacing: 6) {
				if let mark { VegMark(veg: mark, size: 10) }
				Text(s)
				if let count { Text("\(count)").foregroundStyle(Theme.faint) }
			}
			.font(Theme.mono(11.8)).foregroundStyle(on ? Theme.ink : Theme.soft)
			.padding(.horizontal, 12).padding(.vertical, 7)
			.background(on ? Theme.line : Color.clear)
			.overlay(RoundedRectangle(cornerRadius: 8).stroke(Theme.line2))
			.clipShape(RoundedRectangle(cornerRadius: 8))
		}.buttonStyle(.plain)
	}
}

// MARK: spice mixtures (cb_blends)

struct BlendsView: View {
	var body: some View {
		PageScroll {
			PageHead(crumb: [(T(Section.title), .home), (T("Spice mixtures"), nil)], title: T("Spice mixtures and pastes"))
			Lede(T("The masalas and pastes the other recipes call for. Make a spice mixture on the scale, one spice at a time."))
			HideToggle().padding(.bottom, 12)
			ForEach(Store.blends(), id: \.group) { g in
				VStack(alignment: .leading, spacing: 0) {
					SectionHead(title: g.group == "spices" ? T("Spice mixtures") : T("Pastes"), count: g.ids.count)
					CardGrid(ids: g.ids)
				}.padding(.top, 20)
			}
		}
	}
}

// MARK: ingredients (cb_ingredients, cb_ingredient)

/// .ichip: picture, English and Indian names, count
struct IngChipView: View {
	let ing: Store.IngChip
	var showCount = true
	var body: some View {
		NavigationLink(value: Route.ingredient(ing.name)) {
			HStack(spacing: 10) {
				Pic(pic: ing.pic).frame(width: 44, height: 44).clipShape(RoundedRectangle(cornerRadius: 6))
				VStack(alignment: .leading, spacing: 1) {
					Text(T(ing.en)).font(Theme.sans(14.7, .semibold)).foregroundStyle(Theme.ink).lineLimit(2)
					if !ing.indian.isEmpty { Text(ing.indian).font(Theme.sans(12.8)).foregroundStyle(Theme.soft).lineLimit(1) }
				}
				Spacer(minLength: 4)
				if showCount && ing.n > 0 { Text("\(ing.n)").font(Theme.mono(11.2)).foregroundStyle(Theme.faint) }
			}
			.padding(.leading, 6).padding(.trailing, 10).padding(.vertical, 6)
			.overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.line))
			.contentShape(Rectangle())
		}.buttonStyle(.plain)
	}
}
struct IngChipGrid: View {
	let ings: [Store.IngChip]
	var showCount = true
	var body: some View {
		LazyVGrid(columns: [GridItem(.adaptive(minimum: 210), spacing: 10)], alignment: .leading, spacing: 10) {
			ForEach(ings) { IngChipView(ing: $0, showCount: showCount) }
		}
	}
}

struct IngredientsView: View {
	var body: some View {
		PageScroll {
			PageHead(crumb: [(T(Section.title), .home), (T("Ingredients"), nil)], title: T("Ingredients"))
			ForEach(Store.ingredientsByKind(), id: \.kind) { k in
				VStack(alignment: .leading, spacing: 0) {
					SectionHead(title: T(Store.cap(k.kind)))
					IngChipGrid(ings: k.ings)
				}.padding(.top, 22)
			}
		}
	}
}

/// .subs: the substitutes, each with its picture and tip; "Use" on the dish page
struct SubsList: View {
	let subs: [Store.Sub]
	var facts: Facts? = nil
	var body: some View {
		VStack(alignment: .leading, spacing: 12) {
			ForEach(subs) { s in
				HStack(alignment: .top, spacing: 12) {
					Pic(pic: s.pic).frame(width: 44, height: 44).clipShape(RoundedRectangle(cornerRadius: 6)).opacity(s.pic == nil ? 0 : 1)
					VStack(alignment: .leading, spacing: 3) {
						if let l = s.link {
							NavigationLink(value: Route.ingredient(l)) { Text(T(s.en)).font(Theme.sans(16, .semibold)).foregroundStyle(Theme.ink).underline(color: Theme.line2) }.buttonStyle(.plain)
						} else {
							Text(T(s.en)).font(Theme.sans(16, .semibold)).foregroundStyle(Theme.ink)
						}
						if !s.tip.isEmpty { Text(T(s.tip)).font(Theme.sans(14.7)).foregroundStyle(Theme.soft).lineSpacing(2).fixedSize(horizontal: false, vertical: true) }
					}
					Spacer(minLength: 0)
					if let facts { UseButton(sub: s, facts: facts) }
				}
			}
		}
		.frame(maxWidth: 760, alignment: .leading)
	}
}
struct UseButton: View {
	let sub: Store.Sub
	@ObservedObject var facts: Facts
	var body: some View {
		let on = facts.inUse(sub)
		Button { facts.toggleUse(sub) } label: {
			Text(on ? T("Undo") : T("Use")).font(Theme.mono(12)).foregroundStyle(on ? .white : Theme.acc)
				.padding(.horizontal, 12).padding(.vertical, 6)
				.background(on ? Theme.acc : Color.clear, in: RoundedRectangle(cornerRadius: 8))
				.overlay(RoundedRectangle(cornerRadius: 8).stroke(Theme.acc))
		}.buttonStyle(.plain)
	}
}

struct IngredientView: View {
	let name: String
	@ObservedObject private var member = Member.shared
	@ObservedObject private var account = Account.shared
	var body: some View {
		if let i = Store.ingredient(name) {
			PageScroll {
				Crumb(items: [(T(Section.title), .home), (T("Ingredients"), .ingredients), (T(i.en), nil)]).padding(.top, 10)
				VW { vw in
					let wide = !Theme.phone(vw)
					let layout = wide ? AnyLayout(HStackLayout(alignment: .center, spacing: min(44, max(20, vw * 0.04)))) : AnyLayout(VStackLayout(alignment: .leading, spacing: 20))
					layout {
						if i.pic != nil {
							Pic(pic: i.pic).aspectRatio(1, contentMode: .fit).frame(maxWidth: wide ? 280 : 240)
								.clipShape(RoundedRectangle(cornerRadius: 14))
						}
						VStack(alignment: .leading, spacing: 0) {
							Eye(T(i.kind))
							H1(T(i.en)).padding(.top, 4)
							if !i.indian.isEmpty && i.indian.lowercased() != i.en.lowercased() {
								Text(Store.cap(i.indian)).font(Theme.sans(19.2)).foregroundStyle(Theme.soft).padding(.top, 4)
							}
							if account.signedIn && i.pantry {
								let on = member.hasIng(i.have)
								Button { member.toggleHave(i.have) } label: {
									Text(on ? T("In my kitchen ✓") : T("I have this")).font(Theme.sans(14)).foregroundStyle(on ? .white : Theme.acc)
										.padding(.horizontal, 14).padding(.vertical, 8)
										.background(on ? Theme.acc : Color.clear, in: RoundedRectangle(cornerRadius: 9))
										.overlay(RoundedRectangle(cornerRadius: 9).stroke(Theme.acc))
								}.buttonStyle(.plain).padding(.top, 12)
							}
							FlowLayout(spacing: 10, lineSpacing: 10) {
								if let t = i.gPerTsp {
									weight(Store.g(t), T("1 teaspoon"))
									weight(Store.g(t * 3), T("1 tablespoon"))
								}
								if let p = i.gPerPiece { weight(Store.g(p), T("1 {piece}", ["piece": i.piece])) }
							}.padding(.top, 18)
							if !i.note.isEmpty { Text(i.note).font(Theme.sans(14.5)).foregroundStyle(Theme.soft).padding(.top, 12).fixedSize(horizontal: false, vertical: true) }
						}
					}
				}
				.padding(.top, 10).padding(.bottom, 30)
				if !i.subs.isEmpty || !i.noSubWhy.isEmpty {
					Block {
						SectionHead(title: T("Instead of {name}", ["name": T(i.en)]))
						if !i.noSubWhy.isEmpty { Lede(T(i.noSubWhy)) }
						SubsList(subs: i.subs)
					}
				}
				if !i.vegSubs.isEmpty {
					Block {
						SectionHead(title: T("Vegetarian swaps"))
						SubsList(subs: i.vegSubs)
					}
				}
				Block {
					SectionHead(title: T("Recipes with {name}", ["name": T(i.en)]), count: i.dishes.count)
					CardGrid(ids: i.dishes)
				}
			}
		} else {
			NotFoundView()
		}
	}
	private func weight(_ g: String, _ label: String) -> some View {
		VStack(alignment: .leading, spacing: 2) {
			Text("\(g) g").font(Theme.mono(18.4, .medium)).foregroundStyle(Theme.ink)
			Text(label.uppercased()).font(Theme.mono(10.9)).kerning(0.4).foregroundStyle(Theme.faint)
		}
		.padding(.horizontal, 13).padding(.vertical, 9)
		.overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.line))
	}
}

// MARK: search (cb_search)

struct SearchView: View {
	let initial: String
	@State private var q = ""
	@State private var result = Store.SearchResult(ings: [], books: [])
	@State private var all = ""
	@FocusState private var focused: Bool
	var body: some View {
		PageScroll {
			Crumb(items: [(T(Section.title), .home), (T("Search"), nil)]).padding(.top, 10)
			HStack(spacing: 8) {
				Image(systemName: "magnifyingglass").foregroundStyle(Theme.faint)
				TextField(T("Search recipes and ingredients"), text: $q)
					.font(Theme.sans(18)).textInputAutocapitalization(.never).autocorrectionDisabled()
					.focused($focused).submitLabel(.search)
				if !q.isEmpty { Button { q = "" } label: { Image(systemName: "xmark.circle.fill").foregroundStyle(Theme.faint) }.buttonStyle(.plain) }
			}
			.padding(.horizontal, 14).padding(.vertical, 11)
			.overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.line2))
			.padding(.bottom, 24)
			let trimmed = q.trimmingCharacters(in: .whitespaces)
			if trimmed.count < 2 {
				Lede(T("Type at least two letters."))
			} else if result.ings.isEmpty && result.books.isEmpty {
				Lede(T("Nothing matches {q}.", ["q": trimmed]))
			}
			if !result.ings.isEmpty {
				head("ingredients", Text(T("Ingredients")), result.ings.count)
				IngChipGrid(ings: all == "ingredients" ? result.ings : Array(result.ings.prefix(10)), showCount: false).padding(.bottom, 30)
			}
			ForEach(result.books, id: \.source.key) { b in
				head(b.source.key, Text(b.source.short).italic() + Text("  " + T("by") + " " + b.source.author).font(Theme.sans(15)).foregroundColor(Theme.soft), b.ids.count)
				CardGrid(ids: all == b.source.key ? b.ids : Array(b.ids.prefix(10))).padding(.bottom, 30)
			}
		}
		.onAppear { if q.isEmpty { q = initial }; if q.isEmpty { focused = true } }
		.task(id: q) {
			let s = q
			try? await Task.sleep(for: .milliseconds(180))
			if Task.isCancelled { return }
			let r = await Task.detached { Store.search(s) }.value
			if s == q { result = r; all = "" }
		}
	}
	private func head(_ gid: String, _ title: Text, _ n: Int) -> some View {
		HStack(alignment: .firstTextBaseline, spacing: 14) {
			title.font(Theme.sans(22, .semibold)).foregroundStyle(Theme.ink).lineLimit(2)
			Rectangle().fill(Theme.line).frame(height: 1).frame(minWidth: 10)
			Text("\(n)").font(Theme.mono(12)).foregroundStyle(Theme.faint)
			if n > 10 && all != gid {
				Button { all = gid } label: { Text(T("Show all {n}", ["n": n]) + " →").font(Theme.mono(12)).foregroundStyle(Theme.acc).fixedSize() }.buttonStyle(.plain)
			}
		}
		.padding(.bottom, 18)
	}
}

// MARK: glossary (cb_glossary)

struct GlossaryView: View {
	let jump: String
	@State private var q = ""
	private static let entries = Store.glossary()
	var body: some View {
		let words = q.lowercased().split(separator: " ").map(String.init)
		let shown = words.isEmpty ? Self.entries : Self.entries.filter { e in
			let t = (T(e.term) + " " + e.indian + " " + T(e.body) + " " + e.steps.map { T($0) }.joined(separator: " ")).lowercased()
			return words.allSatisfy { t.contains($0) }
		}
		let letters = Array(NSOrderedSet(array: shown.map(\.letter))) as? [String] ?? []
		ScrollViewReader { proxy in
			PageScroll {
				PageHead(crumb: [(T(Section.title), .home), (T("Glossary"), nil)], title: T("Glossary"))
				Lede(T("The ingredients, utensils and basics the recipes call for, in our own words, with how to make the basics (hung yoghurt, coconut milk, a dough seal), and how hot each chilli is."))
				TextField(T("Search the glossary"), text: $q)
					.font(Theme.sans(16)).textInputAutocapitalization(.never).autocorrectionDisabled()
					.padding(.horizontal, 14).padding(.vertical, 10)
					.overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.line2))
					.frame(maxWidth: 480).padding(.bottom, 14)
				if shown.isEmpty { Text(T("Nothing in the glossary matches that.")).font(Theme.sans(15)).foregroundStyle(Theme.soft) }
				if words.isEmpty {
					FlowLayout(spacing: 4, lineSpacing: 4) {
						ForEach(letters, id: \.self) { L in
							Button { withAnimation { proxy.scrollTo("letter-" + L, anchor: .top) } } label: {
								Text(L).font(Theme.mono(13)).foregroundStyle(Theme.soft)
									.padding(.horizontal, 8).padding(.vertical, 3)
									.overlay(RoundedRectangle(cornerRadius: 6).stroke(Theme.line))
							}.buttonStyle(.plain)
						}
					}.padding(.bottom, 18)
				}
				ForEach(letters, id: \.self) { L in
					VStack(alignment: .leading, spacing: 0) {
						Rectangle().fill(Theme.line).frame(height: 1)
						Text(L).font(Theme.sans(22.4, .semibold)).foregroundStyle(Theme.ink).padding(.top, 6).padding(.bottom, 6)
					}.padding(.top, 28).id("letter-" + L)
					ForEach(shown.filter { $0.letter == L }) { e in GlossaryEntryView(e: e).id(e.slug) }
				}
			}
			.onAppear {
				if !jump.isEmpty { DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { proxy.scrollTo(jump, anchor: .top) } }
			}
		}
	}
}
struct GlossaryEntryView: View {
	let e: Store.GlossaryEntry
	private static let chillies = Store.glossary().filter { $0.kind == "chilli" && $0.shuLow != nil }.sorted { ($0.shuLow!, $0.shuHigh ?? 0) < ($1.shuLow!, $1.shuHigh ?? 0) }
	var body: some View {
		HStack(alignment: .top, spacing: 14) {
			if e.pic != nil { Pic(pic: e.pic).frame(width: 64, height: 64).clipShape(RoundedRectangle(cornerRadius: 8)) }
			VStack(alignment: .leading, spacing: 4) {
				HStack(alignment: .firstTextBaseline, spacing: 6) {
					if let ing = e.ingredient {
						NavigationLink(value: Route.ingredient(ing)) { Text(T(e.term)).foregroundStyle(Theme.acc) }.buttonStyle(.plain)
					} else { Text(T(e.term)).foregroundStyle(Theme.ink) }
					if !e.indian.isEmpty && e.indian.lowercased() != e.term.lowercased() { Text("· " + e.indian).foregroundStyle(Theme.soft).fontWeight(.regular) }
				}.font(Theme.sans(16.8, .semibold))
				if e.kind == "chilli", let lo = e.shuLow {
					Text(T("{lo}–{hi} Scoville", ["lo": Store.num(lo), "hi": Store.num(e.shuHigh ?? lo)])).font(Theme.mono(12)).foregroundStyle(Theme.faint)
				}
				Text(T(e.body)).font(Theme.sans(15.5)).foregroundStyle(Theme.ink).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
				if !e.steps.isEmpty {
					VStack(alignment: .leading, spacing: 4) {
						ForEach(Array(e.steps.enumerated()), id: \.offset) { i, s in
							HStack(alignment: .firstTextBaseline, spacing: 8) {
								Text("\(i + 1).").font(Theme.mono(13)).foregroundStyle(Theme.faint)
								Text(T(s)).font(Theme.sans(15)).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
							}
						}
					}.padding(.top, 4)
				}
				if e.slug == "scoville-scale" { scoville.padding(.top, 8) }
			}
		}
		.frame(maxWidth: 736, alignment: .leading)
		.padding(.bottom, 16)
	}
	private var scoville: some View {
		Grid(alignment: .leading, horizontalSpacing: 24, verticalSpacing: 6) {
			GridRow { Eye(T("Chilli")); Eye(T("Scoville")) }
			ForEach(Self.chillies) { c in
				GridRow {
					Text(T(c.term)).font(Theme.sans(14.5)).foregroundStyle(Theme.ink)
					Text("\(Store.num(c.shuLow ?? 0))–\(Store.num(c.shuHigh ?? 0))").font(Theme.mono(13)).foregroundStyle(Theme.soft)
				}
			}
			GridRow { Text(T("A sweet bell pepper")).font(Theme.sans(14.5)).foregroundStyle(Theme.ink); Text("0").font(Theme.mono(13)).foregroundStyle(Theme.soft) }
		}
	}
}
