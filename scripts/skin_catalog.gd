extends RefCounted
## One shared outfit for this local match, so cosmetics do not reveal the human.
const IDS: Array[String] = ["classic", "duck", "noodle"]
static var selected_id: String = "classic"

static func valid(id: String) -> bool:
	return id in IDS

static func select(id: String) -> bool:
	if not valid(id):
		return false
	selected_id = id
	return true

static func info(id: String) -> Dictionary:
	match id:
		"duck":
			return {"id":"duck","name":"鸭力山大","tag":"套上泳圈，工作压力也沉不下去。","accent":Color("f4cc50")}
		"noodle":
			return {"id":"noodle","name":"加班泡面","tag":"泡面头、半掀面盖，上班自带香气。","accent":Color("ef8960")}
		_:
			return {"id":"classic","name":"歪领带打工豆","tag":"歪领带、长鼻子，认真装正常。","accent":Color("f7c454")}

