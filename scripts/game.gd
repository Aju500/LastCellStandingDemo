extends Node2D

## Run director: keeps a population around the player, resolves who ruptures whom,
## drives the camera and flips between the menu, a run, and the results screen.
##
## The world is endless: the arena is a region that rides along with the player,
## new life spawns just off-screen and anything that drifts past the bounds is
## despawned. Drifting biome patches redistribute what spawns where.

const PLAYER_SCENE := preload("res://scenes/player.tscn")
const ENEMY_SCENE := preload("res://scenes/enemy.tscn")
const VIRUS_SCENE := preload("res://scenes/virus.tscn")
const CHEM_SCENE := preload("res://scenes/chemical.tscn")
const STRUCTURE_SCENE := preload("res://scenes/structure.tscn")
const BOSS_SCENE := preload("res://scenes/boss_cluster.tscn")

## Population is a *density*, not a count: targets scale with how much region is
## live. Expressed per screen-sized patch (1280x720 at zoom 1).
const FOOD_PER_SCREEN := 9.0
const PREY_PER_SCREEN := 1.8
const PREDATOR_PER_SCREEN := 1.0
const VIRUS_PER_SCREEN := 0.20   # deliberately rare
const CHEM_PER_SCREEN := 1.8

const SCREEN_AREA := 1280.0 * 720.0
## Below 1.0 so zooming out grows the population sub-linearly. Without this a
## big player ends up rendering a whole region's worth of cells at once.
const DENSITY_DAMPING := 0.42
## Ceiling so a fully zoomed-out run can't melt the O(n^2) contact pass. Cells
## scale with the player now, so fewer of them still fill the screen.
const MAX_CELLS := 100

## Hard limit on how much of the screen is made of cell. A count cap can't hold
## this on its own: cells scale with the player while the camera only zooms as
## r^-0.45, so their on-screen area grows faster than linearly with your size.
## Gate on area and the count falls out of it automatically.
const MAX_COVERAGE := 0.16

## Cells this many times smaller than the player are pointless to render or
## chase, so they're culled outright and replacements are born scaled up.
const MIN_SIZE_RATIO := 15.0

## Phosphorus and glucose are the rare ones; mercury's share is set per biome.
const PHOSPHORUS_SHARE := 0.08
const GLUCOSE_SHARE := 0.025
## Rarer than either -- loose membrane is the hardest thing to find.
const MEMBRANE_SHARE := 0.012

## AI cells notice motes they happen to swim over, but never go looking, and
## leave something behind when they die.
const AI_PICKUP_CHANCE := 0.30
const AI_DROP_CHANCE := 0.20

## Thermal vents scald the membrane just for being in them.
const VENT_BURN := 0.042

## How fast a pressing cell chews through a membrane, before the size bonus.
const BREACH_RATE := 6.5
## Size-gap bonus on top, applied to the *square* of the radius ratio. A wide
## gap should feel like swallowing, not sawing; a small cell should be no threat.
const ADVANTAGE_SCALE := 0.75
const ADVANTAGE_CAP := 6.0
## How far a fully-breached victim lets its attacker sink in. An intact one
## separates at full strength; this is the floor, not a flat rate.
const EAT_SOFTNESS := 0.45
const SPAWN_PER_FRAME := 4
## Ring of world kept live beyond what you can see, for things to swim in from.
const REGION_MARGIN := 500.0

## Beyond vision everything fades into murk. A tight falloff keeps the rim
## legible as an edge rather than a vague gradient.
const FOG_FALLOFF := 1.24

## Sizes that trigger an upgrade offer. The gaps widen deliberately, but the
## first one lands early -- you start at 40, so it's a few good meals away.
const SIZE_THRESHOLDS := [60.0, 87.0, 124.0, 175.0, 239.0, 320.0, 420.0, 540.0, 690.0]

## Elites ramp in on whichever comes first: surviving a while, or getting big.
const ELITE_BASE := 0.04
const ELITE_PEAK := 0.46
const ELITE_TIME := 240.0
const ELITE_SIZE := 240.0
const BURSTER_SHARE := 0.12          # of the elite roll
const BURSTER_MIN_PLAYER := 70.0     # none at all until you've grown past this
const DASHER_SHARE := 0.22           # of the elite roll
const DASHER_MAX_SIZE := 0.80        # never bigger than this much of the player

## Landmarks are rare -- roughly one per ten screens of live region.
const STRUCTURE_PER_SCREEN := 0.10
## Elites cluster around thermal vents.
const VENT_ELITE_RANGE := 620.0
const VENT_ELITE_BONUS := 0.35

const WHIRLPOOL_PULL := 210.0
const WHIRLPOOL_SWIRL := 300.0
const WHIRLPOOL_GRIND := 0.075       # integrity per second inside one
const SPAWNER_CONTACT_DAMAGE := 0.35   # player leaning on it; villi/dash add more

## Ramming something bigger than you is a bad idea: the hit lands soft and you
## bounce off it bruised.
const IMPACT_MIN_SCALE := 0.22
const RECOIL_SIZE_MARGIN := 1.10       # how much bigger before you get hurt
const RECOIL_FRACTION := 0.85          # of your own impact, turned back on you
const RECOIL_BOUNCE := 0.55

## The Cluster shows up three minutes in.
const BOSS_TIME := 180.0
## Nitro-crystals are the rarest landmark by a wide margin.
const CRYSTAL_SHARE := 0.10

enum State { MENU, PLAYING, UPGRADING, OVER, PAUSED }

@onready var background: Background = $Background
@onready var world: Node2D = $World
@onready var arena: Arena = $World/Arena
@onready var camera: Camera2D = $Camera2D
@onready var vision: VisionOverlay = $Vision
@onready var hud: Hud = $UI/HUD
@onready var menu: EvolutionMenu = $UI/Menu
@onready var upgrade_screen: UpgradeScreen = $UI/Upgrade
@onready var game_over: GameOverScreen = $UI/GameOver
@onready var pause_screen: PauseScreen = $UI/Pause
@onready var debug_overlay: DebugOverlay = $UI/Debug
@onready var fade: FadeOverlay = $UI/Fade

