import SwiftUI

/// /cookbooks/indian/kitchen (cookbooks/js/kitchen.js): My Kitchen. Tabs: You can make, One away,
/// Liked, Made, Your cupboard, People, Settings; the Location menu (one cupboard per location, and the
/// people you follow). Signed out, it asks you to log in.
struct KitchenView: View {
	@State var tab: String
	@ObservedObject private var member = Member.shared
	@ObservedObject private var account = Account.shared
	@State private var idx: KitchenIndex?
	var body: some View {
		PageScroll {
			HStack(alignment: .firstTextBaseline) {
				PageHead(crumb: [(T(Section.title), .home), (T("My Kitchen"), nil)], title: T("My Kitchen"))
				Spacer()
				if account.signedIn { LocationMenu(tab: $tab) }
			}
			if !account.signedIn {
				SignInCard()
			} else if let idx {
				KitchenTabs(idx: idx, tab: $tab)
			} else {
				ProgressView().frame(maxWidth: .infinity).padding(40)
			}
		}
		.task { if idx == nil { idx = await Task.detached { KitchenIndex.shared }.value } }
		.onAppear {
			// the site's hashes: #can-make, #one-away, #liked, #made, #cupboard, #people, #settings
			let map = ["can-make": "make", "one-away": "almost", "liked": "wish", "settings": "set", "canmake": "make"]
			tab = map[tab] ?? tab
			if tab == "make" && member.loaded && member.have.isEmpty { tab = "cupboard" }
		}
	}
}

/// "Log in to keep your kitchen": the site's sign-in card (cb_login_page), with the app's sign-in
struct SignInCard: View {
	@ObservedObject private var account = Account.shared
	var body: some View {
		VStack(alignment: .leading, spacing: 14) {
			Text(T("Tick the spices and staples you have, and we'll show you what you can make.")).font(Theme.sans(17)).foregroundStyle(Theme.ink)
				.fixedSize(horizontal: false, vertical: true)
			Text(T("My Kitchen, Liked and Made are kept with your decentespresso.com account, the same as on the website.")).font(Theme.sans(15)).foregroundStyle(Theme.soft)
				.fixedSize(horizontal: false, vertical: true)
			Button { account.signIn() } label: {
				Text(T("Log in")).font(Theme.sans(16, .semibold)).foregroundStyle(.white)
					.padding(.horizontal, 22).padding(.vertical, 11)
					.background(Theme.acc, in: RoundedRectangle(cornerRadius: 10))
			}.buttonStyle(.plain).disabled(account.signingIn)
		}
		.padding(20)
		.frame(maxWidth: 560, alignment: .leading)
		.background(Theme.panel, in: RoundedRectangle(cornerRadius: 14))
		.overlay(RoundedRectangle(cornerRadius: 14).stroke(Theme.line))
	}
}

