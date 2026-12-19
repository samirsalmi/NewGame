# NewGame web build

A browser build of the first playable version (branch `v1-first-playable`, commit bd62194, the polished sunset market look), exported with Godot 4.3 as a single-threaded web build, so it runs on plain static hosting such as GitHub Pages with no special server headers.

Open `index.html` through a web server (not as a local file). On a phone, use Chrome or Safari in portrait.

This branch holds build output only. To rebuild: open the project in Godot 4.3, add a Web export preset with "Thread Support" off and `data/*.json` in "Filters to export non-resource files", and export to this folder.
