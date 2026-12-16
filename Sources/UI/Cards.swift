import SwiftUI

/// .cards: the recipe card grid (2-up on phones, auto-fill 210px wider). Signed in with something in
/// My Kitchen, each card says what's missing, and "Hide what I can't make" hides those
/// (kitchen_marks.js).
struct CardGrid: View {
	let ids: [Int]
	/// show this many, then "Show more" (nil: all)
	var limit: Int? = nil
	/// what the empty grid says (nil: nothing, the grid just isn't there)
	var empty: String? = nil
	@ObservedObject private var member = Member.shared
	@ObservedObject private var account = Account.shared
	@Environment(\.vw) private var vw
	@State private var shownCount: Int?
	var body: some View {
		let have = member.have
		let marking = account.signedIn && !have.isEmpty
		let hide = marking && member.hideUnmakeable
		let idx = marking ? KitchenIndex.shared : nil
		let miss: (Int) -> [String] = { id in
			guard let idx, let r = idx.rec(Store.card(id).dk) else { return [] }
			return member.missing(r.need, have).map(Member.label)
		}
		let visible = hide ? ids.filter { miss($0).isEmpty } : ids
		let n = min(visible.count, shownCount ?? limit ?? visible.count)
		VStack(alignment: .leading, spacing: 14) {
			if ids.isEmpty, let empty {
				Text(empty).font(Theme.mono(13.5)).foregroundStyle(Theme.faint).padding(.vertical, 20)
			}
			if hide && visible.count < ids.count { HideNote() }
			if !ids.isEmpty && visible.isEmpty {
				Text(T("None of these can be made with what's in My Kitchen.")).font(Theme.mono(13.5)).foregroundStyle(Theme.faint).padding(.vertical, 10)
			}
			LazyVGrid(columns: Self.columns(vw), alignment: .leading, spacing: Theme.phone(vw) ? 14 : 26) {
				ForEach(visible.prefix(n), id: \.self) { id in
					NavigationLink(value: Route.dish(Store.card(id).name)) {
						DishCard(card: Store.card(id), missing: marking ? miss(id) : nil)
					}.buttonStyle(.plain)
				}
			}
			if n < visible.count {
				HStack(spacing: 10) {
					Button { shownCount = n + (limit ?? 12) * 2 } label: { MoreButton(label: T("Show more")) }.buttonStyle(.plain)
					Button { shownCount = visible.count } label: { MoreButton(label: T("Show all {n}", ["n": visible.count])) }.buttonStyle(.plain)
				}
			}
		}
	}
	/// .cards: as many 210px+ columns as fit (gap 26 x 34); phones two (gap 14)
	static func columns(_ vw: CGFloat) -> [GridItem] {
		Theme.phone(vw) ? Array(repeating: GridItem(.flexible(), spacing: 14, alignment: .top), count: 2)
			: [GridItem(.adaptive(minimum: 210), spacing: 26, alignment: .top)]
	}
	/// how many cards are in two rows at this width (the dishes page's first cut)
	static func twoRows(_ vw: CGFloat, _ cw: CGFloat) -> Int {
		Theme.phone(vw) ? 4 : 2 * max(1, Int((cw + 26) / (210 + 26)))
	}
}

/// .morebar button
struct MoreButton: View {
	let label: String
	var body: some View {
		Text(label).font(Theme.mono(12.5)).foregroundStyle(Theme.acc)
			.padding(.horizontal, 14).padding(.vertical, 8)
			.overlay(RoundedRectangle(cornerRadius: 8).stroke(Theme.line2))
	}
}

/// "Showing only what you can make with My Kitchen. My Kitchen · Show all"
struct HideNote: View {
	var body: some View {
		FlowLayout(spacing: 6, lineSpacing: 4) {
			Text(T("Showing only what you can make with My Kitchen.")).foregroundStyle(Theme.soft)
			NavigationLink(value: Route.kitchen("make")) { Text(T("My Kitchen")).foregroundStyle(Theme.acc).underline() }.buttonStyle(.plain)
			Text("·").foregroundStyle(Theme.faint)
			Button { Member.shared.setHideUnmakeable(false) } label: { Text(T("Show all")).foregroundStyle(Theme.acc).underline() }.buttonStyle(.plain)
		}
		.font(Theme.sans(14))
		.padding(.horizontal, 14).padding(.vertical, 9)
		.frame(maxWidth: .infinity, alignment: .leading)
		.background(Theme.panel, in: RoundedRectangle(cornerRadius: 10))
		.overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.line))
	}
}

