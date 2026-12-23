extends Node3D

const TILE_SIZE: float = 1.06
const TILE_GAP: float = 0.06
const FLOOR_HEIGHT: float = 0.24
const WALL_HEIGHT: float = 0.88
const DOOR_BAR_HEIGHT: float = 0.86
const CAM_FOV_DEG: float = 36.0
const DEFAULT_CAM_YAW: float = 0.62
const DEFAULT_CAM_PITCH: float = 0.80
const CAM_FIT_PADDING: float = 1.12

const DIR_VEC: Array[Vector2i] = [
	Vector2i(0, -1), # 0 = Utara (-Z)
	Vector2i(1, 0),  # 1 = Timur (+X)
	Vector2i(0, 1),  # 2 = Selatan (+Z)
	Vector2i(-1, 0)  # 3 = Barat (-X)
]

var _world_env: WorldEnvironment = null
var _key_light: DirectionalLight3D = null
var _fill_light: DirectionalLight3D = null
var _camera: Camera3D = null
var _board_root: Node3D = null
var _fx_root: Node3D = null
var _trail_root: Node3D = null
var _hint_root: Node3D = null
var _robot_root: Node3D = null
var _robot_antenna_orb: MeshInstance3D = null
var _robot_visor_mat: StandardMaterial3D = null
var _robot_chevron_mat: StandardMaterial3D = null
var _goal_ring: MeshInstance3D = null

var _grid_w: int = 5
var _grid_h: int = 5
var _start_grid: Vector2i = Vector2i.ZERO
var _start_dir: int = 1
var _accent_color: Color = Color(0.22, 0.74, 0.97, 1.0)

var _star_nodes: Dictionary = {}
var _switch_nodes: Dictionary = {}
var _door_nodes: Dictionary = {}
var _crumble_nodes: Dictionary = {}
var _tp_rings: Array[MeshInstance3D] = []
var _trail_positions: Dictionary = {}
var _hint_nodes: Array[Node3D] = []

var _robot_yaw: float = 0.0
var _anim_time: float = 0.0
var _active_tween: Tween = null
var _side_tweens: Array[Tween] = []

var _cam_yaw: float = DEFAULT_CAM_YAW
var _cam_pitch: float = DEFAULT_CAM_PITCH
var _cam_dist: float = 16.5
var _default_cam_dist: float = 16.5
var _cam_target: Vector3 = Vector3(0.0, 0.21, 0.0)
var _user_moved_cam: bool = false

func _ready() -> void:
	_setup_environment()
	_setup_camera()
	_board_root = Node3D.new()
	add_child(_board_root)
	_trail_root = Node3D.new()
	add_child(_trail_root)
	_hint_root = Node3D.new()
	add_child(_hint_root)
	_fx_root = Node3D.new()
	add_child(_fx_root)
	var vp: Viewport = get_viewport()
	if vp != null and not vp.size_changed.is_connected(_on_viewport_size_changed):
		vp.size_changed.connect(_on_viewport_size_changed)
	_recompute_fit_distance(true)
	_update_camera()

func _setup_environment() -> void:
	_world_env = WorldEnvironment.new()
	var env: Environment = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color(0.040, 0.064, 0.122, 1.0)
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.66, 0.76, 0.94, 1.0)
	env.ambient_light_energy = 0.76
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	_world_env.environment = env
	add_child(_world_env)

	_key_light = DirectionalLight3D.new()
	_key_light.rotation_degrees = Vector3(-52.0, 38.0, 0.0)
	_key_light.light_color = Color(1.0, 0.97, 0.92, 1.0)
	_key_light.light_energy = 1.28
	_key_light.shadow_enabled = true
	_key_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	_key_light.shadow_bias = 0.05
	add_child(_key_light)

	_fill_light = DirectionalLight3D.new()
	_fill_light.rotation_degrees = Vector3(-28.0, -142.0, 0.0)
	_fill_light.light_color = Color(0.45, 0.72, 1.0, 1.0)
	_fill_light.light_energy = 0.58
	_fill_light.shadow_enabled = false
	add_child(_fill_light)

func _setup_camera() -> void:
	_camera = Camera3D.new()
	_camera.fov = CAM_FOV_DEG
	_camera.near = 0.1
	_camera.far = 120.0
	add_child(_camera)

func _on_viewport_size_changed() -> void:
	_recompute_fit_distance(not _user_moved_cam)
	_update_camera()

func _get_vp_aspect() -> float:
	var vp: Viewport = get_viewport()
	if vp == null:
		return 0.89
	var sz: Vector2 = vp.get_visible_rect().size
	if sz.x <= 1.0 or sz.y <= 1.0:
		return 0.89
	return clampf(sz.x / sz.y, 0.35, 3.0)

