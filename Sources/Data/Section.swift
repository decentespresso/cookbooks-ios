import Foundation

/// The cookbook section, as cb_books in lib/cookbooks.tcl: "Indian cooking" at /cookbooks/indian/,
/// one db (india_cookbook.db) holding the recipes of several source books (the db's source table,
/// cb_sources). Each recipe credits its own book (dish.book). Members' saved dishes are keyed
/// "<section key>/<dish name>" (india_cookbook/Butter Chicken), whichever book the dish is from.
enum Section {
	static let key = "india_cookbook"
	static let slug = "indian"
	static let title = "Indian cooking"
	static let short = "Indian"
	/// the five dishes on the book chooser's card (cb_books picks)
	static let picks = ["Butter Chicken", "Hyderabadi Dum ki Biryani", "Palak Paneer", "Dal Makhani", "Kalakand"]

	static let db = SQLiteDB(path: Img.dataDir.appendingPathComponent("india_cookbook.db").path)

	/// /cookbooks/indian on the website (the help page, share links)
	static var web: URL { Lang.siteHost.appendingPathComponent("cookbooks/\(slug)") }

	/// a member's key for a dish
	static func dk(_ dish: String) -> String { "\(key)/\(dish)" }

	struct Source: Hashable, Identifiable {
		let key, title, author, publisher, short: String
		let year: Int
		let recipes: Int
		var id: String { key }
	}
	/// the source books with recipes, in order (cb_sources)
	static let sources: [Source] = db.rows("SELECT book_key, title, author, publisher, year, short, recipes FROM source WHERE recipes > 0 ORDER BY sortorder").map {
		Source(key: $0.s(0), title: $0.s(1), author: $0.s(2), publisher: $0.s(3), short: $0.s(5), year: $0.i(4), recipes: $0.i(6))
	}
	static func source(_ key: String) -> Source { sources.first { $0.key == key } ?? sources[0] }
}
