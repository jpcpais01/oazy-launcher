extends Node
## Persistent user preferences (user://settings.cfg).

signal changed(key: String, value: Variant)

const PATH := "user://settings.cfg"
## The trading desk's tickers out of the box: crypto, the big indices and
## chip ETFs, the Magnificent 7 and the other AI heavyweights. Stocks are
## named short; Hyperliquid.resolve_perp finds the builder market for each.
const HL_DEFAULT_COINS := ["BTC", "ETH", "SOL", "HYPE", "SP500", "XYZ100", "SMH", "DRAM",
	"NVDA", "GOOGL", "AAPL", "MSFT", "AMZN", "META", "TSLA",
	"AVGO", "TSM", "AMD", "ORCL", "PLTR", "ASML", "MU"]
## Bump to merge new defaults into everyone's saved list once more.
const HL_SEED := 1
const DEFAULTS := {
	"minimize_for_games": false,
	"launch_at_startup": false,
	"shell_fullscreen": true,
	"shell_mode": true,
	"hide_windows_taskbar": true,
	"theme_app_windows": true,
	"alt_tab": true,
	"cpu_temp": false,
	"show_stats": true,
	"favorites": [],
	"fav_icon_size": "medium",
	"custom_icons": ["explorer", "terminal", "claude", "whatsapp"],
	## Default custom icons already offered, so new defaults reach old installs once.
	"custom_icons_offered": [],
	"auto_check_updates": true,
	"ui_sounds": true,
	"volume": 0.6,
	"effects": "high",
	"accent": "38d6c4",
	"wallpaper": "oasis",
	"wallpaper_light": "auto",
	"clear_sky": false,
	## The music wallpaper (taskbar toggle), and what it listens to: "chrome"
	## (Chrome alone, everything while it's closed) or "all".
	"music_wallpaper": false,
	"music_source": "chrome",
	## What the music wallpaper's player shows: the song title
	## and the play bar (timeline, buttons and time).
	"music_show_song": true,
	"music_show_controls": true,
	"user_name": "",
	"pins": [],
	"pins_initialized": false,
	## The order the taskbar was dragged into (refs; missing ones keep their spot).
	"taskbar_order": [],
	"recent_apps": [],
	"window_rect": [],
	"last_seen_version": "",
	"pending_update_version": "",
	"pending_update_notes": "",
	"pending_update_from": "",
	"steam_root": "",
	"first_scan_done": false,
	"claude_checked": false,
	"seen_shell_intro": false,
	"weather_unit": "auto",
	"notepad_font_size": 16,
	## Yahoo Finance symbols on the desktop's second screen.
	"market_symbols": ["^GSPC", "^IXIC", "NVDA", "AAPL", "MSFT", "BTC-USD"],
	"news_topic": "top",
	## The desktop's trading desk (Hyperliquid): the coins along the top, the
	## one on the chart, its candle size, and the wallet whose positions show.
	## Only ever a public address; never a key.
	"hl_coins": HL_DEFAULT_COINS,
	"hl_coins_seeded": 0,
	"hl_coin": "BTC",
	"hl_interval": "1h",
	"hl_address": "",
	## "perps" or "spot": which markets the desk shows. Spot keeps its own
	## coins along the top (token names) and its own coin on the chart.
	"hl_market": "perps",
	"hl_spot_coins": ["HYPE", "PURR", "UBTC", "UETH"],
	"hl_spot_coin": "HYPE",
	"browser_links": true,
	"browser_pinned": false,
	"terminal_oazy": true,
	"terminal_pinned": false,
	"flow_pinned": false,
	"flow_in_library": false,
	"claude_app_pinned": false,
	## The orb's Claude popup lets every edit and command through without asking.
	"claude_auto_allow": false,
	## Claude thinks about your GitHub projects in the background and says an
	## idea now and then from the orb popup (ClaudeIdeas).
	"claude_ideas": true,
	## GitHub projects ("owner/name") Claude leaves alone, picked in the orb
	## popup's settings. New projects are in until you leave them out.
	"claude_projects_skip": [],
	"files_oazy": true,
	"cleaner_watch": true,
	"cleaner_weekly": false,
	"cleaner_last_weekly": {},
	"pointer": "oazy",
	"removed_imports": [],
}

var _values := {}
var _dirty := false
var _save_timer: Timer


func _ready() -> void:
	_values = DEFAULTS.duplicate(true)
	var cfg := ConfigFile.new()
	var loaded := not App.smoke_test and cfg.load(PATH) == OK
	if not loaded and not App.smoke_test and FileAccess.file_exists(PATH + ".tmp"):
		loaded = cfg.load(PATH + ".tmp") == OK
	if loaded and cfg.has_section("settings"):
		for key in cfg.get_section_keys("settings"):
			_values[key] = cfg.get_value("settings", key)
	_offer_new_icons()
	_seed_hl_coins()
	_save_timer = Timer.new()
	_save_timer.one_shot = true
	_save_timer.wait_time = 0.6
	_save_timer.timeout.connect(save)
	add_child(_save_timer)


## Turns on custom icons that became defaults after this install picked its set.
func _offer_new_icons() -> void:
	var on: Array = (_values["custom_icons"] as Array).duplicate()
	var offered: Array = (_values["custom_icons_offered"] as Array).duplicate()
	var changed_any := false
	for key in DEFAULTS["custom_icons"]:
		if not offered.has(key):
			offered.append(key)
			if not on.has(key):
				on.append(key)
			changed_any = true
	if changed_any:
		_values["custom_icons"] = on
		_values["custom_icons_offered"] = offered
		_dirty = true


## Adds the default tickers to a saved list once, after your own picks, skipping
## any you already follow (by short name, so "xyz:XYZ100" counts as XYZ100).
func _seed_hl_coins() -> void:
	if int(_values.get("hl_coins_seeded", 0)) >= HL_SEED:
		return
	var list: Array = (_values.get("hl_coins", []) as Array).duplicate()
	var have := {}
	for c in list:
		have[str(c).get_slice(":", 1).to_upper() if str(c).contains(":") else str(c).to_upper()] = true
	for c in HL_DEFAULT_COINS:
		if not have.has(c) and list.size() < 32:
			list.append(c)
	_values["hl_coins"] = list
	_values["hl_coins_seeded"] = HL_SEED
	_dirty = true


func get_value(key: String) -> Variant:
	return _values.get(key, DEFAULTS.get(key))


func set_value(key: String, value: Variant) -> void:
	if _values.get(key) == value:
		return
	_values[key] = value
	_dirty = true
	if is_inside_tree():
		_save_timer.start()
	changed.emit(key, value)


func save() -> void:
	if not _dirty or App.smoke_test:
		return
	var cfg := ConfigFile.new()
	for key in _values.keys():
		cfg.set_value("settings", key, _values[key])
	# Written beside the real file and swapped in, so a crash or power cut
	# mid-save can't leave a half file that loads as all defaults.
	var tmp := PATH + ".tmp"
	if cfg.save(tmp) == OK and DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp), ProjectSettings.globalize_path(PATH)) == OK:
		_dirty = false
	elif cfg.save(PATH) == OK:
		_dirty = false


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_PREDELETE:
		save()