/// .kloc: the Location menu: switch, rename, new, delete; then the people you follow
struct LocationMenu: View {
	@Binding var tab: String
	@ObservedObject private var member = Member.shared
	@State private var prompt: String?
	@State private var text = ""
	@State private var confirmDelete = false
	var body: some View {
		Menu {
			ForEach(member.kitchen.locs) { l in
				Button { member.setLocation(l.id) } label: {
					if l.id == member.kitchen.cur { Label(l.name, systemImage: "checkmark") } else { Text(l.name) }
				}
			}
			Divider()
			Button(T("Rename") + "…") { text = member.kitchen.current.name; prompt = "rename" }
			Button("+ " + T("New location")) { text = ""; prompt = "new" }
			if member.kitchen.locs.count > 1 { Button(T("Delete") + "…", role: .destructive) { confirmDelete = true } }
			Divider()
			SwiftUI.Section(T("Other people's kitchens")) {
				ForEach(member.following) { p in NavigationLink(value: Route.person(p.u)) { Text(p.name) } }
				Button(T("Find people who share…")) { tab = "people" }
			}
		} label: {
			HStack(spacing: 5) {
				Text(T("Location")).font(Theme.mono(11.5)).foregroundStyle(Theme.faint)
				Text(member.kitchen.current.name).font(Theme.sans(15, .semibold)).foregroundStyle(Theme.ink).lineLimit(1)
				Image(systemName: "chevron.down").font(.system(size: 10, weight: .semibold)).foregroundStyle(Theme.faint)
			}
			.padding(.horizontal, 11).padding(.vertical, 7)
			.overlay(RoundedRectangle(cornerRadius: 9).stroke(Theme.line2))
		}
		.alert(prompt == "rename" ? T("Rename this location:") : T("Name this kitchen location (e.g. Home, Office):"), isPresented: Binding(get: { prompt != nil }, set: { if !$0 { prompt = nil } })) {
			TextField("", text: $text)
			Button(T("Cancel"), role: .cancel) { prompt = nil }
			Button(T("Save")) {
				if prompt == "rename" { member.renameLocation(text) } else { member.newLocation(text) }
				prompt = nil
			}
		}
		.confirmationDialog(T("Delete this location and its cupboard?"), isPresented: $confirmDelete, titleVisibility: .visible) {
			Button(T("Delete"), role: .destructive) { member.deleteLocation() }
		}
	}
}

private struct KitchenTabs: View {
	let idx: KitchenIndex
	@Binding var tab: String
	@ObservedObject private var member = Member.shared
	var body: some View {
		let have = member.have
		let miss = { (r: KitchenIndex.Rec) in member.missing(r.need, have) }
		let can = idx.recs.filter { miss($0).isEmpty }
		let almost = idx.recs.filter { miss($0).count == 1 }
		let liked = member.liked.compactMap(idx.rec)
		let made = member.made.sorted { (member.madeOn[$0] ?? 0) > (member.madeOn[$1] ?? 0) }.compactMap(idx.rec)
		let tabs: [(String, String, Int?)] = [("make", T("You can make"), can.count), ("almost", T("One away"), almost.count), ("wish", T("Liked"), member.liked.count),
			("made", T("Made"), member.made.count), ("cupboard", T("Your cupboard"), have.count), ("people", T("People"), nil), ("set", T("Settings"), nil)]
		VStack(alignment: .leading, spacing: 0) {
			ScrollView(.horizontal, showsIndicators: false) {
				HStack(spacing: 4) {
					ForEach(tabs, id: \.0) { t in
						Button { tab = t.0 } label: {
							HStack(spacing: 5) {
								Text(t.1)
								if let n = t.2 { Text("\(n)").foregroundStyle(tab == t.0 ? Theme.paper.opacity(0.7) : Theme.faint) }
							}
							.font(Theme.sans(14, .medium)).foregroundStyle(tab == t.0 ? Theme.paper : Theme.soft)
							.padding(.horizontal, 12).padding(.vertical, 7)
							.background(tab == t.0 ? Theme.ink : Color.clear, in: Capsule())
							.overlay(Capsule().stroke(tab == t.0 ? Color.clear : Theme.line2))
						}.buttonStyle(.plain)
					}
				}
			}
			.padding(.bottom, 22)
			switch tab {
			case "make": KitchenGrid(recs: can, idx: idx)
			case "almost": KitchenGrid(recs: almost, idx: idx)
			case "wish": KitchenGrid(recs: liked, idx: idx)
			case "made": KitchenGrid(recs: made, idx: idx)
			case "people": PeopleTab()
			case "set": SettingsTab()
			default: CupboardTab(idx: idx)
			}
		}
	}
}