func _recompute_fit_distance(apply_to_cam: bool) -> void:
	var hw: float = (float(_grid_w) * TILE_SIZE + 0.56) * 0.5
	var hh: float = (float(_grid_h) * TILE_SIZE + 0.56) * 0.5
	var y_min: float = -0.62
	var y_max: float = maxf(WALL_HEIGHT + 0.14, 1.06) + 0.15
	var target_y: float = (y_min + y_max) * 0.35
	_cam_target = Vector3(0.0, target_y, 0.0)

	var aspect: float = _get_vp_aspect()
	var dir_x: float = sin(DEFAULT_CAM_YAW) * cos(DEFAULT_CAM_PITCH)
	var dir_y: float = sin(DEFAULT_CAM_PITCH)
	var dir_z: float = cos(DEFAULT_CAM_YAW) * cos(DEFAULT_CAM_PITCH)
	var fx: float = -dir_x
	var fy: float = -dir_y
	var fz: float = -dir_z

	var rx: float = -fz
	var rz: float = fx
	var r_len: float = sqrt(rx * rx + rz * rz)
	if r_len > 0.0001:
		rx /= r_len
		rz /= r_len

	var ux: float = -rz * fy
	var uy: float = rz * fx - rx * fz
	var uz: float = rx * fy

	var tan_y: float = tan(deg_to_rad(CAM_FOV_DEG) * 0.5)
	var tan_x: float = tan_y * aspect

	var needed: float = 9.0
	for sx: float in [-hw, hw]:
		for sz: float in [-hh, hh]:
			for sy: float in [y_min, y_max]:
				var cy: float = sy - target_y
				var px: float = sx * rx + sz * rz
				var py: float = sx * ux + cy * uy + sz * uz
				var pz: float = sx * fx + cy * fy + sz * fz
				var dx_req: float = (absf(px) * CAM_FIT_PADDING) / tan_x - pz
				var dy_req: float = (absf(py) * CAM_FIT_PADDING) / tan_y - pz
				needed = maxf(needed, maxf(dx_req, dy_req))

	_default_cam_dist = clampf(needed, 9.5, 34.0)
	if apply_to_cam:
		_cam_dist = _default_cam_dist

func _process(delta: float) -> void:
	_anim_time += delta
	for pos_var: Variant in _star_nodes.keys():
		var star_node: Node3D = _star_nodes[pos_var] as Node3D
		if star_node != null and star_node.visible:
			star_node.rotation.y += delta * 2.1
			star_node.position.y = 0.54 + sin(_anim_time * 3.0 + float(star_node.get_instance_id() % 10)) * 0.08
	if _goal_ring != null:
		_goal_ring.rotation.y += delta * 1.4
		var pulse: float = 1.0 + sin(_anim_time * 3.8) * 0.06
		_goal_ring.scale = Vector3(pulse, 1.0, pulse)
	for tp_ring: MeshInstance3D in _tp_rings:
		if tp_ring != null and is_instance_valid(tp_ring):
			tp_ring.rotation.y -= delta * 2.2
			var tp_pulse: float = 1.0 + sin(_anim_time * 4.2 + float(tp_ring.get_instance_id() % 7)) * 0.08
			tp_ring.scale = Vector3(tp_pulse, 1.0, tp_pulse)
	for i: int in range(_hint_nodes.size()):
		var hn: Node3D = _hint_nodes[i]
		if hn != null and is_instance_valid(hn):
			hn.rotation.y += delta * 2.8
			hn.position.y = 0.24 + sin(_anim_time * 4.6 - float(i) * 0.7) * 0.07
	if _robot_antenna_orb != null:
		_robot_antenna_orb.scale = Vector3.ONE * (0.95 + sin(_anim_time * 5.0) * 0.12)

func _get_switch_color(color_name: String) -> Color:
	if color_name == "orange":
		return Color.from_string("#fb923c", Color(0.98, 0.57, 0.24, 1.0))
	return Color.from_string("#22d3ee", Color(0.13, 0.83, 0.93, 1.0))

func _get_tp_color(color_name: String) -> Color:
	if color_name == "lime":
		return Color.from_string("#a3e635", Color(0.64, 0.90, 0.21, 1.0))
	return Color.from_string("#f472b6", Color(0.96, 0.45, 0.71, 1.0))

func grid_to_world(pos: Vector2i, y_val: float = 0.0) -> Vector3:
	var ox: float = (float(pos.x) - float(_grid_w - 1) * 0.5) * TILE_SIZE
	var oz: float = (float(pos.y) - float(_grid_h - 1) * 0.5) * TILE_SIZE
	return Vector3(ox, y_val, oz)

func dir_to_yaw(dir_idx: int) -> float:
	match posmod(dir_idx, 4):
		0:
			return 0.0
		1:
			return -PI * 0.5
		2:
			return -PI
		3:
			return PI * 0.5
		_:
			return 0.0

