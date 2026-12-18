import Foundation
import SwiftUI

/// "Make on scale": the whole recipe walked on the Half Decent Scale, every line in the book's order
/// (cb_dish's mksteps, run by cocktails/js/scale_maker.js on the site, as the cocktails app's Maker).
/// Connect -> Tare (a bowl on the scale) -> one step per line: a line with grams is weighed, the scale
/// zeroing before each, so each can go in its own bowl or several in one; the rest (salt to taste, 2
/// green chillies) is "add, then Next" -> "Cook it" (reaching it marks the dish made) -> Done, with
/// the target vs what went in. The grams follow the dish page (its facts panel, serves box and swaps).
@MainActor
final class Maker: ObservableObject {
	enum Phase { case choose, connect, tare, step, done }
	enum Kind { case info, success, warn, error }
	struct FinalRow: Identifiable { let id = UUID(); let label: String; let value: String; var ok: Bool? = nil }
	/// one line as the maker weighs it
	struct Line: Identifiable {
		let id: Int
		let label: String
		let part: String
		let qty: String
		let grams: Double
		let pic: Picture?
		/// an instruction (Blend, Mix): the label says it in full; press Next when it's done
		var isDo = false
		var alt: String? = nil
		var weighed: Bool { grams > 0 }
	}

	let dish: Dish
	/// every step of the plan; lines are the ones for the picks (buy or make each spice mix)
	private let allLines: [Line]
	@Published private(set) var lines: [Line]
	/// a spice mix that can be bought ready-made: buy or make, per mix number
	@Published var picks: [Int: Bool] = [:]
	private let scale = Scale.shared

	@Published private(set) var phase: Phase = .connect
	/// the current line; lines.count is "Cook it"
	@Published private(set) var idx = 0
	@Published private(set) var readout = "0.0"
	@Published private(set) var progress: Double = 0
	@Published private(set) var progressKind = ""     // "", ok, under, over
	@Published private(set) var guide: [String] = []
	@Published private(set) var guideKind: Kind = .info
	@Published private(set) var ingredient: String?
	@Published private(set) var picture: Picture?
	@Published private(set) var total: String?
	@Published private(set) var final: [FinalRow] = []

	private static let zeroTol = 0.2, stableSpread = 0.4, stableN = 4
	private static let tareMin = 0.4, tareMax = 2.0, tareZero = 0.5
	/// in range within 1 g, or 3% of a big amount (250 g of rice need not be weighed to the gram)
	private static func tol(_ g: Double) -> Double { max(g < 5 ? 0.3 : 1, g * 0.03) }

	private var current = 0.0
	private var zero: Double?
	private var zeroStep = -1
	private var rawMode = true
	private var madeMarked = false
	private var taring = false
	private var tareAt = Date()
	private var tareTimer: Timer?
	private var onZero: (() -> Void)?
	private var doneWeight: Double?
	private var starts: [Int: Double] = [:]
	private var totalIn = 0.0
	private var added: [Int: Double] = [:]
	private var stable: [Double] = []
	private var dosing = false
	private var dose = (t: 0.0, lo: 0.0, hi: 0.0)
	private var doseSaved = false

	init(dish: Dish, facts: Facts) {
		self.dish = dish
		let all = dish.makerSteps.map { m in
			let st = m.so.flatMap { so in dish.steps.first { $0.so == so } }
			let sw = st.flatMap { facts.swap(for: $0) }
			let g = st.map { facts.grams($0, m.grams) } ?? m.grams * facts.f
			// a range (an estimated salt amount): weigh the low end, say how far to go
			let qty = m.gmax.map { mx in T("up to {g} g", ["g": Store.g(st.map { s in facts.grams(s, mx) } ?? mx * facts.f)]) } ?? m.qty
			return Line(id: m.n, label: sw.map { Store.cap($0.name) + " (" + T("instead of {name}", ["name": st!.label.en]) + ")" } ?? m.labelPrep,
						part: m.part, qty: qty, grams: g, pic: sw?.pic ?? m.pic, isDo: m.isDo, alt: m.alt)
		}
		allLines = all
		lines = all.filter { $0.alt == nil }
		// the default is "I have it" when My Kitchen has it
		let have = Set(Member.shared.have.map { $0.lowercased() })
		for c in dish.choices { picks[c.no] = have.contains(c.have.lowercased()) }
		if !dish.choices.isEmpty { phase = .choose } else { lines = all }
	}
	/// walk only the chosen way's steps (alt "r1" when buying mix 1, "f1" when making it)
	func choose() {
		lines = allLines.filter { l in
			guard let a = l.alt, let no = Int(a.dropFirst()) else { return true }
			return (picks[no] ?? false) == (a.first == "r")
		}
		phase = .connect
		open()
	}

