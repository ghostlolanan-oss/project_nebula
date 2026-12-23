class_name PlayerWeaponMount
extends Node2D

signal weapon_changed(weapon_id: StringName, display_name: String, slot_index: int)
signal weapon_state_updated(state: Dictionary)

enum WeaponType {
	PLASMA_CANNON = 0,
	PLASMA_NUKE = 1,
	PLASMA_LASER = 2,
	MAG_PULSE = 3,
	MAG_NUKE = 4,
	RAILGUN = 5,
	PHOTON_PULSE = 6,
	PHOTON_SCYTHE = 7,
	PHOTON_NUKE = 8,
	PHOTON_RAIL = 9,
}

const WEAPON_COUNT: int = 10

const WEAPON_META: Dictionary = {
	WeaponType.PLASMA_CANNON: {
		"id": &"plasma_cannon",
		"name": "PLASMA CANNON",
		"slot_label": "1",
		"accent": Color("#ff9436"),
		"accent_hi": Color("#fff0a8"),
		"icon_paths": [
			"res://assets/weapons/plasma_cannon.png",
			"res://assets/weapons/plasma_cannon_strip_320x40.png",
			"res://assets/weapons/plasma_cannon_hover_strip_320x40.png",
		],
		"cooldown": 0.8,
		"recoil_impulse": 78.0,
		"visual_kick": 3.5,
		"camera_shake": 2.2,
	},
	WeaponType.PLASMA_NUKE: {
		"id": &"plasma_nuke",
		"name": "PLASMA NUKE",
		"slot_label": "2",
		"accent": Color("#ff7b24"),
		"accent_hi": Color("#fff0a8"),
		"icon_paths": [
			"res://assets/weapons/plasma_nuke.png",
			"res://assets/weapons/plasma_nuke_strip_320x40.png",
			"res://assets/weapons/plasma_nuke_hover_strip_320x40.png",
		],
		"cooldown": 2.0,
		"recoil_impulse": 195.0,
		"visual_kick": 6.5,
		"camera_shake": 5.5,
	},
	WeaponType.PLASMA_LASER: {
		"id": &"plasma_laser",
		"name": "PLASMA LASER",
		"slot_label": "3",
		"accent": Color("#f7d154"),
		"accent_hi": Color("#fff5c2"),
		"icon_paths": [
			"res://assets/weapons/plasma_laser.png",
			"res://assets/weapons/plasma_laser_strip_320x40.png",
			"res://assets/weapons/plasma_laser_hover_strip_320x40.png",
		],
		"cooldown": 0.55,
		"recoil_impulse": 65.0,
		"recoil_continuous": 285.0,
		"visual_kick": 3.0,
		"tremor_px": 1.6,
		"camera_shake": 2.4,
	},
	WeaponType.MAG_PULSE: {
		"id": &"mag_pulse",
		"name": "MAG PULSE",
		"slot_label": "4",
		"accent": Color("#45c4ff"),
		"accent_hi": Color("#d4faff"),
		"icon_paths": [
			"res://assets/weapons/mag_pulse.png",
			"res://assets/weapons/mag_pulse_strip_320x40.png",
			"res://assets/weapons/mag_pulse_hover_strip_320x40.png",
		],
		"cooldown": 0.42,
		"barrel_spread_px": 10.5,
		"recoil_impulse": 58.0,
		"visual_kick": 2.6,
		"camera_shake": 1.6,
	},
	WeaponType.MAG_NUKE: {
		"id": &"mag_nuke",
		"name": "MAG NUKE",
		"slot_label": "5",
		"accent": Color("#5cd8ff"),
		"accent_hi": Color("#ebfeff"),
		"icon_paths": [
			"res://assets/weapons/mag_nuke.png",
			"res://assets/weapons/mag_nuke_strip_320x40.png",
			"res://assets/weapons/mag_nuke_hover_strip_320x40.png",
		],
		"cooldown": 2.0,
		"recoil_impulse": 175.0,
		"visual_kick": 6.0,
		"camera_shake": 5.2,
	},
	WeaponType.RAILGUN: {
		"id": &"railgun",
		"name": "RAILGUN",
		"slot_label": "6",
		"accent": Color("#66e0ff"),
		"accent_hi": Color("#ffffff"),
		"icon_paths": [
			"res://assets/weapons/railgun.png",
			"res://assets/weapons/railgun_strip_320x40.png",
			"res://assets/weapons/railgun_hover_strip_320x40.png",
		],
		"cooldown": 0.90,
		"recoil_impulse": 240.0,
		"visual_kick": 7.5,
		"camera_shake": 6.8,
	},
	WeaponType.PHOTON_PULSE: {
		"id": &"photon_pulse",
		"name": "PHOTON PULSE",
		"slot_label": "7",
		"accent": Color("#d8a8ff"),
		"accent_hi": Color("#fff5a8"),
		"icon_paths": [
			"res://assets/weapons/photon_pulse.png",
			"res://assets/weapons/photon_pulse_strip_320x40.png",
			"res://assets/weapons/photon_pulse_hover_strip_320x40.png",
		],
		"cooldown": 0.44,
		"barrel_spread_px": 11.5,
		"recoil_impulse": 62.0,
		"visual_kick": 2.8,
		"camera_shake": 1.8,
	},
	WeaponType.PHOTON_SCYTHE: {
		"id": &"photon_scythe",
		"name": "PHOTON SCYTHE",
		"slot_label": "8",
		"accent": Color("#d8a8ff"),
		"accent_hi": Color("#fff5b8"),
		"icon_paths": [
			"res://assets/weapons/photon_scythe.png",
			"res://assets/weapons/photon_scythe_strip_320x40.png",
			"res://assets/weapons/photon_scythe_hover_strip_320x40.png",
		],
		"cooldown": 0.34,
		"finisher_cooldown": 0.62,
		"combo_window": 1.15,
		"recoil_impulse": -55.0, # Subtle forward slash lunge on swing!
		"finisher_recoil": -95.0,
		"visual_kick": 2.5,
		"camera_shake": 2.8,
	},
	WeaponType.PHOTON_NUKE: {
		"id": &"photon_nuke",
		"name": "PHOTON NUKE",
		"slot_label": "9",
		"accent": Color("#ffe46b"),
		"accent_hi": Color("#f2d8ff"),
		"icon_paths": [
			"res://assets/weapons/photon_nuke.png",
			"res://assets/weapons/photon_nuke_strip_320x40.png",
			"res://assets/weapons/photon_nuke_hover_strip_320x40.png",
		],
		"cooldown": 2.1,
		"recoil_impulse": 185.0,
		"visual_kick": 6.2,
		"camera_shake": 5.4,
	},
	WeaponType.PHOTON_RAIL: {
		"id": &"photon_rail",
		"name": "PHOTON RAIL",
		"slot_label": "0",
		"accent": Color("#cfa0ff"),
		"accent_hi": Color("#fff5a8"),
		"icon_paths": [
			"res://assets/weapons/photon_rail.png",
			"res://assets/weapons/photon_rail_strip_320x40.png",
			"res://assets/weapons/photon_rail_hover_strip_320x40.png",
		],
		"cooldown": 0.60,
		"recoil_impulse": 75.0,
		"recoil_continuous": 310.0,
		"visual_kick": 3.4,
		"tremor_px": 1.8,
		"camera_shake": 2.7,
	},
}

