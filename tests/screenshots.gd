extends Node
## CI visual check: run with a real renderer, e.g.
##   xvfb-run godot --path . --resolution 2560x1440 -- --screenshots=/tmp/shots
## Seeds a sample library (real Steam app ids, so artwork downloads), walks the
## main screens and saves a PNG of each.

const STEAM_SAMPLES := [
	["ELDEN RING", "1245620", 61],
	["Marvel Rivals", "2767030", 23],
	["Cyberpunk 2077", "1091500", 88],
	["Baldur's Gate 3", "1086940", 140],
	["Hades II", "1145350", 12],
	["Counter-Strike 2", "730", 410],
]

var dir := ""


func _ready() -> void:
	dir = App.screenshot_dir
	DirAccess.make_dir_recursive_absolute(dir)
	var now := int(Time.get_unix_time_from_system())
	var i := 0
	for s in STEAM_SAMPLES:
		Library.add_entry({
			"name": s[0], "source": "steam", "kind": "game", "steam_appid": s[1],
			"playtime": int(s[2]) * 3600 + 1260, "launches": 10 + i,
			"last_played": now - i * 86400 * 2 - 3600, "favorite": i == 0,
		})
		i += 1
	Library.add_entry({"name": "Hollow Knight", "path": "C:/Games/Hollow Knight/hollow_knight.exe", "playtime": 41 * 3600, "last_played": now - 86400 * 30})
	Library.add_entry({"name": "Claude Code", "kind": "app", "path": "C:/Windows/System32/cmd.exe", "args": "/k claude", "launches": 40, "last_played": now - 600})
	Catalog.set_mock_apps([
		{"name": "Google Chrome", "id": "Chrome"},
		{"name": "File Explorer", "id": "Microsoft.Windows.Explorer"},
		{"name": "Discord", "id": "com.squirrel.Discord.Discord"},
		{"name": "Spotify", "id": "SpotifyAB.SpotifyMusic_zpdnekdrzrea0!Spotify"},
		{"name": "Steam", "id": "C:/Program Files (x86)/Steam/steam.exe"},
		{"name": "Visual Studio Code", "id": "Microsoft.VisualStudioCode"},
		{"name": "Terminal", "id": "Microsoft.WindowsTerminal_8wekyb3d8bbwe!App"},
		{"name": "Notepad", "id": "Microsoft.WindowsNotepad_8wekyb3d8bbwe!App"},
		{"name": "Calculator", "id": "Microsoft.WindowsCalculator_8wekyb3d8bbwe!App"},
		{"name": "Paint", "id": "Microsoft.Paint_8wekyb3d8bbwe!App"},
		{"name": "OBS Studio", "id": "C:/Program Files/obs-studio/bin/64bit/obs64.exe"},
		{"name": "Figma", "id": "com.squirrel.figma.Figma"},
		{"name": "Photos", "id": "Microsoft.Windows.Photos_8wekyb3d8bbwe!App"},
		{"name": "Microsoft Edge", "id": "MSEdge"},
		{"name": "Claude", "id": "C:/Users/joao/AppData/Local/AnthropicClaude/claude.exe"},
		{"name": "WhatsApp", "id": "5319275A.WhatsAppDesktop_cv1g1gvanyjgm!App"},
	])
	# Flow as João has it: a Library card with its own art.
	Library.update_entry(Catalog.add_to_library("oazy:flow"), {"launches": 30, "last_played": now - 1800})
	Catalog.set_favorite("app:Chrome", true)
	Catalog.set_favorite("lib:" + str(Library.entries[0]["id"]), true)
	for e in Library.entries:
		if str(e["name"]) == "Claude Code":
			Catalog.set_favorite("lib:" + str(e["id"]), true)
	Catalog.set_favorite("app:SpotifyAB.SpotifyMusic_zpdnekdrzrea0!Spotify", true)
	for r in ["app:5319275A.WhatsAppDesktop_cv1g1gvanyjgm!App", "app:com.squirrel.Discord.Discord", "app:Microsoft.Windows.Explorer", "oazy:browser"]:
		Catalog.set_favorite(r, true)
	for r in ["app:Microsoft.WindowsTerminal_8wekyb3d8bbwe!App", "app:com.squirrel.figma.Figma", "app:Microsoft.VisualStudioCode", "app:com.squirrel.Discord.Discord"]:
		Catalog.note_recent(r)
	await _wait(0.2)
	await shot("00-loading")
	var main := get_tree().current_scene
	var waited := 0.0
	while not main.loaded and waited < 8.0:
		await _wait(0.2)
		waited += 0.2
	if OS.get_environment("OAZY_SHOTS_ONLY") == "assistant":
		# Dev runs: just the Claude popup.
		Account.set_mock({"name": "João Pais", "email": "joao.pais@gmail.com"}, null)
		await _wait(1.5)
		await _assistant(main)
		get_tree().quit()
		return
	# Give artwork a moment to arrive from Steam.
	waited = 0.0
	while waited < 15.0:
		var done := true
		for e in Library.entries:
			if str(e["source"]) == "steam" and not Art.is_resolved(str(e["id"]), &"cover"):
				done = false
		if done:
			break
		await _wait(0.25)
		waited += 0.25
	await _wait_for_hero(str(Library.recent()[0]["id"]))
	main.desktop.refresh()
	Settings.set_value("cpu_temp", true)
	main.desktop.show_mock_stats(0.23, 0.58, {"cpu_mhz": 4712.0, "cpu_temp": 58.0, "gpu_name": "NVIDIA GeForce RTX 4070", "gpu_mhz": 2475.0, "gpu_temp": 61.0, "gpu_load": 34.0, "mem_total": 34359738368.0, "hz": 165})
	Host.set_mock_windows([
		{"hwnd": 101, "title": "Oazy – Google Chrome", "exe": "C:/Program Files/Google/Chrome/Application/chrome.exe", "aumid": "Chrome", "name": "Google Chrome"},
		{"hwnd": 102, "title": "Claude Code", "exe": "C:/Windows/System32/cmd.exe", "name": "Windows Command Processor"},
		{"hwnd": 103, "title": "#general - Discord", "exe": "C:/Users/joao/AppData/Local/Discord/app-1.0/Discord.exe", "aumid": "com.squirrel.Discord.Discord", "name": "Discord"},
	], 0)
	var ws: GDScript = load("res://tests/weather_sample.gd")
	Weather.set_mock(ws.place(), ws.forecast())
	Network.set_mock({"ok": true, "wifi": true, "radio": true, "state": "connected", "internet": true,
		"current": {"id": "4f617a79", "ssid": "Oazy Home", "signal": 92, "mbps": 1201, "ghz": "5"},
		"ethernet": [{"name": "Ethernet", "device": "Intel(R) Ethernet I225-V", "up": true, "mbps": 1000}],
		"networks": [
			{"id": "4f617a79", "ssid": "Oazy Home", "signal": 92, "secure": true, "auth": "wpa2", "known": true, "connected": true, "connectable": true},
			{"id": "4c6162", "ssid": "Lab 5G", "signal": 74, "secure": true, "auth": "wpa3", "known": false, "connected": false, "connectable": true},
			{"id": "436166", "ssid": "Café Lisboa Guest", "signal": 51, "secure": false, "auth": "open", "known": false, "connected": false, "connectable": true},
			{"id": "4e4f53", "ssid": "NOS-8A21", "signal": 38, "secure": true, "auth": "wpa2", "known": true, "connected": false, "connectable": true},
			{"id": "4d454f", "ssid": "MEO-Office", "signal": 22, "secure": true, "auth": "enterprise", "known": false, "connected": false, "connectable": true},
		]})
	await _wait(2.5)
	if OS.get_environment("OAZY_SHOTS_ONLY") == "avatar":
		# Dev runs: Claude's avatar on the popup roof, each act and face.
		await _wait(1.0)
		await _avatar(main)
		get_tree().quit()
		return
	var scene_style := OS.get_environment("OAZY_SHOTS_ONLY")
	if scene_style in ["horizon", "ocean"]:
		Settings.set_value("wallpaper", scene_style)
		for light in ["day", "dusk", "night", "dawn"]:
			Settings.set_value("wallpaper_light", light)
			await _wait(1.5)
			await shot("01h-desktop-" + scene_style + "-" + light)
		get_tree().quit()
		return
	if OS.get_environment("OAZY_SHOTS_ONLY") == "notepad":
		await _wait(1.0)
		main.notepad.open(main.taskbar._notepad_btn)
		main.notepad._edit.text = "Groceries\n- oat milk\n- limes\n\nCall Rui about the weekend trip.\nIdea: tide wallpaper that follows the real moon."
		await _wait(0.9)
		await shot("01n-notepad")
		get_tree().quit()
		return
	if OS.get_environment("OAZY_SHOTS_ONLY") == "tasks":
		await _tasks_shots(main)
		get_tree().quit()
		return
	if OS.get_environment("OAZY_SHOTS_ONLY") == "music":
		await _music(main)
		get_tree().quit()
		return
	if OS.get_environment("OAZY_SHOTS_ONLY") == "switcher":
		await _switcher_shots(main)
		get_tree().quit()
		return
	await shot("01-desktop")
	for size_id in ["small", "large"]:
		Settings.set_value("fav_icon_size", size_id)
		await _wait(0.6)
		await shot("01f-desktop-favs-" + size_id)
	Settings.set_value("fav_icon_size", "medium")
	# Each wallpaper: on the desktop, then on its own.
	for id in Wallpaper.STYLES:
		Settings.set_value("wallpaper", id)
		await _wait(1.3)
		if id != "oasis":
			await shot("01w-desktop-" + id)
		var shown := []
		for c in main.get_children():
			if c is CanvasItem and c != main.wallpaper and (c as CanvasItem).visible:
				(c as CanvasItem).visible = false
				shown.append(c)
		await _wait(0.2)
		await shot("01x-wallpaper-" + id)
		for c in shown:
			(c as CanvasItem).visible = true
	Settings.set_value("wallpaper", "oasis")
	await _wait(1.3)
	await _music(main)
	await _below(main)
	main.notepad.open(main.taskbar._notepad_btn)
	await _wait(0.9)
	await shot("01n-notepad")
	main.notepad.close()
	await _wait(0.3)
	main.weather.open(main.taskbar._weather_btn)
	await _wait(0.9)
	await shot("01b-weather")
	main.weather.close()
	await _wait(0.3)
	main.network.open(main.taskbar._net)
	await _wait(0.9)
	await shot("01c-network")
	main.network._toggle_row("4c6162")
	await _wait(0.6)
	await shot("01d-network-key")
	main.network.close()
	await _wait(0.3)
	await _tasks_shots(main)
	Account.set_mock({"name": "João Pais", "email": "joao.pais@gmail.com"}, _mock_photo(Color("2b6f8f"), Color("f2b27a")))
	main.start.open()
	await _wait(0.9)
	await shot("02-start")
	main.start.open("c")
	await _wait(0.6)
	await shot("03-search")
	main.start.close()
	await _wait(0.5)
	await _assistant(main)
	# Signing in: the picker with the accounts Chrome knows.
	Account.set_mock({})
	Account.set_mock_chrome([
		{"name": "João Pais", "email": "joao.pais@gmail.com", "from": "Chrome", "texture": _mock_photo(Color("2b6f8f"), Color("f2b27a"))},
		{"name": "João Pais", "email": "joao@studio.pt", "from": "Chrome · Work", "texture": _mock_photo(Color("5b3f8f"), Color("9fd6c8"))},
		{"name": "", "email": "oazy.tests@gmail.com", "from": "Chrome · Testing"},
	])
	main.show_account_picker()
	await _wait(1.0)
	await shot("02c-account-picker")
	for m in main.overlay_layer.get_children():
		if m is AccountPicker:
			(m as AccountPicker).close()
	Account.set_mock({"name": "João Pais", "email": "joao.pais@gmail.com"}, _mock_photo(Color("2b6f8f"), Color("f2b27a")))
	await _wait(0.5)
	var lib: ShellWindow = main.open_app(&"library")
	await _wait(1.5)
	await shot("04-library")
	main.focus_entry(str(Library.recent()[1]["id"]))
	await _wait_for_hero(str(Library.recent()[1]["id"]))
	await _wait(1.2)
	await shot("05-game")
	var settings: ShellWindow = main.open_app(&"settings")
	await _wait(1.2)
	await _wait(0.3)
	await shot("06-settings")
	(settings.body.get_child(0) as SettingsApp).open_page("personalise")
	await _wait(0.5)
	var icons := settings.find_child("CustomIcons", true, false) as Control
	var scroller := settings.find_child("*ScrollContainer*", true, false) as ScrollContainer
	if icons and scroller:
		scroller.scroll_vertical = int(icons.global_position.y - scroller.global_position.y) - 160
		await _wait(0.4)
		await shot("06b-settings-icons")
		scroller.scroll_vertical = 0
	var walls := settings.find_child("Wallpapers", true, false) as Control
	if walls and scroller:
		var content := scroller.get_child(0) as Control
		scroller.scroll_vertical = int((content.get_global_transform().affine_inverse() * walls.global_position).y) - 200
		await _wait(0.4)
		await shot("06d-settings-wallpapers")
		scroller.scroll_vertical = 0
	var pointers := settings.find_child("Pointers", true, false) as Control
	if pointers:
		var sc := pointers.get_parent()
		while sc and not sc is ScrollContainer:
			sc = sc.get_parent()
		if sc:
			var content := (sc as ScrollContainer).get_child(0) as Control
			var y := (content.get_global_transform().affine_inverse() * pointers.global_position).y
			(sc as ScrollContainer).scroll_vertical = int(y) - 260
		await _wait(0.4)
		await shot("06c-settings-pointers")
		if sc:
			(sc as ScrollContainer).scroll_vertical = 0
	var st := settings.body.get_child(0) as SettingsApp
	if st:
		for spec in [["desktop", "06d-settings-desktop"], ["network", "06e-settings-network"], ["updates", "06f-settings-updates"]]:
			st.open_page(spec[0])
			await _wait(0.5)
			await shot(spec[1])
		st.search("sound")
		await _wait(0.5)
		await shot("06g-settings-search")
		st.open_page("personalise")
	var work: Rect2 = main.layer.work_rect()
	lib.set_rect(Rect2(work.position + Vector2(40, 30), Vector2(work.size.x * 0.56, work.size.y * 0.8)))
	settings.set_rect(Rect2(work.position + Vector2(work.size.x * 0.48, work.size.y * 0.12), Vector2(work.size.x * 0.48, work.size.y * 0.84)))
	var chrome: TaskbarButton = main.taskbar.button_for("app:Chrome")
	if chrome:
		main.preview.show_for(chrome)
	await _wait(1.0)
	await shot("07-windows")
	main.preview.hide_preview()
	# Stand-in window pictures (no real windows here): the screen as it is now.
	var pic := ImageTexture.create_from_image(get_viewport().get_texture().get_image())
	for w in Host.windows:
		Host.remember_picture(w.hwnd, w.pid, pic)
	main.switcher.handle_key("open")
	await _wait(0.8)
	await shot("07b-switcher")
	main.switcher.step(1)
	await _wait(0.5)
	await shot("07b2-switcher-picture")
	main.switcher.handle_key("cancel")
	await _wait(0.3)
	# A maximised app: the taskbar melts into a full-width shelf.
	var before: Array = Host.windows.duplicate(true)
	var maxed: Array = Host.windows.duplicate(true)
	maxed[0]["max"] = true
	lib.minimize()
	settings.minimize()
	Host.set_mock_windows(maxed, int(maxed[0]["hwnd"]))
	await _wait(1.0)
	await shot("07c-docked")
	Host.set_mock_windows(before, 0)
	lib.unminimize()
	settings.unminimize()
	await _wait(0.6)
	main.open_add({})
	await _wait(0.9)
	await shot("08-add")
	_close_modals()
	await _wait(0.5)
	main.find_apps()
	await _wait(0.6)
	var finder: FindAppsDialog = main.overlay_layer.get_children().filter(func(c: Node) -> bool: return c is FindAppsDialog)[0]
	for r in finder._rows.slice(0, 3):
		finder._toggle(r)
	await _wait(0.5)
	await shot("08b-find-apps")
	finder._add_picked()
	Catalog.add_to_library("app:Microsoft.WindowsNotepad_8wekyb3d8bbwe!App")
	await _wait(0.5)
	var lib_app: LibraryApp = lib.body.get_child(0)
	main.focus_shell_window(lib)
	lib_app.set_filter("apps")
	await _wait(1.2)
	await shot("08c-library-apps")
	lib_app.set_filter("all")
	main.show_ref_menu("app:Microsoft.Paint_8wekyb3d8bbwe!App", Vector2(900, 500))
	await _wait(0.5)
	await shot("08d-app-menu")
	main._menu.hide()
	await _wait(0.3)
	Updater.apply_releases([
		{"tag_name": "v2.0.0", "published_at": "2026-10-25T10:00:00Z", "body": "### Oazy is your desktop now\n- **A real taskbar** with everything that's open.\n- Glass windows you can snap, resize and minimise.\n- Start opens any app, game, folder or website.", "assets": [{"name": "OazyLauncher.exe", "size": 97000000, "browser_download_url": "https://x"}]},
		{"tag_name": "v1.0.8", "published_at": "2026-10-20T10:00:00Z", "body": "### Controller support\n- Shoulder buttons switch pages.", "assets": [{"name": "OazyLauncher.exe", "size": 96000000, "browser_download_url": "https://x"}]},
	], "1.0.3")
	Updater.state = &"available"
	Updater.state_changed.emit(&"available")
	await _wait(2.0)
	await shot("09a-update-pill")
	main.show_update()
	await _wait(1.0)
	await shot("09-update")
	Updater.state = &"downloading"
	Updater.state_changed.emit(&"downloading")
	for k in 8:
		Updater.progress.emit(int(97000000 * 0.06 * (k + 1)), 97000000, 14200000.0)
		await _wait(0.12)
	await _wait(0.8)
	await shot("10-download")
	Updater.state = &"ready"
	Updater.state_changed.emit(&"ready")
	await _wait(0.5)
	await shot("10b-ready")
	Updater.state = &"installing"
	Updater.state_changed.emit(&"installing")
	await _wait(1.6)
	await shot("10c-restarting")
	Updater.state = &"available"
	_close_modals()
	await _wait(0.5)
	var welcome := UpdateWelcome.new()
	welcome.version = "2.1.40"
	welcome.from_version = "2.1.31"
	welcome.markdown = Updater.combined_notes()
	welcome.show_all = main.show_patch_notes
	main.overlay_layer.add_child(welcome)
	await _wait(1.8)
	await shot("10d-welcome")
	_close_modals()
	await _wait(0.5)
	# Downloading in the background: the pill, closed and hovered.
	Updater.state = &"downloading"
	Updater.state_changed.emit(&"downloading")
	main.update_pill._news_left = 0.0
	main.update_pill._refresh_open()
	Updater.progress.emit(int(97000000 * 0.42), 97000000, 14200000.0)
	await _wait(1.4)
	await shot("10e-pill-downloading")
	main.update_pill._set_hover(true)
	await _wait(0.8)
	await shot("10f-pill-open")
	main.update_pill._hovered = false
	Updater.state = &"idle"
	Updater.state_changed.emit(&"idle")
	await _wait(0.5)
	# The launch screen: starting, a slow launcher, and a launch that failed.
	var game_id := str(Library.entries[0]["id"])
	main.launch(game_id)
	await _wait(1.6)
	await shot("11-launch")
	await _wait(2.0)
	var slow := LaunchOverlay.new().setup(game_id)
	main.overlay_layer.add_child(slow)
	slow._started = true
	slow._elapsed = 11.0
	await _wait(0.8)
	slow.show_slow()
	await _wait(0.8)
	await shot("11b-launch-slow")
	slow.fail()
	await _wait(1.0)
	await shot("11c-launch-failed")
	_close_modals()
	await _wait(0.5)
	var cleaner_win: ShellWindow = main.open_app(&"cleaner")
	var cleaner: CleanerApp = cleaner_win.body.get_child(0)
	await _wait(0.8)
	await shot("12-cleaner-scan")
	while Cleaner.busy():
		await _wait(0.2)
	await _wait(1.6)
	await shot("13-cleaner")
	cleaner._go("startup")
	Cleaner.want_startup(Cleaner.scan["startup"][0], false)
	await _wait(0.8)
	await shot("14-cleaner-startup")
	cleaner._go("privacy")
	await _wait(0.8)
	await shot("15-cleaner-privacy")
	Cleaner.apply_picks()
	await _wait(0.6)
	await shot("16-cleaner-applying")
	while Cleaner.busy():
		await _wait(0.2)
	await _wait(1.6)
	await shot("17-cleaner-done")
	print("SCREENSHOTS: DONE")
	get_tree().quit(0)