/// "Hide what I can't make", beside a page's filters (kitchen_marks.js), signed in with a kitchen
struct HideToggle: View {
	@ObservedObject private var member = Member.shared
	@ObservedObject private var account = Account.shared
	var body: some View {
		if account.signedIn && !member.have.isEmpty {
			Toggle(isOn: Binding(get: { member.hideUnmakeable }, set: { member.setHideUnmakeable($0) })) {
				Text(T("Hide what I can't make")).font(Theme.sans(14)).foregroundStyle(Theme.soft)
			}
			.toggleStyle(CheckToggle())
		}
	}
}
struct CheckToggle: ToggleStyle {
	func makeBody(configuration c: Configuration) -> some View {
		Button { c.isOn.toggle() } label: {
			HStack(spacing: 7) {
				Image(systemName: c.isOn ? "checkmark.square.fill" : "square").foregroundStyle(c.isOn ? Theme.acc : Theme.faint)
				c.label
			}
		}.buttonStyle(.plain)
	}
}

/// .card: the dish photo (or a strip of its ingredients), name, subtitle, what's missing
struct DishCard: View {
	let card: Store.Card
	/// what My Kitchen lacks for it ("Missing: …"); nil = say nothing
	var missing: [String]? = nil
	/// a line under the subtitle (a similar dish's comparison, when it was made)
	var extra: AnyView? = nil
	@ObservedObject private var member = Member.shared
	@Environment(\.vw) private var vw
	var body: some View {
		let phone = Theme.phone(vw)
		VStack(alignment: .leading, spacing: 0) {
			CardViz(card: card, height: phone ? 104 : 120)
				.overlay(alignment: .topTrailing) { MarkBadge(wish: member.isLiked(card.dk), made: member.isMade(card.dk)) }
				.padding(.bottom, 12)
			HStack(alignment: .firstTextBaseline, spacing: 7) {
				VegMark(veg: card.veg).alignmentGuide(.firstTextBaseline) { $0[.bottom] - 2 }
				Text(T(card.name)).font(Theme.sans(phone ? 16.5 : 18.9, .semibold)).kerning(-0.19).foregroundStyle(Theme.ink)
					.lineSpacing(-1).fixedSize(horizontal: false, vertical: true)
			}
			if !card.subtitle.isEmpty && card.subtitle.lowercased() != card.name.lowercased() {
				Text(T(card.subtitle)).font(Theme.sans(phone ? 12.8 : 13.6)).foregroundStyle(Theme.soft).lineSpacing(2)
					.padding(.top, 4).fixedSize(horizontal: false, vertical: true)
			}
			if let m = missing, !m.isEmpty {
				(Text(T("Missing") + ":").fontWeight(.semibold).foregroundColor(Theme.acc) + Text(" " + m.map { T(Store.en($0)) }.joined(separator: ", ")).foregroundColor(Theme.soft))
					.font(Theme.sans(12.2)).lineSpacing(2).padding(.top, 6).fixedSize(horizontal: false, vertical: true)
			}
			if let extra { extra }
			Spacer(minLength: 0)
		}
		.padding(phone ? 10 : 14)
		.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
		.background(Theme.paper)
		.overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.line))
		.contentShape(Rectangle())
	}
}

/// .card .viz: the photo, or up to five ingredient thumbnails side by side, or "no masala"
struct CardViz: View {
	let card: Store.Card
	var height: CGFloat = 120
	var body: some View {
		Group {
			if let p = card.photo {
				Pic(pic: p, bg: nil)
			} else if !card.pics.isEmpty {
				HStack(spacing: 2) {
					ForEach(Array(card.pics.enumerated()), id: \.offset) { _, p in
						Pic(pic: p, bg: nil).frame(maxWidth: 64, maxHeight: 64)
					}
				}
			} else {
				Text(T("no masala")).font(Theme.mono(11.2)).foregroundStyle(Color(hex: 0x9B9B92))
			}
		}
		.frame(height: height).frame(maxWidth: .infinity)
		.picBG(card.photo.map { [$0] } ?? card.pics)
		.clipShape(RoundedRectangle(cornerRadius: 8))
	}
}