@export var muzzle_local_offset: Vector2 = Vector2(0.0, -44.0)
@export var plasma_cannon_scene: PackedScene = preload("res://scenes/weapons/PlasmaCannonProjectile.tscn")
@export var plasma_nuke_scene: PackedScene = preload("res://scenes/weapons/PlasmaNukeProjectile.tscn")
@export var plasma_laser_scene: PackedScene = preload("res://scenes/weapons/PlasmaLaserBeam.tscn")
@export var mag_pulse_scene: PackedScene = preload("res://scenes/weapons/MagPulseProjectile.tscn")
@export var mag_nuke_scene: PackedScene = preload("res://scenes/weapons/MagNukeProjectile.tscn")
@export var mag_railgun_scene: PackedScene = preload("res://scenes/weapons/MagRailgun.tscn")
@export var photon_pulse_scene: PackedScene = preload("res://scenes/weapons/PhotonPulseProjectile.tscn")
@export var photon_scythe_scene: PackedScene = preload("res://scenes/weapons/PhotonScythe.tscn")
@export var photon_nuke_scene: PackedScene = preload("res://scenes/weapons/PhotonNukeProjectile.tscn")
@export var photon_rail_scene: PackedScene = preload("res://scenes/weapons/PhotonRailLaser.tscn")
@export var starting_weapon: WeaponType = WeaponType.PLASMA_CANNON

