extends Node3D
## The title scene uses the active car and a single batched, unlit set.
## Its props are in camera space (positive Z toward the viewer). No racing
## scene, physics, track bake, network or random gameplay state is involved.
const MeshKit := preload("res://client/world/geometry.gd")
const SurfaceFinish := preload("res://client/world/surface_finish.gd")
const Data := preload("res://client/game/catalog.gd")
const INK := Color("272048")
const STRIPE := Color("fff5ce")
const SUMMER := ["7151da", "ffad76", "ffe49b", "6653aa", "db779b", "5955b7", "958ceb"]
const BLOOM := ["704abd", "ffb6ab", "ffdbaf", "7652b5", "eb79ad", "7960ac", "b996ef"]
const ICE := ["4351ae", "9bf5e1", "ebfaff", "6478bd", "b6dbfb", "4960a1", "87dae8"]
const NIGHT := ["1d185b", "c461cf", "ffc1be", "41338d", "8945b7", "332e81", "8362df"]
const SUNSET := ["773998", "ff875f", "ffe899", "873971", "de615e", "9d4178", "ec7774"]
const FOREST := ["4d58bd", "fed484", "fff4b4", "435890", "889ab1", "418692", "83ccab"]
var _route := ""
var _palette: Array[Color] = []
var _kit: MeshKit
var _rng := RandomNumberGenerator.new()
var _set: MeshInstance3D
var _clouds: MeshInstance3D


static func colors(id: String) -> Array:
	match id:
		"fuji", "swiss", "himalaya", "antarctic", "aurora", "bath": return ICE
		"sakura", "paris", "venice", "kitchen", "bedroom", "stomach": return BLOOM
		"neon", "shibuya", "orbit", "pasar", "junction", "port", "banjir", "build", "grocery": return NIGHT
		"mesa", "bromo", "caldera", "volcano", "stone", "bolivia", "airport", "wall": return SUNSET
		"grove", "puncak", "kelok", "dino", "dragon", "mudik": return FOREST
	return SUMMER


func dress(id: String) -> void:
	if id == _route:
		return
	_route = id
	if _set:
		SurfaceFinish.apply(self, false, 0)
		_set.queue_free()
		_clouds.queue_free()
	var theme: String = Data.route(id).get("theme", id)
	_rng.seed = id.hash()
	var series := colors(theme)
	_palette.clear()
	for html: String in series:
		_palette.append(Color(html))
	_kit = MeshKit.new()
	_coast(series)
	_speedway()
	var grove := series in [FOREST, ICE]
	for pair: Vector2 in [Vector2(-4.6,-3.45), Vector2(-5.9,-4.35), Vector2(3.8,-4.5), Vector2(5.1,-3.9), Vector2(7.9,-4.)]:
		var at := Vector3(pair.x, -.25, pair.y)
		if series == BLOOM:
			_cherry(at)
		elif grove:
			_spruce(at, series == ICE)
		elif series != NIGHT:
			_palm(at)
		else:
			_beacon(at)
	if series == NIGHT or theme in ["paris", "jakarta", "monaco", "airport", "venice"]:
		_city()
	if theme in ["tide", "bali", "monaco", "amalfi", "port", "venice"]:
		_sails()
	if theme in ["fuji", "sakura", "neon", "shibuya", "bali"]:
		_gate(Vector3(3.5, -.15, -9.2))
	_bunting(Vector3(-7., 3.3, -6.), Vector3(-2.5, 2.1, -6.5))
	_bunting(Vector3(3., 2.15, -6.9), Vector3(8., 3.2, -6.))
	_set = _kit.attach(self, "Promenade", false, true)
	_kit = MeshKit.new()
	for i in 14:
		var spot := Vector3(_rng.randf_range(-30, 31), _rng.randf_range(2.6, 8), -29)
		var half := Vector3(_rng.randf_range(1.1, 3.3), .012, 0)
		_kit.sheet(spot - half, spot + half, spot + Vector3(-.25,.32,0), _palette[1].lerp(STRIPE, .45))
	_clouds = _kit.attach(self, "Clouds", false, true)
	_kit = null
	var profile := (Engine.get_main_loop() as SceneTree).root.get_node("Profile")
	SurfaceFinish.apply(self, profile.realistic(), profile.reflection_level())