## The desktop's second screen: live markets and news when this machine can
## reach them (CI can), otherwise a made-up but realistic sample.
## The music wallpaper on two very different songs.
func _music(main: Node) -> void:
	Music.set_on(true)
	Music.set_mock_media({"has": true, "app": "Chrome", "title": "Celestial Echoes", "artist": "Aura of Sound", "playing": true,
		"can_seek": true, "can_next": true, "can_prev": true, "dur": 252.0, "pos": 165.0})
	var songs := {
		# Bright, quick, major: warm.
		"joy": [[880, 940, 820, 610, 540, 600, 520, 470, 430, 380, 330, 300, 260, 210, 160, 110], 0.75, 0.8, 0, 1.0, 0.62],
		# Slow, dark, minor: deep blue.
		"blue": [[620, 700, 560, 380, 420, 380, 300, 240, 190, 150, 110, 80, 60, 40, 30, 20], -0.65, 0.2, 9, -1.0, 0.3],
		# Hard, noisy, minor and loud: violet.
		"tense": [[999, 960, 900, 700, 640, 660, 600, 560, 520, 500, 480, 440, 400, 360, 320, 260], -0.6, 0.95, 4, -0.8, 0.55],
	}
	for id in songs:
		var song: Array = songs[id]
		Music.key = int(song[3])
		Music.set_mock({"b": song[0], "db": -16.0, "o": 0.6, "k": 0.0, "bpm": 120.0, "bc": 0.8, "ph": 0.1,
			"c": float(song[5]), "f": 0.15, "r": 3.0, "m": float(song[4]), "key": int(song[3]), "kc": 0.8}, float(song[1]), float(song[2]))
		await _wait(1.6)
		await shot("01m-desktop-music-" + id)
	# Party mode: fireworks over the lake, at a few moments of their lives.
	Music.set_party(true)
	Music.set_mock_bursts([[0.55, 0.21, 0.9], [1.3, 0.64, 0.7], [2.1, 0.43, 0.6], [0.12, 0.87, 0.8]])
	await _wait(1.8)
	await shot("01m-desktop-party")
	main.set_clean_view(true)
	for id in songs:
		var song: Array = songs[id]
		Music.key = int(song[3])
		Music.set_mock({"b": song[0], "db": -16.0, "o": 0.6, "k": 0.0, "bpm": 120.0, "bc": 0.8, "ph": 0.1,
			"c": float(song[5]), "f": 0.15, "r": 3.0, "m": float(song[4]), "key": int(song[3]), "kc": 0.8}, float(song[1]), float(song[2]))
		await _wait(1.2)
		await shot("01m-party-" + id)
	main.set_clean_view(false)
	Music.set_party(false)
	await _wait(1.6)
	# Clicking the desktop: just the music and the taskbar.
	main.set_clean_view(true)
	await _wait(1.0)
	await shot("01m-desktop-music-clean")
	main.set_clean_view(false)
	await _wait(0.8)
	var shown := []
	for c in main.get_children():
		if c is CanvasItem and c != main.wallpaper and (c as CanvasItem).visible:
			(c as CanvasItem).visible = false
			shown.append(c)
	await _wait(0.2)
	await shot("01x-wallpaper-music")
	for c in shown:
		(c as CanvasItem).visible = true
	Music.set_mock_media({})
	Music.set_mock({})
	Music.set_on(false)
	await _wait(1.6)