/// .kgrid: dishes, then spice mixtures; each a .kcard
struct KitchenGrid: View {
	let recs: [KitchenIndex.Rec]
	let idx: KitchenIndex
	/// someone else's lists: their made dates, no Like / Made buttons of yours
	var theirMadeOn: [String: Int]? = nil
	var body: some View {
		if recs.isEmpty {
			Lede(T("Nothing here yet."))
		} else {
			let d = recs.filter { $0.kind == "dish" }, b = recs.filter { $0.kind != "dish" }
			VStack(alignment: .leading, spacing: 0) {
				if !d.isEmpty { group(T("Dishes"), d) }
				if !b.isEmpty { group(T("Spice mixtures"), b).padding(.top, 20) }
			}
		}
	}
	private func group(_ title: String, _ list: [KitchenIndex.Rec]) -> some View {
		VStack(alignment: .leading, spacing: 12) {
			(Text(title) + Text("  \(list.count)").font(Theme.mono(13)).foregroundColor(Theme.faint)).font(Theme.sans(19, .semibold)).foregroundStyle(Theme.ink)
			LazyVGrid(columns: [GridItem(.adaptive(minimum: 300), spacing: 12, alignment: .top)], alignment: .leading, spacing: 12) {
				ForEach(list) { KitchenCard(rec: $0, theirMadeOn: theirMadeOn) }
			}
		}
	}
}

/// .kcard: picture, name, subtitle, what's missing (or what to buy fresh), when made, Like and Made
struct KitchenCard: View {
	let rec: KitchenIndex.Rec
	var theirMadeOn: [String: Int]? = nil
	@ObservedObject private var member = Member.shared
	var body: some View {
		let miss = member.missing(rec.need)
		let on = theirMadeOn ?? member.madeOn
		HStack(alignment: .top, spacing: 12) {
			NavigationLink(value: Route.dish(rec.name)) {
				Pic(pic: rec.pic).frame(width: 64, height: 64).clipShape(RoundedRectangle(cornerRadius: 8))
			}.buttonStyle(.plain)
			VStack(alignment: .leading, spacing: 3) {
				NavigationLink(value: Route.dish(rec.name)) {
					Text(T(rec.name)).font(Theme.sans(16, .semibold)).foregroundStyle(Theme.ink).multilineTextAlignment(.leading)
				}.buttonStyle(.plain)
				if !rec.sub.isEmpty { Text(T(rec.sub)).font(Theme.sans(13.5)).foregroundStyle(Theme.soft) }
				if !miss.isEmpty {
					(Text(T("Missing") + ": ").fontWeight(.semibold).foregroundColor(Theme.acc) + Text(miss.map { T(Store.en(Member.label($0))) }.joined(separator: ", ")).foregroundColor(Theme.soft))
						.font(Theme.sans(13))
				} else if !rec.fresh.isEmpty {
					(Text(T("To buy fresh") + ": ").fontWeight(.semibold).foregroundColor(Theme.ink) + Text(rec.fresh.map { T(Store.en($0)) }.joined(separator: ", ")).foregroundColor(Theme.soft))
						.font(Theme.sans(13))
				}
				if let t = on[rec.dk], theirMadeOn != nil || member.isMade(rec.dk) {
					Text(T("Made {d}", ["d": Date(timeIntervalSince1970: TimeInterval(t)).formatted(date: .abbreviated, time: .omitted)]))
						.font(Theme.mono(11.5)).foregroundStyle(Theme.faint)
				}
			}
			.fixedSize(horizontal: false, vertical: true)
			Spacer(minLength: 0)
			if theirMadeOn == nil {
				VStack(spacing: 6) {
					kb("heart.fill", member.isLiked(rec.dk), T("Liked")) { member.toggleLiked(rec.dk) }
					kb("checkmark", member.isMade(rec.dk), T("Made")) { member.toggleMade(rec.dk) }
				}
			}
		}
		.padding(10)
		.overlay(RoundedRectangle(cornerRadius: 12).stroke(Theme.line))
	}
	private func kb(_ icon: String, _ on: Bool, _ label: String, _ act: @escaping () -> Void) -> some View {
		Button(action: act) {
			Image(systemName: icon).font(.system(size: 13, weight: .bold)).foregroundStyle(on ? .white : Theme.faint)
				.frame(width: 32, height: 32).background(on ? Theme.acc : Color.clear, in: Circle()).overlay(Circle().stroke(on ? Theme.acc : Theme.line2))
		}.buttonStyle(.plain).accessibilityLabel(label).accessibilityAddTraits(on ? .isSelected : [])
	}
}

