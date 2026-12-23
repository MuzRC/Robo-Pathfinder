extends RefCounted

const AVATAR_LIST: Array[Dictionary] = [
	{
		"id": "cyber_bot",
		"name": "Cyber Bot",
		"accent": "#38bdf8",
		"bg": "#0f172a",
		"svg": "<svg xmlns='http://www.w3.org/2000/svg' width='160' height='160' viewBox='0 0 128 128'><rect width='128' height='128' rx='26' fill='#111d33'/><rect x='10' y='10' width='108' height='108' rx='20' fill='#1e293b' stroke='#38bdf8' stroke-width='4'/><line x1='64' y1='22' x2='64' y2='38' stroke='#fbbf24' stroke-width='6' stroke-linecap='round'/><circle cx='64' cy='19' r='7' fill='#fbbf24'/><rect x='30' y='38' width='68' height='54' rx='14' fill='#38bdf8'/><rect x='40' y='50' width='48' height='22' rx='8' fill='#0f172a'/><circle cx='52' cy='61' r='6' fill='#7dd3fc'/><circle cx='76' cy='61' r='6' fill='#7dd3fc'/><rect x='48' y='79' width='32' height='6' rx='3' fill='#0f172a'/><rect x='20' y='54' width='10' height='22' rx='4' fill='#0284c7'/><rect x='98' y='54' width='10' height='22' rx='4' fill='#0284c7'/><rect x='44' y='96' width='40' height='14' rx='6' fill='#0284c7'/></svg>"
	},
	{
		"id": "gold_unit",
		"name": "Gold Unit",
		"accent": "#fbbf24",
		"bg": "#1f1910",
		"svg": "<svg xmlns='http://www.w3.org/2000/svg' width='160' height='160' viewBox='0 0 128 128'><rect width='128' height='128' rx='26' fill='#1f1910'/><rect x='10' y='10' width='108' height='108' rx='20' fill='#2b2112' stroke='#fbbf24' stroke-width='4'/><polygon points='64,14 73,32 55,32' fill='#fde047'/><rect x='32' y='34' width='64' height='58' rx='18' fill='#f59e0b'/><rect x='40' y='48' width='48' height='24' rx='10' fill='#1c1917'/><rect x='47' y='56' width='12' height='8' rx='3' fill='#fde047'/><rect x='69' y='56' width='12' height='8' rx='3' fill='#fde047'/><rect x='50' y='80' width='28' height='5' rx='2.5' fill='#1c1917'/><rect x='21' y='52' width='11' height='24' rx='5' fill='#b45309'/><rect x='96' y='52' width='11' height='24' rx='5' fill='#b45309'/><rect x='42' y='96' width='44' height='14' rx='6' fill='#d97706'/></svg>"
	},
	{
		"id": "neon_scout",
		"name": "Neon Scout",
		"accent": "#34d399",
		"bg": "#0b1f1a",
		"svg": "<svg xmlns='http://www.w3.org/2000/svg' width='160' height='160' viewBox='0 0 128 128'><rect width='128' height='128' rx='26' fill='#0b1f1a'/><rect x='10' y='10' width='108' height='108' rx='20' fill='#112d26' stroke='#34d399' stroke-width='4'/><line x1='46' y1='22' x2='52' y2='38' stroke='#6ee7b7' stroke-width='5' stroke-linecap='round'/><line x1='82' y1='22' x2='76' y2='38' stroke='#6ee7b7' stroke-width='5' stroke-linecap='round'/><circle cx='45' cy='20' r='5' fill='#a7f3d0'/><circle cx='83' cy='20' r='5' fill='#a7f3d0'/><rect x='30' y='38' width='68' height='54' rx='12' fill='#10b981'/><rect x='38' y='49' width='52' height='24' rx='7' fill='#052e16'/><path d='M46 61 L56 56 L56 66 Z' fill='#6ee7b7'/><path d='M82 61 L72 56 L72 66 Z' fill='#6ee7b7'/><rect x='48' y='80' width='32' height='5' rx='2.5' fill='#052e16'/><rect x='44' y='96' width='40' height='14' rx='6' fill='#047857'/></svg>"
	},
	{
		"id": "crimson_guard",
		"name": "Crimson Guard",
		"accent": "#fb7185",
		"bg": "#241016",
		"svg": "<svg xmlns='http://www.w3.org/2000/svg' width='160' height='160' viewBox='0 0 128 128'><rect width='128' height='128' rx='26' fill='#241016'/><rect x='10' y='10' width='108' height='108' rx='20' fill='#35151f' stroke='#fb7185' stroke-width='4'/><rect x='54' y='20' width='20' height='16' rx='5' fill='#f43f5e'/><rect x='28' y='36' width='72' height='56' rx='10' fill='#e11d48'/><rect x='38' y='50' width='52' height='18' rx='5' fill='#1f0910'/><rect x='43' y='55' width='42' height='8' rx='3' fill='#fda4af'/><rect x='46' y='77' width='8' height='7' rx='2' fill='#1f0910'/><rect x='60' y='77' width='8' height='7' rx='2' fill='#1f0910'/><rect x='74' y='77' width='8' height='7' rx='2' fill='#1f0910'/><rect x='38' y='96' width='52' height='14' rx='5' fill='#9f1239'/></svg>"
	},
	{
		"id": "astro_cube",
		"name": "Astro Cube",
		"accent": "#a78bfa",
		"bg": "#18122b",
		"svg": "<svg xmlns='http://www.w3.org/2000/svg' width='160' height='160' viewBox='0 0 128 128'><rect width='128' height='128' rx='26' fill='#18122b'/><rect x='10' y='10' width='108' height='108' rx='20' fill='#241a42' stroke='#a78bfa' stroke-width='4'/><circle cx='64' cy='62' r='34' fill='#8b5cf6'/><ellipse cx='64' cy='60' rx='26' ry='21' fill='#0f172a' stroke='#c4b5fd' stroke-width='3'/><circle cx='54' cy='58' r='5' fill='#e9d5ff'/><circle cx='74' cy='58' r='5' fill='#e9d5ff'/><circle cx='52' cy='55' r='2' fill='#ffffff'/><circle cx='72' cy='55' r='2' fill='#ffffff'/><path d='M55 68 Q64 74 73 68' fill='none' stroke='#c4b5fd' stroke-width='3.5' stroke-linecap='round'/><circle cx='98' cy='28' r='4' fill='#fde047'/><circle cx='28' cy='32' r='3' fill='#c4b5fd'/><rect x='44' y='98' width='40' height='12' rx='6' fill='#6d28d9'/></svg>"
	},
	{
		"id": "aqua_drone",
		"name": "Aqua Drone",
		"accent": "#2dd4bf",
		"bg": "#0b1e21",
		"svg": "<svg xmlns='http://www.w3.org/2000/svg' width='160' height='160' viewBox='0 0 128 128'><rect width='128' height='128' rx='26' fill='#0b1e21'/><rect x='10' y='10' width='108' height='108' rx='20' fill='#122e33' stroke='#2dd4bf' stroke-width='4'/><rect x='18' y='26' width='26' height='7' rx='3.5' fill='#5eead4'/><rect x='84' y='26' width='26' height='7' rx='3.5' fill='#5eead4'/><line x1='31' y1='33' x2='44' y2='48' stroke='#2dd4bf' stroke-width='4'/><line x1='97' y1='33' x2='84' y2='48' stroke='#2dd4bf' stroke-width='4'/><rect x='34' y='44' width='60' height='44' rx='22' fill='#14b8a6'/><circle cx='51' cy='66' r='11' fill='#0f172a'/><circle cx='77' cy='66' r='11' fill='#0f172a'/><circle cx='51' cy='66' r='5' fill='#99f6e4'/><circle cx='77' cy='66' r='5' fill='#99f6e4'/><rect x='48' y='92' width='32' height='12' rx='6' fill='#0f766e'/></svg>"
	},
	{
		"id": "blaze_core",
		"name": "Blaze Core",
		"accent": "#fb923c",
		"bg": "#24130a",
		"svg": "<svg xmlns='http://www.w3.org/2000/svg' width='160' height='160' viewBox='0 0 128 128'><rect width='128' height='128' rx='26' fill='#24130a'/><rect x='10' y='10' width='108' height='108' rx='20' fill='#381d0f' stroke='#fb923c' stroke-width='4'/><path d='M64 14 L74 34 L54 34 Z' fill='#f97316'/><rect x='29' y='36' width='70' height='54' rx='14' fill='#ea580c'/><rect x='39' y='48' width='50' height='22' rx='6' fill='#1c1917'/><path d='M45 55 L58 61 L45 64 Z' fill='#fed7aa'/><path d='M83 55 L70 61 L83 64 Z' fill='#fed7aa'/><circle cx='64' cy='81' r='6' fill='#fde047'/><rect x='44' y='94' width='40' height='15' rx='6' fill='#c2410c'/></svg>"
	},
	{
		"id": "shadow_x",
		"name": "Shadow X",
		"accent": "#22d3ee",
		"bg": "#090c14",
		"svg": "<svg xmlns='http://www.w3.org/2000/svg' width='160' height='160' viewBox='0 0 128 128'><rect width='128' height='128' rx='26' fill='#090c14'/><rect x='10' y='10' width='108' height='108' rx='20' fill='#141b2b' stroke='#22d3ee' stroke-width='4'/><polygon points='64,24 98,42 92,86 64,102 36,86 30,42' fill='#1e293b' stroke='#475569' stroke-width='3'/><polygon points='38,54 90,54 84,68 44,68' fill='#020617'/><line x1='45' y1='61' x2='58' y2='61' stroke='#22d3ee' stroke-width='5' stroke-linecap='round'/><line x1='70' y1='61' x2='83' y2='61' stroke='#22d3ee' stroke-width='5' stroke-linecap='round'/><polygon points='64,74 71,84 57,84' fill='#22d3ee'/></svg>"
	}
]

static var _texture_cache: Dictionary = {}

static func get_all() -> Array[Dictionary]:
	return AVATAR_LIST

static func get_by_id(avatar_id: String) -> Dictionary:
	for item: Dictionary in AVATAR_LIST:
		if str(item.get("id", "")) == avatar_id:
			return item
	return AVATAR_LIST[0]

static func get_accent_color(avatar_id: String) -> Color:
	var item: Dictionary = get_by_id(avatar_id)
	return Color.from_string(str(item.get("accent", "#38bdf8")), Color(0.22, 0.74, 0.97, 1.0))

static func get_texture(avatar_id: String) -> Texture2D:
	var item: Dictionary = get_by_id(avatar_id)
	var key: String = str(item.get("id", "cyber_bot"))
	if _texture_cache.has(key):
		return _texture_cache[key] as Texture2D

	var svg_str: String = str(item.get("svg", ""))
	var img: Image = Image.new()
	var err: int = img.load_svg_from_string(svg_str, 1.0)
	if err == OK:
		var tex: ImageTexture = ImageTexture.create_from_image(img)
		_texture_cache[key] = tex
		return tex
	return null
