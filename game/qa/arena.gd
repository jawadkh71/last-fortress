extends SceneTree

const Stage = preload("res://game/main.tscn")
const Data = preload("res://game/combat/catalog.gd")
const Combat = preload("res://game/combat/session.gd")
const Campaign = preload("res://game/progression/campaign.gd")
const Worlds = preload("res://game/progression/worlds.gd")

func _initialize() -> void:
	call_deferred("_open")

func _open() -> void:
	var args := OS.get_cmdline_user_args()
	if not OS.is_debug_build() or "--qa" not in args:
		printerr("Use the debug editor and include --qa to isolate scenario saves.")
		quit(2)
		return
	var encounter := "boss"
	var world := "frontier"
	var round_number := 0
	var day := -1
	var weapons := PackedStringArray(["archer","frost","lightning"])
	for arg in args:
		if arg.begins_with("--encounter="):
			encounter = arg.get_slice("=",1)
		elif arg.begins_with("--loadout="):
			weapons = arg.get_slice("=",1).split(",",false)
		elif arg.begins_with("--world="):
			world = arg.get_slice("=",1)
		elif arg.begins_with("--wave="):
			round_number = clampi(int(arg.get_slice("=",1)),1,90)
		elif arg.begins_with("--daily-day="):
			day = maxi(0,int(arg.get_slice("=",1)))
	if not Data.ENEMIES.has(encounter) or not Worlds.WORLDS.has(world) or weapons.is_empty() or weapons.size() > 4:
		printerr("Unknown encounter or invalid loadout size.")
		quit(2)
		return
	for id in weapons:
		if not Data.WEAPONS.has(id) and not Data.EVOLUTIONS.has(id):
			printerr("Unknown weapon or evolution: " + id)
			quit(2)
			return
	var app = Stage.instantiate()
	root.add_child(app)
	if day>=0:
		var offer := Worlds.daily(day)
		var daily := Combat.new()
		daily.start(offer.seed,true,Campaign.world_options(Campaign.empty(),Worlds.FRONTIER,"daily",offer))
		app._show_battle(daily)
		app._message(offer.name+" · "+offer.copy,6)
		return
	app._start_run()
	var s = app.sim
	s.world_id = world
	app.board.select_world(world)
	app._change_track(world)
	s.wave = round_number if round_number>0 else 20 if encounter != "boss" else 10
	s.cleared = s.wave - 1
	s.gold = 450
	s.mounts.clear()
	for id in weapons:
		var m := {"id":id,"power":2,"tempo":2,"fire":0}
		if Data.EVOLUTIONS.has(id):
			m.id = Data.EVOLUTIONS[id].family
			m.evolution = id
		s.mounts.append(m)
	if round_number>0:
		s._start_wave()
	else:
		s.schedule.clear()
		s.wave_length = 570
		s._schedule_enemy(encounter,38,2,0)
		var allies: Array[String] = ["infantry","armor","swarm","infantry","scout","swarm"]
		for i in range(allies.size()):
			s._schedule_enemy(allies[i],67+i*30,(i+3)%8,(i%3-1)*24)
	app.board.warm_wave(s.schedule)
	app._message(Worlds.name_of(world)+" · "+("wave "+str(round_number) if round_number>0 else Data.ENEMIES[encounter].name),4.0)
	app.ui.queue_redraw()