/// Your cupboard: search, what to get next, each cupboard kind's chips (have / all), spice mixtures
private struct CupboardTab: View {
	let idx: KitchenIndex
	@ObservedObject private var member = Member.shared
	@State private var q = ""
	var body: some View {
		let have = member.have
		let ql = q.lowercased()
		let match = { (i: KitchenIndex.Ing) in ql.isEmpty || i.en.lowercased().contains(ql) || i.name.lowercased().contains(ql) || i.indian.lowercased().contains(ql) }
		var gain: [String: Int] = [:]
		for r in idx.recs {
			let m = member.missing(r.need, have)
			if m.count == 1 && !m[0].hasPrefix("@") { gain[m[0], default: 0] += 1 }
		}
		let next = gain.keys.sorted { gain[$0]! != gain[$1]! ? gain[$0]! > gain[$1]! : $0 < $1 }.prefix(6)
		let blends = idx.recs.filter { $0.kind == "blend" && (ql.isEmpty || $0.name.lowercased().contains(ql)) }
		let ready = blends.filter { have.contains("@" + $0.name) || member.missing($0.need, have).isEmpty }
		let short = blends.filter { r in !ready.contains(r) }
		return VStack(alignment: .leading, spacing: 0) {
			Lede(T("Tick the spices and staples you have, and we'll show you what you can make."))
			TextField(T("Search ingredients"), text: $q)
				.font(Theme.sans(16)).textInputAutocapitalization(.never).autocorrectionDisabled()
				.padding(.horizontal, 14).padding(.vertical, 10)
				.overlay(RoundedRectangle(cornerRadius: 10).stroke(Theme.line2))
				.frame(maxWidth: 480).padding(.bottom, 10)
			if !next.isEmpty && ql.isEmpty {
				head(T("What to get next"), nil)
				chips(next.map { n in
					let i = idx.ings.first { $0.name == n }
					return AnyView(IngToggle(name: n, en: i?.en ?? Store.cap(n), indian: i?.indian ?? "", pic: i?.pic, from: i?.from ?? "", extra: T("unlocks {n} more", ["n": gain[n]!])))
				})
			}
			ForEach(KitchenIndex.kinds, id: \.self) { k in
				let g = idx.ings.filter { $0.pantry && $0.kind == k && match($0) }
				if !g.isEmpty {
					head(T(Store.cap(k)), "\(g.filter { member.hasIng($0.name, have) }.count)/\(g.count)")
					chips(g.map { i in AnyView(IngToggle(name: i.name, en: i.en, indian: i.indian, pic: i.pic, from: i.from)) })
				}
			}
			if !ready.isEmpty {
				head(T("Spice mixtures you have or can make"), "\(ready.count)")
				chips(ready.map { AnyView(MixToggle(rec: $0)) })
			}
			if !short.isEmpty {
				head(T("Spice mixtures you'd need more for"), "\(short.count)")
				Text(T("Each lists what it still needs. Bought a jar ready-made? Tick it.")).font(Theme.sans(14)).foregroundStyle(Theme.soft).padding(.bottom, 10)
				chips(short.map { AnyView(MixToggle(rec: $0)) })
			}
		}
	}
	private func head(_ t: String, _ n: String?) -> some View {
		(Text(t) + Text(n.map { "  " + $0 } ?? "").font(Theme.mono(13)).foregroundColor(Theme.faint))
			.font(Theme.sans(19, .semibold)).foregroundStyle(Theme.ink).padding(.top, 24).padding(.bottom, 12)
	}
	private func chips(_ views: [AnyView]) -> some View {
		LazyVGrid(columns: [GridItem(.adaptive(minimum: 200), spacing: 8, alignment: .top)], alignment: .leading, spacing: 8) {
			ForEach(Array(views.enumerated()), id: \.offset) { $0.element }
		}
	}
}

