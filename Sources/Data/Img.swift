import Foundation

/// Picture locations. The db names each picture in the `image` column of dish and ingredient (and
/// swap_image, the glossary's json): the path below cookbooks/img/ without the extension
/// ("dishes/butter_chicken", "ingredients/cumin_seeds"), NULL where there's none. scripts/sync_data.sh
/// bundles under Data/img: <image>.avif (the full picture, 840px), <dir>/t/<name>.avif (the thumbnail,
/// 360px) and <dir>/dark/t/<name>.avif (the dark-mode cut-out's thumbnail, as cb_dark_png). The full
/// dark cut-outs aren't bundled: Pic fetches them from the website (and shows the thumbnail meanwhile).
/// A missing file = no picture, as on the site (cb_ing_png).
struct Picture: Hashable {
	let key: String
	/// the thumbnail (cards, rows, chips) rather than the full picture (the dish and ingredient pages)
	var thumb = true

	init?(_ key: String?, thumb: Bool = true) {
		guard let key, !key.isEmpty, Img.local("img/\(key).avif") != nil else { return nil }
		self.key = key
		self.thumb = thumb
	}
	private var dir: String { (key as NSString).deletingLastPathComponent }
	private var name: String { (key as NSString).lastPathComponent }

	/// the light picture, bundled
	var url: URL? { thumb ? (Img.local("img/\(dir)/t/\(name).avif") ?? Img.local("img/\(key).avif")) : Img.local("img/\(key).avif") }
	/// the dark-mode cut-out's thumbnail, bundled; nil where none was made
	var darkThumb: URL? { Img.local("img/\(dir)/dark/t/\(name).avif") }
	/// the full dark cut-out on the website (only where its thumbnail exists)
	var darkRemote: URL? { darkThumb == nil ? nil : Img.remote("\(dir)/dark/\(name).avif") }
	/// the same picture at the other size
	var full: Picture { var p = self; p.thumb = false; return p }
}

enum Img {
	static let dataDir: URL = Bundle.main.resourceURL!.appendingPathComponent("Data")

	static func local(_ rel: String) -> URL? {
		let u = dataDir.appendingPathComponent(rel)
		return FileManager.default.fileExists(atPath: u.path) ? u : nil
	}
	static let site = URL(string: "https://decentespresso.com/cookbooks/img/")!
	static func remote(_ rel: String) -> URL? {
		rel.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed).flatMap { URL(string: $0, relativeTo: site)?.absoluteURL }
	}

	/// the section home's picture (cb_hero_img)
	static var hero: URL? { local("img/hero-indian-wide.avif") }

	/// each glossary entry's picture (admin/india_cookbook_glossary_images.json, cb_glossary_pics)
	static let glossary: [String: String] = {
		guard let d = try? Data(contentsOf: dataDir.appendingPathComponent("india_cookbook_glossary_images.json")),
			  let m = try? JSONDecoder().decode([String: String].self, from: d) else { return [:] }
		return m
	}()
}
