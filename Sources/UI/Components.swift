import SwiftUI
import UIKit

// MARK: pictures

/// A picture, decoded once and cached.
final class PicCache {
	static let shared = NSCache<NSURL, UIImage>()
	static func image(_ url: URL) -> UIImage? {
		if let i = shared.object(forKey: url as NSURL) { return i }
		// decoded here, once, rather than lazily on SwiftUI's image threads: many AVIFs decoding at
		// once there deadlocked ImageIO (the cocktails app's Your Bar hung on a blank screen)
		guard url.isFileURL, let raw = UIImage(contentsOfFile: url.path) else { return nil }
		let i = raw.preparingForDisplay() ?? raw
		shared.setObject(i, forKey: url as NSURL)
		return i
	}
	/// a picture from the website (the full dark cut-outs), kept in the caches folder
	static func cachedRemote(_ url: URL) -> URL {
		let dir = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0].appendingPathComponent("pictures")
		try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
		return dir.appendingPathComponent(url.path.replacingOccurrences(of: "/", with: "_"))
	}
}

/// A picture fitted into its frame (object-fit:contain), on white like the site's picture boxes; in
/// dark mode the cut-out where there is one, with no white behind it (cb_add_dark). A full-size
/// picture's cut-out comes from the website (the bundle has only its thumbnail, shown meanwhile).
struct Pic: View {
	let pic: Picture?
	var bg: Color? = Theme.picBG
	@Environment(\.colorScheme) private var scheme
	@State private var remote: UIImage?
	var body: some View {
		let dark = scheme == .dark ? pic?.darkThumb : nil
		ZStack {
			if let bg, dark == nil { bg }
			if let remote, dark != nil {
				Image(uiImage: remote).resizable().interpolation(.high).aspectRatio(contentMode: .fit)
			} else if let url = dark ?? pic?.url, let img = PicCache.image(url) {
				Image(uiImage: img).resizable().interpolation(.high).aspectRatio(contentMode: .fit)
			}
		}
		.task(id: scheme == .dark && pic?.thumb == false ? pic?.key : nil) {
			guard scheme == .dark, let p = pic, !p.thumb, let u = p.darkRemote else { return }
			let f = PicCache.cachedRemote(u)
			if let i = PicCache.image(f) { remote = i; return }
			guard let (d, r) = try? await URLSession.shared.data(from: u), (r as? HTTPURLResponse)?.statusCode == 200 else { return }
			try? d.write(to: f)
			remote = PicCache.image(f)
		}
	}
}

/// the white behind pictures (.card .viz), which goes in dark mode when every picture in it has its
/// cut-out (the site's picture:has(source[data-dark]))
struct PicBG: ViewModifier {
	let pics: [Picture?]
	@Environment(\.colorScheme) private var scheme
	func body(content: Content) -> some View {
		let clear = scheme == .dark && !pics.isEmpty && pics.allSatisfy { $0?.darkThumb != nil }
		content.background(clear ? Color.clear : Theme.picBG)
	}
}
extension View {
	func picBG(_ pics: Picture?...) -> some View { modifier(PicBG(pics: pics)) }
	func picBG(_ pics: [Picture?]) -> some View { modifier(PicBG(pics: pics)) }
}

// MARK: page structure

/// .wrap: the page column with the site's side gutters
struct PageScroll<Content: View>: View {
	@ViewBuilder var content: Content
	var body: some View {
		GeometryReader { geo in
			ScrollView {
				VStack(alignment: .leading, spacing: 0) { content }
					// the layout follows the whole window's width (what the site's media queries see:
					// Safari counts a landscape iPhone's notch margins), sizes the space really there
					.environment(\.vw, geo.size.width + geo.safeAreaInsets.leading + geo.safeAreaInsets.trailing)
					.environment(\.cw, min(geo.size.width, 1180) - 2 * Theme.gutter(geo.size.width))
					.padding(.horizontal, Theme.gutter(geo.size.width))
					.frame(maxWidth: 1180, alignment: .leading)
					.frame(maxWidth: .infinity)
					.padding(.bottom, 40)
			}
			.background(Theme.paper)
		}
	}
}