/// .kchip: an ingredient you tick; a ground spice covered by its whole one says "from your …"
struct IngToggle: View {
	let name: String
	let en: String
	let indian: String
	let pic: Picture?
	var from = ""
	var extra = ""
	@ObservedObject private var member = Member.shared
	var body: some View {
		let on = member.hasIng(name)
		let viaWhole = on && !member.have.contains(name)
		Button { member.toggleHave(name) } label: {
			ChipBody(on: on, pic: pic, title: en, sub: indian, notes: [viaWhole ? T("from your {x}", ["x": T(Store.en(from))]) : "", extra].filter { !$0.isEmpty })
		}.buttonStyle(.plain)
	}
}
struct MixToggle: View {
	let rec: KitchenIndex.Rec
	@ObservedObject private var member = Member.shared
	var body: some View {
		let on = member.have.contains("@" + rec.name)
		let miss = on ? [] : member.missing(rec.need)
		Button { member.toggleHave("@" + rec.name) } label: {
			ChipBody(on: on, pic: rec.pic, title: T(rec.name), sub: T(rec.sub),
					 notes: [miss.isEmpty ? (on ? "" : T("You can make this")) : T("Needs") + ": " + miss.map { T(Store.en(Member.label($0))) }.joined(separator: ", ")].filter { !$0.isEmpty })
		}.buttonStyle(.plain)
	}
}
struct ChipBody: View {
	let on: Bool
	let pic: Picture?
	let title: String
	let sub: String
	let notes: [String]
	var body: some View {
		HStack(spacing: 10) {
			Pic(pic: pic).frame(width: 38, height: 38).clipShape(RoundedRectangle(cornerRadius: 6)).opacity(pic == nil ? 0 : 1)
			VStack(alignment: .leading, spacing: 1) {
				Text(title).font(Theme.sans(14.5, .semibold)).foregroundStyle(Theme.ink).multilineTextAlignment(.leading)
				if !sub.isEmpty { Text(sub).font(Theme.sans(12.5)).italic().foregroundStyle(Theme.soft).lineLimit(1) }
				ForEach(notes, id: \.self) { Text($0).font(Theme.sans(12)).foregroundStyle(Theme.acc).multilineTextAlignment(.leading) }
			}
			Spacer(minLength: 0)
			Image(systemName: on ? "checkmark.circle.fill" : "circle").foregroundStyle(on ? Theme.acc : Theme.line2)
		}
		.padding(.leading, 6).padding(.trailing, 10).padding(.vertical, 6)
		.background(on ? Theme.acc.opacity(0.07) : Color.clear, in: RoundedRectangle(cornerRadius: 10))
		.overlay(RoundedRectangle(cornerRadius: 10).stroke(on ? Theme.acc : Theme.line))
		.contentShape(Rectangle())
	}
}

