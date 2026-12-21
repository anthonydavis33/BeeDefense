## Share codes: a map file compressed into one line of text, to paste anywhere, and a short hash
## of a map's contents so records start over when a map changes. No server is involved.
extends RefCounted

const PREFIX := "BEE1-"  ## the format; a later one gets another number
const MAX_BYTES := 1 << 20  ## a code that claims to unpack to more than this is refused


## The map as a code: BEE1-<unpacked size>-<deflate, base64>. Notes ("_" keys) are left out.
static func encode(m: Dictionary) -> String:
	var bytes := JSON.stringify(_clean(m)).to_utf8_buffer()
	return PREFIX + str(bytes.size()) + "-" + Marshalls.raw_to_base64(bytes.compress(FileAccess.COMPRESSION_DEFLATE))


## The map in a code, or {} if it isn't one. Spaces and line breaks in the code are ignored.
static func decode(code: String) -> Dictionary:
	var text := code.strip_edges().replace(" ", "").replace("\n", "").replace("\r", "")
	if not text.begins_with(PREFIX):
		return {}
	var parts := text.substr(PREFIX.length()).split("-", false, 1)
	if parts.size() != 2 or not parts[0].is_valid_int():
		return {}
	var n := int(parts[0])
	if n <= 0 or n > MAX_BYTES:
		return {}
	var b64 := RegEx.create_from_string("^[A-Za-z0-9+/]+=*$")
	if parts[1].length() % 4 != 0 or b64.search(parts[1]) == null:
		return {}
	var packed := Marshalls.base64_to_raw(parts[1])
	if packed.is_empty():
		return {}
	var bytes := packed.decompress(n, FileAccess.COMPRESSION_DEFLATE)
	if bytes.size() != n:
		return {}
	var m: Variant = JSON.parse_string(bytes.get_string_from_utf8())
	return m if m is Dictionary and m.has("tiles") else {}


## A short name for a map's contents: the same map always gets the same hash, notes aside.
static func map_hash(m: Dictionary) -> String:
	return JSON.stringify(JSON.parse_string(JSON.stringify(_clean(m))), "", true).sha256_text().substr(0, 10)


static func _clean(m: Dictionary) -> Dictionary:
	var out := {}
	for k in m:
		if not str(k).begins_with("_"):
			out[k] = m[k]
	return out
