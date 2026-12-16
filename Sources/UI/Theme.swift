import SwiftUI
import UIKit

/// The site's design tokens (cookbooks/cookbooks.css :root, the same as Decent Cocktails'), light and dark.
enum Theme {
	static let paper = dyn(0xFFFFFF, 0x0B0B0C)
	static let panel = dyn(0xFAFAF8, 0x141416)
	static let ink = dyn(0x0A0A0A, 0xF2F1EC)
	static let soft = dyn(0x55554E, 0xAFAEA6)
	static let faint = dyn(0x9B9B92, 0x6D6D66)
	static let line = dyn(0xE7E7E1, 0x242428)
	static let line2 = dyn(0xD9D9D2, 0x323238)
	static let acc = dyn(0xFF3B1D, 0xFF5338)
	static let acc2 = dyn(0xE22E12, 0xFF6B50)
	static let green = Color(hex: 0x1AA35A)
	/// the vegetarian / non-vegetarian marks (--veg, --nonveg)
	static let veg = dyn(0x1AA35A, 0x3CCF7D)
	static let nonveg = dyn(0xB3261E, 0xFF6B5E)
	/// picture backgrounds stay white in dark mode, as on the site (.card .viz)
	static let picBG = Color.white

	private static func dyn(_ light: UInt32, _ dark: UInt32) -> Color {
		Color(UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light) })
	}

	/// Archivo (--sans), a variable font: weight via .weight()
	static func sans(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
		.custom("Archivo", size: size).weight(weight)
	}
	/// IBM Plex Mono (--mono)
	static func mono(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
		let name = weight == .semibold || weight == .bold ? "IBMPlexMono-SemiBold" : weight == .medium ? "IBMPlexMono-Medium" : "IBMPlexMono-Regular"
		return .custom(name, size: size).monospacedDigit()
	}
	/// the page gutter (.wrap padding-inline: clamp(16px,4vw,34px))
	static func gutter(_ width: CGFloat) -> CGFloat { min(34, max(16, width * 0.04)) }
	/// the site's breakpoints: phones (<= 699px), the dish page in one column (<= 860px), compact
	/// recipe rows (<= 520px)
	static func phone(_ vw: CGFloat) -> Bool { vw < 700 }
	static func narrow(_ vw: CGFloat) -> Bool { vw <= 860 }
	static func small(_ vw: CGFloat) -> Bool { vw <= 520 }
}

extension Color {
	init(hex: UInt32) { self.init(UIColor(hex: hex)) }
	init(hexString: String) {
		self.init(hex: UInt32(hexString.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) ?? 0)
	}
}
extension UIColor {
	convenience init(hex: UInt32) {
		self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
	}
}