/// People: members who share what they made or liked; Add puts them in the Location menu
private struct PeopleTab: View {
	@ObservedObject private var member = Member.shared
	@State private var people: [Member.Sharer]?
	var body: some View {
		VStack(alignment: .leading, spacing: 0) {
			if let people {
				if people.isEmpty { Lede(T("Nobody shares their lists yet.")) }
				else {
					Lede(T("Members who share what they made or liked. Add them to see their lists under Location."))
					ForEach(people) { p in
						let f = member.following.contains { $0.u == p.u }
						HStack(spacing: 12) {
							NavigationLink(value: Route.person(p.u)) { Text(p.name).font(Theme.sans(16, .semibold)).foregroundStyle(Theme.ink) }.buttonStyle(.plain)
							Text([p.made >= 0 ? T("{n} made", ["n": p.made]) : nil, p.wish >= 0 ? T("{n} liked", ["n": p.wish]) : nil].compactMap { $0 }.joined(separator: " · "))
								.font(Theme.mono(12)).foregroundStyle(Theme.faint)
							Spacer()
							Button { if f { member.unfollow(p.u) } else { member.follow(.init(u: p.u, name: p.name)) } } label: {
								Text(f ? T("Remove") : T("Add")).font(Theme.mono(12)).foregroundStyle(Theme.acc)
									.padding(.horizontal, 12).padding(.vertical, 5).overlay(RoundedRectangle(cornerRadius: 8).stroke(Theme.line2))
							}.buttonStyle(.plain)
						}
						.padding(.vertical, 10)
						.overlay(alignment: .top) { Rectangle().fill(Theme.line).frame(height: 1) }
					}
				}
			} else {
				ProgressView().padding(20)
			}
		}
		.task { people = await member.sharers() ?? [] }
	}
}

/// Settings: Share (what I made / liked, the name others see, my pages to share) and Appearance
private struct SettingsTab: View {
	@ObservedObject private var member = Member.shared
	@AppStorage(Appearance.key) private var theme = "system"
	@State private var editingName = false
	@State private var name = ""
	@State private var nameErr = ""
	@State private var copied = ""
	var body: some View {
		let share = member.share ?? .init(made: true, liked: true)
		VStack(alignment: .leading, spacing: 14) {
			H2(T("Share"), bottom: 0)
			Toggle(isOn: Binding(get: { share.made }, set: { member.setShare(.init(made: $0, liked: share.liked)) })) { Text(T("Share what I made")).font(Theme.sans(15.5)) }
				.toggleStyle(CheckToggle())
			Toggle(isOn: Binding(get: { share.liked }, set: { member.setShare(.init(made: share.made, liked: $0)) })) { Text(T("Share what I liked")).font(Theme.sans(15.5)) }
				.toggleStyle(CheckToggle())
			if member.shareName.isEmpty && !editingName {
				Text(T("Your account has no name, so you aren't listed for others to add. Add a name to your account to share.")).font(Theme.sans(14)).foregroundStyle(Theme.soft)
					.fixedSize(horizontal: false, vertical: true)
			} else if !editingName {
				Text(T("Members who add you see what you share, listed as {name}", ["name": member.shareName])).font(Theme.sans(14)).foregroundStyle(Theme.soft)
					.fixedSize(horizontal: false, vertical: true)
			}
			if editingName {
				VStack(alignment: .leading, spacing: 8) {
					Eye(T("Name other members see"))
					TextField("", text: $name).font(Theme.sans(16)).padding(.horizontal, 12).padding(.vertical, 8)
						.overlay(RoundedRectangle(cornerRadius: 8).stroke(Theme.line2)).frame(maxWidth: 320)
					Text(T("This name is also used in Decent Cocktails.")).font(Theme.sans(13)).foregroundStyle(Theme.faint)
					if !nameErr.isEmpty { Text(nameErr).font(Theme.sans(13)).foregroundStyle(Theme.acc) }
					HStack(spacing: 10) {
						Button(T("Save")) { Task { if let e = await member.setShareName(name) { nameErr = e } else { editingName = false } } }
						Button(T("Cancel")) { editingName = false; nameErr = "" }.foregroundStyle(Theme.soft)
					}.font(Theme.sans(15, .semibold))
				}
			} else {
				Button(T("Name other members see") + "…") { name = member.shareName; editingName = true }.font(Theme.sans(14.5)).foregroundStyle(Theme.acc)
			}
			if member.userid > 0 {
				Text(T("Your pages to share with other members:")).font(Theme.sans(14.5)).foregroundStyle(Theme.soft).padding(.top, 6)
				ForEach([("made", T("What I made")), ("liked", T("What I liked"))], id: \.0) { k in
					if let u = member.shareURL(k.0) {
						HStack(spacing: 10) {
							Text(k.1).font(Theme.sans(14.5, .semibold))
							Text(u.absoluteString).font(Theme.mono(12)).foregroundStyle(Theme.faint).lineLimit(1).truncationMode(.middle)
							ShareLink(item: u) { Image(systemName: "square.and.arrow.up") }
							Button(copied == k.0 ? T("Copied") : T("Copy")) {
								UIPasteboard.general.url = u; copied = k.0
								DispatchQueue.main.asyncAfter(deadline: .now() + 1.6) { if copied == k.0 { copied = "" } }
							}.font(Theme.mono(12))
						}
					}
				}
			}
			H2(T("Appearance"), bottom: 0).padding(.top, 22)
			Picker(T("Appearance"), selection: $theme) {
				Text(T("System")).tag("system"); Text(T("Light")).tag("light"); Text(T("Dark")).tag("dark")
			}.pickerStyle(.segmented).frame(maxWidth: 360)
			Text(T("System follows your device's light or dark setting.")).font(Theme.sans(13.5)).foregroundStyle(Theme.faint)
		}
		.onAppear { member.openedSettings() }
	}
}