var active_weapon: WeaponType = WeaponType.PLASMA_CANNON
var _cooldown_timer: float = 0.0
var _active_max_cd: float = 0.8
var _laser_instance: PlasmaLaserBeam = null
var _railgun_instance: MagRailgun = null
var _photon_rail_instance: PhotonRailLaser = null
var _ship: CharacterBody2D = null
var _fire_held_last: bool = false

# Photon Scythe 3-Hit Combo State (0 = next Left, 1 = next Right, 2 = next Dual Both-Directions Finisher)
var _scythe_combo_step: int = 0
var _scythe_combo_timer: float = 0.0


func _ready() -> void:
	_ship = get_parent() as CharacterBody2D
	active_weapon = starting_weapon
	_ensure_mounted_weapons()
	call_deferred(&"_emit_weapon_changed")


func _ensure_mounted_weapons() -> void:
	if _laser_instance == null or not is_instance_valid(_laser_instance):
		_laser_instance = (plasma_laser_scene.instantiate() as PlasmaLaserBeam) if plasma_laser_scene != null else PlasmaLaserBeam.new()
		_laser_instance.name = "ActivePlasmaLaser"
		_laser_instance.position = muzzle_local_offset
		_laser_instance.shooter = _ship
		_laser_instance.beam_started.connect(_on_laser_beam_started)
		_laser_instance.beam_ended.connect(_on_laser_beam_ended)
		add_child(_laser_instance)

	if _railgun_instance == null or not is_instance_valid(_railgun_instance):
		_railgun_instance = (mag_railgun_scene.instantiate() as MagRailgun) if mag_railgun_scene != null else MagRailgun.new()
		_railgun_instance.name = "ActiveMagRailgun"
		_railgun_instance.position = muzzle_local_offset
		_railgun_instance.shooter = _ship
		_railgun_instance.railgun_fired.connect(_on_railgun_fired)
		add_child(_railgun_instance)

	if _photon_rail_instance == null or not is_instance_valid(_photon_rail_instance):
		_photon_rail_instance = (photon_rail_scene.instantiate() as PhotonRailLaser) if photon_rail_scene != null else PhotonRailLaser.new()
		_photon_rail_instance.name = "ActivePhotonRail"
		_photon_rail_instance.position = muzzle_local_offset
		_photon_rail_instance.shooter = _ship
		_photon_rail_instance.beam_started.connect(_on_photon_rail_started)
		_photon_rail_instance.beam_ended.connect(_on_photon_rail_ended)
		add_child(_photon_rail_instance)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		var key_ev := event as InputEventKey
		match key_ev.physical_keycode:
			KEY_1:
				select_weapon(WeaponType.PLASMA_CANNON)
			KEY_2:
				select_weapon(WeaponType.PLASMA_NUKE)
			KEY_3:
				select_weapon(WeaponType.PLASMA_LASER)
			KEY_4:
				select_weapon(WeaponType.MAG_PULSE)
			KEY_5:
				select_weapon(WeaponType.MAG_NUKE)
			KEY_6:
				select_weapon(WeaponType.RAILGUN)
			KEY_7:
				select_weapon(WeaponType.PHOTON_PULSE)
			KEY_8:
				select_weapon(WeaponType.PHOTON_SCYTHE)
			KEY_9:
				select_weapon(WeaponType.PHOTON_NUKE)
			KEY_0:
				select_weapon(WeaponType.PHOTON_RAIL)
			KEY_Q:
				var delta_idx: int = -1 if key_ev.shift_pressed else 1
				var next_idx: int = (int(active_weapon) + delta_idx + WEAPON_COUNT) % WEAPON_COUNT
				select_weapon(next_idx as WeaponType)


