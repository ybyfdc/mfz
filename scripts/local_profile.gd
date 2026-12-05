extends RefCounted
## A remembered local nickname, separate from the identity for this app session.

const DEFAULT_PATH := "user://local_profile.cfg"
static var storage_path: String = DEFAULT_PATH
static var session_nickname: String = ""

static func validate_nickname(value: String) -> String:
	var nickname := value.strip_edges()
	if nickname.length() < 2:
		return "昵称至少需要 2 个字。"
	if nickname.length() > 12:
		return "昵称最多 12 个字，换个短一点的吧。"
	for i in range(nickname.length()):
		var code := nickname.unicode_at(i)
		if code < 32 or code == 127 or code == 0x200B or code == 0x2028 or code == 0x2029 or (code >= 0x202A and code <= 0x202E) or (code >= 0x2066 and code <= 0x2069):
			return "昵称里有无法显示的字符，请重新输入。"
	return ""

static func load_preferences() -> Dictionary:
	var config := ConfigFile.new()
	if config.load(storage_path) != OK:
		return {"nickname": "", "remember": true}
	var remember := bool(config.get_value("profile", "remember", true))
	var nickname := str(config.get_value("profile", "nickname", "")).strip_edges() if remember else ""
	if not validate_nickname(nickname).is_empty():
		nickname = ""
	return {"nickname": nickname, "remember": remember}

static func save_preferences(nickname: String, remember: bool) -> Error:
	var config := ConfigFile.new()
	config.set_value("profile", "remember", remember)
	config.set_value("profile", "nickname", nickname.strip_edges() if remember else "")
	return config.save(storage_path)
