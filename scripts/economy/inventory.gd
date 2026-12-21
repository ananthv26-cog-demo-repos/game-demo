extends RefCounted

const MANIFEST := "res://assets/models/characters/outfits.json"
const BOOST_SECONDS := 60.0

var cash := 350
var catalog := {}
var owned := {}
var outfit: String
var footwear := ""
var boost_left := 0.0


func _init() -> void:
	var manifest: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(MANIFEST))
	outfit = manifest.default_outfit
	owned[outfit] = true
	for entry in manifest.outfits:
		var climbing: bool = "climb" in entry.tags
		catalog[entry.id] = {
			"title": entry.display_name, "slot": "outfit", "climbing": climbing,
			"shop": "" if entry.id == outfit else "gear", "price": 260,
			"perk": "Hold Space + W at a wall to climb" if climbing else "+10% sprint  /  light streetwear",
		}
	catalog["runners"] = {
		"title": "Hyde runners", "slot": "footwear", "shop": "gear", "price": 115,
		"perk": "+20% sprint  /  replaces other footwear",
	}
	catalog["fins"] = {
		"title": "Bay fins", "slot": "footwear", "shop": "gear", "price": 80,
		"perk": "+40% swim speed  /  replaces other footwear",
	}
	catalog["coffee"] = {
		"title": "Mission cold brew", "slot": "drink", "shop": "bar", "price": 8,
		"perk": "+25% sprint for 60 seconds  /  single use",
	}


func acquire(id: String, shop: String, steal: bool) -> bool:
	if shop.is_empty() or not catalog.has(id) or owned.has(id) or catalog[id].shop != shop:
		return false
	if not steal:
		if cash < catalog[id].price:
			return false
		cash -= catalog[id].price
	owned[id] = true
	return true


func use_item(id: String, player: Node3D) -> bool:
	if not owned.has(id):
		return false
	match catalog[id].slot:
		"outfit":
			if player.has_method("set_outfit") and not player.set_outfit(id):
				return false
			outfit = id
		"footwear":
			footwear = "" if footwear == id else id
		"drink":
			if boost_left > 0:
				return false
			owned.erase(id)
			boost_left = BOOST_SECONDS
	apply_perks(player)
	return true


func apply_perks(player: Node3D) -> void:
	var climbing: bool = catalog[outfit].climbing
	var sprint := 1.0 if climbing else 1.1
	if footwear == "runners":
		sprint += 0.2
	if boost_left > 0:
		sprint += 0.25
	player.set_meta(&"can_climb", climbing)
	player.set_meta(&"sprint_multiplier", sprint)
	player.set_meta(&"swim_multiplier", 1.4 if footwear == "fins" else 1.0)


func save(path: String) -> Error:
	var data := ConfigFile.new()
	data.set_value("inventory", "cash", cash)
	data.set_value("inventory", "owned", owned.keys())
	data.set_value("inventory", "outfit", outfit)
	data.set_value("inventory", "footwear", footwear)
	# Keep the last good loadout until the complete replacement is on disk.
	var pending := path + ".tmp"
	var result := data.save(pending)
	if result != OK:
		return result
	if FileAccess.get_file_as_string(pending) != data.encode_to_text():
		return ERR_FILE_CANT_WRITE
	return DirAccess.rename_absolute(pending, path)


func restore(path: String) -> void:
	var data := ConfigFile.new()
	# On Windows Godot removes the destination before moving its replacement.
	var recovering := not FileAccess.file_exists(path)
	var source := path + ".tmp" if recovering else path
	if data.load(source) != OK:
		return
	if recovering:
		for key in ["cash", "owned", "outfit", "footwear"]:
			if not data.has_section_key("inventory", key):
				return
		DirAccess.rename_absolute(source, path)
	var balance: Variant = data.get_value("inventory", "cash", cash)
	var items: Variant = data.get_value("inventory", "owned", [])
	if balance is not int or balance < 0 or items is not Array:
		return
	cash = balance
	for id in items:
		if catalog.has(id):
			owned[id] = true
	var suit: Variant = data.get_value("inventory", "outfit", outfit)
	var shoes: Variant = data.get_value("inventory", "footwear", "")
	if owned.has(suit) and catalog[suit].slot == "outfit":
		outfit = suit
	if owned.has(shoes) and catalog[shoes].slot == "footwear":
		footwear = shoes
