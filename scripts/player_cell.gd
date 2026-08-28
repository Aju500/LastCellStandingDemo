class_name PlayerCell
extends Cell

const BASE_SPEED := 300.0
## Slightly roomier than it was, so suspended organelles have somewhere to sit
## without crowding the DNA. Most other tuning is expressed relative to this.
const BASE_RADIUS := 46.0
const START_STRANDS := 5
const START_ENERGY := 50.0

## Swimming burns energy, and a bigger body burns it faster than it grows --
## the exponent is what stops unlimited growth from being free.
const MOVE_DRAIN := 1.0
const SIZE_DRAIN_EXPONENT := 1.2

## Steering is WASD; the body turns to face the cursor independently.
const TURN_RATE := 9.0

## Wind up by holding, release to spring toward the cursor. The stretch is the
## tell -- both for the player and for anything watching an elite do the same.
const DASH_CHARGE_TIME := 0.55
const DASH_MIN_CHARGE := 0.18     # below this it was a tap, not a dash
const DASH_SPEED := 1250.0
const DASH_DURATION := 0.30
const DASH_COOLDOWN := 0.40
const DASH_ENERGY := 8.0
const DASH_STRETCH := 0.34
const DASH_WINDUP_SLOW := 0.55    # how much charging bogs you down
const DASH_IMPACT := 2.6          # integrity/sec torn out of whatever you hit

## Sensory range at base size, in world units. Grows sub-linearly, but faster
## than the camera zooms out, so a bigger cell really does feel further.
const BASE_VISION := 310.0
const VISION_EXPONENT := 0.60

## A sulfur mote is worth this per unit of its own size; a cell always beats
## the base rate, and scales with what you ate.
const SULFUR_ENERGY := 3.0
const CELL_ENERGY_BASE := 3.0
const CELL_ENERGY_FREE_RADIUS := 15.0   # plankton-sized prey pays the base rate
const CELL_ENERGY_PER_RADIUS := 1.0 / 12.0

## Blue membrane motes: the rarest thing in the water. Patch first, bulk second.
const MEMBRANE_PATCH := 0.22
const MEMBRANE_GROWTH := 1.02

## Mercury burns a hole now, and permanently lowers what the membrane mends to.
const MERCURY_HIT := 0.25
const MERCURY_SCAR := 0.06
const MIN_MAX_INTEGRITY := 0.40
## A big cell hoovers up motes it can't dodge, so mercury hits can't chain.
const MERCURY_GRACE := 0.7

## Raw glucose is nearly worthless without the machinery to respire it.
const GLUCOSE_ENERGY := 2.0
const GLUCOSE_ENERGY_AEROBIC := 12.0
const CHLOROPLAST_INTERVAL := 14.0

var evolution_points := 0.0
var energy := START_ENERGY
var phosphorus := 0
var equipped: Array = []
var rig := OrganelleRig.new()

# --- upgrade-modified stats -------------------------------------------------
var max_strands := START_STRANDS
var phosphorus_per_repair := 5
var dna_shield_chance := 0.0
var drain_mult := 1.0
var sulfur_mult := 1.0
var exhausted_speed := 0.25
var vision_mult := 1.0
var magnet_range := 0.0        # multiples of own radius; 0 disables
var mercury_damage_mult := 1.0
var vent_resist := 0.0         # fraction of thermal-vent burn shrugged off

# --- organelle-derived stats ---
## Cilia push you along whatever way you're already going; a flagellum only
## drives you forward, along the axis the cell is pointed.
var speed_mult := 1.0
var forward_boost := 0.0
var accel_mult := 1.0
var dash_cost_mult := 1.0
var cell_energy_mult := 1.0
var mote_energy_mult := 1.0    # upgrades only; applies to sulfur and glucose
var has_mitochondria := false
var glucose_interval := 0.0    # 0 means no chloroplast
var glucose_size_mult := 1.0
var glucose_gives_phosphorus := false

var dash_charge := 0.0        # 0..1 while winding up
var dash_time := 0.0          # counts down while the dash is live
var dash_cooldown := 0.0
var charging := false

var _mercury_grace := 0.0


func _ready() -> void:
	setup(BASE_RADIUS, 0.47, true, START_STRANDS)
	super()


## Which way the cell is pointed, as a unit vector.
func facing() -> Vector2:
	return Vector2.RIGHT.rotated(rotation)


func steer(delta: float) -> void:
	_mercury_grace = maxf(0.0, _mercury_grace - delta)
	dash_cooldown = maxf(0.0, dash_cooldown - delta)

	# Orientation is the mouse, independent of which way you're swimming.
	var toward := get_global_mouse_position() - global_position
	if toward.length() > radius * 0.35:
		rotation = lerp_angle(rotation, toward.angle(), clampf(delta * TURN_RATE, 0.0, 1.0))

	var dir := Vector2.ZERO
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		dir.x -= 1.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		dir.x += 1.0
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		dir.y -= 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		dir.y += 1.0
	_desired = dir.normalized()

	_tick_dash(delta)

	if _desired != Vector2.ZERO and not velocity_locked:
		energy = maxf(0.0, energy - drain_rate() * delta)

	# A flagellum only helps to the extent you're swimming the way you point.
	var align := maxf(0.0, _desired.dot(facing())) if _desired != Vector2.ZERO else 0.0
	var bulk := clampf(pow(BASE_RADIUS / radius, 0.28), 0.62, 1.0)
	var fuel := 1.0 if energy > 0.0 else exhausted_speed
	var windup := 1.0 - DASH_WINDUP_SLOW * dash_charge
	max_speed = BASE_SPEED * speed_mult * (1.0 + forward_boost * align) * bulk * fuel * windup
	accel = 1100.0 * accel_mult