/// the window's width, as the site's CSS media queries see the viewport: pages pick the site's
/// layout for it (Theme.phone < 700 = pdt_mobile.css, Theme.narrow <= 860 = one column)
private struct VWKey: EnvironmentKey { static let defaultValue: CGFloat = 402 }
/// the page column's width (the window inside the safe area, at most 1180, less the gutters)
private struct CWKey: EnvironmentKey { static let defaultValue: CGFloat = 370 }
extension EnvironmentValues {
	var cw: CGFloat {
		get { self[CWKey.self] }
		set { self[CWKey.self] = newValue }
	}
	var vw: CGFloat {
		get { self[VWKey.self] }
		set { self[VWKey.self] = newValue }
	}
}

/// a view built for the window's width (the site's media queries): VW { vw in ... }
struct VW<Content: View>: View {
	@Environment(\.vw) private var vw
	@ViewBuilder let content: (CGFloat) -> Content
	var body: some View { content(vw) }
}
/// a view built for the page column's width: CW { cw in ... }
struct CW<Content: View>: View {
	@Environment(\.cw) private var cw
	@ViewBuilder let content: (CGFloat) -> Content
	var body: some View { content(cw) }
}

/// .crumb: Indian cooking / Dishes / Butter Chicken (mono, faint); the last item is the current page
struct Crumb: View {
	let items: [(String, Route?)]
	@Environment(\.navRoot) private var toRoot
	/// the first item, the section's home ("Indian cooking"), goes back to the root
	private var shown: [(String, Route?, root: Bool)] {
		items.enumerated().map { i, it in (it.0, it.1, i == 0 && it.1 == .home) }
	}
	var body: some View {
		FlowLayout(spacing: 9, lineSpacing: 4) {
			ForEach(Array(shown.enumerated()), id: \.offset) { i, it in
				HStack(spacing: 9) {
					if i > 0 { Text("/").foregroundStyle(Theme.faint) }
					if it.root {
						Button { toRoot() } label: { Text(it.0).foregroundStyle(Theme.faint) }.buttonStyle(.plain)
					} else if let r = it.1 {
						NavigationLink(value: r) { Text(it.0).foregroundStyle(Theme.faint) }.buttonStyle(.plain)
					} else {
						Text(it.0).foregroundStyle(Theme.faint)
					}
				}
			}
		}
		.font(Theme.mono(12))
		.padding(.bottom, 14)
	}
}

/// .phead: breadcrumb, big title, optional mono sub line
struct PageHead: View {
	var crumb: [(String, Route?)] = []
	let title: String
	var sub: String? = nil
	var body: some View {
		VStack(alignment: .leading, spacing: 0) {
			if !crumb.isEmpty { Crumb(items: crumb) }
			H1(title)
			if let sub { Text(sub).font(Theme.mono(13)).foregroundStyle(Theme.soft).padding(.top, 10) }
		}
		.padding(.top, 10)
		.padding(.bottom, 22)
	}
}

/// .phead h1: clamp(2rem,5vw,3.2rem), tight leading
struct H1: View {
	let text: String
	init(_ t: String) { text = t }
	@Environment(\.vw) private var vw
	var body: some View {
		// .phead h1: clamp(2rem, 5vw, 3.2rem), letter-spacing -.025em
		let size = min(51.2, max(32, vw * 0.05))
		Text(text).font(Theme.sans(size, .semibold)).kerning(-size * 0.025).lineSpacing(-size * 0.1).foregroundStyle(Theme.ink)
			.fixedSize(horizontal: false, vertical: true)
	}
}

