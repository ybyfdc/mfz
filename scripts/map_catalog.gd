extends RefCounted
## Stable map IDs shared by the menu, world builder and save-free session state.

const SMALL_IDS := ["shop_small", "laundry_small", "station_small"]
const LARGE_IDS := ["banquet", "laundry", "station"]
const IDS := SMALL_IDS + LARGE_IDS

static func valid(map_id: String) -> bool:
	return map_id in IDS

static func info(map_id: String) -> Dictionary:
	match map_id:
		"shop_small":
			return {"id": "shop_small", "name": "加班便利店", "tag": "2–4 人 · 临期快乐，顺手摸券", "route": "绕过歪货架，从北侧领券，到南侧兑奖。", "color": Color("8acbb3"), "players": "2–4 人"}
		"laundry_small":
			return {"id": "laundry_small", "name": "一只袜子洗衣房", "tag": "2–4 人 · 袜子成精，机器打盹", "route": "利用洗衣机和晾衣区遮挡，从北侧领券，到南侧兑奖。", "color": Color("b5a0d0"), "players": "2–4 人"}
		"station_small":
			return {"id": "station_small", "name": "末班车候车室", "tag": "2–4 人 · 车不准点，人先演上", "route": "穿过候车长椅和售票区，从北侧领券，到南侧兑奖。", "color": Color("9ebad1"), "players": "2–4 人"}
		"laundry":
			return {"id": "laundry", "name": "摸鱼洗衣厂", "tag": "5–8 人 · 泡泡乱飞，袜子比人高", "route": "穿过洗衣机阵列，从四角取券，到南侧兑奖。", "color": Color("71c9bb"), "players": "5–8 人"}
		"station":
			return {"id": "station", "name": "云端候车站", "tag": "5–8 人 · 车没来，年终奖先到", "route": "沿站台绕过候车岛，从两翼取券，到入口兑奖。", "color": Color("a9baf1"), "players": "5–8 人"}
		_:
			return {"id": "banquet", "name": "歪歪宴会厅", "tag": "5–8 人 · 桌椅长歪，照常开席", "route": "在宴席间穿行，从北侧取券，到南侧兑奖。", "color": Color("ee9669"), "players": "5–8 人"}