func _below(main: Node) -> void:
	var below: DesktopBelow = main.desktop.below
	below.set_active(true)
	below.markets.refresh(true)
	below.news.refresh(true)
	var waited := 0.0
	while waited < 25.0 and (below.markets.busy or below.news.busy):
		await _wait(0.25)
		waited += 0.25
	print("  markets live: %d of %d, news live: %d" % [below.markets.quotes.size(), Markets.symbols().size(), below.news.items().size()], "  (", below.markets.last_error, " / ", below.news.last_error, ")")
	if below.markets.quotes.size() < Markets.symbols().size():
		below.markets.set_mock(_mock_quotes())
	if below.news.items().is_empty():
		below.news.set_mock(News.topic(), _mock_news())
	main.desktop.scroll_to(main.desktop.size.y * 0.45)
	await _wait(0.12)
	await shot("01s0-desktop-scrolling")
	main.desktop.page(1)
	await _wait(1.6)
	await shot("01s-desktop-below")
	below._open_market_edit()
	await _wait(0.3)
	await shot("01s2-desktop-markets-edit")
	below._close_market_edit()
	await _trade(main)
	main.desktop.scroll_to(0.0)
	await _wait(1.6)


## The trading desk. CI can reach Hyperliquid, so first a live look (logged,
## to catch API changes), then a fixed sample so the pictures compare.
func _trade(main: Node) -> void:
	var trade: DesktopTrade = main.desktop.trade
	var hl := trade.hl
	hl.start(true)
	main.desktop.page(1)
	var waited := 0.0
	while waited < 12.0 and (hl.candles.is_empty() or hl.book.is_empty() or hl.trades.is_empty()):
		await _wait(0.25)
		waited += 0.25
	print("  hyperliquid live: feed %s, mids %d, ctxs %d, candles %d, book %d/%d, trades %d (%s)" % [str(hl.live), hl.mids.size(), hl.ctxs.size(), hl.candles.size(),
		(hl.book.get("bids", []) as Array).size(), (hl.book.get("asks", []) as Array).size(), hl.trades.size(), hl.last_error])
	if hl.live and not hl.candles.is_empty():
		await _wait(3.0)
		print("  hyperliquid after 3 s: mids %d, BTC %s" % [hl.mids.size(), Hyperliquid.fmt_px(hl.price("BTC"))])
		await shot("01t0-desktop-trade-live")
	var builder := 0
	for k in hl.meta:
		if str(k).contains(":"):
			builder += 1
	print("  hyperliquid hip-3: dexes %s, builder markets %d, xyz:XYZ100 %s" % [str(hl.dexes), builder, Hyperliquid.fmt_px(hl.price("xyz:XYZ100"))])
	if hl.meta.has("xyz:XYZ100"):
		Settings.set_value("hl_coin", "xyz:XYZ100")
		var w2 := 0.0
		while w2 < 8.0 and (hl.candles.is_empty() or hl.book.is_empty()):
			await _wait(0.25)
			w2 += 0.25
		print("  hyperliquid xyz:XYZ100 live: candles %d, book %d, trades %d" % [hl.candles.size(), (hl.book.get("bids", []) as Array).size(), hl.trades.size()])
		await shot("01t3-desktop-trade-live-xyz")
		Settings.set_value("hl_coin", "BTC")
	hl.set_mock(_mock_hl())
	Settings.set_value("hl_address", "")
	await _wait(1.0)
	await shot("01t1-desktop-trade-no-wallet")
	Settings.set_value("hl_coins", ["BTC", "ETH", "xyz:XYZ100", "SOL", "HYPE"])
	Settings.set_value("hl_address", "0x" + "5e9ee1089755c3435139848e47e6635505d5a13a".substr(0, 40))
	hl.set_mock({"account": _mock_hl()["account"], "orders": _mock_hl()["orders"]})
	await _wait(0.6)
	await shot("01t4-desktop-trade-setup")
	trade.ex.set_mock("0x2c7536e3605d9c16a7a3d7b1898e529396a65c23")
	await _wait(0.4)
	trade._chart._hover = Vector2(trade._chart.size.x * 0.62, trade._chart.size.y * 0.35)
	trade._chart.queue_redraw()
	await _wait(0.4)
	await shot("01t-desktop-trade")
	trade.ex.armed = true
	trade.ex.changed.emit()
	await _wait(0.5)
	await shot("01t5-desktop-trade-armed")
	trade._ticket._usd.text = "2500"
	trade._ticket._tpsl.button_pressed = true
	trade._ticket.refresh_quote()
	trade._show_tab("orders")
	await _wait(0.5)
	await shot("01t7-desktop-trade-tpsl-ticket")
	trade._show_tab("balances")
	await _wait(0.4)
	await shot("01t8-desktop-trade-balances")
	trade._show_tab("positions")
	trade._open_tpsl(hl.account["positions"][0])
	await _wait(0.6)
	await shot("01t9-desktop-trade-tpsl-dialog")
	for d in main.overlay_layer.get_children():
		if d is TpslDialog:
			d.close()
	await _wait(0.4)
	trade._ticket._tpsl.button_pressed = false
	trade._ticket._usd.text = ""
	trade.ex.armed = false
	trade.ex.changed.emit()
	Settings.set_value("hl_coin", "xyz:XYZ100")
	Settings.set_value("hl_interval", "today")
	var xyz := _mock_hl("xyz:XYZ100")
	var xc: Array = xyz["candles"]
	# Today runs on 5m candles: space the mock ones the same way.
	var t_end := int(Time.get_unix_time_from_system()) / 300 * 300
	for i in xc.size():
		xc[i][0] = t_end - (xc.size() - 1 - i) * 300
	xyz["prev_close"] = float(xc[maxi(0, xc.size() - 90)][4])
	hl.set_mock(xyz)
	await _wait(0.6)
	await shot("01t6-desktop-trade-xyz")
	# YTD: daily candles from January 1st.
	Settings.set_value("hl_coin", "BTC")
	Settings.set_value("hl_interval", "ytd")
	var ytd := _mock_hl("BTC")
	var yc: Array = ytd["candles"]
	var y0 := Hyperliquid.year_start(int(Time.get_unix_time_from_system()))
	for i in yc.size():
		yc[i][0] = y0 + i * 86400
	hl.set_mock(ytd)
	await _wait(0.6)
	await shot("01t10-desktop-trade-ytd")
	Settings.set_value("hl_interval", "1h")
	# Spot: its own coins, balances instead of positions, a plain buy ticket.
	Hyperliquid.use_spot_pairs({"@107": {"base": "HYPE", "quote": "USDC", "label": "HYPE/USDC", "index": 107},
		"PURR/USDC": {"base": "PURR", "quote": "USDC", "label": "PURR/USDC", "index": 0},
		"@142": {"base": "UBTC", "quote": "USDC", "label": "UBTC/USDC", "index": 142},
		"@151": {"base": "UETH", "quote": "USDC", "label": "UETH/USDC", "index": 151}})
	var sp := _mock_hl("HYPE")
	for pair in [["@107", "HYPE", 2, 46.214], ["PURR/USDC", "", 0, 0.1912], ["@142", "BTC", 5, 111842.0], ["@151", "ETH", 4, 3951.4]]:
		var src: String = pair[1]
		var px: float = pair[3]
		sp["meta"][pair[0]] = {"sz": pair[2], "lev": 0, "dex": "", "asset": 10000 + int(Hyperliquid.spot_pairs[pair[0]]["index"]), "spot": true}
		sp["ctxs"][pair[0]] = {"mark": px, "prev": px / 1.031, "vol": 8200000.0, "mid": px} if src == "" else sp["ctxs"][src]
		sp["mids"][pair[0]] = str(px)
		sp["sparks"][pair[0]] = (sp["sparks"][src] if src != "" else (sp["sparks"]["SOL"] as Array).map(func(v: float) -> float: return v / 194.62 * px))
	sp["account"]["usdc_free"] = 32119.72
	sp["orders"] = [{"coin": "@107", "buy": true, "px": 44.5, "sz": 20.0, "orig": 20.0, "oid": 9, "reduce": false, "kind": "Limit", "time": int(Time.get_unix_time_from_system()) * 1000, "trigger": 0.0, "tpsl": "", "position": false}]
	Settings.set_value("hl_market", "spot")
	Settings.set_value("hl_spot_coin", "HYPE")
	hl.set_mock(sp)
	trade.ex.armed = true
	trade.ex.changed.emit()
	trade._ticket._usd.text = "500"
	trade._ticket.refresh_quote()
	await _wait(0.6)
	await shot("01t11-desktop-trade-spot")
	trade._ticket._usd.text = ""
	trade.ex.armed = false
	trade.ex.changed.emit()
	Settings.set_value("hl_market", "perps")
	Hyperliquid.use_spot_pairs({})
	Settings.set_value("hl_coin", "ETH")
	hl.set_mock(_mock_hl("ETH"))
	await _wait(0.6)
	await shot("01t2-desktop-trade-eth")
	# A long coin list: cards keep their width and the strip slides.
	Settings.set_value("hl_coins", ["BTC", "ETH", "xyz:XYZ100", "SOL", "HYPE", "xyz:DRAM", "xyz:SPCX", "xyz:TSLA"])
	await _wait(0.3)
	trade._set_strip_x(trade._strip_max * 0.5)
	await _wait(0.2)
	await shot("01t12-desktop-trade-carousel")
	trade._set_strip_x(0.0)
	Settings.set_value("hl_coin", "BTC")
	Settings.set_value("hl_coins", ["BTC", "ETH", "SOL", "HYPE"])
	hl.set_mock(_mock_hl())


