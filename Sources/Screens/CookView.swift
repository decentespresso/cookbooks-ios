import SwiftUI
import UIKit

/// "Make this" (cb_dish's cookjs): the name, ingredients and method only, the screen kept awake.
/// The current step stands out, with the recipe rows it names and the spice cards made for it; the
/// ingredients scroll to them. Side by side on a wide screen, one above the other on a phone.
/// "Done" marks the dish made (signed in) and closes.
struct CookView: View {
	let dish: Dish
	@ObservedObject var facts: Facts
	@Environment(\.dismiss) private var dismiss
	@State private var cur = 0
	var body: some View {
		let step = dish.method.indices.contains(cur) ? dish.method[cur] : nil
		let sos = step?.sos ?? []
		GeometryReader { geo in
			let wide = geo.size.width > 700
			VStack(spacing: 0) {
				HStack(alignment: .firstTextBaseline) {
					Text(T(dish.name)).font(Theme.sans(wide ? 26 : 21, .semibold)).foregroundStyle(Theme.ink).lineLimit(2)
					Spacer()
					Button { dismiss() } label: {
						Text(T("Show the whole page")).font(Theme.sans(13.5, .semibold)).foregroundStyle(Theme.acc)
							.padding(.horizontal, 12).padding(.vertical, 7)
							.overlay(RoundedRectangle(cornerRadius: 9).stroke(Theme.acc))
					}.buttonStyle(.plain)
				}
				.padding(.horizontal, 18).padding(.vertical, 12)
				Rectangle().fill(Theme.line).frame(height: 1)
				let layout = wide ? AnyLayout(HStackLayout(spacing: 0)) : AnyLayout(VStackLayout(spacing: 0))
				layout {
					ingredients(sos: sos)
						.frame(maxWidth: .infinity, maxHeight: .infinity)
					if wide { Rectangle().fill(Theme.line).frame(width: 1) } else { Rectangle().fill(Theme.line2).frame(height: 2) }
					steps
						.frame(maxWidth: wide ? min(460, geo.size.width * 0.45) : .infinity, maxHeight: .infinity)
				}
			}
		}
		.background(Theme.paper)
		.environment(\.vw, 400)
		.onAppear { UIApplication.shared.isIdleTimerDisabled = true }
		.onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
	}

	/// the masala cards made for the current step come first, then the rest in the book's order
	private func ingredients(sos: Set<Int>) -> some View {
		let n = cur + 1
		let cards = dish.masalas.sorted { a, b in
			let ha = a.forSteps.contains(n) || a.rows.contains { sos.contains($0.so) }
			let hb = b.forSteps.contains(n) || b.rows.contains { sos.contains($0.so) }
			return ha && !hb
		}
		let firstHit = cards.first { $0.forSteps.contains(n) || $0.rows.contains { sos.contains($0.so) } }.map { "m\($0.no)" }
			?? dish.others.first { sos.contains($0.so) }.map { "r\($0.so)" }
		return ScrollViewReader { proxy in
			ScrollView {
				VStack(alignment: .leading, spacing: 18) {
					ForEach(cards) { m in
						MasalaCard(masala: m, facts: facts, highlight: m.forSteps.contains(n), hlRows: sos).id("m\(m.no)")
					}
					if !dish.others.isEmpty {
						VStack(alignment: .leading, spacing: 0) {
							H2(dish.masalas.isEmpty ? T("Ingredients") : T("Everything else"))
							ForEach(Array(dish.others.enumerated()), id: \.element.so) { i, s in
								RecipeRow(n: i + 1, step: s, facts: facts, highlight: sos.contains(s.so)).id("r\(s.so)")
							}
						}
					}
				}
				.padding(18)
			}
			.onChange(of: cur) { _, _ in
				if let id = firstHit { withAnimation(.easeOut(duration: 0.26)) { proxy.scrollTo(id, anchor: .top) } }
			}
		}
	}

	private var steps: some View {
		ScrollViewReader { proxy in
			ScrollView {
				VStack(alignment: .leading, spacing: 8) {
					H2(T("Method"), bottom: 4)
					ForEach(dish.method) { m in
						let i = m.n - 1
						HStack(alignment: .firstTextBaseline, spacing: 10) {
							Text("\(m.n)").font(Theme.mono(13, .semibold)).foregroundStyle(i == cur ? .white : Theme.acc)
								.frame(width: 24, height: 24).background(i == cur ? Theme.acc : Color.clear, in: Circle())
							Text(facts.methodText(m)).font(Theme.sans(i == cur ? 18 : 16)).foregroundStyle(i < cur ? Theme.faint : Theme.ink)
								.lineSpacing(4).fixedSize(horizontal: false, vertical: true)
							Spacer(minLength: 0)
							if i == cur {
								Button { withAnimation { cur = min(cur + 1, dish.method.count) } } label: {
									Image(systemName: "arrow.down").font(.system(size: 14, weight: .bold)).foregroundStyle(Theme.acc)
										.frame(width: 34, height: 34).overlay(Circle().stroke(Theme.acc))
								}.buttonStyle(.plain).accessibilityLabel(T("Next step"))
							}
						}
						.padding(10)
						.background(i == cur ? Theme.acc.opacity(0.08) : Color.clear, in: RoundedRectangle(cornerRadius: 10))
						.contentShape(Rectangle())
						.onTapGesture { withAnimation { cur = i } }
						.id(i)
					}
					Button {
						if Account.shared.signedIn { Member.shared.addMade(dish.dk) }
						dismiss()
					} label: {
						Text(T("Done")).font(Theme.sans(16, .semibold)).foregroundStyle(.white)
							.frame(maxWidth: .infinity).padding(.vertical, 12)
							.background(Theme.acc, in: RoundedRectangle(cornerRadius: 10))
					}.buttonStyle(.plain).padding(.top, 14).id(dish.method.count)
				}
				.padding(18)
			}
			.onChange(of: cur) { _, c in withAnimation(.easeOut(duration: 0.26)) { proxy.scrollTo(c, anchor: .top) } }
		}
	}
}