	// MARK: lifecycle

	func open() {
		if phase == .choose { return }
		scale.onWeight = { [weak self] w in self?.setWeight(w) }
		if scale.connected { startMaking() } else { viewPreconnect() }
	}
	func close() { scale.onWeight = nil; reset() }
	func scaleChanged(_ s: Scale.State) {
		if phase == .choose { return }
		if s == .connected { if phase == .connect { startMaking() } }
		else if phase != .connect { viewPreconnect() }
	}

	private var target: Double { lines.reduce(0) { $0 + $1.grams } }
	private func f1(_ v: Double) -> String { String(format: "%.1f", v) }

	// MARK: weight

	private func setWeight(_ w: Double) {
		current = w
		checkTare()
		showWeight()
		if dosing && zero != nil { onDose(w) }
	}
	private var amount: Double { (taring || zero == nil) ? 0 : current - (zero ?? 0) }
	private func showWeight() {
		if let d = doneWeight { readout = f1(d); return }
		if rawMode { readout = f1(current); return }
		let t = totalIn + amount
		readout = f1(idx >= lines.count ? t : amount)
		total = T("Total: {g}g", ["g": f1(t)])
	}
	private func tareNow() {
		taring = true; zero = nil; tareAt = Date(); onZero = nil
		scale.tare()
		if tareTimer == nil {
			tareTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
				MainActor.assumeIsolated { self?.checkTare() }
			}
		}
	}
	private func checkTare() {
		guard taring else { return }
		let t = Date().timeIntervalSince(tareAt)
		if (t >= Self.tareMin && abs(current) <= Self.tareZero) || t >= Self.tareMax {
			let f = onZero
			stopTare(); zero = current; showWeight()
			f?()
		}
	}
	private func stopTare() { taring = false; onZero = nil; tareTimer?.invalidate(); tareTimer = nil }
	private func whenZero(_ f: @escaping () -> Void) { if taring { onZero = f } else { f() } }
	private func setProg(_ pct: Double, _ kind: String) { progress = max(0, min(100, pct)) / 100; progressKind = kind }
	private func say(_ s: String, _ k: Kind) { guide = [s]; guideKind = k }

	// MARK: dosing

	private func startDose(_ t: Double) {
		let tol = Self.tol(t)
		dosing = true; dose = (t, t - tol, t + tol); stable = []; doseSaved = false; setProg(0, "")
		if scale.fake && scale.fakeAuto && amount <= Self.zeroTol { fakePour(t) }
	}
	private func stopDose() { dosing = false; setProg(0, "") }
	private var isStable: Bool {
		guard stable.count >= Self.stableN else { return false }
		let r = stable.suffix(Self.stableN)
		return r.max()! - r.min()! <= Self.stableSpread
	}
	private func onDose(_ w: Double) {
		let a = w - (zero ?? 0), t = dose.t, rem = t - a
		setProg(t > 0 ? a / t * 100 : 100, (a >= dose.lo && a <= dose.hi) ? "ok" : (a < dose.lo ? "under" : "over"))
		stable.append(w); if stable.count > Self.stableN { stable.removeFirst() }
		if isStable {
			if doseSaved { return }
			if a >= dose.lo && a <= dose.hi { doseSaved = true; say(T("Good! Press Next for the next ingredient."), .success) }
			else if a > dose.hi { say(T("Over by {g}g", ["g": f1(a - t)]), .error) }
			else if a > Self.zeroTol { say(T("Add {g}g", ["g": f1(rem)]), .info) }
		} else {
			doseSaved = false
			if rem > 0 { say(T("Add {g}g", ["g": f1(a <= Self.zeroTol ? t : rem)]), .info) }
			else { say(T("Pouring… over by {g}g", ["g": f1(-rem)]), .warn) }
		}
	}
	private func tally() {
		let d = amount
		added[idx + 1] = d; totalIn += d
		tareNow(); zeroStep = idx + 1
	}

	// MARK: steps

	private func showStep(_ i: Int, z: Double? = nil) {
		idx = i; doneWeight = nil; rawMode = false; phase = .step
		if i <= lines.count { starts[i] = totalIn }
		if i > lines.count { complete(); return }
		stopDose()
		if let z { stopTare(); zero = z; zeroStep = i }
		else if zeroStep != i { tareNow(); zeroStep = i }
		if i == lines.count {
			// "Cook it": everything is weighed, which counts as making it (signed in), once per run
			if !madeMarked && Account.shared.signedIn { madeMarked = true; Member.shared.addMade(dish.dk, source: "app") }
			ingredient = T("Cook it"); picture = dish.photo
			showWeight()
			say(T("Everything is weighed. Now follow the method."), .success)
			return
		}
		let s = lines[i]
		showWeight()
		ingredient = s.label; picture = s.pic
		if s.weighed {
			say(T("Add {g}g", ["g": f1(s.grams)]) + (s.qty.isEmpty ? "" : " (\(s.qty))"), .info)
			whenZero { [weak self] in if self?.idx == i { self?.startDose(s.grams) } }
		} else if s.isDo {
			say(T("Press Next when it's done."), .info)
		} else {
			say(T("{action}, then press Next.", ["action": T("Add") + (s.qty.isEmpty ? "" : " " + s.qty)]), .info)
		}
	}
	func next() {
		if phase == .tare { reset(); showStep(0); return }
		guard phase == .step else { return }
		stopDose()
		if idx < lines.count && zeroStep <= idx { tally() }
		showStep(idx + 1)
	}
	func prev() {
		guard phase == .step else { return }
		if idx <= 0 { startMaking(); return }
		let k = idx - 1
		var since = 0.0
		if k < zeroStep { for j in k..<zeroStep { since += added[j + 1] ?? 0 } }
		let z = (taring || zero == nil ? 0 : zero!) - since
		if let s = starts[k] { totalIn = s }
		for m in (k + 1)...(lines.count + 1) { added.removeValue(forKey: m) }
		showStep(k, z: z)
	}
	private func complete() {
		stopDose(); phase = .done; ingredient = nil; picture = dish.photo
		say(T("Done!"), .success)
		let ut = added.values.reduce(0, +)
		doneWeight = ut; showWeight(); total = nil; setProg(0, "")
		let tg = target, diff = ut - tg
		final = [
			FinalRow(label: T("Recipe target"), value: "\(f1(tg)) g"),
			FinalRow(label: T("Your final weight"), value: "\(f1(ut)) g"),
			FinalRow(label: T("Difference"), value: (diff >= 0 ? "+" : "") + f1(diff) + " g"
				+ (tg > 0 ? " (" + (diff >= 0 ? "+" : "") + f1(diff / tg * 100) + "%)" : ""), ok: abs(diff) <= max(2, tg * 0.02)),
		]
	}

	// MARK: views

	private func reset() {
		madeMarked = false; starts = [:]; idx = 0; totalIn = 0; added = [:]; current = 0; stable = []
		stopDose(); readout = "0.0"; final = []; picture = nil
		stopTare(); zero = nil; zeroStep = -1; rawMode = true; doneWeight = nil; total = nil
		ingredient = nil; guide = []
	}
	private func viewPreconnect() { reset(); phase = .connect }
	func startMaking() {
		guard scale.connected else { return }
		reset()
		phase = .tare
		say(T("Place a bowl on the scale, then press Next. The scale zeroes before each ingredient, so you can weigh each one into its own bowl or several into one."), .info)
		if scale.fake && scale.fakeAuto {
			DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { [weak self] in
				guard let self, self.phase == .tare else { return }
				self.scale.fakeTo(self.scale.fakeWeight + 318.4, 0.7)
			}
		}
	}
	private func fakePour(_ g: Double) {
		let want = g + (Double.random(in: 0..<1) - 0.4) * min(0.8, g * 0.04)
		whenZero { [weak self] in
			DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { self?.scale.fakePour(want) }
		}
	}

	enum RowState { case todo, current, done }
	func state(ofRow r: Int) -> RowState {
		guard phase == .step || phase == .done else { return .todo }
		return r < idx ? .done : (r == idx ? .current : .todo)
	}
}