static func _mock_hl(c: String = "BTC") -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var spec := {"BTC": [111842.0, -1.27, 5], "ETH": [3951.4, 2.31, 4], "xyz:XYZ100": [25184.0, 0.84, 4], "SOL": [194.62, 4.08, 2], "HYPE": [46.214, 6.42, 2]}
	var ctxs := {}
	var meta := {}
	var mids := {}
	var sparks := {}
	for k in spec:
		var px: float = spec[k][0]
		ctxs[k] = {"mark": px, "prev": px / (1.0 + spec[k][1] / 100.0), "vol": px * 21000.0, "oi": 300000000.0 / px * 8.0, "funding": 0.0000125, "oracle": px * 1.0002}
		meta[k] = {"sz": spec[k][2], "lev": 40 if k == "BTC" else (25 if k == "ETH" else (20 if k == "xyz:XYZ100" else 10)),
			"asset": 110000 if k == "xyz:XYZ100" else spec.keys().find(k), "dex": "xyz" if k == "xyz:XYZ100" else "", "isolated": k == "xyz:XYZ100"}
		mids[k] = str(px)
		var line := []
		var v: float = ctxs[k]["prev"]
		for i in 24:
			v += (px - v) / (24 - i) + rng.randf_range(-0.006, 0.006) * px
			line.append(v)
		line[23] = px
		sparks[k] = line
	var last: float = spec[c][0]
	var now := int(Time.get_unix_time_from_system()) / 3600 * 3600
	var candles := []
	var p := last * 0.955
	for i in 160:
		var o := p
		var drift := (last - p) / (160 - i) * 0.6
		var cl := o + drift + rng.randf_range(-0.0075, 0.0075) * last
		var hi := maxf(o, cl) + rng.randf_range(0.0, 0.004) * last
		var lo := minf(o, cl) - rng.randf_range(0.0, 0.004) * last
		candles.append([now - (159 - i) * 3600, o, hi, lo, cl, rng.randf_range(200.0, 1400.0) * (1.0 if c == "BTC" else 20.0)])
		p = cl
	candles[159][4] = last
	candles[159][2] = maxf(candles[159][2], last)
	candles[159][3] = minf(candles[159][3], last)
	var tick := 1.0 if c == "BTC" else 0.1
	var bids := []
	var asks := []
	for i in 20:
		bids.append([last - tick * (i + 1) * (1 + i / 4), snappedf(rng.randf_range(0.05, 3.5) * (1.0 if c == "BTC" else 30.0), 0.0001)])
		asks.append([last + tick * (i + 1) * (1 + i / 4), snappedf(rng.randf_range(0.05, 3.5) * (1.0 if c == "BTC" else 30.0), 0.0001)])
	var trades := []
	var t_ms := int(Time.get_unix_time_from_system()) * 1000
	var tick_now := Time.get_ticks_msec()
	for i in 60:
		t_ms -= rng.randi_range(200, 4000)
		trades.append({"px": last + tick * rng.randi_range(-6, 6), "sz": snappedf(rng.randf_range(0.001, 1.2) * (1.0 if c == "BTC" else 25.0), 0.00001), "side": "B" if rng.randf() > 0.45 else "A",
			"time": t_ms, "tid": i, "seen": tick_now - 200 if i < 2 else 0})
	var acct := {
		"value": 48210.55, "ntl": 92000.0, "margin": 9120.4, "withdrawable": 36120.0, "at": 0,
		"unified": true, "spot": 46765.8, "perps": 9120.4, "upnl": 1444.75,
		"balances": [{"coin": "USDC", "total": 41240.12, "hold": 9120.4, "entry": 0.0, "usd": 41240.12}, {"coin": "HYPE", "total": 118.4, "hold": 0.0, "entry": 5200.0, "usd": 5471.7}, {"coin": "UBTC", "total": 0.00048, "hold": 0.0, "entry": 50.0, "usd": 53.7}],
		"positions": [
			{"coin": "BTC", "szi": 0.42, "entry": 108420.0, "value": 46973.6, "upnl": 1437.2, "roe": 0.31, "liq": 79310.0, "margin": 4697.4, "lev": 10, "cross": true},
			{"coin": "ETH", "szi": -6.5, "entry": 4122.3, "value": 25684.1, "upnl": 1110.85, "roe": 0.43, "liq": 4890.5, "margin": 2568.4, "lev": 10, "cross": true},
			{"coin": "HYPE", "szi": 410.0, "entry": 48.905, "value": 18947.7, "upnl": -1103.3, "roe": -0.59, "liq": 31.22, "margin": 1854.6, "lev": 10, "cross": false},
		],
	}
	var orders := [
		{"coin": "BTC", "buy": false, "px": 100000.0, "sz": 0.42, "orig": 0.42, "oid": 1, "reduce": true, "kind": "Take Profit Market", "time": t_ms, "trigger": 112300.0, "tpsl": "tp", "position": true},
		{"coin": "BTC", "buy": false, "px": 94000.0, "sz": 0.42, "orig": 0.42, "oid": 2, "reduce": true, "kind": "Stop Market", "time": t_ms, "trigger": 104500.0, "tpsl": "sl", "position": true},
		{"coin": "ETH", "buy": true, "px": 3880.0, "sz": 1.5, "orig": 2.0, "oid": 3, "reduce": false, "kind": "Limit", "time": t_ms, "trigger": 0.0, "tpsl": "", "position": false},
	]
	return {"ctxs": ctxs, "meta": meta, "mids": mids, "sparks": sparks, "candles": candles, "book": {"bids": bids, "asks": asks, "time": 0}, "trades": trades, "account": acct, "orders": orders}


