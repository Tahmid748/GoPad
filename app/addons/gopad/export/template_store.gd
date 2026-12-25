@tool
extends Node
## Gets Godot's official export templates, one at a time.
##
## Godot publishes them as one archive of 1.3 GB. The web server can send any part of a file, so
## this reads the archive's list of contents and then only the bytes of the template it needs.
## A download that was stopped goes on where it was.

signal moved(part: float)

const ARCHIVE := "https://github.com/godotengine/godot/releases/download/%s/Godot_v%s_export_templates.tpz"
const CHUNK := 8 * 1024 * 1024
const TRIES := 3
const STOPPED := "Stopped"
const OFFLINE := "Couldn't reach the download. Check the internet connection and try again"

## Built by platform/ios/build_player.sh, as Godot has nothing like it.
const PLAYER := "ios_player.zip"
const PLAYER_AT := "https://github.com/Tahmid748/GoPad/releases/download/ios-player-%s/ios_player.zip"

var url := ""
var stopped := false
var request: HTTPRequest
var archive_size := 0


## For example 4.8-stable
static func version() -> String:
	var v := Engine.get_version_info()
	var patch := ".%d" % v.patch if v.patch > 0 else ""
	return "%d.%d%s-%s" % [v.major, v.minor, patch, v.status]


static func folder() -> String:
	return EditorInterface.get_editor_paths().get_data_dir().path_join(
		"gopad_templates/" + version()
	)


static func path_of(template: String) -> String:
	return folder().path_join(template)


static func has(template: String) -> bool:
	return FileAccess.file_exists(path_of(template))


## [name, bytes] of every template on this device.
static func list() -> Array:
	var out := []
	if DirAccess.dir_exists_absolute(folder()):
		for f in DirAccess.get_files_at(folder()):
			if not f.get_extension() in ["part", "new"]:
				out.append([f, FileAccess.get_size(folder().path_join(f))])
	return out


static func remove(template: String) -> void:
	DirAccess.remove_absolute(path_of(template))


func stop() -> void:
	stopped = true
	if request:
		request.cancel_request()
		request.request_completed.emit(HTTPRequest.RESULT_REQUEST_FAILED, 0, [], PackedByteArray())


## Returns what went wrong, or "".
func fetch(template: String) -> String:
	if has(template):
		return ""
	stopped = false
	url = PLAYER_AT % version() if template == PLAYER else ARCHIVE % [version(), version()]
	DirAccess.make_dir_recursive_absolute(folder())
	var entry := await find(template)
	if entry.has("why"):
		return entry.why
	var part := path_of(template) + ".part"
	var have := FileAccess.get_size(part) if FileAccess.file_exists(part) else 0
	if have > entry.packed:
		DirAccess.remove_absolute(part)
		have = 0
	var room := DirAccess.open(folder()).get_space_left()
	var need: int = entry.packed - have + (entry.size if entry.has("crc") else 0)
	if room > 0 and room < need + 50_000_000:
		return "This needs %s of free space" % String.humanize_size(need)
	while have < entry.packed:
		var last: int = mini(have + CHUNK, entry.packed) - 1
		var bytes := await get_range(entry.start + have, entry.start + last, have, entry.packed)
		if stopped:
			return STOPPED
		if bytes.is_empty():
			return OFFLINE
		var f := FileAccess.open(part, FileAccess.READ_WRITE if have else FileAccess.WRITE)
		if f == null:
			return "Couldn't save the download. Is this device full?"
		f.seek_end()
		var good := f.store_buffer(bytes)
		f.close()
		if not good:
			return "Couldn't save the download. Is this device full?"
		have += bytes.size()
	if not entry.has("crc"):
		var moved_it := DirAccess.rename_absolute(part, path_of(template)) == OK
		return "" if moved_it else "Couldn't save the download. Is this device full?"
	var thread := Thread.new()
	thread.start(unpack.bind(part, path_of(template), entry))
	while thread.is_alive():
		await get_tree().process_frame
	var why: String = thread.wait_to_finish()
	DirAccess.remove_absolute(part)
	return why


