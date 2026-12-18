import SwiftUI

@main
struct CookbooksApp: App {
	init() {
		Lang.start()
		#if DEBUG
		// checks against the site: -dumpdishes <file of names> writes each dish's ingredient order, method
		// and scale walk to /tmp/cookbooks-dump.json, then quits
		if let f = UserDefaults.standard.string(forKey: "dumpdishes"), let names = try? String(contentsOfFile: f, encoding: .utf8) {
			var out: [[String: Any]] = []
			for n in names.split(separator: "\n").map(String.init) where !n.isEmpty {
				guard let d = Dish.load(n) else { out.append(["name": n, "missing": true]); continue }
				let list = d.blocks.flatMap { b -> [String] in
					switch b { case .card(let m): return ["#\(m.no)"]; case .rows(let r): return r.map { "\($0.step.so)" } }
				}
				let mk = d.makerSteps.map { m -> [String: Any] in ["label": m.labelPrep, "part": m.part, "g": m.grams, "qty": m.gmax.map { T("up to {g} g", ["g": Store.g($0)]) } ?? m.qty, "gmax": m.gmax ?? 0, "do": m.isDo, "alt": m.alt ?? ""] }
				out.append(["name": n, "list": list, "method": d.method.map(\.text), "maker": mk, "choices": d.choices.map { ["no": $0.no, "ask": $0.ask, "buy": $0.buy] }])
			}
			if let data = try? JSONSerialization.data(withJSONObject: out, options: [.prettyPrinted]) { try? data.write(to: URL(fileURLWithPath: "/tmp/cookbooks-dump.json")) }
			exit(0)
		}
		#endif
		KitchenIndex.warm()
	}
	var body: some Scene {
		WindowGroup {
			RootView()
		}
	}
}

/// The light / dark setting (My Kitchen > Settings, as the site's): system, light or dark, kept on the device
enum Appearance {
	static let key = "theme"
	static func scheme(_ v: String) -> ColorScheme? { v == "light" ? .light : v == "dark" ? .dark : nil }
}

/// /cookbooks/indian/: the section home, with every page of the site pushed on one stack.
struct RootView: View {
	@State private var path = NavigationPath()
	@ObservedObject private var lang = LangState.shared
	@AppStorage(Appearance.key) private var theme = "system"
	@Environment(\.scenePhase) private var phase
	var body: some View {
		NavigationStack(path: $path) {
			HomeView()
				.siteChrome()
				.navigationDestination(for: Route.self) { r in r.view.siteChrome() }
		}
		// a new language rebuilds every screen (T() reads the table as each view is built); the
		// pages open stay open
		.id(lang.code)
		.environment(\.locale, Lang.locale)
		.tint(Theme.acc)
		.preferredColorScheme(Appearance.scheme(theme))
		.environment(\.navPush) { path.append($0) }
		.environment(\.navRoot) { path = NavigationPath() }
		.onAppear {
			// debug / screenshots: launch straight onto a page, e.g. -open "/cookbooks/indian/dishes/Butter Chicken"
			if let p = UserDefaults.standard.string(forKey: "open") { for r in Route.fromPath(p) { path.append(r) } }
		}
		// the member's lists and kitchen, fresh each time the app comes forward (the website may have changed them)
		.task { await Member.shared.load() }
		.onChange(of: phase) { _, p in if p == .active { Task { await Member.shared.load() } } }
		.onOpenURL { url in
			// decentcookbooks://open/cookbooks/indian/dishes/... and https links to the site
			let r = Route.fromPath(url.path + (url.query.map { "?\($0)" } ?? "") + (url.fragment.map { "#\($0)" } ?? ""))
			path = NavigationPath(); for x in r { path.append(x) }
		}
	}
}