func dash_cost() -> float:
	return DASH_ENERGY * dash_cost_mult


func dash_ready() -> bool:
	return dash_cooldown <= 0.0 and dash_time <= 0.0 and energy >= dash_cost() * 0.4


func _tick_dash(delta: float) -> void:
	if dash_time > 0.0:
		dash_time -= delta
		if dash_time <= 0.0:
			velocity_locked = false
			impact_power = 0.0
		return

	var held := Input.is_key_pressed(KEY_SPACE) \
		or Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT)

	if held and (charging or dash_ready()):
		charging = true
		dash_charge = minf(1.0, dash_charge + delta / DASH_CHARGE_TIME)
		membrane.stretch_dir = Vector2.RIGHT      # local frame: the cell's nose
		membrane.stretch = DASH_STRETCH * dash_charge
	elif charging:
		_release_dash()


func _release_dash() -> void:
	var power := dash_charge
	charging = false
	dash_charge = 0.0
	membrane.stretch = 0.0
	if power < DASH_MIN_CHARGE:
		return

	energy = maxf(0.0, energy - dash_cost() * power)
	dash_time = DASH_DURATION
	dash_cooldown = DASH_COOLDOWN + DASH_DURATION
	velocity_locked = true
	impact_power = DASH_IMPACT * power
	velocity = facing() * DASH_SPEED * (0.45 + 0.55 * power)
	# Snap back through the rest shape and overshoot, so it recoils like a spring.
	membrane.impulse_directional(Vector2.RIGHT, -0.55 * power)


## Energy burned per second of swimming, at the current size.
func drain_rate() -> float:
	return MOVE_DRAIN * drain_mult * pow(radius / BASE_RADIUS, SIZE_DRAIN_EXPONENT)


## How far this cell can sense, in world units.
func vision_radius() -> float:
	return BASE_VISION * vision_mult * pow(radius / BASE_RADIUS, VISION_EXPONENT)


func on_grown(eaten_radius: float) -> void:
	evolution_points += 1.0
	energy += energy_from_cell(eaten_radius) * cell_energy_mult


## 3 for the smallest drifters, climbing with size -- a fat predator is a feast.
static func energy_from_cell(eaten_radius: float) -> float:
	return CELL_ENERGY_BASE \
		+ maxf(0.0, eaten_radius - CELL_ENERGY_FREE_RADIUS) * CELL_ENERGY_PER_RADIUS


## Bigger motes carry proportionally more energy.
func energy_from_sulfur(mote_radius: float) -> float:
	return SULFUR_ENERGY * sulfur_mult * mote_energy_mult \
		* (mote_radius / Chemical.BASE_RADIUS)


## Mitochondria are what make glucose worth picking up at all.
func energy_from_glucose(mote_radius: float) -> float:
	var base := GLUCOSE_ENERGY_AEROBIC if has_mitochondria else GLUCOSE_ENERGY
	return base * mote_energy_mult * (mote_radius / Chemical.BASE_RADIUS)


## Permanent structures, applied once at the start of a run.
func apply_organelle(id: String) -> void:
	if not equipped.has(id):
		equipped.append(id)
	rig.configure(equipped)
	match id:
		"flagellum":
			forward_boost += 0.34
		"cilia":
			speed_mult *= 1.10
			accel_mult *= 1.45
			vision_mult *= 1.12
		"villi":
			villi_power = maxf(villi_power, 0.40)
		"cell_wall":
			max_integrity = maxf(max_integrity, 1.35)
			integrity = max_integrity
			breach_resist = maxf(breach_resist, 0.15)
		"mitochondria":
			has_mitochondria = true
			cell_energy_mult *= 1.40
			sulfur_mult *= 1.40
		"chloroplast":
			glucose_interval = CHLOROPLAST_INTERVAL
		"nucleus":
			dna_shield_chance = 1.0 - (1.0 - dna_shield_chance) * 0.70


func gain_energy(amount: float) -> void:
	energy += amount


## Loose lipid: patch the membrane first, and only bulk out once you're whole.
func absorb_membrane_mote() -> void:
	if integrity < max_integrity - 0.01:
		integrity = minf(max_integrity, integrity + MEMBRANE_PATCH)
	else:
		radius = minf(max_radius, radius * MEMBRANE_GROWTH)
	membrane.pulse(0.35)