static func _mock_quotes() -> Dictionary:
	var out := {}
	var spec := {
		"^GSPC": [6712.4, 0.62, "S&P 500"], "^IXIC": [22840.1, 0.94, "NASDAQ Composite"], "NVDA": [186.32, 1.84, "NVIDIA Corporation"],
		"AAPL": [258.11, -0.42, "Apple Inc."], "MSFT": [521.77, 0.31, "Microsoft Corporation"], "BTC-USD": [111842.0, -1.27, "Bitcoin USD"],
	}
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for sym in spec:
		var price: float = spec[sym][0]
		var pct: float = spec[sym][1]
		var prev := price / (1.0 + pct / 100.0)
		var pts := []
		var v := prev
		for i in 78:
			var drift := (price - v) / float(78 - i)
			v += drift + rng.randfn(0.0, prev * 0.0018)
			pts.append(v)
		pts[-1] = price
		out[sym] = {"symbol": sym, "name": spec[sym][2], "price": price, "prev": prev, "currency": "USD", "points": pts, "at": int(Time.get_unix_time_from_system()),
			"open_from": int(Time.get_unix_time_from_system()) - 3 * 3600, "open_to": int(Time.get_unix_time_from_system()) + 3 * 3600}
	return out


static func _mock_news() -> Array:
	var now := int(Time.get_unix_time_from_system())
	var list := [
		["Central banks signal a slower path for rate cuts as inflation cools unevenly", "Reuters", 18],
		["Lisbon unveils plan to plant 20,000 trees along the riverfront by 2030", "The Guardian", 42],
		["Chipmakers rally after record quarter for AI data-centre demand", "Bloomberg", 65],
		["Scientists map the deepest coral reef yet found in the Atlantic", "BBC News", 96],
		["The best games of the year so far, from indie gems to blockbusters", "The Verge", 140],
		["European rail operators agree on single ticket for cross-border trips", "Financial Times", 190],
		["New battery chemistry promises faster charging for budget electric cars", "Wired", 260],
		["Champions League: late winner keeps the group wide open", "ESPN", 320],
	]
	var out := []
	for it in list:
		out.append({"title": it[0], "source": it[1], "link": "https://example.com", "at": now - int(it[2]) * 60})
	return out


