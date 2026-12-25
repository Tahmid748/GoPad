@tool
extends RefCounted
## Signs an Android app the way Android 7 and later check it: APK Signature Scheme v2.
## https://source.android.com/docs/security/features/apksigning/v2
##
## The signature is a block between the files of the APK and its list of files. It holds a hash of
## everything else, so nothing in the APK can change afterwards.

const CHUNK := 1024 * 1024
const RSA_SHA256 := 0x0103
const BLOCK_V2 := 0x7109871a
const MAGIC := "APK Sig Block 42"


## Signs the file in place. Returns what went wrong, or "".
static func sign_apk(path: String, key: CryptoKey, certificate: X509Certificate) -> String:
	var apk := FileAccess.open(path, FileAccess.READ_WRITE)
	if apk == null:
		return "Couldn't open the app to sign it"
	# The end of a ZIP is 22 bytes, as long as it has no comment, and Godot writes none.
	var end_at := apk.get_length() - 22
	apk.seek(maxi(end_at, 0))
	var end := apk.get_buffer(22)
	if end.size() < 22 or end.decode_u32(0) != 0x06054b50:
		return "Couldn't sign the app: it isn't complete"
	var list_at := end.decode_u32(16)
	apk.seek(list_at)
	var list := apk.get_buffer(end_at - list_at)

	var hashes := PackedByteArray()
	var count := 0
	apk.seek(0)
	while apk.get_position() < list_at:
		hashes += hash_chunk(apk.get_buffer(mini(CHUNK, list_at - apk.get_position())))
		count += 1
	for rest in [list, end]:
		for at in range(0, rest.size(), CHUNK):
			hashes += hash_chunk(rest.slice(at, at + CHUNK))
			count += 1
	var digest := sha256(PackedByteArray([0x5a]) + u32(count) + hashes)

	var signed := (
		sized(sized(u32(RSA_SHA256) + sized(digest)))
		+ sized(sized(der(certificate.save_to_string())))
		+ sized(PackedByteArray())
	)
	var signature := Crypto.new().sign(HashingContext.HASH_SHA256, sha256(signed), key)
	if signature.is_empty():
		return "Couldn't sign the app with this key"
	var signer := (
		sized(signed)
		+ sized(sized(u32(RSA_SHA256) + sized(signature)))
		+ sized(der(key.save_to_string(true)))
	)
	var value := u32(BLOCK_V2) + sized(sized(signer))
	var pair := u64(value.size()) + value
	var size := u64(pair.size() + 8 + MAGIC.length())
	var block := size + pair + size + MAGIC.to_ascii_buffer()

	apk.seek(list_at)
	end.encode_u32(16, list_at + block.size())
	if apk.store_buffer(block) and apk.store_buffer(list) and apk.store_buffer(end):
		return ""
	return "Couldn't sign the app. Is this device full?"


static func hash_chunk(bytes: PackedByteArray) -> PackedByteArray:
	return sha256(PackedByteArray([0xa5]) + u32(bytes.size()) + bytes)


static func sha256(bytes: PackedByteArray) -> PackedByteArray:
	var h := HashingContext.new()
	h.start(HashingContext.HASH_SHA256)
	h.update(bytes)
	return h.finish()


static func u32(n: int) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(4)
	b.encode_u32(0, n)
	return b


static func u64(n: int) -> PackedByteArray:
	var b := PackedByteArray()
	b.resize(8)
	b.encode_u64(0, n)
	return b


## Everything in the block says its size first.
static func sized(bytes: PackedByteArray) -> PackedByteArray:
	return u32(bytes.size()) + bytes


## The bytes in a text like -----BEGIN CERTIFICATE-----
static func der(pem: String) -> PackedByteArray:
	var text := ""
	for l in pem.split("\n"):
		if not l.begins_with("-----"):
			text += l.strip_edges()
	return Marshalls.base64_to_raw(text)