func build_level(level_dict: Dictionary, accent_color: Color) -> void:
	_kill_tweens()
	_accent_color = accent_color

	for container: Node3D in [_board_root, _trail_root, _hint_root, _fx_root]:
		if container != null:
			for c: Node in container.get_children():
				c.queue_free()

	_star_nodes.clear()
	_switch_nodes.clear()
	_door_nodes.clear()
	_crumble_nodes.clear()
	_tp_rings.clear()
	_trail_positions.clear()
	_hint_nodes.clear()
	_goal_ring = null
	_robot_root = null
	_robot_antenna_orb = null

	var grid_var: Variant = level_dict.get("grid", [])
	if not (grid_var is Array) or (grid_var as Array).is_empty():
		return
	var rows: Array = grid_var as Array
	_grid_h = rows.size()
	_grid_w = str(rows[0]).length()
	_start_dir = int(level_dict.get("start_dir", 1))

	_cam_yaw = DEFAULT_CAM_YAW
	_cam_pitch = DEFAULT_CAM_PITCH
	_user_moved_cam = false
	_recompute_fit_distance(true)
	_update_camera()

	var base_mesh: BoxMesh = BoxMesh.new()
	base_mesh.size = Vector3(float(_grid_w) * TILE_SIZE + 0.40, 0.36, float(_grid_h) * TILE_SIZE + 0.40)
	var base_inst: MeshInstance3D = MeshInstance3D.new()
	base_inst.mesh = base_mesh
	base_inst.position = Vector3(0.0, -FLOOR_HEIGHT - 0.18, 0.0)
	base_inst.material_override = _make_mat(Color(0.050, 0.080, 0.140, 1.0), 0.72, 0.18)
	_board_root.add_child(base_inst)

	var rim_mesh: BoxMesh = BoxMesh.new()
	rim_mesh.size = Vector3(float(_grid_w) * TILE_SIZE + 0.46, 0.05, float(_grid_h) * TILE_SIZE + 0.46)
	var rim_inst: MeshInstance3D = MeshInstance3D.new()
	rim_inst.mesh = rim_mesh
	rim_inst.position = Vector3(0.0, -FLOOR_HEIGHT - 0.02, 0.0)
	rim_inst.material_override = _make_emissive_mat(_accent_color.darkened(0.3), _accent_color, 0.42)
	_board_root.add_child(rim_inst)

	var tile_box: BoxMesh = BoxMesh.new()
	tile_box.size = Vector3(TILE_SIZE - TILE_GAP, FLOOR_HEIGHT, TILE_SIZE - TILE_GAP)
	var inset_box: BoxMesh = BoxMesh.new()
	inset_box.size = Vector3(TILE_SIZE - TILE_GAP - 0.18, 0.02, TILE_SIZE - TILE_GAP - 0.18)
	var mat_tile_a: StandardMaterial3D = _make_mat(Color(0.114, 0.160, 0.240, 1.0), 0.58, 0.14)
	var mat_tile_b: StandardMaterial3D = _make_mat(Color(0.148, 0.205, 0.305, 1.0), 0.58, 0.14)
	var mat_inset_a: StandardMaterial3D = _make_mat(Color(0.145, 0.205, 0.300, 1.0), 0.45, 0.18)
	var mat_inset_b: StandardMaterial3D = _make_mat(Color(0.182, 0.252, 0.365, 1.0), 0.45, 0.18)

	var wall_box: BoxMesh = BoxMesh.new()
	wall_box.size = Vector3(TILE_SIZE - TILE_GAP, WALL_HEIGHT, TILE_SIZE - TILE_GAP)
	var wall_cap: BoxMesh = BoxMesh.new()
	wall_cap.size = Vector3(TILE_SIZE - TILE_GAP - 0.08, 0.10, TILE_SIZE - TILE_GAP - 0.08)
	var wall_strip: BoxMesh = BoxMesh.new()
	wall_strip.size = Vector3(TILE_SIZE - TILE_GAP + 0.01, 0.06, TILE_SIZE - TILE_GAP + 0.01)
	var mat_wall: StandardMaterial3D = _make_mat(Color(0.19, 0.25, 0.35, 1.0), 0.54, 0.22)
	var mat_wall_cap: StandardMaterial3D = _make_mat(Color(0.32, 0.42, 0.56, 1.0), 0.42, 0.28)
	var mat_wall_strip: StandardMaterial3D = _make_emissive_mat(Color(0.24, 0.56, 0.80, 1.0), Color(0.20, 0.65, 0.92, 1.0), 0.35)

	for y: int in range(_grid_h):
		var row_str: String = str(rows[y])
		for x: int in range(_grid_w):
			var ch: String = row_str.substr(x, 1)
			var gpos: Vector2i = Vector2i(x, y)

			if ch == "B":
				_build_crumble_tile(gpos)
				continue

			var world_pos: Vector3 = grid_to_world(gpos, -FLOOR_HEIGHT * 0.5)
			var tile: MeshInstance3D = MeshInstance3D.new()
			tile.mesh = tile_box
			tile.position = world_pos
			var even: bool = ((x + y) % 2 == 0)
			tile.material_override = mat_tile_a if even else mat_tile_b
			_board_root.add_child(tile)

			var inset: MeshInstance3D = MeshInstance3D.new()
			inset.mesh = inset_box
			inset.position = grid_to_world(gpos, 0.008)
			inset.material_override = mat_inset_a if even else mat_inset_b
			_board_root.add_child(inset)

			if ch == "#":
				var wall: MeshInstance3D = MeshInstance3D.new()
				wall.mesh = wall_box
				wall.position = grid_to_world(gpos, WALL_HEIGHT * 0.5)
				wall.material_override = mat_wall
				_board_root.add_child(wall)

				var strip: MeshInstance3D = MeshInstance3D.new()
				strip.mesh = wall_strip
				strip.position = grid_to_world(gpos, WALL_HEIGHT - 0.14)
				strip.material_override = mat_wall_strip
				_board_root.add_child(strip)

				var cap: MeshInstance3D = MeshInstance3D.new()
				cap.mesh = wall_cap
				cap.position = grid_to_world(gpos, WALL_HEIGHT + 0.04)
				cap.material_override = mat_wall_cap
				_board_root.add_child(cap)
			elif ch == "S":
				_start_grid = gpos
				var start_pad: MeshInstance3D = MeshInstance3D.new()
				var pad_cyl: CylinderMesh = CylinderMesh.new()
				pad_cyl.top_radius = 0.36
				pad_cyl.bottom_radius = 0.40
				pad_cyl.height = 0.05
				start_pad.mesh = pad_cyl
				start_pad.position = grid_to_world(gpos, 0.025)
				start_pad.material_override = _make_emissive_mat(_accent_color.darkened(0.2), _accent_color, 0.65)
				_board_root.add_child(start_pad)
			elif ch == "G":
				_build_goal(gpos)
			elif ch == "*":
				_build_star(gpos)

	var sw_var: Variant = level_dict.get("switches", [])
	if sw_var is Array:
		for s_item: Variant in (sw_var as Array):
			if s_item is Dictionary:
				var sd: Dictionary = s_item as Dictionary
				_build_switch(Vector2i(int(sd.get("x", 0)), int(sd.get("y", 0))), str(sd.get("color", "cyan")))

	var dr_var: Variant = level_dict.get("doors", [])
	if dr_var is Array:
		for d_item: Variant in (dr_var as Array):
			if d_item is Dictionary:
				var dd: Dictionary = d_item as Dictionary
				_build_door(Vector2i(int(dd.get("x", 0)), int(dd.get("y", 0))), str(dd.get("color", "cyan")))

	var tp_var: Variant = level_dict.get("teleporters", [])
	if tp_var is Array:
		for tp_item: Variant in (tp_var as Array):
			if tp_item is Dictionary:
				var td: Dictionary = tp_item as Dictionary
				var tcol: String = str(td.get("color", "magenta"))
				_build_teleporter(Vector2i(int(td.get("ax", 0)), int(td.get("ay", 0))), tcol)
				_build_teleporter(Vector2i(int(td.get("bx", 0)), int(td.get("by", 0))), tcol)

	_build_robot()
	reset_entities()