func select_weapon(weapon: WeaponType) -> void:
	if active_weapon == weapon:
		return
	if _laser_instance != null and not _laser_instance.is_firing():
		_laser_instance.cancel_charge()
	if _railgun_instance != null:
		_railgun_instance.cancel_charge()
	if _photon_rail_instance != null and not _photon_rail_instance.is_firing():
		_photon_rail_instance.cancel_charge()
	_scythe_combo_step = 0
	_scythe_combo_timer = 0.0
	active_weapon = weapon
	_emit_weapon_changed()


func equip_weapon_by_id(weapon_id: StringName) -> void:
	for wt_key: int in WEAPON_META.keys():
		var meta: Dictionary = WEAPON_META[wt_key]
		if meta["id"] == weapon_id:
			select_weapon(wt_key as WeaponType)
			return


func get_muzzle_world_pos() -> Vector2:
	return to_global(muzzle_local_offset)


func get_hud_state() -> Dictionary:
	var meta: Dictionary = WEAPON_META[active_weapon]
	var max_cd: float = maxf(_active_max_cd, float(meta["cooldown"]))
	var cd_ratio: float = clampf(_cooldown_timer / maxf(max_cd, 0.01), 0.0, 1.0)
	var charge_ratio: float = 0.0
	var charge_ready: bool = false
	var is_firing_now: bool = false
	var is_charge_weapon: bool = false

	if active_weapon == WeaponType.PLASMA_LASER and _laser_instance != null:
		is_charge_weapon = true
		charge_ratio = _laser_instance.get_charge_ratio()
		charge_ready = (_laser_instance.state == PlasmaLaserBeam.State.CHARGED_READY)
		is_firing_now = _laser_instance.is_firing()
	elif active_weapon == WeaponType.RAILGUN and _railgun_instance != null:
		is_charge_weapon = true
		charge_ratio = _railgun_instance.get_charge_ratio()
		charge_ready = (_railgun_instance.state == MagRailgun.State.CHARGED_READY)
	elif active_weapon == WeaponType.PHOTON_RAIL and _photon_rail_instance != null:
		is_charge_weapon = true
		charge_ratio = _photon_rail_instance.get_charge_ratio()
		charge_ready = (_photon_rail_instance.state == PhotonRailLaser.State.CHARGED_READY)
		is_firing_now = _photon_rail_instance.is_firing()

	return {
		"slot": int(active_weapon) + 1,
		"slot_label": str(meta["slot_label"]),
		"id": meta["id"],
		"name": meta["name"],
		"accent": meta["accent"],
		"accent_hi": meta["accent_hi"],
		"icon_paths": meta["icon_paths"],
		"cooldown_ratio": cd_ratio,
		"charge_ratio": charge_ratio,
		"charge_ready": charge_ready,
		"is_charge_weapon": is_charge_weapon,
		"is_firing": is_firing_now,
		"combo_step": _scythe_combo_step if active_weapon == WeaponType.PHOTON_SCYTHE else -1,
		"combo_active": (_scythe_combo_timer > 0.0 and active_weapon == WeaponType.PHOTON_SCYTHE),
	}


