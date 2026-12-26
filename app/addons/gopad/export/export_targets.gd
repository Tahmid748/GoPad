@tool
extends RefCounted
## What a project can be exported to, and how to turn a target's files into the one that is shared.

## system: what Godot calls it for a script. preset: its name in export_presets.cfg.
## size: of the download, in MB.
const LIST := {
	"ios":
	{
		"title": "iPhone and iPad",
		"note": "An app to sideload",
		"icon": "screen",
		"system": "iOS",
		"preset": "iOS",
		"template": "ios_player.zip",
		"size": 24,
		"file": "Player.pck",
		"textures": ["etc2"],
		"help":
		"Makes an IPA. Apple only lets people install it with a tool that signs it, such as Sideloadly or SideStore."
	},
	"android":
	{
		"title": "Android",
		"note": "For phones and tablets",
		"icon": "screen",
		"system": "Android",
		"preset": "Android",
		"template": "android_release.apk",
		"size": 102,
		"file": "%s.apk",
		"textures": ["etc2"],
		"help": "Makes an APK, which anyone with Android 7 or later can install."
	},
	"xcode":
	{
		"title": "Xcode project",
		"note": "For the App Store",
		"icon": "code",
		"system": "iOS",
		"preset": "iOS",
		"template": "ios.zip",
		"size": 193,
		"file": "%s.xcodeproj",
		"textures": ["etc2"],
		"help":
		"Makes a ZIP to open on a Mac with Xcode, which can put the game on the App Store. Choose your team in Xcode, under Signing & Capabilities."
	},
	"web":
	{
		"title": "Web",
		"note": "To play in a browser",
		"icon": "screen",
		"system": "Web",
		"preset": "Web",
		"template": "web_nothreads_release.zip",
		"size": 10,
		"file": "index.html",
		"textures": ["s3tc"],
		"help":
		'Makes a ZIP. On itch.io, upload it, choose HTML and tick "This file will be played in the browser".'
	},
	"windows":
	{
		"title": "Windows",
		"note": "For Windows 10 or later",
		"icon": "panel",
		"system": "Windows",
		"preset": "Windows Desktop",
		"template": "windows_release_x86_64.exe",
		"size": 37,
		"file": "%s.exe",
		"textures": ["s3tc"],
		"help":
		"Makes a ZIP with the game in it. Windows warns about games it doesn't know: choose More info, then Run anyway."
	},
	"linux":
	{
		"title": "Linux",
		"note": "For PCs and the Steam Deck",
		"icon": "console",
		"system": "Linux",
		"preset": "Linux",
		"template": "linux_release.x86_64",
		"size": 30,
		"file": "%s.x86_64",
		"textures": ["s3tc"],
		"help": "Makes a ZIP with the game in it."
	},
	"mac":
	{
		"title": "Mac",
		"note": "For any Mac",
		"icon": "square",
		"system": "macOS",
		"preset": "macOS",
		"template": "macos.zip",
		"size": 118,
		"file": "%s.zip",
		"textures": ["s3tc", "etc2"],
		"help":
		"Makes a ZIP with the app in it. A Mac blocks apps it doesn't know: try to open it, then allow it in System Settings, Privacy & Security."
	}
}
## Always used, whatever the project says.
const FIXED := {"binary_format/embed_pck": true, "debug/export_console_wrapper": 0}
const UNSUPPORTED := {
	"variant/thread_support": "The game would need special server settings",
	"variant/extensions_support": "Needs another export template",
	"binary_format/": "GoPad Engine makes a single 64-bit file",
	"debug/": "Only for looking into Godot itself",
	"codesign/": "Needs a computer",
	"notarization/": "Needs a Mac",
	"export/distribution_type": "Needs a Mac",
	"application/console_wrapper_icon": "Only for looking into Godot itself",
	"application/export_method_": "Choose this in Xcode",
	"application/code_sign_identity_": "Choose this in Xcode",
	"application/provisioning_profile_": "Choose this in Xcode",
	"application/export_project_only": "Needs a Mac",
	"application/delete_old_export_files_unconditionally": "Every export starts empty",
	"application/modify_resources": "Needs a computer",
	"gradle_build/": "Needs a computer",
	"keystore/": "GoPad Engine signs the app itself. See Signing key",
	"package/signed": "GoPad Engine signs the app itself. See Signing key",
	"apk_expansion/": "Only for old versions of Google Play",
	"command_line/": "Only for looking into Godot itself",
	"xr_features/": "Needs a computer",
	"ssh_remote_deploy/": "Needs a computer",
	"shader_baker/": "Needs a computer"
}


## Why GoPad can't use one of Godot's options, or "".
static func why_not(option: String) -> String:
	for k in UNSUPPORTED:
		if option.begins_with(k):
			return UNSUPPORTED[k]
	return ""


## Options a target needs to work without the tools of a computer.
static func options(target: String) -> Dictionary:
	var out := FIXED.duplicate()
	if target == "mac":
		# Signed by Godot itself. A Mac with Apple's own chip refuses apps without any signature.
		out["codesign/codesign"] = 1
		out["notarization/notarization"] = 0
		out["binary_format/architecture"] = "universal"
		out["export/distribution_type"] = 1
	elif target == "xcode":
		out["application/export_project_only"] = true
	elif target == "android":
		out["package/signed"] = false
		out["gradle_build/use_gradle_build"] = false
	elif target != "web":
		out["binary_format/architecture"] = "x86_64"
		out["application/modify_resources"] = target == "windows"
	return out


## org.example.my_game, as phones and Macs want it.
static func app_id(project: String) -> String:
	var out := ""
	for c in project.to_lower():
		if c >= "a" and c <= "z" or c >= "0" and c <= "9" and out != "":
			out += c
	return "org.gopad." + (out if out != "" else "game")


## Puts the files in folder into one ZIP. Returns what went wrong, or "".
static func bundle(folder: String, zip: String, inside: String) -> String:
	var writer := ZIPPacker.new()
	if writer.open(zip) != OK:
		return "Couldn't make the ZIP file"
	var good := add_folder(writer, folder, inside)
	good = writer.close() == OK and good
	return "" if good else "Couldn't make the ZIP file. Is this device full?"


static func add_folder(writer: ZIPPacker, folder: String, inside: String) -> bool:
	var good := true
	for f in DirAccess.get_files_at(folder):
		var from := FileAccess.open(folder.path_join(f), FileAccess.READ)
		# Linux only starts files that are marked as programs.
		var rights := 0b111101101 if f.get_extension() == "x86_64" else 0b110100100
		good = good and from != null
		good = good and writer.start_file(inside.path_join(f), rights) == OK
		while good and from.get_position() < from.get_length():
			good = writer.write_file(from.get_buffer(1 << 20)) == OK
		good = good and writer.close_file() == OK
	for d in DirAccess.get_directories_at(folder):
		good = good and add_folder(writer, folder.path_join(d), inside.path_join(d))
	return good


## Everyone who shares a game made with Godot has to include these.
static func licenses() -> String:
	var out := "This game uses Godot Engine, and Godot uses the software listed here.\n\n"
	out += Engine.get_license_text() + "\n"
	for part in Engine.get_copyright_info():
		out += "\n%s\n" % part.name
		for p in part.parts:
			for c in p.copyright:
				out += "  (c) %s\n" % c
			out += "  License: %s\n" % p.license
	var texts := Engine.get_license_info()
	for k in texts:
		out += "\n\n%s\n\n%s\n" % [k, texts[k]]
	return out