## The Start orb's Claude popup: empty, mid-conversation and asking. With
## OAZY_SHOTS_LIVE=1 (a dev run on a PC with Claude Code signed in) it talks
## to the real claude instead.
func _assistant(main: Node) -> void:
	var a: AssistantPanel = main.assistant
	var live := OS.get_environment("OAZY_SHOTS_LIVE") == "1"
	a.mock = not live
	a.open()
	await _wait(0.9)
	await shot("02d-assistant")
	Settings.set_value("claude_auto_allow", true)
	await _wait(0.3)
	await shot("02d2-assistant-allow-all")
	Settings.set_value("claude_auto_allow", false)
	a.say_idea({"idea": "Let Start search find open windows and past Claude chats", "why": "Mock.", "repo": "jpcpais01/oazy-launcher", "path": "", "at": 0})
	await _wait(1.4)
	await shot("02d3-assistant-idea")
	a.say_idea({})
	await _wait(0.4)
	Settings.set_value("claude_projects_skip", ["jpcpais01/portfolio"])
	a._show_settings(true)
	await _wait(0.6)
	await shot("02d4-assistant-settings")
	a._show_settings(false)
	Settings.set_value("claude_projects_skip", [])
	if live:
		a.submit("In two short sentences: what is in my home folder?")
		var waited := 0.0
		while a.running and waited < 90.0:
			await _wait(0.5)
			waited += 0.5
			if waited == 3.0:
				await shot("02e-assistant-live-working")
		await _wait(0.6)
		await shot("02e-assistant-live")
		a.submit("Create a file called oazy-hello.txt in my home folder with the word hi in it.")
		waited = 0.0
		while a.running and a._asks.is_empty() and waited < 90.0:
			await _wait(0.5)
			waited += 0.5
		await _wait(0.6)
		await shot("02f-assistant-live-ask")
		for id in a._asks.keys():
			a._answer(str(id), false)
		waited = 0.0
		while a.running and waited < 60.0:
			await _wait(0.5)
			waited += 0.5
		await _wait(0.4)
		await shot("02g-assistant-live-denied")
		a.new_chat()
		a.close()
		await _wait(0.4)
		return
	a.submit("What's taking up the most space in my Downloads folder?")
	a.handle_message({"type": "stream_event", "event": {"type": "message_start", "message": {"id": "m1"}}})
	a.handle_message({"type": "stream_event", "event": {"type": "content_block_start", "index": 0, "content_block": {"type": "tool_use", "id": "t1", "name": "Bash"}}})
	a.handle_message({"type": "stream_event", "event": {"type": "content_block_delta", "index": 0, "delta": {"type": "input_json_delta", "partial_json": "{\"command\": \"du -sh ~/Downloads/*\", \"description\": \"Measure what's in Downloads\"}"}}})
	a.handle_message({"type": "stream_event", "event": {"type": "content_block_stop", "index": 0}})
	await _wait(0.5)
	await shot("02e-assistant-working")
	a.handle_message({"type": "user", "message": {"content": [{"type": "tool_result", "tool_use_id": "t1", "content": "ok"}]}})
	a.handle_message({"type": "stream_event", "event": {"type": "message_start", "message": {"id": "m2"}}})
	a.handle_message({"type": "stream_event", "event": {"type": "content_block_start", "index": 0, "content_block": {"type": "text"}}})
	var reply := "Your **Downloads** folder is using about **18.4 GB**, and most of it is three big installers:\n\n| File | Size |\n|---|---|\n| `Cyberpunk2077_setup.exe` | 9.1 GB |\n| `DaVinci_Resolve_19.zip` | 3.4 GB |\n| `Win11_23H2.iso` | 2.9 GB |\n\nThe rest is small stuff: PDFs, screenshots and a few zips from this month.\n\nWant me to move the installers you've already used into a folder called **Old installers**, so you can check before deleting anything?"
	a.handle_message({"type": "stream_event", "event": {"type": "content_block_delta", "index": 0, "delta": {"type": "text_delta", "text": reply}}})
	a.handle_message({"type": "stream_event", "event": {"type": "content_block_stop", "index": 0}})
	a.handle_message({"type": "result", "subtype": "success"})
	await _wait(0.6)
	await shot("02f-assistant-reply")
	a.submit("Yes please")
	a.handle_message({"type": "stream_event", "event": {"type": "message_start", "message": {"id": "m3"}}})
	a.handle_message({"type": "assistant", "message": {"id": "m3", "content": [{"type": "tool_use", "id": "t2", "name": "PowerShell", "input": {"command": "New-Item -ItemType Directory \"$HOME\\Downloads\\Old installers\"\nMove-Item \"$HOME\\Downloads\\Cyberpunk2077_setup.exe\", \"$HOME\\Downloads\\Win11_23H2.iso\" \"$HOME\\Downloads\\Old installers\"", "description": "Move the used installers into Old installers"}}]}})
	a.handle_message({"type": "control_request", "request_id": "r1", "request": {"subtype": "can_use_tool", "tool_name": "PowerShell", "tool_use_id": "t2", "input": {"command": "New-Item -ItemType Directory \"$HOME\\Downloads\\Old installers\"\nMove-Item \"$HOME\\Downloads\\Cyberpunk2077_setup.exe\", \"$HOME\\Downloads\\Win11_23H2.iso\" \"$HOME\\Downloads\\Old installers\"", "description": "Move the used installers into Old installers"}}})
	await _wait(0.6)
	await shot("02g-assistant-ask")
	a._answer("r1", true)
	a.handle_message({"type": "user", "message": {"content": [{"type": "tool_result", "tool_use_id": "t2", "content": "ok"}]}})
	a.handle_message({"type": "assistant", "message": {"id": "m4", "content": [{"type": "text", "text": "Done. Both installers are in **Downloads/Old installers** now."}]}})
	a.handle_message({"type": "result", "subtype": "success"})
	await _wait(0.4)
	# A picture (this screen, as a file) and a document come along.
	var pic := ProjectSettings.globalize_path("user://shots_desktop.png")
	get_viewport().get_texture().get_image().save_png(pic)
	var doc := ProjectSettings.globalize_path("user://Trip budget.xlsx")
	FileAccess.open(doc, FileAccess.WRITE).store_string("x")
	a.attach_paths(PackedStringArray([pic, doc]))
	var waited_att := 0.0
	while a._loading > 0 and waited_att < 10.0:
		await _wait(0.1)
		waited_att += 0.1
	await _wait(0.3)
	await shot("02g2-assistant-attach")
	a.submit()
	a.handle_message({"type": "assistant", "message": {"id": "m5", "content": [{"type": "text", "text": "That's your Oazy desktop. The budget sheet has your Algarve costs: about **€1,240** so far."}]}})
	a.handle_message({"type": "result", "subtype": "success"})
	await _wait(0.5)
	await shot("02g3-assistant-sent-attach")
	a.close()
	await _wait(0.4)
	# Alt+Tab: the conversation waits there like a window.
	main.switcher.handle_key("open")
	for i in main.switcher._entries.size():
		if main.switcher._entries[i].has("assistant"):
			main.switcher.selected = i
	main.switcher._select(main.switcher.selected, false)
	await _wait(0.8)
	await shot("02h-assistant-alt-tab")
	main.switcher.handle_key("cancel")
	await _wait(0.4)
	a.new_chat()
	# Past chats, from a made-up Claude Code history.
	var was_conf := OS.get_environment("CLAUDE_CONFIG_DIR")
	OS.set_environment("CLAUDE_CONFIG_DIR", ProjectSettings.globalize_path("user://shots_claude"))
	var dir := ClaudeHistory.project_dir(ClaudeCli.home())
	DirAccess.make_dir_recursive_absolute(dir)
	var chats := [
		["Free up space in Downloads", "What's taking up the most space in my Downloads folder?", 0],
		["Birthday message for Rita", "Help me write a birthday message to Rita", 3600 * 5],
		["Explain how VPNs work", "Explain this to me simply: how does a VPN work?", 86400 + 3600],
		["Rename holiday photos by date", "Rename the photos in Pictures/Algarve by the date they were taken", 86400 * 3],
		["What I worked on this week", "What did I work on this week?", 86400 * 6],
	]
	var now := int(Time.get_unix_time_from_system())
	for i in chats.size():
		var path := dir.path_join("shot-%d.jsonl" % i)
		var f := FileAccess.open(path, FileAccess.WRITE)
		f.store_line(JSON.stringify({"type": "user", "cwd": ClaudeCli.home(), "message": {"role": "user", "content": chats[i][1]}}))
		f.store_line(JSON.stringify({"type": "assistant", "message": {"id": "h%d" % i, "role": "assistant", "content": [{"type": "text", "text": "Sure, here's a short summary."}]}}))
		f.store_line(JSON.stringify({"type": "ai-title", "aiTitle": chats[i][0]}))
		f.close()
		# Older chats, older files.
		OS.execute("touch", PackedStringArray(["-d", "@%d" % (now - int(chats[i][2])), path]))
	a.open()
	await _wait(0.5)
	a.show_history()
	await _wait(0.6)
	await shot("02i-assistant-past-chats")
	var past := ClaudeHistory.recent(ClaudeCli.home())
	if past.size() > 1:
		a.load_chat(past[1])
	await _wait(0.6)
	await shot("02j-assistant-past-chat-open")
	OS.set_environment("CLAUDE_CONFIG_DIR", was_conf)
	a.close()
	await _wait(0.4)
	a.new_chat()
	a.mock = false