var state := State.MENU
var player: PlayerCell = null
var cells: Array = []
var viruses: Array = []
var motes: Array = []
var structures: Array = []
var biome := BiomeField.new()

var _cam_zoom := 1.0
var _screens := 1.0
var _base_screens := 0.0
var _transitioning := false
var _death_reason := "ABSORBED"
var _run_time := 0.0
var _next_threshold := 0
var _taken_upgrades := {}
var _glucose_timer := 0.0
var save := SaveGame.blank()

var boss: BossCluster = null
var _boss_spawned := false
var quest := {}
var quest_progress := 0
var run_nitrogen := 0


func _ready() -> void:
	save = SaveGame.load_data()
	menu.configure(save)
	menu.start_requested.connect(_begin)
	menu.data_changed.connect(_persist)
	game_over.restart_pressed.connect(_begin)
	game_over.menu_pressed.connect(_show_menu)
	upgrade_screen.chosen.connect(_on_upgrade_chosen)
	hud.pause_pressed.connect(_pause_run)
	pause_screen.resumed.connect(_resume_run)
	pause_screen.quit_run.connect(func() -> void:
		_resume_run()
		if is_instance_valid(player):
			player.alive = false
			_death_reason = "WITHDREW")
	debug_overlay.director = self
	camera.make_current()
	_show_menu()


## Camera and fog track on the render frame, not the physics tick. Position
## smoothing is off for the same reason: anything that moves the camera on a
## different clock from the cell slides it around and reads as blur. Following
## it here -- after the player's own _physics_process has run -- pins the cell
## to screen centre exactly.
func _process(_delta: float) -> void:
	if state != State.PLAYING or not is_instance_valid(player):
		return
	camera.position = player.global_position
	_update_vision()


func _persist() -> void:
	save = menu.data
	SaveGame.save_data(save)


func _show_menu() -> void:
	state = State.MENU
	hud.visible = false
	game_over.dismiss()
	upgrade_screen.dismiss()
	background.clear_tint()
	menu.configure(save)
	menu.visible = true
	for group in [cells, viruses, motes, structures]:
		for n in group:
			if is_instance_valid(n):
				n.queue_free()
	cells.clear()
	viruses.clear()
	motes.clear()
	structures.clear()
	player = null
	_reset_vision()


# ---------------------------------------------------------------- run control

func _begin() -> void:
	if _transitioning:
		return
	_transitioning = true
	await fade.cover()
	menu.visible = false
	game_over.dismiss()
	_start_run()
	await fade.reveal()
	_transitioning = false


func _start_run() -> void:
	for group in [cells, viruses, motes, structures]:
		for n in group:
			if is_instance_valid(n):
				n.queue_free()
	cells.clear()
	viruses.clear()
	motes.clear()
	structures.clear()

	player = PLAYER_SCENE.instantiate() as PlayerCell
	player.global_position = Vector2.ZERO
	world.add_child(player)
	cells.append(player)
	for id in save.equipped:
		player.apply_organelle(id)
	_glucose_timer = player.glucose_interval

	_cam_zoom = 1.0
	_base_screens = 0.0
	_death_reason = "ABSORBED"
	_run_time = 0.0
	_next_threshold = 0
	_taken_upgrades = {}
	_boss_spawned = false
	run_nitrogen = 0
	if is_instance_valid(boss):
		boss.queue_free()
	boss = null
	pause_screen.dismiss()
	_load_quest()
	world.process_mode = Node.PROCESS_MODE_INHERIT
	upgrade_screen.dismiss()
	camera.zoom = Vector2.ONE
	camera.position = Vector2.ZERO
	camera.reset_smoothing()
	arena.set_region(Vector2.ZERO, arena.half_extents)
	biome.reset(Vector2.ZERO)
	background.clear_tint()

	_update_region()
	for i in _target_for(FOOD_PER_SCREEN):
		_spawn_cell(EnemyCell.Role.DRIFTER, true)
	for i in _target_for(PREY_PER_SCREEN):
		_spawn_cell(EnemyCell.Role.PREY, true)
	for i in _target_for(PREDATOR_PER_SCREEN):
		_spawn_cell(EnemyCell.Role.PREDATOR, true)
	for i in _target_for(VIRUS_PER_SCREEN):
		_spawn_virus(true)
	for i in _target_for(CHEM_PER_SCREEN):
		_spawn_chem(true)
	for i in _target_for(STRUCTURE_PER_SCREEN):
		_spawn_structure(true)

	hud.visible = true
	state = State.PLAYING


func _end_run(title: String) -> void:
	state = State.OVER
	hud.visible = false
	background.clear_tint()
	upgrade_screen.dismiss()
	pause_screen.dismiss()
	world.process_mode = Node.PROCESS_MODE_INHERIT
	if is_instance_valid(boss):
		boss.queue_free()
	boss = null

	# Cut every AI reference to the shared list before the player is freed.
	for c in cells:
		if c is EnemyCell:
			(c as EnemyCell).director = null
	for v in viruses:
		if is_instance_valid(v):
			v.director = null

	var earned := int(player.evolution_points)
	save.points += float(earned)
	save.nitrogen = int(save.nitrogen) + run_nitrogen
	save.runs = int(save.runs) + 1
	save.best_size = maxi(int(save.best_size), int(player.radius))
	save.quest_progress = quest_progress
	SaveGame.save_data(save)

	# The points fly off the cell's last position on screen.
	var from := get_viewport().get_canvas_transform() * player.global_position
	game_over.show_result(earned, title, from)

	player.begin_death(true)
	player = null
	cells = []
	_reset_vision()


# ---------------------------------------------------------------- spawning