## Where a template is in the archive: {start, packed, size, crc}, or {why}.
func find(template: String) -> Dictionary:
	# Its list of contents is at the end, and this server only takes positions from the start.
	var first := await get_range(0, 0)
	if template == PLAYER and first.size() == 1:
		return {"start": 0, "packed": archive_size, "size": archive_size}
	var tail := PackedByteArray()
	if archive_size > 0:
		tail = await get_range(maxi(archive_size - 65536, 0), archive_size - 1)
	if tail.is_empty():
		return {"why": STOPPED if stopped else OFFLINE}
	var at := tail.size() - 22
	while at >= 0 and tail.decode_u32(at) != 0x06054b50:
		at -= 1
	if at < 0:
		return {"why": "The download has changed. GoPad Engine needs an update"}
	var list_at := tail.decode_u32(at + 16) - (archive_size - tail.size())
	if list_at < 0:
		return {"why": "The download has changed. GoPad Engine needs an update"}
	while list_at + 46 <= at and tail.decode_u32(list_at) == 0x02014b50:
		var name_size := tail.decode_u16(list_at + 28)
		var name := tail.slice(list_at + 46, list_at + 46 + name_size).get_string_from_utf8()
		if name == "templates/" + template and tail.decode_u16(list_at + 10) == 8:
			var header := tail.decode_u32(list_at + 42)
			# The file's own header repeats the name, and its extra field can have another size.
			var own := await get_range(header, header + 29)
			if own.size() < 30:
				return {"why": STOPPED if stopped else OFFLINE}
			return {
				"start": header + 30 + own.decode_u16(26) + own.decode_u16(28),
				"packed": tail.decode_u32(list_at + 20),
				"size": tail.decode_u32(list_at + 24),
				"crc": tail.decode_u32(list_at + 16)
			}
		list_at += (46 + name_size + tail.decode_u16(list_at + 30) + tail.decode_u16(list_at + 32))
	return {"why": "Godot has no export template called " + template}


## The bytes from first to last, or nothing.
func get_range(first: int, last: int, before := 0, all := 0) -> PackedByteArray:
	var what := "Range: bytes=%d-%d" % [first, last]
	for i in TRIES:
		if stopped:
			break
		request = HTTPRequest.new()
		request.use_threads = true
		request.timeout = 0
		add_child(request)
		var got := []
		request.request_completed.connect(
			func(result, code, headers, body): got.append_array([result, code, headers, body]),
			CONNECT_ONE_SHOT
		)
		var quiet := Time.get_ticks_msec()
		var seen := 0
		if request.request(url, [what]) == OK:
			while got.is_empty():
				await get_tree().process_frame
				var now := request.get_downloaded_bytes()
				if now != seen:
					seen = now
					quiet = Time.get_ticks_msec()
					if all:
						moved.emit(float(before + now) / all)
				elif Time.get_ticks_msec() - quiet > 30000:
					request.cancel_request()
					break
		request.queue_free()
		request = null
		if got and got[0] == HTTPRequest.RESULT_SUCCESS and got[1] == 206:
			for h in got[2]:
				if h.to_lower().begins_with("content-range:"):
					archive_size = h.get_slice("/", 1).to_int()
			return got[3]
	return PackedByteArray()


## A ZIP and a GZIP file pack data the same way. With the start and end of a GZIP file around it,
## Godot unpacks it bit by bit and checks that it is undamaged.
static func unpack(part: String, to: String, entry: Dictionary) -> String:
	var from := FileAccess.open(part, FileAccess.READ)
	var out := FileAccess.open(to + ".new", FileAccess.WRITE)
	var gzip := StreamPeerGZIP.new()
	if from == null or out == null or gzip.start_decompression(false, 1 << 22) != OK:
		return "Couldn't unpack the download"
	var ending := PackedByteArray()
	ending.resize(8)
	ending.encode_u32(0, entry.crc)
	ending.encode_u32(4, entry.size)
	var head := PackedByteArray([0x1f, 0x8b, 8, 0, 0, 0, 0, 0, 0, 255])
	var why := "The download is damaged. Try again"
	var written := 0
	var good := true
	var bytes := head
	var ended := false
	while good:
		while bytes.size() and good:
			var put: Array = gzip.put_partial_data(bytes)
			good = put[0] == OK
			bytes = bytes.slice(put[1]) if good else bytes
			var ready := gzip.get_available_bytes()
			if ready:
				good = good and out.store_buffer(gzip.get_partial_data(ready)[1])
				written += ready
			elif put[1] == 0:
				break
		if ended:
			break
		bytes = from.get_buffer(1 << 18)
		if bytes.is_empty():
			bytes = ending
			ended = true
	if out.get_error() != OK:
		why = "Couldn't unpack the download. Is this device full?"
	out.close()
	from.close()
	if good and written == entry.size and DirAccess.rename_absolute(to + ".new", to) == OK:
		return ""
	DirAccess.remove_absolute(to + ".new")
	return why