func tick_weapon(delta: float, fire_pressed: bool, fire_just_pressed: bool, fire_just_released: bool, ui_blocked: bool) -> void:
	if _cooldown_timer > 0.0:
		_cooldown_timer = maxf(_cooldown_timer - delta, 0.0)

	if _scythe_combo_timer > 0.0:
		_scythe_combo_timer = maxf(_scythe_combo_timer - delta, 0.0)
		if _scythe_combo_timer <= 0.0:
			_scythe_combo_step = 0

	if ui_blocked:
		if _laser_instance != null and not _laser_instance.is_firing():
			_laser_instance.cancel_charge()
		if _railgun_instance != null:
			_railgun_instance.cancel_charge()
		if _photon_rail_instance != null and not _photon_rail_instance.is_firing():
			_photon_rail_instance.cancel_charge()
		_fire_held_last = false
		weapon_state_updated.emit(get_hud_state())
		return

	# Continuous recoil while Plasma Laser or Photon Rail is actively firing!
	if _laser_instance != null and _laser_instance.is_firing():
		var lmeta: Dictionary = WEAPON_META[WeaponType.PLASMA_LASER]
		if _ship != null and _ship.has_method(&"apply_continuous_recoil"):
			_ship.apply_continuous_recoil(
				float(lmeta["recoil_continuous"]),
				float(lmeta["tremor_px"]),
				float(lmeta["camera_shake"]),
				delta
			)
	elif _photon_rail_instance != null and _photon_rail_instance.is_firing():
		var prmeta: Dictionary = WEAPON_META[WeaponType.PHOTON_RAIL]
		if _ship != null and _ship.has_method(&"apply_continuous_recoil"):
			_ship.apply_continuous_recoil(
				float(prmeta["recoil_continuous"]),
				float(prmeta["tremor_px"]),
				float(prmeta["camera_shake"]),
				delta
			)

	match active_weapon:
		WeaponType.PLASMA_CANNON:
			if (fire_just_pressed or fire_pressed) and _cooldown_timer <= 0.0:
				_fire_plasma_cannon()

		WeaponType.PLASMA_NUKE:
			if fire_just_pressed and _cooldown_timer <= 0.0:
				_fire_plasma_nuke()

		WeaponType.PLASMA_LASER:
			_ensure_mounted_weapons()
			if fire_pressed and _cooldown_timer <= 0.0 and not _laser_instance.is_busy():
				_laser_instance.begin_charge(_ship)
			elif (fire_just_released or not fire_pressed) and _fire_held_last:
				_laser_instance.release_fire()

		WeaponType.MAG_PULSE:
			if (fire_just_pressed or fire_pressed) and _cooldown_timer <= 0.0:
				_fire_mag_pulse()

		WeaponType.MAG_NUKE:
			if fire_just_pressed and _cooldown_timer <= 0.0:
				_fire_mag_nuke()

		WeaponType.RAILGUN:
			_ensure_mounted_weapons()
			if fire_pressed and _cooldown_timer <= 0.0 and not _railgun_instance.is_busy():
				_railgun_instance.begin_charge(_ship)
			elif (fire_just_released or not fire_pressed) and _fire_held_last:
				_railgun_instance.release_fire()

		WeaponType.PHOTON_PULSE:
			if (fire_just_pressed or fire_pressed) and _cooldown_timer <= 0.0:
				_fire_photon_pulse()

		WeaponType.PHOTON_SCYTHE:
			# Snappy 3-hit melee combo on click (or hold to auto-chain!)
			if (fire_just_pressed or fire_pressed) and _cooldown_timer <= 0.0:
				_fire_photon_scythe()

		WeaponType.PHOTON_NUKE:
			if fire_just_pressed and _cooldown_timer <= 0.0:
				_fire_photon_nuke()

		WeaponType.PHOTON_RAIL:
			_ensure_mounted_weapons()
			if fire_pressed and _cooldown_timer <= 0.0 and not _photon_rail_instance.is_busy():
				_photon_rail_instance.begin_charge(_ship)
			elif (fire_just_released or not fire_pressed) and _fire_held_last:
				_photon_rail_instance.release_fire()

	_fire_held_last = fire_pressed
	weapon_state_updated.emit(get_hud_state())


func _fire_plasma_cannon() -> void:
	if plasma_cannon_scene == null or _ship == null:
		return
	var meta: Dictionary = WEAPON_META[WeaponType.PLASMA_CANNON]
	_active_max_cd = float(meta["cooldown"])
	_cooldown_timer = _active_max_cd

	var forward: Vector2 = -_ship.global_transform.y.normalized()
	var proj := plasma_cannon_scene.instantiate() as PlasmaCannonProjectile
	get_tree().current_scene.add_child(proj)
	proj.launch(get_muzzle_world_pos(), forward, _ship, _ship.velocity)

	if _ship.has_method(&"apply_recoil"):
		_ship.apply_recoil(float(meta["recoil_impulse"]), float(meta["visual_kick"]), float(meta["camera_shake"]))