func _spawn_cell(role: int, anywhere: bool) -> bool:
	var pos := _spawn_pos(anywhere, BiomeField.Category.CELL)
	if pos == Vector2.INF:
		return false

	var pr := player.radius if player != null else PlayerCell.BASE_RADIUS
	var r := 12.0
	match role:
		EnemyCell.Role.DRIFTER:
			# Plankton scales with you, so it never falls under the cull ratio.
			r = randf_range(maxf(8.0, pr * 0.12), maxf(15.0, pr * 0.30))
		EnemyCell.Role.PREY:
			r = pr * randf_range(0.35, 0.86)
		EnemyCell.Role.PREDATOR:
			r = pr * randf_range(1.18, 2.1)
	r = clampf(r * biome.size_bias(biome.kind_at(pos)), 7.0, 300.0)

	# Elite traits. Villi and flagella stack; bursters and dashers are their own.
	# Bursters are the harshest surprise, so they're rare and hold off until
	# you've actually grown a bit. Thermal vents breed elites.
	var chance := elite_chance()
	if _near_vent(pos):
		chance = minf(1.0, chance + VENT_ELITE_BONUS)
	var grown: bool = player != null and player.radius > BURSTER_MIN_PLAYER
	var burster := grown and role != EnemyCell.Role.PREDATOR \
		and randf() < chance * BURSTER_SHARE
	var dasher := false
	var villi := false
	var flagella := false
	if burster:
		r = minf(r, player.radius * 0.42 if player != null else 18.0)
	else:
		dasher = role != EnemyCell.Role.DRIFTER and randf() < chance * DASHER_SHARE
		if dasher and player != null:
			# A lunging spike-ball has to be small enough to be a threat you
			# answer rather than simply run from.
			r = minf(r, player.radius * DASHER_MAX_SIZE)
		villi = not dasher and role != EnemyCell.Role.DRIFTER and randf() < chance
		flagella = randf() < chance * 0.85

	var e := ENEMY_SCENE.instantiate() as EnemyCell
	e.configure(r, role, PlayerCell.BASE_SPEED, _cam_zoom, villi, flagella,
		burster, dasher)
	e.director = self
	e.global_position = pos
	world.add_child(e)
	cells.append(e)
	return true


## The Cluster arrives once, on the clock, just off the edge of your senses.
func _tick_boss() -> void:
	if is_instance_valid(boss):
		if boss.finished():
			var was_alive := not boss.released
			boss.release()
			if was_alive:
				run_nitrogen += 2
				note(Objectives.Kind.KILL_BOSS)
			boss.queue_free()
			boss = null
		return
	if _boss_spawned or _run_time < BOSS_TIME:
		return
	_boss_spawned = true
	spawn_boss()


func spawn_boss() -> void:
	if is_instance_valid(boss) or player == null:
		return
	var at := player.global_position \
		+ Vector2(vision_radius() * 1.3, 0.0).rotated(randf() * TAU)
	var b := BOSS_SCENE.instantiate() as BossCluster
	b.director = self
	world.add_child(b)
	b.build(at, player.radius, PlayerCell.BASE_SPEED, ENEMY_SCENE, _cam_zoom)
	for m in b.members():
		world.add_child(m)
		cells.append(m)
	boss = b


## Ramps from 4% to ~46% on whichever of time-survived or size climbs first.
func elite_chance() -> float:
	var by_time := clampf(_run_time / ELITE_TIME, 0.0, 1.0)
	var by_size := 0.0
	if player != null:
		by_size = clampf((player.radius - PlayerCell.BASE_RADIUS) / ELITE_SIZE, 0.0, 1.0)
	return ELITE_BASE + (ELITE_PEAK - ELITE_BASE) * maxf(by_time, by_size)


func _spawn_virus(anywhere: bool) -> bool:
	var pos := _spawn_pos(anywhere, BiomeField.Category.VIRUS)
	if pos == Vector2.INF:
		return false
	_make_virus(pos)
	return true


func _make_virus(at: Vector2, force_variant := -1) -> Virus:
	var v := VIRUS_SCENE.instantiate() as Virus
	v.configure(PlayerCell.BASE_SPEED)
	if force_variant >= 0:
		v.variant = force_variant
	elif randf() < Virus.CLINGER_SHARE:
		v.variant = Virus.Variant.CLINGER
	v.director = self
	v.global_position = at
	world.add_child(v)
	viruses.append(v)
	return v


func _near_vent(point: Vector2) -> bool:
	for s in structures:
		if s.kind == Structure.Kind.VENT \
				and point.distance_squared_to(s.global_position) \
					< VENT_ELITE_RANGE * VENT_ELITE_RANGE:
			return true
	return false


func _spawn_structure(anywhere: bool) -> bool:
	var pos := _spawn_pos(anywhere, BiomeField.Category.CELL)
	if pos == Vector2.INF:
		return false

	# Which landmark belongs here is decided by the water it lands in.
	var kind := Structure.Kind.CARCASS
	if randf() < CRYSTAL_SHARE:
		# Nitro-crystals grow anywhere, and almost nowhere.
		kind = Structure.Kind.CRYSTAL
	else:
		match biome.kind_at(pos):
			BiomeField.Kind.VENT:
				kind = Structure.Kind.VENT
			BiomeField.Kind.TOXIC:
				kind = Structure.Kind.SPAWNER
			BiomeField.Kind.DEAD:
				kind = Structure.Kind.WHIRLPOOL
			_:
				# Open water only ever grows carcasses, and not often.
				if randf() > 0.45:
					return false

	var growth := 1.0
	if player != null:
		growth = pow(player.radius / PlayerCell.BASE_RADIUS, 0.7)
	var s := STRUCTURE_SCENE.instantiate() as Structure
	s.configure(kind, float(Structure.BASE_RADIUS[kind]) * growth)
	s.global_position = pos
	world.add_child(s)
	structures.append(s)
	return true


func _spawn_chem(anywhere: bool) -> bool:
	var pos := _spawn_pos(anywhere, BiomeField.Category.CHEM)
	if pos == Vector2.INF:
		return false
	var c := CHEM_SCENE.instantiate() as Chemical
	c.kind = _chem_kind_at(pos)
	c.set_world_radius(_chem_radius())
	c.global_position = pos
	world.add_child(c)
	motes.append(c)
	return true