func _build_crumble_tile(gpos: Vector2i) -> void:
	var holder: Node3D = Node3D.new()
	holder.position = grid_to_world(gpos, 0.0)

	var slab: MeshInstance3D = MeshInstance3D.new()
	var s_mesh: BoxMesh = BoxMesh.new()
	s_mesh.size = Vector3(TILE_SIZE - TILE_GAP - 0.02, FLOOR_HEIGHT * 0.85, TILE_SIZE - TILE_GAP - 0.02)
	slab.mesh = s_mesh
	slab.position = Vector3(0.0, -FLOOR_HEIGHT * 0.5, 0.0)
	slab.material_override = _make_mat(Color(0.38, 0.22, 0.14, 1.0), 0.65, 0.15)
	holder.add_child(slab)

	var mat_crack: StandardMaterial3D = _make_emissive_mat(Color(0.98, 0.62, 0.18, 1.0), Color(0.98, 0.45, 0.12, 1.0), 0.85)
	var bar_mesh: BoxMesh = BoxMesh.new()
	bar_mesh.size = Vector3(0.76, 0.035, 0.10)
	for off_z: float in [-0.22, 0.0, 0.22]:
		var stripe: MeshInstance3D = MeshInstance3D.new()
		stripe.mesh = bar_mesh
		stripe.position = Vector3(0.0, 0.015, off_z)
		stripe.material_override = mat_crack
		holder.add_child(stripe)

	_board_root.add_child(holder)
	_crumble_nodes[gpos] = {"node": holder, "broken": false}

func _build_teleporter(gpos: Vector2i, color_name: String) -> void:
	var col: Color = _get_tp_color(color_name)

	var pad: MeshInstance3D = MeshInstance3D.new()
	var pad_mesh: CylinderMesh = CylinderMesh.new()
	pad_mesh.top_radius = 0.38
	pad_mesh.bottom_radius = 0.43
	pad_mesh.height = 0.06
	pad.mesh = pad_mesh
	pad.position = grid_to_world(gpos, 0.03)
	pad.material_override = _make_emissive_mat(col.darkened(0.25), col, 1.10)
	_board_root.add_child(pad)

	var core: MeshInstance3D = MeshInstance3D.new()
	var core_mesh: CylinderMesh = CylinderMesh.new()
	core_mesh.top_radius = 0.20
	core_mesh.bottom_radius = 0.22
	core_mesh.height = 0.08
	core.mesh = core_mesh
	core.position = grid_to_world(gpos, 0.04)
	core.material_override = _make_emissive_mat(col.lightened(0.35), col, 1.75)
	_board_root.add_child(core)

	var ring: MeshInstance3D = MeshInstance3D.new()
	var torus: TorusMesh = TorusMesh.new()
	torus.inner_radius = 0.29
	torus.outer_radius = 0.36
	torus.rings = 20
	torus.ring_segments = 10
	ring.mesh = torus
	ring.position = grid_to_world(gpos, 0.26)
	ring.material_override = _make_emissive_mat(col, col, 1.65)
	_board_root.add_child(ring)
	_tp_rings.append(ring)

func _build_goal(gpos: Vector2i) -> void:
	var pad: MeshInstance3D = MeshInstance3D.new()
	var pad_mesh: CylinderMesh = CylinderMesh.new()
	pad_mesh.top_radius = 0.42
	pad_mesh.bottom_radius = 0.46
	pad_mesh.height = 0.07
	pad.mesh = pad_mesh
	pad.position = grid_to_world(gpos, 0.035)
	pad.material_override = _make_emissive_mat(Color(0.06, 0.72, 0.50, 1.0), Color(0.20, 0.95, 0.68, 1.0), 1.35)
	_board_root.add_child(pad)

	var ring: MeshInstance3D = MeshInstance3D.new()
	var torus: TorusMesh = TorusMesh.new()
	torus.inner_radius = 0.30
	torus.outer_radius = 0.39
	torus.rings = 24
	torus.ring_segments = 12
	ring.mesh = torus
	ring.position = grid_to_world(gpos, 0.28)
	ring.material_override = _make_emissive_mat(Color(0.35, 1.0, 0.76, 0.9), Color(0.25, 0.95, 0.72, 1.0), 1.65)
	_board_root.add_child(ring)
	_goal_ring = ring