/// .vd: the vegetarian mark (a green dot in a square), or the non-vegetarian one (red)
struct VegMark: View {
	let veg: Bool
	var size: CGFloat = 11
	var body: some View {
		let c = veg ? Theme.veg : Theme.nonveg
		RoundedRectangle(cornerRadius: 2).stroke(c, lineWidth: 1.4)
			.overlay(Circle().fill(c).padding(size * 0.25))
			.frame(width: size, height: size)
			.accessibilityLabel(T(veg ? "Vegetarian" : "Non-vegetarian"))
	}
}

/// .cmk: a heart (liked) and/or check (made) in the top right of a card's picture; when both, the
/// check sits small on the heart. Fixed colours: the picture is white in dark mode too.
struct MarkBadge: View {
	let wish: Bool
	let made: Bool
	var body: some View {
		if wish || made {
			ZStack {
				if wish { Image(systemName: "heart.fill").font(.system(size: 16)).foregroundStyle(Color(hex: 0xFF3B1D)) }
				if made { Image(systemName: "checkmark").font(.system(size: wish ? 9 : 15, weight: .heavy)).foregroundStyle(Color(hex: 0x0A0A0A)).offset(y: wish ? -1 : 0) }
			}
			.frame(width: 18, height: 18).opacity(0.3).padding(4)
			.accessibilityElement().accessibilityLabel([wish ? T("Like") : nil, made ? T("Made") : nil].compactMap { $0 }.joined(separator: " · "))
		}
	}
}

/// .ctog: the course toggle (All, Dishes, Breads...), the current one dark
struct CourseToggle: View {
	@Binding var course: String
	var body: some View {
		FlowLayout(spacing: 2, lineSpacing: 2) {
			ForEach(Store.courses, id: \.key) { c in
				Button { course = c.key } label: {
					Text(T(c.label)).font(Theme.mono(11.8)).lineLimit(1)
						.foregroundStyle(c.key == course ? Theme.paper : Theme.soft)
						.padding(.horizontal, 9).padding(.vertical, 4)
						.background(c.key == course ? Theme.ink : Color.clear, in: Capsule())
				}.buttonStyle(.plain)
			}
		}
	}
}

/// .srow: a main ingredient's row: thumbnail and name, a bar against the first, the count
struct MainRow: View {
	let main: Store.Main
	let max: Int
	let route: Route
	@Environment(\.vw) private var vw
	var body: some View {
		NavigationLink(value: route) {
			VStack(spacing: 0) {
				Rectangle().fill(Theme.line).frame(height: 1)
				HStack(spacing: Theme.phone(vw) ? 10 : 18) {
					HStack(spacing: 11) {
						Pic(pic: main.img).frame(width: 36, height: 36).clipShape(RoundedRectangle(cornerRadius: 7))
						Text(T(main.name)).font(Theme.sans(Theme.phone(vw) ? 17 : 19.2, .semibold)).kerning(-0.19).foregroundStyle(Theme.ink).lineLimit(1)
					}
					.frame(maxWidth: .infinity, alignment: .leading)
					GeometryReader { g in
						ZStack(alignment: .leading) {
							Capsule().fill(Theme.line)
							Capsule().fill(Theme.acc).frame(width: g.size.width * CGFloat(main.n) / CGFloat(Swift.max(1, max)))
						}
					}
					.frame(width: Theme.phone(vw) ? 60 : nil, height: 6)
					.frame(maxWidth: Theme.phone(vw) ? 60 : .infinity)
					Text("\(main.n)").font(Theme.mono(13.4)).foregroundStyle(Theme.ink).frame(minWidth: 28, alignment: .trailing)
					Text("→").font(Theme.mono(13.4)).foregroundStyle(Theme.faint)
				}
				.padding(.vertical, 12).padding(.horizontal, 6)
			}
			.contentShape(Rectangle())
		}.buttonStyle(.plain)
	}
}

/// .more: "All 40 main ingredients →"
struct MoreLink: View {
	let label: String
	let route: Route
	var body: some View {
		NavigationLink(value: route) {
			Text("\(label) →").font(Theme.mono(13)).foregroundStyle(Theme.acc)
		}.buttonStyle(.plain).padding(.top, 16)
	}
}

/// .lede
struct Lede: View {
	let text: String
	init(_ t: String) { text = t }
	var body: some View {
		Text(text).font(Theme.sans(16.5)).foregroundStyle(Theme.soft).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
			.padding(.bottom, 24)
	}
}