func _chem_kind_at(point: Vector2) -> int:
	var roll := randf()
	if roll < MEMBRANE_SHARE:
		return Chemical.Kind.MEMBRANE
	if roll < MEMBRANE_SHARE + GLUCOSE_SHARE:
		return Chemical.Kind.GLUCOSE
	if roll < MEMBRANE_SHARE + GLUCOSE_SHARE + PHOSPHORUS_SHARE:
		return Chemical.Kind.PHOSPHORUS
	var mercury: float = biome.mercury_share(biome.kind_at(point))
	if roll < MEMBRANE_SHARE + GLUCOSE_SHARE + PHOSPHORUS_SHARE + mercury:
		return Chemical.Kind.MERCURY
	return Chemical.Kind.SULFUR


func _chem_radius() -> float:
	var pr := player.radius if player != null else PlayerCell.BASE_RADIUS
	return Chemical.radius_for(pr, PlayerCell.BASE_RADIUS)


## Inside the rolling bounds; when not `anywhere`, guaranteed off-screen so
## nothing is seen popping in. Biome richness is applied as rejection sampling,
## which is what actually makes dead water feel dead. Returns Vector2.INF when
## the local biome declined the spawn.
func _spawn_pos(anywhere: bool, category: int) -> Vector2:
	var origin := player.global_position if player != null else Vector2.ZERO
	var bounds := arena.bounds()
	var clearance := (player.radius if player != null else 40.0) * 5.0
	# Beyond the fog is what actually hides a spawn -- and it's a smaller bar
	# than "off-screen" whenever the fog is tighter than the viewport.
	var hidden := vision_radius() * FOG_FALLOFF + 60.0

	for attempt in 30:
		var p := Vector2(
			randf_range(bounds.position.x, bounds.end.x),
			randf_range(bounds.position.y, bounds.end.y))
		var away := (p - origin).length()
		if anywhere:
			if away <= clearance:
				continue
		elif away <= hidden:
			continue
		if randf() > biome.spawn_weight(biome.kind_at(p), category) / BiomeField.MAX_WEIGHT:
			continue
		return p
	return Vector2.INF


# ---------------------------------------------------------------- simulation

func _physics_process(delta: float) -> void:
	if state != State.PLAYING:
		return

	_run_time += delta
	# One pass: keep the living, and roll a drop for whatever just died -- this
	# is the single place every death path converges.
	var survivors := []
	for c in cells:
		if not is_instance_valid(c):
			continue
		if c.alive:
			survivors.append(c)
		elif c != player and not c.drop_rolled:
			c.drop_rolled = true
			_maybe_drop(c.global_position)
	cells = survivors
	viruses = viruses.filter(func(v): return is_instance_valid(v) and not v.dying)
	motes = motes.filter(func(m): return is_instance_valid(m) and not m.taken)
	structures = structures.filter(func(s): return is_instance_valid(s) and not s.dying)

	_update_region()
	biome.update(delta, player.global_position)
	_cull()
	_resolve_contacts(delta)
	_resolve_viruses()
	_trigger_bursters()
	_collect_chemicals(delta)
	_ai_forage()
	_grow_glucose(delta)
	_run_structures(delta)
	_apply_biome(delta)
	_despawn_far()
	_tick_boss()
	_top_up()
	_update_camera(delta)

	hud.set_readout(int(player.radius), int(player.evolution_points),
		player.energy, player.strands_left(), _run_time)
	hud.set_quest(quest.get("text", ""), quest_progress, int(quest.get("target", 1)))
	hud.set_boss(is_instance_valid(boss) and not boss.finished(),
		boss.health() if is_instance_valid(boss) else 0.0)
	var dash_state := "DASH  ready"
	if player.dash_time > 0.0:
		dash_state = "DASH  !"
	elif player.charging:
		dash_state = "DASH  charging %d%%" % int(round(player.dash_charge * 100.0))
	elif not player.dash_ready():
		dash_state = "DASH  --"
	hud.set_vitals(player.integrity, player.max_integrity, player.phosphorus,
		player.phosphorus_per_repair, player.drain_rate(), dash_state)

	if player.integrity <= 0.0 and player.alive:
		player.alive = false
		_death_reason = "MEMBRANE RUPTURED"

	if not player.alive:
		_end_run(_death_reason)
		return

	_check_threshold()


# ---------------------------------------------------------------- upgrades

func _check_threshold() -> void:
	if _next_threshold >= SIZE_THRESHOLDS.size():
		return
	if player.radius < SIZE_THRESHOLDS[_next_threshold]:
		return
	_next_threshold += 1
	var offer := Upgrades.draw_offer(_taken_upgrades, player.equipped)
	if offer.is_empty():
		return
	state = State.UPGRADING
	world.process_mode = Node.PROCESS_MODE_DISABLED
	upgrade_screen.present(offer)


func _pause_run() -> void:
	if state != State.PLAYING:
		return
	state = State.PAUSED
	world.process_mode = Node.PROCESS_MODE_DISABLED
	pause_screen.show_paused(quest, quest_progress, run_nitrogen, _run_time)


func _resume_run() -> void:
	if state != State.PAUSED:
		return
	pause_screen.dismiss()
	world.process_mode = Node.PROCESS_MODE_INHERIT
	state = State.PLAYING


# ---------------------------------------------------------------- objectives

func _load_quest() -> void:
	quest = Objectives.make(int(save.quest_index))
	quest_progress = int(save.quest_progress)


## Called whenever something happens that a quest might care about.
func note(event: int, amount := 1, chem := -1) -> void:
	if quest.is_empty() or state != State.PLAYING:
		return
	if not Objectives.counts(quest, event, chem):
		return
	quest_progress += amount
	if quest_progress < int(quest.target):
		return
	# Completed: pay out, bank it, and roll the next one.
	run_nitrogen += int(quest.nitrogen)
	if is_instance_valid(player):
		player.evolution_points += float(quest.points)
	save.quest_index = int(save.quest_index) + 1
	save.quest_progress = 0
	SaveGame.save_data(save)
	_load_quest()