func _build_star(gpos: Vector2i) -> void:
	var holder: Node3D = Node3D.new()
	holder.position = grid_to_world(gpos, 0.54)

	var mat_gold: StandardMaterial3D = _make_emissive_mat(Color(1.0, 0.80, 0.16, 1.0), Color(0.98, 0.68, 0.08, 1.0), 1.15)
	mat_gold.metallic = 0.65
	mat_gold.roughness = 0.22

	var d1: MeshInstance3D = MeshInstance3D.new()
	var b1: BoxMesh = BoxMesh.new()
	b1.size = Vector3(0.32, 0.32, 0.12)
	d1.mesh = b1
	d1.rotation_degrees = Vector3(0.0, 0.0, 45.0)
	d1.material_override = mat_gold
	holder.add_child(d1)

	var d2: MeshInstance3D = MeshInstance3D.new()
	var b2: BoxMesh = BoxMesh.new()
	b2.size = Vector3(0.12, 0.32, 0.32)
	d2.mesh = b2
	d2.rotation_degrees = Vector3(45.0, 0.0, 0.0)
	d2.material_override = mat_gold
	holder.add_child(d2)

	_board_root.add_child(holder)
	_star_nodes[gpos] = holder

func _build_switch(gpos: Vector2i, color_name: String) -> void:
	var col: Color = _get_switch_color(color_name)

	var rim: MeshInstance3D = MeshInstance3D.new()
	var rim_mesh: CylinderMesh = CylinderMesh.new()
	rim_mesh.top_radius = 0.40
	rim_mesh.bottom_radius = 0.44
	rim_mesh.height = 0.05
	rim.mesh = rim_mesh
	rim.position = grid_to_world(gpos, 0.025)
	rim.material_override = _make_mat(col.darkened(0.55), 0.5, 0.25)
	_board_root.add_child(rim)

	var cap: MeshInstance3D = MeshInstance3D.new()
	var cap_mesh: CylinderMesh = CylinderMesh.new()
	cap_mesh.top_radius = 0.29
	cap_mesh.bottom_radius = 0.31
	cap_mesh.height = 0.13
	cap.mesh = cap_mesh
	cap.position = grid_to_world(gpos, 0.105)
	cap.material_override = _make_emissive_mat(col, col, 1.05)
	_board_root.add_child(cap)

	_switch_nodes[gpos] = {"cap": cap, "color": color_name, "active": false}

func _build_door(gpos: Vector2i, color_name: String) -> void:
	var col: Color = _get_switch_color(color_name)

	var floor_frame: MeshInstance3D = MeshInstance3D.new()
	var ff_mesh: BoxMesh = BoxMesh.new()
	ff_mesh.size = Vector3(TILE_SIZE - TILE_GAP - 0.06, 0.04, TILE_SIZE - TILE_GAP - 0.06)
	floor_frame.mesh = ff_mesh
	floor_frame.position = grid_to_world(gpos, 0.02)
	floor_frame.material_override = _make_mat(col.darkened(0.52), 0.45, 0.3)
	_board_root.add_child(floor_frame)

	var bars_holder: Node3D = Node3D.new()
	bars_holder.position = grid_to_world(gpos, 0.0)

	var bar_mat: StandardMaterial3D = _make_emissive_mat(Color(col.r, col.g, col.b, 0.88), col, 1.25)
	bar_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var post_mat: StandardMaterial3D = _make_mat(Color(0.18, 0.22, 0.30, 1.0), 0.45, 0.4)

	var post_mesh: BoxMesh = BoxMesh.new()
	post_mesh.size = Vector3(0.12, DOOR_BAR_HEIGHT, 0.12)
	for px_var: float in [-0.36, 0.36]:
		for pz_var: float in [-0.36, 0.36]:
			var post: MeshInstance3D = MeshInstance3D.new()
			post.mesh = post_mesh
			post.position = Vector3(px_var, DOOR_BAR_HEIGHT * 0.5, pz_var)
			post.material_override = post_mat
			bars_holder.add_child(post)

	var slab_mesh: BoxMesh = BoxMesh.new()
	slab_mesh.size = Vector3(0.72, 0.16, 0.72)
	for h_val: float in [0.22, 0.48, 0.74]:
		var slab: MeshInstance3D = MeshInstance3D.new()
		slab.mesh = slab_mesh
		slab.position = Vector3(0.0, h_val, 0.0)
		slab.material_override = bar_mat
		bars_holder.add_child(slab)

	_board_root.add_child(bars_holder)
	_door_nodes[gpos] = {"bars": bars_holder, "color": color_name, "open": false}