/// Someone's shared kitchen: their Liked and Made, only the lists they share
struct PersonView: View {
	let u: Int
	@ObservedObject private var member = Member.shared
	@State private var s: Member.Shared?
	@State private var tab = "wish"
	@State private var idx: KitchenIndex?
	var body: some View {
		PageScroll {
			PageHead(crumb: [(T(Section.title), .home), (T("My Kitchen"), .kitchen("people")), (s?.name ?? "", nil)],
					 title: T("{name}'s kitchen", ["name": s?.name ?? "…"]))
			if let s, let idx {
				if s.gone {
					Lede(T("{name} no longer shares their lists.", ["name": s.name]))
				} else {
					let tabs = [("wish", T("They Liked"), s.wish), ("made", T("They Made"), s.made.map { m in m.sorted { (s.madeOn[$0] ?? 0) > (s.madeOn[$1] ?? 0) } })].filter { $0.2 != nil }
					HStack(spacing: 6) {
						ForEach(tabs, id: \.0) { t in
							Button { tab = t.0 } label: {
								Text("\(t.1) \(t.2!.count)").font(Theme.sans(14, .medium)).foregroundStyle(tab == t.0 ? Theme.paper : Theme.soft)
									.padding(.horizontal, 12).padding(.vertical, 7)
									.background(tab == t.0 ? Theme.ink : Color.clear, in: Capsule()).overlay(Capsule().stroke(Theme.line2))
							}.buttonStyle(.plain)
						}
						Spacer()
						let f = member.following.contains { $0.u == u }
						Button(f ? T("Remove") : T("Add")) { if f { member.unfollow(u) } else { member.follow(.init(u: u, name: s.name)) } }
							.font(Theme.mono(12.5)).foregroundStyle(Theme.acc)
					}.padding(.bottom, 20)
					let keys = (tabs.first { $0.0 == tab } ?? tabs.first)?.2 ?? []
					let list = keys.compactMap(idx.rec)
					if keys.isEmpty { Lede(tab == "made" ? T("Nothing marked made yet.") : T("Nothing liked yet.")) }
					else {
						KitchenGrid(recs: list, idx: idx, theirMadeOn: s.madeOn)
						if keys.count > list.count { Lede(T("{n} more in other cookbooks", ["n": keys.count - list.count])).padding(.top, 14) }
					}
				}
			} else {
				ProgressView().frame(maxWidth: .infinity).padding(40)
			}
		}
		.task {
			idx = await Task.detached { KitchenIndex.shared }.value
			s = await member.shared(u)
			if s?.wish == nil { tab = "made" }
		}
	}
}