func _on_upgrade_chosen(id: String) -> void:
	if state != State.UPGRADING:
		return
	_taken_upgrades[id] = true
	if player != null:
		player.apply_upgrade(id)
	upgrade_screen.dismiss()
	world.process_mode = Node.PROCESS_MODE_INHERIT
	state = State.PLAYING


# ---------------------------------------------------------------- vision

func vision_radius() -> float:
	return player.vision_radius() if player != null else PlayerCell.BASE_VISION


## No cell, no fog -- the menu and results screen shouldn't be murked over.
func _reset_vision() -> void:
	vision.set_vision(Vector2(0.5, 0.5), 100000.0, 200000.0, background.fog_color())


## Screen-space fog centred on the cell, tinted to the water it's swimming in.
func _update_vision() -> void:
	var screen := get_viewport().get_canvas_transform() * player.global_position
	var vp := get_viewport_rect().size
	var inner := vision_radius() * _cam_zoom
	vision.set_vision(screen / vp, inner, inner * FOG_FALLOFF, background.fog_color())


func _view_half() -> Vector2:
	return get_viewport_rect().size * 0.5 / _cam_zoom


## Keep the region centred on the player and sized to what can actually be
## perceived -- the smaller of the fog disc and the viewport -- plus a ring to
## spawn into. Sizing it off the viewport alone meant that at small sizes, where
## the fog is far tighter than the screen, we simulated a whole screen's worth
## of world to display a small disc: ~85 cells to show 6, which cost more frame
## time than the physics tick had.
func _update_region() -> void:
	var view_half := _view_half()
	var sight := vision_radius() * FOG_FALLOFF
	var half := Vector2(
		minf(view_half.x, sight) + REGION_MARGIN,
		minf(view_half.y, sight) + REGION_MARGIN)
	arena.set_region(player.global_position, Vector2(
		maxf(arena.half_extents.x, half.x),
		maxf(arena.half_extents.y, half.y)))
	var b := arena.bounds()
	_screens = (b.size.x * b.size.y) / SCREEN_AREA
	if _base_screens <= 0.0:
		_base_screens = _screens


## Damped so a 4x wider region carries roughly 2x the life, not 4x.
func _target_for(per_screen: float) -> int:
	var damped := _base_screens * pow(_screens / maxf(_base_screens, 0.001), DENSITY_DAMPING)
	return maxi(1, int(round(per_screen * damped)))


## Hidden cells skip membrane simulation and _draw entirely; they keep swimming.
## Anything past the fog's outer edge is invisible anyway, so vision does most
## of the culling now -- the view rect only matters when zoomed right out.
func _cull() -> void:
	var half := _view_half()
	var view := Rect2(camera.get_screen_center_position() - half, half * 2.0).grow(140.0)
	var focus := player.global_position
	var sight := vision_radius() * FOG_FALLOFF

	for c: Cell in cells:
		var reach := sight + c.radius
		c.visible = focus.distance_squared_to(c.global_position) < reach * reach \
			and view.grow(c.radius).has_point(c.global_position)
	var sight2 := sight * sight
	for v in viruses:
		v.visible = focus.distance_squared_to(v.global_position) < sight2 \
			and view.has_point(v.global_position)
	for m in motes:
		m.visible = focus.distance_squared_to(m.global_position) < sight2 \
			and view.has_point(m.global_position)
	for s: Structure in structures:
		var span := sight + s.radius
		s.visible = focus.distance_squared_to(s.global_position) < span * span \
			and view.grow(s.radius).has_point(s.global_position)


func _resolve_contacts(delta: float) -> void:
	# Positions and radii are lifted into packed arrays first. The inner loop
	# runs once per *pair*, and reading global_position/radius off the node each
	# time made property lookups the dominant cost of the whole frame. Nodes are
	# only touched for pairs that actually overlap, and the cache is written back
	# whenever one gets moved.
	var count := cells.size()
	var pos := PackedVector2Array()
	var rad := PackedFloat32Array()
	pos.resize(count)
	rad.resize(count)
	for i in count:
		var c: Cell = cells[i]
		pos[i] = c.global_position
		rad[i] = c.radius

	for i in count:
		var a: Cell = cells[i]
		if not a.alive:
			continue
		for j in range(i + 1, count):
			# Squared compare first -- almost every pair fails here, and this
			# skips both the sqrt and any node access for all of them.
			var delta_pos := pos[j] - pos[i]
			var reach := rad[i] + rad[j]
			var d2 := delta_pos.length_squared()
			if d2 > reach * reach or d2 < 0.000001:
				continue
			var b: Cell = cells[j]
			if not b.alive:
				continue
			# Parts of the same organism don't fight each other -- the shell
			# sits hard against the core, and its villi would kill it.
			if a.squad != null and a.squad == b.squad:
				continue
			var dist := sqrt(d2)
			var pen := reach - dist

			# Membranes always collide. A pair sinks in only as far as the weaker
			# one has actually been breached: intact cells push back at full
			# strength. Applying EAT_SOFTNESS unconditionally let a bigger cell
			# slide clean through anything it hadn't finished breaching.
			var n := delta_pos / dist
			var ma := a.radius * a.radius
			var mb := b.radius * b.radius
			var total := ma + mb
			var weakest := minf(a.integrity, b.integrity)
			var soft: float = EAT_SOFTNESS \
				+ (1.0 - EAT_SOFTNESS) * clampf(weakest, 0.0, 1.0)
			a.global_position -= n * pen * (mb / total) * soft
			b.global_position += n * pen * (ma / total) * soft
			pos[i] = a.global_position
			pos[j] = b.global_position
			a.membrane.poke(a.to_local_dir(n), 0.16)
			b.membrane.poke(b.to_local_dir(-n), 0.16)
			_squish_clingers(a, n)
			_squish_clingers(b, -n)

			# Villi gouge whoever they're touching regardless of who is bigger,
			# so a small spiky cell is still worth avoiding.
			# Both cells work on each other. Size advantage is quadratic, so
			# something much smaller is harmless while a peer is a real fight --
			# and a dash or a set of villi can wear down something bigger than
			# you until it's edible.
			#
			# A boss part can only be hurt by the player. Ambient wildlife would
			# otherwise shred the Cluster's core in under a second, since a
			# grown predator dwarfs it.
			if b.squad == null or a == player:
				_apply_villi(a, b, delta)
				_apply_impact(a, b, -n, delta)
				_breach(a, b, pen, delta)
			if a.squad == null or b == player:
				_apply_villi(b, a, delta)
				_apply_impact(b, a, n, delta)
				_breach(b, a, pen, delta)

			# Whatever ruptured gets eaten by the other, whatever the sizes.
			var eaten: Cell = null
			var eater: Cell = null
			if b.integrity <= 0.0:
				eaten = b
				eater = a
			elif a.integrity <= 0.0:
				eaten = a
				eater = b
			if eaten != null:
				eater.absorb(eaten)
				rad[i] = a.radius
				rad[j] = b.radius
				if eater == player:
					player.evolution_points += eaten.radius * 0.6
					_note_kill(eaten)
				eaten.begin_death()
				if eaten == player:
					return
				if not a.alive:
					break