func _wait_for_hero(id: String) -> void:
	var waited := 0.0
	while waited < 6.0 and not Art.is_resolved(id, &"hero"):
		await _wait(0.25)
		waited += 0.25


func _close_modals() -> void:
	for m in get_tree().get_nodes_in_group("modal"):
		if m.has_method("close"):
			m.close()


## The task manager over its taskbar button: apps, then Background unfolded
## with a row asking before it ends something.
func _tasks_shots(main: Node) -> void:
	var tf: TasksFlyout = main.tasks
	main.open_tasks()
	await _wait(3.4)
	await shot("01t-tasks")
	tf._folded["background"] = false
	var chrome: Dictionary = tf._data["apps"][0]
	for g in tf._data["apps"]:
		if g["ref"] == "app:Chrome":
			chrome = g
	tf.toggle_details(chrome["key"])
	var sys: Array = tf._data["system"]
	for g in tf._data["apps"]:
		if str(g["name"]).contains("Claude"):
			tf._confirm[g["key"]] = Time.get_ticks_msec() + 60000
	await _wait(1.6)
	await shot("01u-tasks-more")
	tf._folded["background"] = true
	tf._confirm.clear()
	tf.toggle_details(chrome["key"])
	tf.close()
	await _wait(0.3)


## A stand-in profile photo: a soft sky with a figure, like a portrait.
func _mock_photo(sky: Color, glow: Color) -> Texture2D:
	var n := 192
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var u := Vector2(x, y) / float(n)
			var c := sky.lerp(glow, clampf(u.y * 1.1 - 0.1, 0.0, 1.0))
			var head := (u - Vector2(0.5, 0.42)).length() < 0.17
			var body := (u - Vector2(0.5, 1.02)).length() < 0.38
			if head or body:
				c = c.darkened(0.55)
			img.set_pixel(x, y, c)
	return ImageTexture.create_from_image(img)


