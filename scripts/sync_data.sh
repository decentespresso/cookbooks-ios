#!/bin/bash
# Copies the site's data into the app bundle (Resources/Data, a folder reference), so the app browses
# fully offline: the cookbook db (/d/admin/india_cookbook.db, every source book in one), the glossary's
# picture map, and the pictures from /d/cookbooks/img: each dish and ingredient photo (AVIF), their
# thumbnails (t/), and the dark-mode cut-outs' thumbnails (dark/t/). The full-size dark cut-outs
# (~140 MB) aren't bundled: the app shows the thumbnail's and fetches the full one from the site.
# Re-run after the site's data or pictures change, then rebuild.
set -euo pipefail
D=${D:-/d}
HERE="$(cd "$(dirname "$0")" && pwd)"
OUT="$HERE/../Resources/Data"
rm -rf "$OUT"; mkdir -p "$OUT/img"
cp "$D/admin/india_cookbook.db" "$OUT/"
cp "$D/admin/india_cookbook_glossary_images.json" "$OUT/"
cd "$D/cookbooks/img"
for dir in dishes ingredients glossary; do
	mkdir -p "$OUT/img/$dir/t" "$OUT/img/$dir/dark/t"
	cp $dir/*.avif "$OUT/img/$dir/" 2>/dev/null || true
	cp $dir/t/*.avif "$OUT/img/$dir/t/" 2>/dev/null || true
	cp $dir/dark/t/*.avif "$OUT/img/$dir/dark/t/" 2>/dev/null || true
done
# the section home's picture, and the help page's
cp hero-indian-wide.avif "$OUT/img/"
mkdir -p "$OUT/img/video"; cp video/explainer.jpg "$OUT/img/video/" 2>/dev/null || true
# the scale picture on the dish page's "Make on scale" button and the maker's first step
cp "$D/img/small/DE-SCALETHIN_V2-75870-add-06_220x142.avif" "$OUT/img/scale-cta.avif"
# the site's translations of every phrase the app shows (live /admin/api/translation, read-only)
python3 "$HERE/sync_lang.py"
du -sh "$OUT"