## Works for the player's own villi organelle as well as elite enemies.
func _apply_villi(attacker: Cell, victim: Cell, delta: float) -> void:
	if attacker.villi_power <= 0.0:
		return
	victim.integrity -= attacker.villi_power * delta * (1.0 - victim.breach_resist)
	victim.breached_this_frame = true


## A dash slamming into something. Ramming a cell heavier than you barely marks
## it and hurts you instead -- `push_dir` points away from the victim, so the
## attacker bounces off it.
func _apply_impact(attacker: Cell, victim: Cell, push_dir: Vector2, delta: float) -> void:
	if attacker.impact_power <= 0.0:
		return
	var ratio := attacker.radius / maxf(victim.radius, 0.001)
	var landed := clampf(ratio, IMPACT_MIN_SCALE, 1.0)
	victim.integrity -= attacker.impact_power * landed * delta \
		* (1.0 - victim.breach_resist)
	victim.breached_this_frame = true

	if ratio >= 1.0 / RECOIL_SIZE_MARGIN:
		return
	attacker.integrity -= attacker.impact_power * RECOIL_FRACTION * delta \
		* (1.0 - attacker.breach_resist)
	attacker.breached_this_frame = true
	attacker.velocity = push_dir * attacker.velocity.length() * RECOIL_BOUNCE
	attacker.membrane.poke(attacker.to_local_dir(-push_dir), 0.3)
	attacker.on_recoil()


## One cell chewing on another. Squaring the size ratio is what keeps plankton
## harmless while making a same-size scrap genuinely dangerous.
func _breach(attacker: Cell, victim: Cell, pen: float, delta: float) -> void:
	var ratio := attacker.radius / maxf(victim.radius, 0.001)
	var advantage := clampf(ratio * ratio * ADVANTAGE_SCALE, 0.0, ADVANTAGE_CAP)
	if advantage <= 0.0001:
		return
	var depth := clampf(pen / (victim.radius * 2.0), 0.0, 1.0)
	victim.integrity -= depth * BREACH_RATE * advantage * delta \
		* attacker.breach_bonus * (1.0 - victim.breach_resist)
	victim.breached_this_frame = true


## Bursters pop the moment you can see them, seeding viruses in your face.
func _trigger_bursters() -> void:
	var sight := vision_radius()
	for c: Cell in cells:
		if not (c is EnemyCell):
			continue
		var e := c as EnemyCell
		if not e.is_burster or e.burst_spent or not e.alive:
			continue
		if player.global_position.distance_squared_to(e.global_position) > sight * sight:
			continue
		e.burst_spent = true
		for i in randi_range(2, 3):
			var v := VIRUS_SCENE.instantiate() as Virus
			v.configure(PlayerCell.BASE_SPEED)
			v.director = self
			v.global_position = e.global_position \
				+ Vector2(e.radius * 1.2, 0.0).rotated(randf() * TAU)
			world.add_child(v)
			viruses.append(v)
		e.begin_death(true)


func _resolve_viruses() -> void:
	for v in viruses:
		if v.dying or v.host != null:
			continue
		for c: Cell in cells:
			if not c.alive:
				continue
			if v.global_position.distance_to(c.global_position) > c.radius + Virus.RADIUS * 0.4:
				continue
			if v.variant == Virus.Variant.CLINGER:
				# Doesn't spend itself -- it latches on and starts chewing.
				v.attach(c, v.global_position)
				break
			v.begin_death()
			if c == player:
				if player.break_strand() <= 0:
					player.alive = false
					_death_reason = "DNA DESTROYED"
			else:
				c.begin_death(true)
			break


## Anything latched onto a cell that gets pressed against another cell on the
## same side gets crushed. `n` points away from the host at the contact.
func _squish_clingers(host: Cell, n: Vector2) -> void:
	for v in viruses:
		if v.dying or v.host != host:
			continue
		var at := Vector2(cos(v.host_angle + host.rotation), sin(v.host_angle + host.rotation))
		if at.dot(n) > 0.55:
			v.begin_death()


func _collect_chemicals(delta: float) -> void:
	var want := _chem_radius()
	var pull := player.radius * player.magnet_range   # 0 without chemoreception
	for m: Chemical in motes:
		if m.taken:
			continue
		m.set_world_radius(want)   # keep every mote sized to the current player
		var to_player := player.global_position - m.global_position
		var dist := to_player.length()

		if pull > 0.0 and dist < pull and dist > 0.01:
			var strength := 1.0 - dist / pull
			m.global_position += to_player / dist * (260.0 * strength * delta)

		if dist > player.radius + m.radius:
			continue
		m.collect()
		match m.kind:
			Chemical.Kind.SULFUR:
				player.gain_energy(player.energy_from_sulfur(m.radius))
			Chemical.Kind.PHOSPHORUS:
				player.gain_phosphorus()
			Chemical.Kind.MERCURY:
				player.take_mercury()
			Chemical.Kind.GLUCOSE:
				player.gain_energy(player.energy_from_glucose(m.radius))
				if player.glucose_gives_phosphorus:
					player.gain_phosphorus()
			Chemical.Kind.MEMBRANE:
				player.absorb_membrane_mote()
			Chemical.Kind.NITROGEN:
				run_nitrogen += 1
		note(Objectives.Kind.COLLECT_CHEM, 1, m.kind)