/// a pair page's h1: "Gin + Rum", the second half faint, at the page title's size
struct H1Pair: View {
	let a: String
	let b: String
	@Environment(\.vw) private var vw
	var body: some View {
		let size = min(51.2, max(32, vw * 0.05))
		(Text(a) + Text(" + \(b)").foregroundColor(Theme.faint))
			.font(Theme.sans(size, .semibold)).kerning(-size * 0.025).lineSpacing(-size * 0.1).foregroundStyle(Theme.ink)
			.fixedSize(horizontal: false, vertical: true)
	}
}

/// section.blk: a block with a top rule
struct Block<Content: View>: View {
	var rule = true
	var top: CGFloat = 38
	@ViewBuilder var content: Content
	var body: some View {
		VStack(alignment: .leading, spacing: 0) {
			if rule { Rectangle().fill(Theme.line).frame(height: 1).padding(.horizontal, -40) }
			content.padding(.top, top)
		}
		.padding(.bottom, 4)
	}
}

/// .sh: section head: title, a hairline to the right, then a count and/or a pill link
struct SectionHead<Trailing: View>: View {
	let title: String
	var count: Int? = nil
	@ViewBuilder var trailing: Trailing
	var body: some View {
		// one line when the title fits beside the link; on a narrow screen the link goes under it
		ViewThatFits(in: .horizontal) {
			HStack(alignment: .firstTextBaseline, spacing: 14) {
				titleText.fixedSize()
				rule
				trailing
			}
			VStack(alignment: .leading, spacing: 10) {
				HStack(alignment: .firstTextBaseline, spacing: 14) {
					titleText.fixedSize(horizontal: false, vertical: true)
					rule
				}
				trailing
			}
		}
		.padding(.bottom, 22)
	}
	private var titleText: some View {
		Text(title).font(Theme.sans(22, .semibold)).kerning(-0.3).foregroundStyle(Theme.ink)
	}
	@ViewBuilder private var rule: some View {
		Rectangle().fill(Theme.line).frame(height: 1).frame(minWidth: 10).alignmentGuide(.firstTextBaseline) { $0[.bottom] + 6 }
		if let count { Text("\(count)").font(Theme.mono(12)).foregroundStyle(Theme.faint) }
	}
}
extension SectionHead where Trailing == EmptyView {
	init(title: String, count: Int? = nil) { self.title = title; self.count = count; trailing = EmptyView() }
}

/// .sh a: the accent pill link at the end of a section head ("All →")
struct PillLink: View {
	let label: String
	let route: Route
	var body: some View {
		NavigationLink(value: route) {
			Text("\(label) →").font(Theme.mono(12)).foregroundStyle(Theme.acc).lineLimit(1)
				.padding(.horizontal, 10).padding(.vertical, 4)
				.overlay(RoundedRectangle(cornerRadius: 7).stroke(Theme.line2))
				.fixedSize()
		}.buttonStyle(.plain)
	}
}

/// .eye: small mono upper-case label
struct Eye: View {
	let text: String
	init(_ t: String) { text = t }
	var body: some View {
		Text(text.uppercased()).font(Theme.mono(11.5)).kerning(0.5).foregroundStyle(Theme.faint)
	}
}

// MARK: chips and rows

/// .lchip: mono upper-case chip, optional picture, count, selected (×) or dashed reset
struct Chip: View {
	let label: String
	var image: Picture? = nil
	var count: Int? = nil
	var selected = false
	var reset = false
	var body: some View {
		HStack(spacing: 0) {
			if let image { Pic(pic: image).frame(width: 18, height: 18).clipShape(RoundedRectangle(cornerRadius: 3)).padding(.trailing, 7) }
			Text(label.uppercased()).kerning(0.35)
			if let count { Text("\(count)").foregroundStyle(Theme.faint).padding(.leading, 8) }
			if selected { Text("×").fontWeight(.bold).padding(.leading, 8) }
		}
		.font(Theme.mono(11.5))
		.foregroundStyle(reset ? Theme.faint : selected ? Theme.ink : Theme.soft)
		.padding(.horizontal, 11).padding(.vertical, 6)
		.background(selected ? Theme.line : Color.clear)
		.overlay(Rectangle().stroke(Theme.line2, style: StrokeStyle(lineWidth: 1, dash: reset ? [3, 2] : [])))
	}
}