/// The site header (header.site / nav.main): brand in the bar, search, language and account at the
/// right, and the nav links as a strip under it.
struct SiteChrome: ViewModifier {
	@ObservedObject private var account = Account.shared
	@Environment(\.navRoot) private var toRoot
	func body(content: Content) -> some View {
		content
			.navigationBarTitleDisplayMode(.inline)
			.toolbar {
				// the brand ("Indian cooking") goes home, as the site's does
				ToolbarItem(placement: .principal) {
					Button { toRoot() } label: {
						(Text(T(Section.short)) + Text(" ") + Text(T("cooking")).italic().foregroundColor(Theme.acc))
							.font(Theme.sans(17, .bold)).kerning(-0.3).foregroundStyle(Theme.ink).lineLimit(1)
					}.buttonStyle(.plain)
					.frame(maxWidth: .infinity, alignment: .leading)
				}
				ToolbarItemGroup(placement: .topBarTrailing) {
					NavigationLink(value: Route.search("")) {
						Image(systemName: "magnifyingglass").foregroundStyle(Theme.soft)
					}.accessibilityLabel(T("Search"))
					LanguageMenu()
					accountButton
				}
			}
			.safeAreaInset(edge: .top, spacing: 0) { SiteNav() }
	}
	/// the account menu (My Kitchen, Liked, Made, sign out)
	@ViewBuilder private var accountButton: some View {
		if account.signedIn {
			Menu {
				NavigationLink(value: Route.kitchen("make")) { Label(T("My Kitchen"), systemImage: "frying.pan") }
				NavigationLink(value: Route.kitchen("wish")) { Label(T("Liked"), systemImage: "heart") }
				NavigationLink(value: Route.kitchen("made")) { Label(T("Made"), systemImage: "checkmark") }
				Divider()
				Button(T("Sign out"), role: .destructive) { account.signOut() }
			} label: { Image(systemName: "person.crop.circle").foregroundStyle(Theme.soft) }
		}
	}
}

/// nav.main as a strip under the bar: Dishes, Spice mixtures, Ingredients, Glossary, My Kitchen (or
/// Log in), Help (cb_page)
struct SiteNav: View {
	@ObservedObject private var account = Account.shared
	@ObservedObject private var lang = LangState.shared
	@State private var helpOpen = false
	var body: some View {
		VStack(spacing: 0) {
			// wraps to a second line when a narrow window can't fit it all
			FlowLayout(spacing: 18, lineSpacing: 6) {
				Group {
					navLink(T("Dishes"), .dishes)
					navLink(T("Spice mixtures"), .blends)
					navLink(T("Ingredients"), .ingredients)
					navLink(T("Glossary"), .glossary(""))
					if account.signedIn { navLink(T("My Kitchen"), .kitchen("make")) }
					else { Button { account.signIn() } label: { label(T("Log in")) }.buttonStyle(.plain).disabled(account.signingIn) }
					Button { helpOpen = true } label: { label(T("Help")) }.buttonStyle(.plain)
				}
			}
			.padding(.horizontal, 16).padding(.vertical, 7)
			.frame(maxWidth: .infinity, alignment: .leading)
			Rectangle().fill(Theme.line2).frame(height: 1)
		}
		.background(.bar)
		// the site's help page (its clips show the website), in the chosen language
		.sheet(isPresented: $helpOpen) { SafariView(url: Section.web.appendingPathComponent("help")).ignoresSafeArea() }
	}
	private func label(_ s: String) -> some View { Text(s).font(Theme.sans(13.5)).foregroundStyle(Theme.soft) }
	private func navLink(_ s: String, _ r: Route) -> some View {
		NavigationLink(value: r) { label(s) }.buttonStyle(.plain)
	}
}

import SafariServices
/// a web page in the app (SFSafariViewController)
struct SafariView: UIViewControllerRepresentable {
	let url: URL
	func makeUIViewController(context: Context) -> SFSafariViewController { SFSafariViewController(url: url) }
	func updateUIViewController(_ vc: SFSafariViewController, context: Context) {}
}
/// the site's language menu: each language in its own words, the current one ticked
struct LanguageMenu: View {
	@ObservedObject private var lang = LangState.shared
	var body: some View {
		Menu {
			ForEach(Lang.all, id: \.code) { l in
				Button { Lang.choose(l.code) } label: {
					if l.code == lang.code { Label(l.name, systemImage: "checkmark") } else { Text(l.name) }
				}
			}
		} label: { Image(systemName: "globe").foregroundStyle(Theme.soft) }
		.accessibilityLabel(T("Languages"))
	}
}

extension View {
	func siteChrome() -> some View { modifier(SiteChrome()) }
}

// MARK: programmatic navigation

private struct NavPushKey: EnvironmentKey { static let defaultValue: (Route) -> Void = { _ in } }
private struct NavRootKey: EnvironmentKey { static let defaultValue: () -> Void = {} }
extension EnvironmentValues {
	/// back to the section home (the stack's root): the crumbs' first item
	var navRoot: () -> Void {
		get { self[NavRootKey.self] }
		set { self[NavRootKey.self] = newValue }
	}
	/// push a page from code (a search submit, a picker choice)
	var navPush: (Route) -> Void {
		get { self[NavPushKey.self] }
		set { self[NavPushKey.self] = newValue }
	}
}