## AI cells don't hunt motes, but they'll take one they happen to swim over --
## one roll per mote, latched, so they can't re-roll their way through the field.
func _ai_forage() -> void:
	for m: Chemical in motes:
		if m.taken:
			continue
		for c: Cell in cells:
			if c == player or not c.alive:
				continue
			var reach := c.radius + m.radius
			if c.global_position.distance_squared_to(m.global_position) > reach * reach:
				continue
			if not m.ai_rolled:
				m.ai_rolled = true
				m.ai_takes = randf() < AI_PICKUP_CHANCE
			if not m.ai_takes:
				break
			m.collect()
			match m.kind:
				Chemical.Kind.MERCURY:
					c.integrity -= 0.20
					c.breached_this_frame = true
				Chemical.Kind.MEMBRANE:
					c.integrity = minf(c.max_integrity, c.integrity + 0.15)
			break


## Credit a kill against whichever objective cares about it.
func _note_kill(eaten: Cell) -> void:
	note(Objectives.Kind.CONSUME_CELLS)
	if eaten.radius > player.radius:
		note(Objectives.Kind.CONSUME_PREDATORS)
	if eaten is EnemyCell:
		var e := eaten as EnemyCell
		if e.has_villi or e.has_flagella or e.is_burster or e.is_dasher:
			note(Objectives.Kind.CONSUME_ELITES)


## Corpses leave something behind now and then.
func _maybe_drop(at: Vector2) -> void:
	if randf() > AI_DROP_CHANCE:
		return
	var c := CHEM_SCENE.instantiate() as Chemical
	c.kind = _chem_kind_at(at)
	c.set_world_radius(_chem_radius())
	c.global_position = at + Vector2(randf_range(0.0, 18.0), 0.0).rotated(randf() * TAU)
	world.add_child(c)
	motes.append(c)


## A chloroplast fixes carbon as you swim, budding a glucose mote beside you.
func _grow_glucose(delta: float) -> void:
	if player.glucose_interval <= 0.0:
		return
	_glucose_timer -= delta
	if _glucose_timer > 0.0:
		return
	_glucose_timer = player.glucose_interval

	var c := CHEM_SCENE.instantiate() as Chemical
	c.kind = Chemical.Kind.GLUCOSE
	c.size_mult = player.glucose_size_mult
	c.set_world_radius(_chem_radius())
	c.global_position = player.global_position \
		+ Vector2(player.radius * 1.6, 0.0).rotated(randf() * TAU)
	world.add_child(c)
	motes.append(c)


## Landmarks: vents and carcasses leak chemicals, spawners pump out viruses and
## take a beating, whirlpools drag everything in and grind it down.
func _run_structures(delta: float) -> void:
	for s: Structure in structures:
		match s.kind:
			Structure.Kind.VENT:
				if s.ready_to_emit(delta):
					_emit_from(s, [Chemical.Kind.SULFUR, Chemical.Kind.SULFUR,
						Chemical.Kind.PHOSPHORUS, Chemical.Kind.MERCURY])
			Structure.Kind.CARCASS:
				# A burst cell sheds its own membrane along with everything else.
				if s.ready_to_emit(delta):
					_emit_from(s, [Chemical.Kind.GLUCOSE, Chemical.Kind.SULFUR,
						Chemical.Kind.SULFUR, Chemical.Kind.PHOSPHORUS,
						Chemical.Kind.MEMBRANE])
			Structure.Kind.SPAWNER:
				if s.ready_to_emit(delta):
					_make_virus(s.global_position
						+ Vector2(s.radius * 1.2, 0.0).rotated(randf() * TAU))
				_grind_spawner(s, delta)
			Structure.Kind.WHIRLPOOL:
				_churn(s, delta)
			Structure.Kind.CRYSTAL:
				_crack_crystal(s, delta)


## Crystals have to be broken open, and they cut you while you do it.
func _crack_crystal(s: Structure, delta: float) -> void:
	if player == null:
		return
	var reach := s.radius + player.radius
	if player.global_position.distance_squared_to(s.global_position) > reach * reach:
		return
	player.integrity -= Structure.CRYSTAL_BITE * delta
	player.breached_this_frame = true
	s.take_damage((1.0 + player.villi_power + player.impact_power * 2.0) * delta)
	if s.dying:
		var mote := CHEM_SCENE.instantiate() as Chemical
		mote.kind = Chemical.Kind.NITROGEN
		mote.set_world_radius(_chem_radius() * 1.3)
		mote.global_position = s.global_position
		world.add_child(mote)
		motes.append(mote)
		note(Objectives.Kind.BREAK_STRUCTURES)


func _emit_from(s: Structure, kinds: Array) -> void:
	var c := CHEM_SCENE.instantiate() as Chemical
	c.kind = kinds[randi() % kinds.size()]
	c.set_world_radius(_chem_radius())
	c.global_position = s.global_position \
		+ Vector2(randf_range(s.radius * 0.4, s.radius * 1.15), 0.0).rotated(randf() * TAU)
	world.add_child(c)
	motes.append(c)


## Attacking a spawner takes intent: the player leaning on it, or anything with
## spines or a dash behind it. Plain AI cells drifting past do nothing -- letting
## ambient traffic demolish them meant they never survived long enough to matter.
func _grind_spawner(s: Structure, delta: float) -> void:
	for c: Cell in cells:
		var reach := s.radius + c.radius
		if c.global_position.distance_squared_to(s.global_position) > reach * reach:
			continue
		var bite := c.villi_power + c.impact_power * 2.0
		if c == player:
			bite += SPAWNER_CONTACT_DAMAGE
		if bite > 0.0:
			s.take_damage(bite * delta)
			if s.dying and c == player:
				note(Objectives.Kind.BREAK_STRUCTURES)
		# Shove them back out so they can't simply park inside it.
		var away := (c.global_position - s.global_position)
		if away.length() > 0.01:
			c.global_position = s.global_position + away.normalized() * reach