/// .ll: a link row with a dotted leader to its count
struct LinkRow: View {
	let label: String
	var image: Picture? = nil
	var imageSize: CGFloat = 22
	let count: Int
	let route: Route
	var indent: CGFloat = 0
	var sub = false
	var topRule = true
	var body: some View {
		NavigationLink(value: route) {
			VStack(spacing: 0) {
				if topRule && !sub { Rectangle().fill(Theme.line).frame(height: 1) }
				HStack(alignment: .center, spacing: 8) {
					if let image { Pic(pic: image).frame(width: imageSize, height: imageSize).clipShape(RoundedRectangle(cornerRadius: imageSize > 30 ? 6 : 5)) }
					Text(label).font(sub ? Theme.sans(14.7, .medium) : Theme.sans(16, .medium)).foregroundStyle(sub ? Theme.soft : Theme.ink)
					Dotted().frame(height: 1).padding(.top, 8)
					Text("\(count)").font(Theme.mono(12.5)).foregroundStyle(Theme.faint)
				}
				.padding(.vertical, sub ? 4 : 11).padding(.leading, 4 + indent).padding(.trailing, 4)
			}
			.contentShape(Rectangle())
		}.buttonStyle(.plain)
	}
}

struct Dotted: View {
	var body: some View {
		GeometryReader { g in
			Path { p in p.move(to: .zero); p.addLine(to: CGPoint(x: g.size.width, y: 0)) }
				.stroke(Theme.line2, style: StrokeStyle(lineWidth: 1, dash: [1, 2]))
		}
	}
}

/// .sortpill
struct SortPill: View {
	let label: String
	let on: Bool
	var body: some View {
		Text(label.uppercased()).font(Theme.mono(11.8)).kerning(0.35)
			.foregroundStyle(on ? Theme.ink : Theme.soft)
			.padding(.horizontal, 12).padding(.vertical, 7)
			.background(on ? Theme.line : Color.clear)
			.overlay(RoundedRectangle(cornerRadius: 8).stroke(Theme.line2))
			.clipShape(RoundedRectangle(cornerRadius: 8))
	}
}

// MARK: layout

/// Wrapping row layout (flex-wrap), for chips
struct FlowLayout: Layout {
	var spacing: CGFloat = 8
	var lineSpacing: CGFloat = 8
	/// a subview at its own size, or wrapped to the line when it's wider (a long breadcrumb name
	/// would otherwise run past the edge, under whatever sits beside it)
	private func size(_ s: LayoutSubview, _ w: CGFloat) -> CGSize {
		let sz = s.sizeThatFits(.unspecified)
		return sz.width > w && w.isFinite ? s.sizeThatFits(ProposedViewSize(width: w, height: nil)) : sz
	}
	func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
		let w = proposal.width ?? .infinity
		var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0, maxX: CGFloat = 0
		for s in subviews {
			let sz = size(s, w)
			if x > 0 && x + sz.width > w { y += rowH + lineSpacing; x = 0; rowH = 0 }
			x += sz.width + spacing; rowH = max(rowH, sz.height); maxX = max(maxX, x - spacing)
		}
		return CGSize(width: proposal.width ?? maxX, height: y + rowH)
	}
	func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
		var x = bounds.minX, y = bounds.minY, rowH: CGFloat = 0
		for s in subviews {
			let sz = size(s, bounds.width)
			if x > bounds.minX && x + sz.width > bounds.maxX { y += rowH + lineSpacing; x = bounds.minX; rowH = 0 }
			s.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(sz))
			x += sz.width + spacing; rowH = max(rowH, sz.height)
		}
	}
}

