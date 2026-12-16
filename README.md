# Indian Cooking: the Decent Cookbooks app for iPhone, iPad and Mac

A native SwiftUI app of [Decent Cookbooks](https://decentespresso.com/cookbooks/indian/): Indian dishes and spice mixtures from six cookbooks, every ingredient in grams, each dish's masalas weighed spice by spice. It is built the same way as [Decent Cocktails](https://github.com/decentespresso/cocktails-ios).

- **Offline:** the recipe database, the translations and the pictures are bundled. Only the full-size dark-mode cut-outs come from the website.
- **Same as the site:** it runs the same SQL as `lib/cookbooks.tcl`, and ports the facts panel (`dish_facts.js`) and My Kitchen (`kitchen.js`).
- **Members:** sign-in uses OAuth (client `cookbooks-ios`, redirect `decentcookbooks://auth`). Liked, Made, My Kitchen and sharing go through `/cookbooks/api/me`, shared with the website.
- **Make on scale:** each line is weighed on a Half Decent Scale over Bluetooth. "Make this" is a cooking view that keeps the screen awake.

## Build

```bash
scripts/sync_data.sh          # copies the db, pictures and translations from ~/d into Resources/Data (not in git)
xcodegen generate
scripts/build-mac.sh          # Mac Catalyst debug build, signed for this Mac only
scripts/shot.sh "/cookbooks/indian/dishes/Butter Chicken" /tmp/b.png 1200 1400
```

Launch arguments: `-open <site path>` opens on a page, `-lang de` picks a language, and `-fakescale 1` uses a pretend scale.

## Licence

GPL-3.0. The recipes credit their books; see https://decentespresso.com/cookbooks/license.