func drift(seconds: float) -> void:
	if _clouds:
		_clouds.position.x = 1.2 * sin(.23 * seconds)


func _coast(series: Array) -> void:
	_kit.panel(Vector3(0,-.84,-48), Vector3.RIGHT*90., Vector3.FORWARD*62., _palette[5])
	for i in 165:
		var z := _rng.randf_range(-30, -3.)
		var x := _rng.randf_range(z*.75,-z*.75)
		var tint := _palette[6] if absf(x-2.5) > 1. or i % 3 else _palette[2]
		_kit.panel(Vector3(x, -.82, z), Vector3.RIGHT*_rng.randf_range(.07,.87), Vector3.FORWARD*.04, tint)
	for row in 2:
		for i in 16:
			var x := (float(i)-7.)*(6.-1.5*row)
			var z := -43. + 17.*row
			var h := _rng.randf_range(2.1, 7.0)
			h *= .49 + .51*smoothstep(2.,11.,absf(x-5.))
			var width := _rng.randf_range(3.,8.)
			var at := Vector3(x,-1.1,z)
			if series in [FOREST, ICE] and i == 7:
				h = 7. + row*1.5
				width = 12.
			var tint := _palette[4-row].lightened(_rng.randf_range(.0,.12))
			_kit.column(at, h, width, width*.1, tint, 6, Vector3(.25,0,0))
			if h > 4. and series in [FOREST, ICE, BLOOM]:
				_kit.column(at+Vector3(.175,h*.70,0), .31*h, width*.376, width*.1, STRIPE, 6)


func _speedway() -> void:
	var road := Color("4f477a").lerp(_palette[5], .23)
	var axis := Basis(Vector3.UP,-.12)
	_kit.box(axis * Vector3(0, -.2, 2.65), Vector3(42., .39, 11.5), road, axis)
	for side in [-1., 1.]:
		for i in range(-25,26):
			_kit.box(axis * Vector3(i*.8,.002,.65+side*3.48),Vector3(.8,.02,.45),
				STRIPE if i % 2 == 0 else Color("ff5676"), axis)
		_kit.box(axis*Vector3(0,.004,.65+side*3.16),Vector3(40.,.012,.073),STRIPE,axis)
		_kit.box(axis*Vector3(0,.002,.65+side*2.98),Vector3(40.,.012,.15),Color("bd95ff"),axis)
	for i in range(-7, 8):
		_kit.box(axis*Vector3(i*2.2,.002,-1.87),Vector3(1.28,.008,.08),Color("eee2ff"),axis)
	for row in 2:
		for i in range(-48, 49):
			var center := axis*Vector3(i*.215,.004,2.06+row*.215)
			_kit.box(center, Vector3(.215,.006,.215), Color("b4a8d3") if (row+i)%2 else Color("3c315f"), axis)
	for i in range(-24, 25):
		var depth := _rng.randf_range(-1.7, 1.9)
		_kit.box(axis*Vector3(i*.35,.003,depth),Vector3(_rng.randf_range(.04,.43),.005,.021),
			road.lightened(.07) if i%2 else road.darkened(.07),axis)
	for i in [-8,-7,-6,5,6,7,8]:
		var base := axis*Vector3(i*.71,.007,0)
		for side in [-1.,1.]:
			_kit.beam(base, base+axis*Vector3(-.36,0,side*.55),.14,.004, Color("ffd255"))
	# Contact under the wheels, plus two long rubber marks leading out of the frame.
	for offset in [-.33,.81]:
		var prev := Vector3(-8,.012,offset)
		for i in range(-15, 1):
			var point := Vector3(i*.5,.012,offset+sin(i*.31)*.39)
			_kit.beam(prev,point,.19,.004,road.darkened(.21))
			prev = point


