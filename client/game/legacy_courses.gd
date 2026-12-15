extends RefCounted
## Version 0.6 used the entire car catalog when fingerprinting a route.
## Restore its records under their own keys so they never set a best time
## on changed physics. Keep the shipped fingerprints and compute Workshop
## keys from the frozen v6 columns, independent of future balance changes.
const LAYOUTS_6 := {
	"amalfi": ["amalfi_ice6_1fdc654f", "amalfi_ice6_b6ea0775"],
	"aurora": ["aurora_ice6_2f9214cb", "aurora_ice6_d89a4e00"],
	"bali": ["bali_ice6_b3d6cfab", "bali_ice6_53a6a6f8"],
	"caldera": ["caldera_ice6_c3f027b0", "caldera_ice6_51aa2c0a"],
	"dragon": ["dragon_ice6_f16f8135", "dragon_ice6_f5eb620a"],
	"fuji": ["fuji_ice6_05347ac2", "fuji_ice6_8da6de45"],
	"grove": ["grove_ice6_25d8cdf7", "grove_ice6_72af2553"],
	"jakarta": ["jakarta_ice6_6f2dcaf9", "jakarta_ice6_f2895cc8"],
	"junction": ["junction_ice6_9decf2f2", "junction_ice6_3ff300eb"],
	"kitchen": ["kitchen_ice6_2ff77ea2", "kitchen_ice6_c82c0323"],
	"mesa": ["mesa_ice6_7a7153da", "mesa_ice6_dc906834"],
	"monaco": ["monaco_ice6_c58926d7", "monaco_ice6_b920ce78"],
	"neon": ["neon_ice6_fa29e8af", "neon_ice6_bbd91981"],
	"paris": ["paris_ice6_f1f0dace", "paris_ice6_8b86ab69"],
	"port": ["port_ice6_b5f45978", "port_ice6_2f838505"],
	"sakura": ["sakura_ice6_e0386228", "sakura_ice6_5f971ee8"],
	"swiss": ["swiss_ice6_25f09ad8", "swiss_ice6_ee963c92"],
	"tide": ["tide_ice6_4b9daebf", "tide_ice6_62d3a7e2"],
}

const COLUMNS := ["id", "name", "speed", "accel", "turn", "grip", "mass", "paint", "capsule"]
const CARS := [
	["grt", "Nassin GRT", 28.88888888888889, 5.1, 1.92, 1.48, 1.1, 0.0],
	["sprint", "Henda Sprint", 26.38888888888889, 5.4, 2.08, 1.71, 0.83, 1.0],
	["tofu", "Toyoda 86B", 27.22222222222222, 4.9, 2.1, 1.26, 0.92, 6.0],
	["comet", "Matsa Comet", 26.944444444444443, 5.6, 2.26, 1.41, 0.75, 3.0],
	["bison", "Frod Bison", 25.555555555555554, 4.2, 1.68, 1.55, 1.4, 4.0],
	["rocket", "Porsh 119", 31.666666666666664, 4.8, 1.96, 1.59, 1.0, 2.0],
	["papaya", "MacLarin 756", 30.27777777777778, 5.46, 2.04, 1.54, 0.86, 4.0],
	["zed", "Nassin Z530", 27.5, 5.14, 2.18, 1.29, 0.96, 5.0],
	["pony", "Frod Musdang", 28.61111111111111, 5.22, 1.91, 1.37, 1.09, 0.0],
	["derby", "Blitza Quicklap", 28.055555555555554, 5.01, 2.17, 1.63, 1.02, 2.0],
	["winch", "Tater Tow", 25.833333333333332, 4.28, 1.72, 1.69, 1.37, 3.0],
	["pip", "Mino 1001", 26.11111111111111, 5.58, 2.24, 1.52, 0.76, 8.0, [1.76, 0.95]],
	["skiff", "Bikano Skiff", 26.666666666666664, 4.54, 1.86, 1.34, 0.87, 6.0],
	["sting", "Chevvy Caramo", 29.166666666666664, 4.77, 1.88, 1.62, 1.07, 1.0],
	["rsr", "Porshe 119 RS", 30.833333333333332, 5.36, 2.02, 1.49, 1.04, 6.0],
	["bull", "Lamborkini Huracan't", 32.5, 5.76, 1.87, 1.42, 0.91, 8.0],
	["soup", "Toyoda Soupra", 30.27777777777778, 5.29, 2.14, 1.29, 1.05, 4.0],
	["brick", "Volvov 420", 26.944444444444443, 4.62, 1.83, 1.64, 1.31, 5.0],
	["peel", "Peel P05", 25.555555555555554, 5.62, 2.29, 1.67, 0.56, 0.0, [1.28, 0.8]],
	["cart", "Carty McCart", 26.38888888888889, 5.2, 2.26, 1.27, 0.61, 2.0, [1.49, 0.83]],
	["bus", "Skool Bas", 25.555555555555554, 4.04, 1.72, 1.53, 1.6, 1.0, [2.5, 1.05]],
	["fork", "Forky Lift", 25.27777777777778, 4.39, 1.86, 1.68, 1.47, 4.0],
	["sundae", "Sundae Driver", 26.11111111111111, 4.48, 1.79, 1.6, 1.23, 7.0],
	["chair", "Chairman GT", 28.333333333333332, 5.24, 2.22, 1.41, 0.52, 3.0, [1.12, 0.8]],
]
static var _catalog := {}


static func record_id(route: Dictionary) -> String:
	if route.id in LAYOUTS_6:
		return LAYOUTS_6[route.id][int(route.reverse)]
	if not route.id.begins_with("SD6"):
		return ""
	if _catalog.is_empty():
		for row: Array in CARS:
			var car := {}
			for i in row.size():
				car[COLUMNS[i]] = row[i]
			_catalog[row[0]] = car
	var layout := [route.points, route.half_width, route.ramp_starts, route.ramps, route.landings,
		route.get("hazards", []), route.get("shortcuts", []), _catalog]
	return "%s_ice6_%08x" % [route.id, hash(layout)]
