extends RefCounted

const TROPHY_LIST: Array[Dictionary] = [
	{
		"id": "profile_ready",
		"title": "Identiti Baharu",
		"desc": "Ubah nama pengguna anda buat pertama kali dalam skrin Profil.",
		"tier": "GANGSA",
		"category": "Profil",
		"target_key": "profile_edited",
		"target_value": 1
	},
	{
		"id": "style_switch",
		"title": "Gaya Tersendiri",
		"desc": "Pilih dan tukar avatar robot kegemaran anda.",
		"tier": "GANGSA",
		"category": "Profil",
		"target_key": "avatar_changes",
		"target_value": 1
	},
	{
		"id": "trophy_visitor",
		"title": "Peneroka Galeri",
		"desc": "Lawati Bilik Trophy buat pertama kali untuk melihat koleksi.",
		"tier": "GANGSA",
		"category": "Profil",
		"target_key": "trophy_visits",
		"target_value": 1
	},
	{
		"id": "first_step",
		"title": "Langkah Pertama",
		"desc": "Selesaikan tahap pertama dalam misi pathfinding robot.",
		"tier": "GANGSA",
		"category": "Kemajuan",
		"target_key": "levels_completed",
		"target_value": 1
	},
	{
		"id": "zone1_clear",
		"title": "Jaguh Zon 1",
		"desc": "Selesaikan 5 tahap asas dengan jayanya.",
		"tier": "PERAK",
		"category": "Kemajuan",
		"target_key": "levels_completed",
		"target_value": 5
	},
	{
		"id": "star_collector",
		"title": "Pengumpul Bintang",
		"desc": "Kumpul sekurang-kurangnya 15 bintang emas merentas semua tahap.",
		"tier": "PERAK",
		"category": "Cabaran",
		"target_key": "total_stars",
		"target_value": 15
	},
	{
		"id": "logic_master",
		"title": "Pakar Logik",
		"desc": "Raih 3 bintang penuh pada 3 tahap berbeza.",
		"tier": "PERAK",
		"category": "Cabaran",
		"target_key": "perfect_runs",
		"target_value": 3
	},
	{
		"id": "zone2_clear",
		"title": "Penjelajah Zon 2",
		"desc": "Selesaikan 10 tahap mencabar tanpa mengalah.",
		"tier": "EMAS",
		"category": "Kemajuan",
		"target_key": "levels_completed",
		"target_value": 10
	},
	{
		"id": "speed_runner",
		"title": "Pecut Pintar",
		"desc": "Capai 3 kemenangan berturut-turut tanpa mengulang tahap.",
		"tier": "EMAS",
		"category": "Cabaran",
		"target_key": "best_streak",
		"target_value": 3
	},
	{
		"id": "grand_master",
		"title": "Legenda Pathfinder",
		"desc": "Tamatkan semua 15 tahap dengan sempurna. Gelaran tertinggi!",
		"tier": "BERLIAN",
		"category": "Legenda",
		"target_key": "perfect_runs",
		"target_value": 15
	}
]

static var _texture_cache: Dictionary = {}

static func get_all() -> Array[Dictionary]:
	return TROPHY_LIST

static func get_total_count() -> int:
	return TROPHY_LIST.size()

static func get_by_id(trophy_id: String) -> Dictionary:
	for item: Dictionary in TROPHY_LIST:
		if str(item.get("id", "")) == trophy_id:
			return item
	return {}

static func get_tier_color(tier: String) -> Color:
	match tier:
		"GANGSA":
			return Color.from_string("#cd7f32", Color(0.8, 0.5, 0.2, 1.0))
		"PERAK":
			return Color.from_string("#cbd5e1", Color(0.8, 0.84, 0.88, 1.0))
		"EMAS":
			return Color.from_string("#fbbf24", Color(0.98, 0.75, 0.14, 1.0))
		"BERLIAN":
			return Color.from_string("#38bdf8", Color(0.22, 0.74, 0.97, 1.0))
		_:
			return Color(0.6, 0.65, 0.72, 1.0)

static func get_trophy_texture(tier: String, unlocked: bool) -> Texture2D:
	var cache_key: String = "%s_%s" % [tier, "on" if unlocked else "off"]
	if _texture_cache.has(cache_key):
		return _texture_cache[cache_key] as Texture2D

	var main_col: String = "#475569"
	var shine_col: String = "#64748b"
	var base_col: String = "#334155"
	var bg_col: String = "#111827"
	var rim_col: String = "#334155"

	if unlocked:
		match tier:
			"GANGSA":
				main_col = "#d97706"
				shine_col = "#fdba74"
				base_col = "#92400e"
				bg_col = "#24160b"
				rim_col = "#d97706"
			"PERAK":
				main_col = "#cbd5e1"
				shine_col = "#f8fafc"
				base_col = "#64748b"
				bg_col = "#18202c"
				rim_col = "#cbd5e1"
			"EMAS":
				main_col = "#fbbf24"
				shine_col = "#fef08a"
				base_col = "#b45309"
				bg_col = "#261d09"
				rim_col = "#fbbf24"
			"BERLIAN":
				main_col = "#38bdf8"
				shine_col = "#e0f2fe"
				base_col = "#0369a1"
				bg_col = "#0c2033"
				rim_col = "#38bdf8"

	var overlay_svg: String = ""
	if unlocked:
		overlay_svg = "<polygon points='64,34 68,45 80,45 70,52 74,63 64,56 54,63 58,52 48,45 60,45' fill='%s'/>" % bg_col
	else:
		overlay_svg = "<rect x='50' y='48' width='28' height='22' rx='5' fill='#0f172a' stroke='#94a3b8' stroke-width='3'/><path d='M56 48 L56 42 A8 8 0 0 1 72 42 L72 48' fill='none' stroke='#94a3b8' stroke-width='3'/>"

	var svg_str: String = (
		"<svg xmlns='http://www.w3.org/2000/svg' width='128' height='128' viewBox='0 0 128 128'>"
		+ "<rect width='128' height='128' rx='24' fill='%s' stroke='%s' stroke-width='4'/>" % [bg_col, rim_col]
		+ "<path d='M36 28 L22 28 C18 46 26 60 38 62' fill='none' stroke='%s' stroke-width='6' stroke-linecap='round'/>" % main_col
		+ "<path d='M92 28 L106 28 C110 46 102 60 90 62' fill='none' stroke='%s' stroke-width='6' stroke-linecap='round'/>" % main_col
		+ "<path d='M36 22 H92 V50 C92 70 79 80 64 80 C49 80 36 70 36 50 Z' fill='%s'/>" % main_col
		+ "<rect x='42' y='26' width='10' height='30' rx='5' fill='%s' opacity='0.45'/>" % shine_col
		+ "<rect x='56' y='78' width='16' height='16' rx='3' fill='%s'/>" % main_col
		+ "<rect x='40' y='92' width='48' height='13' rx='5' fill='%s'/>" % base_col
		+ overlay_svg
		+ "</svg>"
	)

	var img: Image = Image.new()
	var err: int = img.load_svg_from_string(svg_str, 1.0)
	if err == OK:
		var tex: ImageTexture = ImageTexture.create_from_image(img)
		_texture_cache[cache_key] = tex
		return tex
	return null