## Spends a full clutch to mend a strand, never past your current maximum.
## At full DNA it stalls one short, so a virus hit can't be undone the instant
## it lands -- you have to go find one more mote.
func gain_phosphorus() -> void:
	phosphorus += 1
	if phosphorus >= phosphorus_per_repair and dna.strand_count() < max_strands:
		phosphorus -= phosphorus_per_repair
		dna.add_strand()
		membrane.pulse(0.6)
	var cap := phosphorus_per_repair
	if dna.strand_count() >= max_strands:
		cap = phosphorus_per_repair - 1
	phosphorus = mini(phosphorus, cap)


func take_mercury() -> void:
	if _mercury_grace > 0.0:
		return
	_mercury_grace = MERCURY_GRACE
	max_integrity = maxf(MIN_MAX_INTEGRITY, max_integrity - MERCURY_SCAR)
	integrity = maxf(0.0, minf(integrity, max_integrity) - MERCURY_HIT * mercury_damage_mult)
	membrane.pulse(0.8)


## A virus made contact. Returns strands remaining; zero means the run is over.
func break_strand() -> int:
	membrane.pulse(0.9)
	if randf() < dna_shield_chance:
		return dna.strand_count()   # the wrap held
	return dna.break_strand()


func strands_left() -> int:
	return dna.strand_count()


func update_extras(delta: float, motion: Vector2) -> void:
	# The body is drawn in its own rotated frame, so the rig gets local motion.
	rig.lock_heading = true
	rig.update(delta, radius, to_local_dir(motion),
		velocity.length() / maxf(max_speed, 1.0))
	# A nucleus houses the strands; without one they drift loose as before.
	dna.nucleus_center = rig.nucleus_center()
	dna.nucleus_radius = rig.nucleus_radius(radius) * 0.80


func draw_nucleus() -> void:
	rig.draw_nucleus(self, radius)


func on_recoil() -> void:
	# Bouncing off something heavier cuts the dash short.
	dash_time = minf(dash_time, 0.06)


func dna_obstacles() -> Array:
	return rig.dna_obstacles(radius)


func draw_beneath() -> void:
	rig.draw_outside(self, membrane, radius)


func draw_organelles() -> void:
	rig.draw_inside(self, radius)


func draw_extras() -> void:
	rig.draw_rim(self, membrane, radius)


func apply_upgrade(id: String) -> void:
	match id:
		"histone_wrap":
			dna_shield_chance = 0.35
		"repair_enzymes":
			phosphorus_per_repair = 3
			phosphorus = mini(phosphorus, phosphorus_per_repair)
		"extra_chromatin":
			max_strands += 1
			dna.add_strand()

		"lipid_reinforcement":
			integrity_regen_mult = 1.8
		"thick_bilayer":
			breach_resist = 0.30
		"heat_resistant_bonds":
			vent_resist = 0.60

		"mobile_efficiency":
			drain_mult = 0.75
		"sulfur_oxidase":
			sulfur_mult = 1.6
		"metabolic_reserve":
			energy += 40.0
			exhausted_speed = 0.5

		"extra_sensory":
			vision_mult = 1.35
		"chemoreception":
			magnet_range = 2.5
		"selective_uptake":
			mercury_damage_mult = 0.4
		"elastic_recoil":
			dash_cost_mult *= 0.55

		# --- flagellum ---
		"flag_power":
			forward_boost += 0.15
		"flag_burst":
			accel_mult *= 1.80
		"flag_glide":
			drain_mult *= 0.80

		# --- cilia ---
		"cilia_sweep":
			magnet_range = maxf(magnet_range, 0.1) + 2.0
		"cilia_sense":
			vision_mult *= 1.25
		"cilia_agility":
			accel_mult *= 1.50

		# --- villi ---
		"villi_barbs":
			villi_power *= 1.80
		"villi_grip":
			breach_bonus *= 1.25
		"villi_recoil":
			breach_resist = 1.0 - (1.0 - breach_resist) * 0.75

		# --- cell wall ---
		"wall_thick":
			max_integrity += 0.20
			integrity = minf(max_integrity, integrity + 0.20)
		"wall_seal":
			integrity_regen_mult *= 2.0
		"wall_nucleoid":
			dna_shield_chance = 1.0 - (1.0 - dna_shield_chance) * 0.70

		# --- mitochondria ---
		"mito_krebs":
			cell_energy_mult *= 1.50
		"mito_cristae":
			mote_energy_mult *= 1.50
		"mito_reserve":
			energy += 60.0
			exhausted_speed = maxf(exhausted_speed, 0.6)

		# --- chloroplast ---
		"chloro_stacking":
			glucose_interval = maxf(3.0, glucose_interval * 0.6)
		"chloro_fixation":
			glucose_size_mult *= 1.8
		"chloro_surplus":
			glucose_gives_phosphorus = true

		# --- nucleus ---
		"nuclear_envelope":
			dna_shield_chance = 1.0 - (1.0 - dna_shield_chance) * 0.60
		"nucleolus":
			phosphorus_per_repair = maxi(1, phosphorus_per_repair - 2)
			phosphorus = mini(phosphorus, phosphorus_per_repair)
		"chromatin_bank":
			max_strands += 2
			dna.add_strand()
			dna.add_strand()
