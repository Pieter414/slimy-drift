extends RefCounted
## Versions 0.6 and 0.7 used the entire car catalog when fingerprinting a route.
## Restore its records under their own keys so they never set a best time
## on changed physics. Keep the shipped fingerprints and compute Workshop
## keys from the frozen columns, independent of future balance changes.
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

# v7 recorded the model's layout too. Keep the exact column order used in
# the shipped JSON. Older models have their optional capsule before layout.
const DRIVE_7 := [2.0, 1.0, 0.0, 0.0, 2.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 0.0, 2.0, 0.0, 0.0, 0.0, 1.0, 0.0, 0.0, 1.0, 0.0]
const NEW_CARS_7 := [
	["civic", "Hondu Sivik", 28.055555555555554, 5.38, 2.2, 1.54, 0.88, 6.0, 1.0],
	["rotary", "Mazdut RX-8½", 29.166666666666664, 5.2, 2.16, 1.34, 0.95, 2.0, 0.0],
	["rally", "SubUwU WRZ", 29.166666666666664, 5.53, 2.06, 1.61, 1.08, 0.0, 2.0],
	["evo", "Mitsubishu Revolushion", 29.72222222222222, 5.42, 2.0, 1.54, 1.09, 6.0, 2.0],
	["bug", "Buggaty Chiron't", 32.5, 5.68, 1.85, 1.44, 1.22, 0.0, 2.0],
	["firenza", "Ferarri 459", 31.666666666666664, 5.64, 2.14, 1.36, 0.93, 2.0, 0.0],
	["banso", "Toyoda Banso", 26.944444444444443, 4.76, 1.92, 1.57, 1.07, 6.0, 0.0],
	["safari", "Susuki Jimny Cricket", 26.11111111111111, 4.69, 2.12, 1.65, 0.87, 8.0, 2.0, [1.83, 0.932]],
	["bajaj", "Tuk Tuk Turbo", 26.38888888888889, 5.2, 2.31, 1.38, 0.62, 0.0, 0.0, [1.48, 0.807]],
	["medic", "Ambulance of Regret", 28.055555555555554, 4.94, 1.83, 1.54, 1.32, 6.0, 1.0, [2.27, 1.035]],
	["loo", "Porcelain Express", 27.22222222222222, 5.26, 2.24, 1.35, 0.58, 6.0, 1.0, [1.18, 0.754]],
	["fridge", "Fridge 3000", 25.555555555555554, 4.44, 1.91, 1.43, 1.16, 3.0, 0.0, [1.352, 0.862]],
	["trans", "Tranz Jakarto", 25.833333333333332, 4.15, 1.69, 1.62, 1.64, 0.0, 0.0, [2.54, 1.064]],
	["metro", "Metro Trance", 26.11111111111111, 4.52, 1.78, 1.54, 1.46, 6.0, 0.0, [2.347, 1.012]],
	["angkot", "Mikro Tranz", 26.38888888888889, 4.86, 2.04, 1.54, 0.98, 6.0, 0.0, [1.97, 0.93]],
	["flint", "Rock & Roller", 25.555555555555554, 4.33, 1.75, 1.55, 1.58, 4.0, 2.0, [2.08, 1.03]],
]
# Built-ins by direction, then Wrong Way / Double Back in both directions.
const LAYOUTS_7 := {
	"airport": ["1fcfac2c", "4c2a3770", "c8c8d271", "c713a878"],
	"amalfi": ["217b09c8", "bbb2b831", "d44d75a0", "1ba7b8e1"],
	"aurora": ["bd0eb676", "55f84ea6", "0e426109", "c20e34ff"],
	"bali": ["2a44ed1f", "fa82909d", "df8d1d96", "9fd0e616"],
	"bath": ["46e3a0a1", "6704d9a8", "34f4cb97", "033ca0a9"],
	"bedroom": ["4db0a84a", "54dccd4e", "c954aede", "5376355d"],
	"build": ["2cff52cc", "33c89d86", "0f3a549a", "d4d4d80b"],
	"caldera": ["76eaa880", "0e85b2e1", "92824ae2", "4f7d598c"],
	"dino": ["3374b299", "462245d1", "513cf120", "6894dd1d"],
	"dragon": ["c6c8e284", "45b12334", "efd2bfa2", "d00b4e0f"],
	"fuji": ["4b1f4d05", "89c93cfd", "b32969a2", "5251fac8"],
	"grove": ["ac871c8a", "16febffd", "1c7ae45f", "5ef3f3e9"],
	"himalaya": ["85d3bd27", "8d3a451a", "1bae239b", "8d7d1166"],
	"jakarta": ["3a441cb0", "4e83a9f7", "f5c8c0af", "820c828b"],
	"junction": ["e9116c89", "a40d1593", "2044cbf1", "f3a20681"],
	"kitchen": ["7df9c9a2", "5174abae", "75a14aa2", "8ee5ed29"],
	"mesa": ["55533628", "7fff82cf", "ff2bffd3", "02732450"],
	"monaco": ["9ef4792c", "9333a04a", "69429b2a", "24aa9a00"],
	"neon": ["816b014d", "90aa125c", "13f31f50", "9f82c56b"],
	"orbit": ["c13532cf", "d9883bfd", "a9a351fb", "70fb584f"],
	"paris": ["08f9f258", "2ac0c0f1", "d689bbfe", "169af573"],
	"port": ["f695d1a8", "3e6f04df", "8ad6c20f", "bcb8c3d5"],
	"sakura": ["8ea953fe", "7223f964", "c8281801", "7f10d98c"],
	"shibuya": ["fe5c1cbd", "63801379", "018761f0", "200906d5"],
	"stone": ["e80f9b57", "04f06b26", "a1d3118e", "37b2ebc9"],
	"swiss": ["4de5714f", "6ea9d467", "25218d9a", "109a2729"],
	"tide": ["1fa24aac", "1bcb5163", "f32aca28", "f0711c31"],
	"wall": ["438c846d", "31ee1892", "5d4de84d", "0e0bfa3c"],
}
static var _catalog_7 := {}


static func record_id_7(route: Dictionary) -> String:
	if route.id in LAYOUTS_7:
		var slot := int(route.reverse) + 2 * int(route.get("two_way", false))
		return "%s_ice7_%s" % [route.id, LAYOUTS_7[route.id][slot]]
	if not route.id.begins_with("SD6"):
		return ""
	if _catalog_7.is_empty():
		for i in CARS.size():
			var row: Array = CARS[i]
			var car := {}
			for j in row.size():
				car[COLUMNS[j]] = row[j]
			car.layout = DRIVE_7[i]
			_catalog_7[car.id] = car
		for row: Array in NEW_CARS_7:
			var car := {}
			for j in 8:
				car[COLUMNS[j]] = row[j]
			car.layout = row[8]
			if row.size() > 9:
				car.capsule = row[9]
			_catalog_7[car.id] = car
	var layout := [route.points, route.half_width, route.ramp_starts, route.ramps, route.landings,
		route.get("hazards", []), route.get("shortcuts", []), _catalog_7]
	return "%s_ice7_%08x" % [route.id, hash(layout)]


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