func _build_robot() -> void:
	_robot_root = Node3D.new()

	var body_mat: StandardMaterial3D = _make_mat(_accent_color, 0.32, 0.35)
	var trim_mat: StandardMaterial3D = _make_mat(Color(0.14, 0.18, 0.26, 1.0), 0.45, 0.4)
	_robot_visor_mat = _make_emissive_mat(Color(0.85, 0.96, 1.0, 1.0), Color(0.55, 0.92, 1.0, 1.0), 1.65)
	_robot_chevron_mat = _make_emissive_mat(Color(0.98, 0.80, 0.18, 0.95), Color(0.98, 0.75, 0.14, 1.0), 1.45)

	var base: MeshInstance3D = MeshInstance3D.new()
	var base_mesh: CylinderMesh = CylinderMesh.new()
	base_mesh.top_radius = 0.26
	base_mesh.bottom_radius = 0.31
	base_mesh.height = 0.14
	base.mesh = base_mesh
	base.position = Vector3(0.0, 0.07, 0.0)
	base.material_override = trim_mat
	_robot_root.add_child(base)

	var chevron: MeshInstance3D = MeshInstance3D.new()
	var prism: PrismMesh = PrismMesh.new()
	prism.size = Vector3(0.28, 0.24, 0.06)
	chevron.mesh = prism
	chevron.rotation_degrees = Vector3(-90.0, 0.0, 0.0)
	chevron.position = Vector3(0.0, 0.04, -0.40)
	chevron.material_override = _robot_chevron_mat
	_robot_root.add_child(chevron)

	var torso: MeshInstance3D = MeshInstance3D.new()
	var torso_mesh: BoxMesh = BoxMesh.new()
	torso_mesh.size = Vector3(0.46, 0.34, 0.38)
	torso.mesh = torso_mesh
	torso.position = Vector3(0.0, 0.30, 0.0)
	torso.material_override = body_mat
	_robot_root.add_child(torso)

	var pod_mesh: CylinderMesh = CylinderMesh.new()
	pod_mesh.top_radius = 0.11
	pod_mesh.bottom_radius = 0.11
	pod_mesh.height = 0.10
	for sx: float in [-0.27, 0.27]:
		var pod: MeshInstance3D = MeshInstance3D.new()
		pod.mesh = pod_mesh
		pod.rotation_degrees = Vector3(0.0, 0.0, 90.0)
		pod.position = Vector3(sx, 0.29, 0.0)
		pod.material_override = trim_mat
		_robot_root.add_child(pod)

	var head: MeshInstance3D = MeshInstance3D.new()
	var head_mesh: BoxMesh = BoxMesh.new()
	head_mesh.size = Vector3(0.42, 0.28, 0.34)
	head.mesh = head_mesh
	head.position = Vector3(0.0, 0.62, 0.0)
	head.material_override = body_mat
	_robot_root.add_child(head)

	var visor: MeshInstance3D = MeshInstance3D.new()
	var visor_mesh: BoxMesh = BoxMesh.new()
	visor_mesh.size = Vector3(0.32, 0.14, 0.05)
	visor.mesh = visor_mesh
	visor.position = Vector3(0.0, 0.63, -0.175)
	visor.material_override = _make_mat(Color(0.04, 0.07, 0.12, 1.0), 0.2, 0.1)
	_robot_root.add_child(visor)

	var eye_mesh: SphereMesh = SphereMesh.new()
	eye_mesh.radius = 0.042
	eye_mesh.height = 0.084
	for ex: float in [-0.085, 0.085]:
		var eye: MeshInstance3D = MeshInstance3D.new()
		eye.mesh = eye_mesh
		eye.position = Vector3(ex, 0.63, -0.20)
		eye.material_override = _robot_visor_mat
		_robot_root.add_child(eye)

	var stem: MeshInstance3D = MeshInstance3D.new()
	var stem_mesh: CylinderMesh = CylinderMesh.new()
	stem_mesh.top_radius = 0.025
	stem_mesh.bottom_radius = 0.03
	stem_mesh.height = 0.18
	stem.mesh = stem_mesh
	stem.position = Vector3(0.0, 0.84, 0.0)
	stem.material_override = trim_mat
	_robot_root.add_child(stem)

	var orb: MeshInstance3D = MeshInstance3D.new()
	var orb_mesh: SphereMesh = SphereMesh.new()
	orb_mesh.radius = 0.075
	orb_mesh.height = 0.15
	orb.mesh = orb_mesh
	orb.position = Vector3(0.0, 0.96, 0.0)
	orb.material_override = _make_emissive_mat(Color(1.0, 0.82, 0.22, 1.0), Color(0.98, 0.72, 0.12, 1.0), 1.65)
	_robot_root.add_child(orb)
	_robot_antenna_orb = orb

	_board_root.add_child(_robot_root)

func reset_entities() -> void:
	_kill_tweens()
	if _fx_root != null:
		for c: Node in _fx_root.get_children():
			c.queue_free()
	clear_trail()

	for pos_var: Variant in _star_nodes.keys():
		var st: Node3D = _star_nodes[pos_var] as Node3D
		if st != null:
			st.visible = true
			st.scale = Vector3.ONE

	for pos_var: Variant in _switch_nodes.keys():
		var info: Dictionary = _switch_nodes[pos_var] as Dictionary
		var cap: MeshInstance3D = info["cap"] as MeshInstance3D
		if cap != null:
			var sp: Vector2i = pos_var as Vector2i
			cap.position = grid_to_world(sp, 0.105)
		info["active"] = false

	for pos_var: Variant in _door_nodes.keys():
		var info: Dictionary = _door_nodes[pos_var] as Dictionary
		var bars: Node3D = info["bars"] as Node3D
		if bars != null:
			var dp: Vector2i = pos_var as Vector2i
			bars.position = grid_to_world(dp, 0.0)
			bars.visible = true
		info["open"] = false

	for pos_var: Variant in _crumble_nodes.keys():
		var info: Dictionary = _crumble_nodes[pos_var] as Dictionary
		var node: Node3D = info["node"] as Node3D
		if node != null:
			var cp: Vector2i = pos_var as Vector2i
			node.position = grid_to_world(cp, 0.0)
			node.scale = Vector3.ONE
			node.visible = true
		info["broken"] = false

	if _robot_root != null:
		_robot_root.position = grid_to_world(_start_grid, 0.0)
		_robot_yaw = dir_to_yaw(_start_dir)
		_robot_root.rotation = Vector3(0.0, _robot_yaw, 0.0)
		_robot_root.scale = Vector3.ONE

func add_trail_at(grid_pos: Vector2i) -> void:
	if _trail_root == null or _trail_positions.has(grid_pos):
		return
	_trail_positions[grid_pos] = true
	var pad: MeshInstance3D = MeshInstance3D.new()
	var cyl: CylinderMesh = CylinderMesh.new()
	cyl.top_radius = 0.14
	cyl.bottom_radius = 0.16
	cyl.height = 0.025
	pad.mesh = cyl
	pad.position = grid_to_world(grid_pos, 0.024)
	var trail_col: Color = Color(_accent_color.r, _accent_color.g, _accent_color.b, 0.68)
	var mat: StandardMaterial3D = _make_emissive_mat(trail_col, _accent_color, 0.85)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	pad.material_override = mat
	_trail_root.add_child(pad)