## Dev runs: just the Alt+Tab stack, with stand-in pictures of a few screens.
func _switcher_shots(main: Node) -> void:
	var pics: Array[Texture2D] = [ImageTexture.create_from_image(get_viewport().get_texture().get_image())]
	var lib: ShellWindow = main.open_app(&"library")
	await _wait(1.2)
	pics.append(ImageTexture.create_from_image(get_viewport().get_texture().get_image()))
	var settings: ShellWindow = main.open_app(&"settings")
	await _wait(1.2)
	pics.append(ImageTexture.create_from_image(get_viewport().get_texture().get_image()))
	var list: Array = Host.windows.duplicate(true)
	list.append({"hwnd": 104, "title": "Spotify Premium", "exe": "C:/Users/joao/AppData/Roaming/Spotify/Spotify.exe", "name": "Spotify", "min": true})
	list.append({"hwnd": 105, "title": "Notes.txt - Notepad", "exe": "C:/Windows/System32/notepad.exe", "name": "Notepad", "min": true})
	Host.set_mock_windows(list, 0)
	for i in Host.windows.size():
		var hw := int(Host.windows[i]["hwnd"])
		if hw != 105:
			Host.remember_picture(hw, Host.windows[i].pid, pics[i % pics.size()])
	lib.minimize()
	await _wait(0.6)
	main.switcher.handle_key("open")
	await _wait(1.0)
	await shot("07b-switcher")
	main.switcher.step(1)
	await _wait(0.12)
	await shot("07b1-switcher-moving")
	await _wait(0.8)
	await shot("07b2-switcher-next")
	main.switcher.step(-1)
	main.switcher.step(-1)
	await _wait(0.12)
	await shot("07b3-switcher-back-moving")
	await _wait(0.8)
	await shot("07b4-switcher-back")
	main.switcher._select(main.switcher._entries.size() - 1)
	await _wait(0.9)
	await shot("07b5-switcher-minimised")
	main.switcher.handle_key("cancel")
	await _wait(0.4)
	var chrome: TaskbarButton = main.taskbar.button_for("app:Chrome")
	if chrome:
		main.preview.show_for(chrome)
	await _wait(0.8)
	await shot("07c-preview")


func _avatar(main: Node) -> void:
	var a: AssistantPanel = main.assistant
	a.mock = true
	a.open()
	await _wait(1.2)
	var blob: ClaudeBlob = a._blob
	var only := OS.get_environment("OAZY_AVATAR")
	for about: String in ClaudeScene.TOPICS:
		if only != "" and not only.split(",").has(about):
			continue
		blob.reset()
		await _wait(0.6)
		blob.thinking()
		blob.topic(about)
		await _wait(3.2)
		await _roof("av-%s-a" % about, blob)
		await _wait(2.2)
		await _roof("av-%s-b" % about, blob)
		blob.done("")
		await _wait(1.6)
		await _roof("av-%s-c" % about, blob)
	if only != "" and not only.split(",").has("faces"):
		return
	blob.reset()
	await _wait(1.0)
	for mood: String in ClaudeMood.MOODS + ["dizzy", "sleepy", "giggle"]:
		blob._react = ""
		blob._mood = mood
		blob._mood_until = blob._t + 30.0
		if not ClaudeMood.MOODS.has(mood):
			blob._reaction(mood, 30.0)
		blob._show_sign(ClaudeBlob.SIGNS.get(mood, ""), 30.0)
		blob._act = ""
		blob._next_idle = blob._t + 999.0
		await _wait(0.8)
		await _roof("av-face-%s" % mood, blob)
	blob._react = ""
	blob._mood = "calm"
	for act: Array in [["wave", 1.6], ["stretch", 2.4], ["bubble", 4.2], ["butterfly", 5.5], ["sneeze", 2.2], ["dance", 3.6]]:
		blob._next_idle = blob._t + 999.0
		blob._start_act(act[0], act[1])
		blob._act_spot = Vector2(blob._x + 60.0, 20.0)
		await _wait(float(act[1]) * 0.4)
		await _roof("av-act-%s" % act[0], blob)
		await _wait(float(act[1]) * 0.7)
	for work: String in ["read", "run", "make"]:
		blob.working({"read": "Read", "run": "Bash", "make": "Edit"}[work])
		await _wait(1.2)
		await _roof("av-tool-%s" % work, blob)
	blob.thinking()
	await _wait(2.4)
	await _roof("av-think", blob)


## Just the roof strip, three times bigger.
func _roof(name: String, blob: Control) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var xf := get_viewport().get_final_transform() * blob.get_global_transform_with_canvas()
	var r := Rect2(xf * Vector2.ZERO, xf.get_scale() * blob.size).grow(4).intersection(Rect2(Vector2.ZERO, img.get_size()))
	if name.begins_with("av-face") or name.begins_with("av-act") or name.begins_with("av-tool") or name == "av-think":
		# Just around the jelly.
		var bx: float = xf.get_scale().x * float(blob.get("_x"))
		r = Rect2(r.position.x + bx - 110.0 * xf.get_scale().x, r.position.y, 220.0 * xf.get_scale().x, r.size.y).intersection(Rect2(Vector2.ZERO, img.get_size()))
	var part := img.get_region(Rect2i(r))
	part.resize(part.get_width() * 3, part.get_height() * 3, Image.INTERPOLATE_NEAREST)
	part.save_png(dir.path_join(name + ".png"))
	print("  saved ", name)


func shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var path := dir.path_join(name + ".png")
	if Shell.native:
		# Dev runs with --shell-native: the layers are separate windows, so
		# grab the whole (composited) X screen instead.
		OS.execute("import", ["-window", "root", path])
		print("  saved ", path)
		return
	var img := get_viewport().get_texture().get_image()
	img.save_png(path)
	print("  saved ", path, " ", img.get_size())


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds).timeout
