import SwiftUI

/// Every page of the site, as a navigation destination. Mirrors the URL routes of
/// direct_cookbook (/cookbooks/indian/<seg3>/<seg4>...).
enum Route: Hashable {
	case home                                      // /indian/
	case dishes                                    // /indian/dishes/
	case dish(String)                              // /indian/dishes/<name>
	case blends                                    // /indian/spice-mixtures/
	case mains(course: String)                     // /indian/main/?c=
	case main(String, and: String, course: String) // /indian/main/<A>[/<B>]?c=
	case ingredients                               // /indian/ingredients/
	case ingredient(String)                        // /indian/ingredients/<name>
	case search(String)                            // /indian/search?q=
	case glossary(String)                          // /indian/glossary/#<slug>
	case kitchen(String)                           // /indian/kitchen#<tab>: My Kitchen
	case person(Int)                               // My Kitchen > People: someone's shared kitchen

	/// false where the site answers 404
	var exists: Bool {
		switch self {
		case .dish(let n): return Store.dishId(n) != nil
		case .main(let a, let b, _): return Store.main(a) != nil && (b.isEmpty || (Store.main(b) != nil && b != a))
		case .ingredient(let n): return Store.ingredientName(n) != nil
		default: return true
		}
	}

	@ViewBuilder var view: some View {
		if exists { page } else { NotFoundView() }
	}
	@ViewBuilder private var page: some View {
		switch self {
		case .home: HomeView()
		case .dishes: DishesView()
		case .dish(let n): DishView(name: n)
		case .blends: BlendsView()
		case .mains(let c): MainsView(course: c)
		case .main(let a, let b, let c): MainView(a: a, b: b, course: c)
		case .ingredients: IngredientsView()
		case .ingredient(let n): IngredientView(name: Store.ingredientName(n) ?? n)
		case .search(let q): SearchView(initial: q)
		case .glossary(let s): GlossaryView(jump: s)
		case .kitchen(let t): KitchenView(tab: t)
		case .person(let u): PersonView(u: u)
		}
	}
}

extension Route {
	/// A site path -> its pages: "/cookbooks/indian/dishes/Butter Chicken", "/cookbooks/indian/main/Chicken/Paneer?c=dish".
	/// For deep links and the -open launch argument. [] = the home page.
	static func fromPath(_ raw: String) -> [Route] {
		guard let comps = URLComponents(string: raw.hasPrefix("/") ? raw : "/" + raw) else { return [] }
		var segs = comps.path.split(separator: "/").map { String($0).removingPercentEncoding ?? String($0) }
		if segs.first == "cookbooks" { segs.removeFirst() }
		if segs.first == Section.slug || segs.first == Section.key { segs.removeFirst() }
		let q = { (k: String) in comps.queryItems?.first { $0.name == k }?.value ?? "" }
		let s3 = segs.first ?? "", s4 = segs.count > 1 ? segs[1] : "", s5 = segs.count > 2 ? segs[2] : ""
		switch s3 {
		case "dishes": return s4.isEmpty ? [.dishes] : [.dish(s4)]
		case "spice-mixtures": return [.blends]
		case "main":
			let c = q("c")
			if s4.isEmpty { return [.mains(course: c)] }
			// Lamb became Mutton (2026-11-02), as on the site
			let a = s4 == "Lamb" ? "Mutton" : s4, b = s5 == "Lamb" ? "Mutton" : s5
			return b.isEmpty ? [.main(a, and: "", course: c)] : [.main(a, and: "", course: c), .main(a, and: b, course: c)]
		case "ingredients": return s4.isEmpty ? [.ingredients] : [.ingredient(s4)]
		case "search": return [.search(q("q"))]
		case "glossary": return [.glossary(comps.fragment ?? "")]
		case "kitchen": return [.kitchen(comps.fragment ?? "make")]
		case "help", "": return []
		default: return []
		}
	}
}

struct NotFoundView: View {
	var body: some View {
		PageScroll {
			PageHead(crumb: [(T(Section.title), .home)], title: T("We couldn't find that page"))
			NavigationLink(value: Route.dishes) { Text(T("See every recipe")).foregroundStyle(Theme.acc).underline() }.buttonStyle(.plain)
		}
	}
}