func clear_trail() -> void:
	_trail_positions.clear()
	if _trail_root != null:
		for c: Node in _trail_root.get_children():
			c.queue_free()

func show_hint_tiles(positions: Array[Vector2i]) -> void:
	clear_hints()
	if _hint_root == null:
		return
	var mat_hint: StandardMaterial3D = _make_emissive_mat(Color(1.0, 0.86, 0.28, 0.90), Color(0.98, 0.75, 0.14, 1.0), 1.55)
	mat_hint.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var box_mesh: BoxMesh = BoxMesh.new()
	box_mesh.size = Vector3(0.24, 0.24, 0.24)
	for gp: Vector2i in positions:
		var marker: MeshInstance3D = MeshInstance3D.new()
		marker.mesh = box_mesh
		marker.rotation_degrees = Vector3(45.0, 45.0, 0.0)
		marker.position = grid_to_world(gp, 0.24)
		marker.material_override = mat_hint
		_hint_root.add_child(marker)
		_hint_nodes.append(marker)

func clear_hints() -> void:
	_hint_nodes.clear()
	if _hint_root != null:
		for c: Node in _hint_root.get_children():
			c.queue_free()

func collapse_crumble_at(grid_pos: Vector2i) -> void:
	if not _crumble_nodes.has(grid_pos):
		return
	var info: Dictionary = _crumble_nodes[grid_pos] as Dictionary
	if bool(info.get("broken", false)):
		return
	info["broken"] = true
	var node: Node3D = info["node"] as Node3D
	if node == null or not is_inside_tree():
		return
	_spawn_burst(grid_to_world(grid_pos, 0.12), Color(0.98, 0.56, 0.16, 1.0), 10)
	var tw: Tween = create_tween()
	_track_side_tween(tw)
	tw.parallel().tween_property(node, "position", grid_to_world(grid_pos, -1.25), 0.36).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.parallel().tween_property(node, "scale", Vector3(0.55, 0.55, 0.55), 0.36).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	tw.tween_callback(Callable(node, "hide"))

