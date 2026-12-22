# NewGame web build

A browser build of the game (branch `v1-first-playable`, commit 96812c4), exported with Godot 4.3 as a single-threaded web build, so it runs on plain static hosting such as GitHub Pages with no special server headers.

Open `index.html` through a web server (not as a local file). On a phone, use Chrome or Safari in portrait.

This branch holds build output only. To rebuild: open the project in Godot 4.3, add a Web export preset with "Thread Support" off and `data/*.json` in "Filters to export non-resource files", and export to this folder.

## Lobiza-sounds-test.apk

Android test build of `v1-first-playable` at commit 1781242 (new station and action sounds), version 1.6. It is signed with a different key from `Lobiza.apk`, so it has its own package name and installs beside the main app as "Lobiza Sounds", with its own save.
