@tool
extends RefCounted
## The key that signs this person's Android games. Android only updates an app with one signed by
## the same key, so it is made once, kept outside the project, and can be saved and brought back.

const START := "-----BEGIN CERTIFICATE-----"

static var folder := ""


static func file() -> String:
	var home := folder if folder else EditorInterface.get_editor_paths().get_data_dir()
	return home.path_join("gopad_signing_key.pem")


static func exists() -> bool:
	return FileAccess.file_exists(file())


## [key, certificate], or nothing if the file isn't a key.
static func read(path: String) -> Array:
	var text := FileAccess.get_file_as_string(path)
	var at := text.find(START)
	if at < 0 or not "PRIVATE KEY" in text.left(at):
		return []
	var key := CryptoKey.new()
	var certificate := X509Certificate.new()
	if (
		key.load_from_string(text.left(at)) != OK
		or certificate.load_from_string(text.substr(at)) != OK
	):
		return []
	return [key, certificate]


## Takes a moment. Returns whether it worked.
static func make() -> bool:
	var crypto := Crypto.new()
	var key := crypto.generate_rsa(2048)
	var certificate := crypto.generate_self_signed_certificate(
		key, "CN=GoPad Engine game", "20200101000000", "20700101000000"
	)
	var f := FileAccess.open(file(), FileAccess.WRITE)
	return f != null and f.store_string(key.save_to_string() + certificate.save_to_string())


static func bring_in(path: String) -> bool:
	return not read(path).is_empty() and DirAccess.copy_absolute(path, file()) == OK