func animate_teleport(dest_pos: Vector2i, color_name: String, duration: float) -> void:
	if _robot_root == null or not is_inside_tree():
		return
	var col: Color = _get_tp_color(color_name)
	_spawn_burst(_robot_root.position + Vector3(0.0, 0.45, 0.0), col, 12)
	_kill_primary_tween()
	_active_tween = create_tween()
	_active_tween.tween_property(_robot_root, "scale", Vector3(0.08, 1.35, 0.08), duration * 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await _active_tween.finished
	if _robot_root == null or not is_inside_tree():
		return
	_robot_root.position = grid_to_world(dest_pos, 0.0)
	_spawn_burst(_robot_root.position + Vector3(0.0, 0.45, 0.0), col, 12)
	_kill_primary_tween()
	_active_tween = create_tween()
	_active_tween.tween_property(_robot_root, "scale", Vector3.ONE, duration * 0.55).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	await _active_tween.finished

func animate_move_to(grid_pos: Vector2i, duration: float) -> void:
	if _robot_root == null or not is_inside_tree():
		return
	var target: Vector3 = grid_to_world(grid_pos, 0.0)
	var mid_pos: Vector3 = (_robot_root.position + target) * 0.5 + Vector3(0.0, 0.30, 0.0)
	_kill_primary_tween()
	_active_tween = create_tween()
	_active_tween.tween_property(_robot_root, "position", mid_pos, duration * 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_active_tween.tween_property(_robot_root, "position", target, duration * 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await _active_tween.finished

func animate_turn(dir_delta: int, duration: float) -> void:
	if _robot_root == null or not is_inside_tree():
		return
	_robot_yaw += -float(dir_delta) * (PI * 0.5)
	_kill_primary_tween()
	_active_tween = create_tween()
	_active_tween.tween_property(_robot_root, "rotation:y", _robot_yaw, duration).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN_OUT)
	await _active_tween.finished

func animate_bump(dir_vec: Vector2i, duration: float) -> void:
	if _robot_root == null or not is_inside_tree():
		return
	var origin: Vector3 = _robot_root.position
	var nudge: Vector3 = origin + Vector3(float(dir_vec.x) * 0.28, 0.06, float(dir_vec.y) * 0.28)
	_spawn_burst(origin + Vector3(float(dir_vec.x) * 0.42, 0.42, float(dir_vec.y) * 0.42), Color(0.98, 0.32, 0.38, 1.0), 8)
	_kill_primary_tween()
	_active_tween = create_tween()
	_active_tween.tween_property(_robot_root, "position", nudge, duration * 0.38).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_active_tween.tween_property(_robot_root, "position", origin, duration * 0.62).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	await _active_tween.finished

func collect_star_at(grid_pos: Vector2i) -> void:
	if not _star_nodes.has(grid_pos):
		return
	var star_node: Node3D = _star_nodes[grid_pos] as Node3D
	if star_node == null or not star_node.visible:
		return
	star_node.visible = false
	_spawn_burst(grid_to_world(grid_pos, 0.56), Color(1.0, 0.82, 0.22, 1.0), 12)

func activate_switch_color(color_name: String) -> void:
	var col: Color = _get_switch_color(color_name)
	for pos_var: Variant in _switch_nodes.keys():
		var info: Dictionary = _switch_nodes[pos_var] as Dictionary
		if str(info.get("color", "")) == color_name and not bool(info.get("active", false)):
			info["active"] = true
			var cap: MeshInstance3D = info["cap"] as MeshInstance3D
			if cap != null and is_inside_tree():
				var sp: Vector2i = pos_var as Vector2i
				var tw: Tween = create_tween()
				_track_side_tween(tw)
				tw.tween_property(cap, "position", grid_to_world(sp, 0.045), 0.16)
			_spawn_burst(grid_to_world(pos_var as Vector2i, 0.22), col, 10)

	for pos_var: Variant in _door_nodes.keys():
		var info: Dictionary = _door_nodes[pos_var] as Dictionary
		if str(info.get("color", "")) == color_name and not bool(info.get("open", false)):
			info["open"] = true
			var bars: Node3D = info["bars"] as Node3D
			if bars != null and is_inside_tree():
				var dp: Vector2i = pos_var as Vector2i
				var tw_d: Tween = create_tween()
				_track_side_tween(tw_d)
				tw_d.tween_property(bars, "position", grid_to_world(dp, -0.92), 0.34).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
				tw_d.tween_callback(Callable(bars, "hide"))
			_spawn_burst(grid_to_world(pos_var as Vector2i, 0.5), col, 12)

func animate_victory() -> void:
	if _robot_root == null or not is_inside_tree():
		return
	var base_pos: Vector3 = _robot_root.position
	_spawn_burst(base_pos + Vector3(0.0, 0.6, 0.0), Color(0.25, 0.95, 0.72, 1.0), 16)
	_spawn_burst(base_pos + Vector3(0.0, 0.85, 0.0), Color(1.0, 0.82, 0.22, 1.0), 12)
	_kill_primary_tween()
	_active_tween = create_tween()
	_active_tween.parallel().tween_property(_robot_root, "position:y", base_pos.y + 0.62, 0.28).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_active_tween.parallel().tween_property(_robot_root, "rotation:y", _robot_yaw + TAU, 0.58).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	_active_tween.tween_property(_robot_root, "position:y", base_pos.y, 0.28).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
	await _active_tween.finished

func orbit_by(delta_yaw: float, delta_pitch: float) -> void:
	_user_moved_cam = true
	_cam_yaw += delta_yaw
	_cam_pitch = clampf(_cam_pitch + delta_pitch, 0.42, 1.32)
	_update_camera()

func zoom_by(delta_dist: float) -> void:
	_user_moved_cam = true
	var min_d: float = maxf(6.0, _default_cam_dist * 0.48)
	var max_d: float = maxf(28.0, _default_cam_dist * 1.45)
	_cam_dist = clampf(_cam_dist + delta_dist, min_d, max_d)
	_update_camera()

func reset_camera() -> void:
	if not is_inside_tree():
		return
	_user_moved_cam = false
	_cam_yaw = DEFAULT_CAM_YAW
	_cam_pitch = DEFAULT_CAM_PITCH
	_recompute_fit_distance(true)
	_update_camera()

func _update_camera() -> void:
	if _camera == null or not _camera.is_inside_tree():
		return
	var cx: float = _cam_target.x + _cam_dist * sin(_cam_yaw) * cos(_cam_pitch)
	var cy: float = _cam_target.y + _cam_dist * sin(_cam_pitch)
	var cz: float = _cam_target.z + _cam_dist * cos(_cam_yaw) * cos(_cam_pitch)
	_camera.look_at_from_position(Vector3(cx, cy, cz), _cam_target, Vector3.UP)

func _spawn_burst(origin: Vector3, col: Color, count: int) -> void:
	if _fx_root == null or not is_inside_tree():
		return
	var mat: StandardMaterial3D = _make_emissive_mat(col, col, 1.6)
	var cube: BoxMesh = BoxMesh.new()
	cube.size = Vector3(0.11, 0.11, 0.11)
	for i: int in range(count):
		var p: MeshInstance3D = MeshInstance3D.new()
		p.mesh = cube
		p.material_override = mat
		p.position = origin
		_fx_root.add_child(p)
		var angle: float = (TAU / float(maxi(1, count))) * float(i) + randf_range(-0.2, 0.2)
		var radius: float = randf_range(0.55, 1.15)
		var target: Vector3 = origin + Vector3(cos(angle) * radius, randf_range(0.35, 0.95), sin(angle) * radius)
		var tw: Tween = create_tween()
		_track_side_tween(tw)
		tw.parallel().tween_property(p, "position", target, 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.parallel().tween_property(p, "scale", Vector3.ZERO, 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_callback(Callable(p, "queue_free"))

func _make_mat(col: Color, rough: float, metal: float) -> StandardMaterial3D:
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	return m

func _make_emissive_mat(col: Color, em_col: Color, energy: float) -> StandardMaterial3D:
	var m: StandardMaterial3D = StandardMaterial3D.new()
	m.albedo_color = col
	m.emission_enabled = true
	m.emission = em_col
	m.emission_energy_multiplier = energy
	m.roughness = 0.25
	return m

func _track_side_tween(tw: Tween) -> void:
	var alive: Array[Tween] = []
	for old_tw: Tween in _side_tweens:
		if old_tw != null and old_tw.is_valid():
			alive.append(old_tw)
	alive.append(tw)
	_side_tweens = alive

func _kill_primary_tween() -> void:
	if _active_tween != null and _active_tween.is_valid():
		_active_tween.kill()
	_active_tween = null

func _kill_tweens() -> void:
	_kill_primary_tween()
	for old_tw: Tween in _side_tweens:
		if old_tw != null and old_tw.is_valid():
			old_tw.kill()
	_side_tweens.clear()