func _fire_plasma_nuke() -> void:
	if plasma_nuke_scene == null or _ship == null:
		return
	var meta: Dictionary = WEAPON_META[WeaponType.PLASMA_NUKE]
	_active_max_cd = float(meta["cooldown"])
	_cooldown_timer = _active_max_cd

	var forward: Vector2 = -_ship.global_transform.y.normalized()
	var nuke := plasma_nuke_scene.instantiate() as PlasmaNukeProjectile
	get_tree().current_scene.add_child(nuke)
	nuke.launch(get_muzzle_world_pos(), forward, _ship)

	if _ship.has_method(&"apply_recoil"):
		_ship.apply_recoil(float(meta["recoil_impulse"]), float(meta["visual_kick"]), float(meta["camera_shake"]))


func _fire_mag_pulse() -> void:
	if mag_pulse_scene == null or _ship == null:
		return
	var meta: Dictionary = WEAPON_META[WeaponType.MAG_PULSE]
	_active_max_cd = float(meta["cooldown"])
	_cooldown_timer = _active_max_cd

	var forward: Vector2 = -_ship.global_transform.y.normalized()
	var right: Vector2 = _ship.global_transform.x.normalized()
	var muzzle_center: Vector2 = get_muzzle_world_pos()
	var spread: float = float(meta["barrel_spread_px"])

	for side: float in [-1.0, 1.0]:
		var bolt := mag_pulse_scene.instantiate() as MagPulseProjectile
		get_tree().current_scene.add_child(bolt)
		bolt.launch(muzzle_center + right * (side * spread), forward, _ship, _ship.velocity)

	if _ship.has_method(&"apply_recoil"):
		_ship.apply_recoil(float(meta["recoil_impulse"]), float(meta["visual_kick"]), float(meta["camera_shake"]))


func _fire_mag_nuke() -> void:
	if mag_nuke_scene == null or _ship == null:
		return
	var meta: Dictionary = WEAPON_META[WeaponType.MAG_NUKE]
	_active_max_cd = float(meta["cooldown"])
	_cooldown_timer = _active_max_cd

	var forward: Vector2 = -_ship.global_transform.y.normalized()
	var orb := mag_nuke_scene.instantiate() as MagNukeProjectile
	get_tree().current_scene.add_child(orb)
	orb.launch(get_muzzle_world_pos(), forward, _ship)

	if _ship.has_method(&"apply_recoil"):
		_ship.apply_recoil(float(meta["recoil_impulse"]), float(meta["visual_kick"]), float(meta["camera_shake"]))


func _fire_photon_pulse() -> void:
	if photon_pulse_scene == null or _ship == null:
		return
	var meta: Dictionary = WEAPON_META[WeaponType.PHOTON_PULSE]
	_active_max_cd = float(meta["cooldown"])
	_cooldown_timer = _active_max_cd

	var forward: Vector2 = -_ship.global_transform.y.normalized()
	var right: Vector2 = _ship.global_transform.x.normalized()
	var muzzle_center: Vector2 = get_muzzle_world_pos()
	var spread: float = float(meta["barrel_spread_px"])

	# 2 parallel light-yellow arrows with shimmering light-purple tips!
	for side: float in [-1.0, 1.0]:
		var arrow := photon_pulse_scene.instantiate() as PhotonPulseProjectile
		get_tree().current_scene.add_child(arrow)
		arrow.launch(muzzle_center + right * (side * spread), forward, _ship, _ship.velocity)

	if _ship.has_method(&"apply_recoil"):
		_ship.apply_recoil(float(meta["recoil_impulse"]), float(meta["visual_kick"]), float(meta["camera_shake"]))