func _palm(at: Vector3) -> void:
	var tip := at + Vector3(.44 * signf(-at.x), _rng.randf_range(2.35, 3.95),0)
	for i in 7:
		var foot := at.lerp(tip,float(i)/7.)
		_kit.column(foot, (tip.y-at.y)/7.,.12-i*.007,.105-i*.007,
			Color("68366a") if i%2 else Color("502964"),7,Vector3((tip.x-at.x)/7.,0,0))
	for i in 9:
		var d := Vector3(cos(i*.698),0,sin(i*.698))
		var middle := tip + d*.76 + Vector3.UP*_rng.randf_range(.05,.46)
		var end := tip + d*_rng.randf_range(1.,1.65) + Vector3.DOWN*_rng.randf_range(.12,.78)
		var half := d.cross(Vector3.UP)*.26
		var color := Color("237a8d") if i%3 else Color("2aa7a0")
		for side in [-1, 1]:
			_kit.sheet(tip,middle+half*side,middle+Vector3.UP*.1,color)
			_kit.sheet(end,middle+half*side,middle+Vector3.UP*.1,color.darkened(.16))
			color = color.darkened(.21)


func _cherry(at: Vector3) -> void:
	_kit.beam(at,at+Vector3(0,2.,0),.19,.19,INK)
	for i in 6:
		var high := at+Vector3(sin(1.9*i)*.65, 2.05+cos(1.9*i)*.58, cos(1.9*i)*.38)
		_kit.beam(at+Vector3.UP,high,.08,.08,INK)
		_kit.oval(high, Vector3(.75,.62,.79),Color("ff97c0").lightened(.07*i))


func _spruce(at: Vector3, snow: bool) -> void:
	_kit.column(at, 1.4, .13, .11, INK)
	for i in 3:
		_kit.column(at+Vector3.UP*(.73+.66*i), 1.57, .89-i*.14, 0.,
			_palette[5].darkened(.34-.12*i))
		if snow:
			_kit.column(at+Vector3.UP*(1.2+.66*i),1.11, .69-i*.09, 0.,Color("e4f3ff"))


func _beacon(at: Vector3) -> void:
	_kit.box(at+Vector3.UP*1.8,Vector3(.1,4.,.11),INK)
	_kit.box(at+Vector3.UP*2.8,Vector3(.13,1.56,.14),Color("7bfff0"))


func _sails() -> void:
	for i in 5:
		var at := Vector3(-8.+i*4.4,-.82,-13.-i*.4)
		_kit.box(at,Vector3(1.4,.35,.31),_palette[4])
		_kit.sheet(at+Vector3(-.65,.3,0), at+Vector3(0,1.93,0),at+Vector3(0,.3,0), STRIPE)
		_kit.sheet(at+Vector3(.72,.3,0), at+Vector3(.08,1.5,0),at+Vector3(.08,.3,0),_palette[2])


func _city() -> void:
	for i in range(-18,20):
		var at := Vector3(float(i)*1.15,-1.,_rng.randf_range(-22.,-17.))
		var levels := _rng.randi_range(3,19)
		_kit.box(at+Vector3.UP*.145*levels,Vector3(1.1,.29*levels,1.05),_palette[3].darkened(_rng.randf_range(.1,.55)))
		var light := Color("ff7fbb") if i%3 else Color("54fdeb")
		for j in range(1, levels):
			_kit.box(at+Vector3(0,.29*j,.53),Vector3(.83,.095,.01),light if _rng.randf()>.5 else _palette[3])


func _gate(at: Vector3) -> void:
	for i in [-1.,1.]:
		_kit.column(at+Vector3.RIGHT*i,2.7,.12,.08,Color("d23850"))
	_kit.box(at+Vector3.UP*2.15,Vector3(3.55,.13,.17),Color("ed415d"))
	_kit.box(at+Vector3.UP*2.65,Vector3(3.83,.18,.23),Color("ed415d"))
	_kit.box(at+Vector3.UP*2.83,Vector3(4.08,.18,.29),INK)


func _bunting(a: Vector3, b: Vector3) -> void:
	_kit.beam(a,b,.018,.018,INK)
	for end in [a,b]:
		_kit.beam(end, end-Vector3.UP*(end.y+.4),.04,.04,INK)
	for i in 10:
		var point := a.lerp(b,.055+.099*i)
		_kit.sheet(point-Vector3.RIGHT*.165,point+Vector3.RIGHT*.165,point-Vector3.UP*.34,
			[Color("ffc34e"),Color("ff5a77"),Color("61efcf"),STRIPE][i%4])
