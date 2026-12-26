@tool
extends RefCounted
## Makes an app for iPhone and iPad without a Mac.
##
## Only Xcode can build an iOS app, but the program inside every Godot game is the same. GoPad
## keeps one that was built once (platform/ios/build_player.sh). This puts a game's files, name and
## icon into it. The app is not signed: whoever installs it does that, with their own Apple ID.

const APP := "Payload/Player.app/"
const MADE_FOR_PHONE := [["AppIcon60x60@2x", 120], ["AppIcon60x60@3x", 180]]
const MADE_FOR_PAD := [["AppIcon76x76@2x~ipad", 152], ["AppIcon83.5x83.5@2x~ipad", 167]]
const LEFT := "UIInterfaceOrientationLandscapeLeft"
const RIGHT := "UIInterfaceOrientationLandscapeRight"
const UPRIGHT := "UIInterfaceOrientationPortrait"
const FLIPPED := "UIInterfaceOrientationPortraitUpsideDown"
## In the order of Godot's display/window/handheld/orientation
const TURNS := [
	[LEFT],
	[UPRIGHT],
	[RIGHT],
	[FLIPPED],
	[LEFT, RIGHT],
	[UPRIGHT, FLIPPED],
	[UPRIGHT, FLIPPED, LEFT, RIGHT]
]
const FULL := "Couldn't make the app. Is this device full?"


## about: name, id, version, build, turn and more (extra lines for Info.plist).
## Returns what went wrong, or "".
static func make(
	player: String, pack: String, about: Dictionary, icon: Image, notices: String, out: String
) -> String:
	var reader := ZIPReader.new()
	if reader.open(player) != OK or not reader.file_exists(APP + "Info.plist"):
		return "The download is damaged. Delete it in Downloads and try again"
	var writer := ZIPPacker.new()
	if writer.open(out) != OK:
		return FULL
	var good := true
	var ours := [APP + "Info.plist", APP + "Player.pck", APP + "LICENSES.txt"]
	ours.append_array((MADE_FOR_PHONE + MADE_FOR_PAD).map(func(i): return APP + i[0] + ".png"))
	for f in reader.get_files():
		if f.ends_with("/") or f in ours:
			continue
		# Programs have no ending, and iOS only starts what is marked as one.
		var rights := 0b111101101 if f.get_extension() in ["", "dylib"] else 0b110100100
		good = good and add(writer, f, reader.read_file(f), rights)
	var plist := reader.read_file(APP + "Info.plist").get_string_from_utf8()
	reader.close()
	good = good and add(writer, APP + "Info.plist", info(plist, about).to_utf8_buffer())
	good = good and add(writer, APP + "LICENSES.txt", notices.to_utf8_buffer())
	for i in MADE_FOR_PHONE + MADE_FOR_PAD:
		good = good and add(writer, APP + i[0] + ".png", square(icon, i[1]))
	var from := FileAccess.open(pack, FileAccess.READ)
	good = good and from != null and writer.start_file(APP + "Player.pck") == OK
	while good and from.get_position() < from.get_length():
		good = writer.write_file(from.get_buffer(1 << 20)) == OK
	good = good and writer.close_file() == OK
	good = writer.close() == OK and good
	return "" if good else FULL


static func add(
	writer: ZIPPacker, path: String, bytes: PackedByteArray, rights := 0b110100100
) -> bool:
	return (
		writer.start_file(path, rights) == OK
		and writer.write_file(bytes) == OK
		and writer.close_file() == OK
	)


## iOS icons can't be see-through.
static func square(icon: Image, side: int) -> PackedByteArray:
	var from: Image = icon.duplicate()
	if from.is_compressed():
		from.decompress()
	from.convert(Image.FORMAT_RGBA8)
	from.resize(side, side, Image.INTERPOLATE_LANCZOS)
	var out := Image.create_empty(side, side, false, Image.FORMAT_RGBA8)
	out.fill(Color.BLACK)
	out.blend_rect(from, Rect2i(0, 0, side, side), Vector2i.ZERO)
	out.convert(Image.FORMAT_RGB8)
	return out.save_png_to_buffer()


static func info(plist: String, about: Dictionary) -> String:
	var out := plist
	var icons := "<dict><key>CFBundlePrimaryIcon</key><dict><key>CFBundleIconFiles</key>%s</dict></dict>"
	var phone := texts(["AppIcon60x60"])
	var pad := texts(["AppIcon60x60", "AppIcon76x76", "AppIcon83.5x83.5"])
	var all := {
		"CFBundleDisplayName": text(about.name),
		"CFBundleName": text(about.name),
		"CFBundleIdentifier": text(about.id),
		"CFBundleShortVersionString": text(about.version),
		"CFBundleVersion": text(about.build),
		"UISupportedInterfaceOrientations": texts(TURNS[about.turn]),
		"UISupportedInterfaceOrientations~ipad": texts(TURNS[about.turn]),
		"CFBundleIcons": icons % phone,
		"CFBundleIcons~ipad": icons % pad
	}
	for k in all:
		out = put(out, k, all[k])
	var end := out.rfind("</dict>")
	return out.left(end) + about.more + "\n" + out.substr(end)


static func text(t: String) -> String:
	return "<string>%s</string>" % t.xml_escape()


static func texts(all: Array) -> String:
	return "<array>%s</array>" % "".join(all.map(text))


## Sets a key at the top of an Info.plist, whether it is there or not.
static func put(plist: String, key: String, value: String) -> String:
	var there := RegEx.create_from_string(
		(
			"<key>%s</key>\\s*(<string>[^<]*</string>|<string/>|<array/>|<array>[\\s\\S]*?</array>)"
			% key
		)
	)
	var out := there.sub(plist, "")
	var end := out.rfind("</dict>")
	return out.left(end) + "<key>%s</key>%s\n" % [key, value] + out.substr(end)