func _fire_photon_scythe() -> void:
	if photon_scythe_scene == null or _ship == null:
		return
	var meta: Dictionary = WEAPON_META[WeaponType.PHOTON_SCYTHE]

	# 3-Hit Combo: Step 0 = Left Swing (-1), Step 1 = Right Swing (+1), Step 2 = Dual Both-Directions Finisher (0)!
	var step_now: int = _scythe_combo_step
	var is_finisher: bool = (step_now == 2)
	var swing_mode: float = -1.0 if step_now == 0 else (1.0 if step_now == 1 else 0.0)

	var slash := photon_scythe_scene.instantiate() as PhotonScytheSlash
	slash.setup(_ship, swing_mode, is_finisher)
	# Mounted slightly forward of ship nose so the crystal scythe sweeps cleanly around the bow!
	slash.position = Vector2(0.0, -18.0)
	add_child(slash)

	if is_finisher:
		_active_max_cd = float(meta["finisher_cooldown"])
		_cooldown_timer = _active_max_cd
		_scythe_combo_step = 0
		_scythe_combo_timer = 0.0
		if _ship.has_method(&"apply_recoil"):
			_ship.apply_recoil(float(meta["finisher_recoil"]), float(meta["visual_kick"]) * 1.5, float(meta["camera_shake"]) * 1.8)
	else:
		_active_max_cd = float(meta["cooldown"])
		_cooldown_timer = _active_max_cd
		_scythe_combo_step = step_now + 1
		_scythe_combo_timer = float(meta["combo_window"])
		if _ship.has_method(&"apply_recoil"):
			_ship.apply_recoil(float(meta["recoil_impulse"]), float(meta["visual_kick"]), float(meta["camera_shake"]))


func _fire_photon_nuke() -> void:
	if photon_nuke_scene == null or _ship == null:
		return
	var meta: Dictionary = WEAPON_META[WeaponType.PHOTON_NUKE]
	_active_max_cd = float(meta["cooldown"])
	_cooldown_timer = _active_max_cd

	var forward: Vector2 = -_ship.global_transform.y.normalized()
	var nuke := photon_nuke_scene.instantiate() as PhotonNukeProjectile
	get_tree().current_scene.add_child(nuke)
	nuke.launch(get_muzzle_world_pos(), forward, _ship)

	if _ship.has_method(&"apply_recoil"):
		_ship.apply_recoil(float(meta["recoil_impulse"]), float(meta["visual_kick"]), float(meta["camera_shake"]))


func _on_laser_beam_started() -> void:
	var meta: Dictionary = WEAPON_META[WeaponType.PLASMA_LASER]
	if _ship != null and _ship.has_method(&"apply_recoil"):
		_ship.apply_recoil(float(meta["recoil_impulse"]), float(meta["visual_kick"]), float(meta["camera_shake"]) * 1.4)


func _on_laser_beam_ended() -> void:
	var meta: Dictionary = WEAPON_META[WeaponType.PLASMA_LASER]
	_active_max_cd = float(meta["cooldown"])
	_cooldown_timer = _active_max_cd


func _on_railgun_fired() -> void:
	var meta: Dictionary = WEAPON_META[WeaponType.RAILGUN]
	_active_max_cd = float(meta["cooldown"])
	_cooldown_timer = _active_max_cd
	if _ship != null and _ship.has_method(&"apply_recoil"):
		_ship.apply_recoil(float(meta["recoil_impulse"]), float(meta["visual_kick"]), float(meta["camera_shake"]))


func _on_photon_rail_started() -> void:
	var meta: Dictionary = WEAPON_META[WeaponType.PHOTON_RAIL]
	if _ship != null and _ship.has_method(&"apply_recoil"):
		_ship.apply_recoil(float(meta["recoil_impulse"]), float(meta["visual_kick"]), float(meta["camera_shake"]) * 1.4)


func _on_photon_rail_ended() -> void:
	var meta: Dictionary = WEAPON_META[WeaponType.PHOTON_RAIL]
	_active_max_cd = float(meta["cooldown"])
	_cooldown_timer = _active_max_cd


func _emit_weapon_changed() -> void:
	var meta: Dictionary = WEAPON_META[active_weapon]
	weapon_changed.emit(meta["id"], meta["name"], int(active_weapon) + 1)
	weapon_state_updated.emit(get_hud_state())