## Drags cells inward and spins them round. A dash breaks the grip; smaller
## cells are held far harder, so plankton just circles the drain.
func _churn(s: Structure, delta: float) -> void:
	for c: Cell in cells:
		var away := s.global_position - c.global_position
		var d := away.length()
		if d > s.radius or d < 0.001:
			continue
		var bite := 1.0 - d / s.radius
		c.integrity -= WHIRLPOOL_GRIND * delta
		c.breached_this_frame = true
		if c.velocity_locked:
			continue    # mid-dash: you tear free
		# Displace rather than push velocity: the cell's own steering damps
		# velocity toward its input every frame, which cancelled the pull
		# almost entirely. Small cells are gripped hardest, so plankton just
		# circles the drain.
		var grip := clampf(s.radius / maxf(c.radius, 1.0) * 0.22, 0.35, 2.6)
		var inward := away / d
		c.global_position += (inward * WHIRLPOOL_PULL
			+ inward.orthogonal() * WHIRLPOOL_SWIRL) * bite * grip * delta


## Standing in a thermal vent scalds you; the sky tints to whatever you're in.
func _apply_biome(delta: float) -> void:
	var here := biome.kind_at(player.global_position)
	background.set_water(BiomeField.WATER[here])
	if here == BiomeField.Kind.VENT:
		var burn := VENT_BURN * (1.0 - player.vent_resist)
		player.integrity = maxf(0.0, player.integrity - burn * delta)
		player.breached_this_frame = true

	# Heat cooks anything latched onto a cell sitting in a vent.
	for v in viruses:
		if v.dying or v.host == null:
			continue
		if biome.kind_at(v.host.global_position) == BiomeField.Kind.VENT:
			v.heat += delta


## Drop anything out of the rolling region, plus cells too small to matter.
## Entries are pulled from the lists as they're freed -- leaving freed nodes in
## there until the next frame's filter would hand dangling refs to the AI scans.
func _despawn_far() -> void:
	var bounds := arena.bounds().grow(160.0)
	var min_radius := player.radius / MIN_SIZE_RATIO

	var kept_cells := []
	for c: Cell in cells:
		if c == player or c.no_despawn:
			kept_cells.append(c)
			continue
		if not bounds.has_point(c.global_position):
			c.alive = false
			c.queue_free()
		elif c.radius < min_radius and not c.visible:
			# Only cull out of sight -- dissolving one next to the player reads
			# as it phasing through you.
			c.alive = false
			c.queue_free()
		else:
			kept_cells.append(c)
	cells = kept_cells

	var kept_viruses := []
	for v in viruses:
		if not bounds.has_point(v.global_position):
			v.dying = true
			v.queue_free()
		else:
			kept_viruses.append(v)
	viruses = kept_viruses

	var kept_motes := []
	for m in motes:
		if not bounds.has_point(m.global_position):
			m.taken = true
			m.queue_free()
		else:
			kept_motes.append(m)
	motes = kept_motes

	var kept_structures := []
	for s: Structure in structures:
		if not bounds.grow(s.radius).has_point(s.global_position):
			s.dying = true
			s.queue_free()
		else:
			kept_structures.append(s)
	structures = kept_structures


## Fraction of the *screen* currently made of cell, the player included.
##
## Measured against the viewport rather than the fog disc on purpose. When
## you're small the fog is tighter than the screen and hides most of the world,
## so the same disc-relative density reads as far emptier; once you're big the
## fog is wider than the screen and hides nothing. Screen area is what the
## player actually perceives as crowding.
func visible_coverage() -> float:
	var half := _view_half()
	var area := half.x * half.y * 4.0
	var covered := 0.0
	for c: Cell in cells:
		if c.visible:
			covered += PI * c.radius * c.radius
	return covered / maxf(area, 1.0)


func _top_up() -> void:
	var food := 0
	var prey := 0
	var pred := 0
	for c in cells:
		if c is EnemyCell:
			match (c as EnemyCell).role:
				EnemyCell.Role.DRIFTER: food += 1
				EnemyCell.Role.PREY: prey += 1
				EnemyCell.Role.PREDATOR: pred += 1

	var budget := SPAWN_PER_FRAME
	# Both gates: a count ceiling for the O(n^2) pass, and an area ceiling so
	# the screen keeps more water than cell however big everything has got.
	var room := cells.size() < MAX_CELLS and visible_coverage() < MAX_COVERAGE
	while room and food < _target_for(FOOD_PER_SCREEN) and budget > 0:
		budget -= 1
		if _spawn_cell(EnemyCell.Role.DRIFTER, false):
			food += 1
	while room and prey < _target_for(PREY_PER_SCREEN) and budget > 0:
		budget -= 1
		if _spawn_cell(EnemyCell.Role.PREY, false):
			prey += 1
	while room and pred < _target_for(PREDATOR_PER_SCREEN) and budget > 0:
		budget -= 1
		if _spawn_cell(EnemyCell.Role.PREDATOR, false):
			pred += 1
	while viruses.size() < _target_for(VIRUS_PER_SCREEN) and budget > 0:
		budget -= 1
		_spawn_virus(false)
	while motes.size() < _target_for(CHEM_PER_SCREEN) and budget > 0:
		budget -= 1
		_spawn_chem(false)
	while structures.size() < _target_for(STRUCTURE_PER_SCREEN) and budget > 0:
		budget -= 1
		_spawn_structure(false)


func _update_camera(delta: float) -> void:
	var want := clampf(pow(PlayerCell.BASE_RADIUS / player.radius, 0.45), 0.34, 1.1)
	_cam_zoom = lerpf(_cam_zoom, want, clampf(delta * 2.0, 0.0, 1.0))
	camera.zoom = Vector2.ONE * _cam_zoom
