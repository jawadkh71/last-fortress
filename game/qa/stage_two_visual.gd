extends SceneTree

const Stage = preload("res://game/main.tscn")
const Data = preload("res://game/combat/catalog.gd")
const Policy = preload("res://game/qa/stage_two_balance.gd")

var app
var out := "res://work/stage2-visual"
var checks := 0
var failures := 0
var only_bosses := false
var layout_only := false
var crowd_only := false
var clock_only := false
var crowd_size := 130
var reports: Array[Dictionary] = []

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.get_slice("=",1)
		elif arg == "--bosses":
			only_bosses = true
		elif arg == "--layout":
			layout_only = true
		elif arg == "--crowd":
			crowd_only = true
		elif arg == "--clock":
			clock_only = true
		elif arg.begins_with("--actors="):
			crowd_size = clampi(int(arg.get_slice("=",1)),1,Data.MAX_ENEMIES)
	call_deferred("_run")

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	app = Stage.instantiate()
	root.add_child(app)
	app.set_process(false)
	await _frame()
	if only_bosses:
		await _boss_gallery()
	elif layout_only:
		await _layout_checks()
	elif crowd_only:
		await _crowd()
	elif clock_only:
		_clock_parity()
	else:
		for run in ["artillery","control","attrition"]:
			await _journey(run)
		var file := FileAccess.open(out.path_join("journeys.json"),FileAccess.WRITE)
		file.store_string(JSON.stringify(reports,"  "))
	print("STAGE TWO VISUAL %s CHECKS / %s FAILURES" % [checks, failures])
	quit(int(failures > 0))

func _check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		printerr("FAIL ",message)

func _frame() -> void:
	app.ui.queue_redraw()
	app.board.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw

func _shot(id: String) -> void:
	await _frame()
	var img := root.get_texture().get_image()
	_check(img != null and not img.is_empty() and img.save_png(out.path_join(id+".png")) == OK,"screenshot " + id)

func _tap(id: String) -> bool:
	var at: Vector2 = app.ui.hit_center(id)
	if at.x < 0:
		return false
	var touch := InputEventScreenTouch.new()
	touch.index = 0
	touch.position = at
	touch.pressed = true
	root.push_input(touch,true)
	var release := touch.duplicate() as InputEventScreenTouch
	release.pressed = false
	root.push_input(release,true)
	return true

func _seek(predicate: Callable, profile: String, use_policy: bool = true, limit: int = 23000) -> void:
	for i in range(limit):
		if predicate.call() or app.sim.phase == "dead":
			break
		if use_policy:
			Policy.drive(app.sim,profile)
		app.sim.step()
		app._consume()
		if i % 7 == 0:
			app.board.animate(.23,true,1)
	await _frame()

func _journey(profile: String) -> void:
	var plan: Dictionary = Policy.POLICIES[profile]
	app.chosen_seed = Policy.matching_seed(7400,profile)
	app._start_run()
	await _frame()
	_check(app.sim.expanded and app.sim.mounts.size() == 1,"fresh expanded game " + profile)
	await _seek(func() -> bool: return app.sim.gold >= 24,profile,false,390)
	_check(_tap("rank_power") and app.sim.mounts[0].power == 1,"touch buys rank " + profile)
	await _seek(func() -> bool: return app.sim.wave == 3 and app.sim.gold >= 60,profile,false,1800)
	_check(_tap("mount_1"),"touch opens mount II " + profile)
	await _frame()
	_check(_tap("recruit_"+plan.opening) and app.sim.mounts.size() == 2,"touch buys opening recruit " + profile)
	await _seek(func() -> bool: return app.sim.phase == "draft",profile)
	var power := Policy.pick(app.sim,profile)
	_check(_tap("power_"+power) and app.sim.wave == 6,"first draft via touch " + profile)
	await _seek(func() -> bool: return app.sim.gold >= app.sim.recruit_cost(),profile,false,1300)
	_check(_tap("mount_2"),"touch opens mount III " + profile)
	await _frame()
	_check(_tap("recruit_view") and app.overlay == "recruit","opens new recruit options " + profile)
	if profile == "control":
		await _shot("01-lightning-recruit")
	await _frame()
	_check(_tap("recruit_"+plan.third) and app.sim.mounts.size() == 3 and app.sim.mounts[2].id == plan.third,"buys new family by touch " + profile)
	await _seek(func() -> bool: return app.sim.wave >= 11,profile)
	_check(app.sim.metrics.boss_kills >= 1,"reaches first boss and wins " + profile)
	await _seek(func() -> bool: return app.sim.evolution_reason(2).is_empty(),profile)
	_check(_tap("mount_2"),"touch selects the mount to evolve " + profile)
	await _frame()
	_check(_tap("evolution_view") and app.overlay == "evolution","evolution options visible " + profile)
	await _frame()
	if profile == "control":
		await _shot("02-lightning-evolution")
	var chosen: String = Data.PATHS[plan.third][0] if profile != "attrition" else "corrosion"
	var bank: int = app.sim.gold
	var fee: int = app.sim.evolution_price()
	_check(_tap("evolve_"+chosen) and app.sim.gold == bank - fee and app.sim.mounts[2].get("evolution","") == chosen and app.overlay.is_empty(),"buys exclusive evolution by touch " + profile)
	await _seek(func() -> bool: return app.sim.wave == 20 and app.sim.metrics.boss2 > 0,profile)
	_check(app.sim.wave == 20 and app.sim.metrics.boss2 > 0,"reaches the second encounter " + profile)
	await _seek(func() -> bool: return app.sim.metrics.boss_kills >= 2 or app.sim.enemies.any(func(actor: Dictionary) -> bool: return actor.get("boss",false) and actor.state == "brace"),profile,false,160)
	await _shot("03-"+profile+"-boss")
	await _seek(func() -> bool: return app.sim.phase == "dead",profile)
	_check(app.sim.phase == "dead" and app.sim.metrics.boss_kills >= 2,"full run ends after two bosses " + profile)
	await _shot("04-"+profile+"-results")
	var s = app.sim
	var report := {"policy":profile,"seed":s.seed_value-1,"time":s.tick/30.0,"wave":s.wave,"kills":s.kills,"boss_wins":s.metrics.boss_kills,
		"damage":s.power_by_source,"paths":s.mounts.map(func(m: Dictionary): return m.get("evolution",m.id))}
	reports.append(report)
	print("VISUAL JOURNEY ",JSON.stringify(report))
	_check(_tap("retry") and app.sim.wave == 1 and app.sim.gold == 0,"instant replay " + profile)

func _boss_gallery() -> void:
	for id in ["boss"] + Data.BOSS_ROTATION:
		app._start_run()
		var sim = app.sim
		sim.schedule.clear()
		sim.wave = 20 if id != "boss" else 10
		sim.wave_length = 9000
		sim.mounts[0].fire = 3000
		sim._spawn(id,2,0,575)
		for i in range(4):
			sim._spawn(["captain","flying","healer","shielded"][i],(i + 4) % 8,(i - 2)*16,620-i*20)
		await _seek(func() -> bool: return sim.enemies[0].state == "brace", "artillery",false,90)
		_check(sim.enemies[0].state == "brace","visible boss telegraph " + id)
		await _shot("boss-"+id)

func _layout_checks() -> void:
	app.chosen_seed = 7400
	app._start_run()
	var s = app.sim
	s.wave = 11
	s.cleared = 10
	s.gold = 1200
	s.mounts[0].power = 2
	s.mounts[0].tempo = 2
	s.buy_mount("frost",1)
	var tag := "%sx%s" % [root.size.x,root.size.y]
	await _frame()
	_check(_tap("evolution_view"),"evolution tray target")
	await _frame()
	for key in app.ui.hits:
		_check(app.ui.safe.encloses(app.ui.hits[key].rect),"safe evolution touch area "+key)
	await _shot("evolution-layout-"+tag)
	_check(_tap("close_evolution"),"back from evolution tray")
	await _frame()
	_check(_tap("mount_2"),"next mount target")
	await _frame()
	_check(_tap("recruit_view"),"recruit tray target")
	await _frame()
	for key in app.ui.hits:
		_check(app.ui.safe.encloses(app.ui.hits[key].rect),"safe recruit touch area "+key)
	await _shot("recruit-layout-"+tag)

func _crowd() -> void:
	app._start_run()
	var s = app.sim
	s.wave = 40
	s.cleared = 39
	s.schedule.clear()
	s.wave_length = 20000
	s.gold = 1200
	s.hp = 3000
	s.max_hp = 3000
	s.mounts.assign([
		{"id":"lightning","power":4,"tempo":4,"fire":0,"evolution":"storm_rod"},
		{"id":"frost","power":4,"tempo":3,"fire":0,"evolution":"glacier"},
		{"id":"poison","power":3,"tempo":3,"fire":0,"evolution":"plague"},
		{"id":"flame","power":3,"tempo":3,"fire":0,"evolution":"ember_jet"}
	])
	s.powers.merge({"static_frost":1,"caustic_fire":1})
	for i in range(crowd_size):
		var id: String = ["armor","swarm","flying","fire_resist","shielded","burrower","healer","captain"][i % 8]
		s._spawn(id,i / 4 % 8,(i % 5 - 2)*12,560+i%12*27)
	app._consume()
	await _frame()
	app.speed = 2
	app.set_process(true)
	var start := Time.get_ticks_usec()
	var previous := start
	var samples: Array[float] = []
	var max_active := 0
	while Time.get_ticks_usec() - start < 6500000:
		await process_frame
		var now := Time.get_ticks_usec()
		samples.append(float(now-previous)/1000)
		previous = now
		max_active = maxi(max_active,s.enemies.size())
	samples.sort()
	_check(max_active >= crowd_size - 3 and s.enemies.size() <= Data.MAX_ENEMIES and s.shots.size() <= 192,"busy 2x actor and projectile bounds")
	print("CROWD ",JSON.stringify({"frames":samples.size(),"p50_ms":samples[samples.size()/2],"p95_ms":samples[int(samples.size()*.95)],"peak_actors":max_active,"speed":2}))
	await _shot("crowded-2x")

func _clock_parity() -> void:
	app.chosen_seed = 7400
	app._start_run()
	for i in range(900):
		app._process(1.0/60.0)
	var one: Array = [app.sim.tick,app.sim.wave,app.sim.gold,app.sim.kills,app.sim.hp,app.sim.power_by_source.duplicate()]
	app._start_run()
	app.speed = 2
	for i in range(300):
		app._process(.009)
		app._process(.016)
	var two: Array = [app.sim.tick,app.sim.wave,app.sim.gold,app.sim.kills,app.sim.hp,app.sim.power_by_source.duplicate()]
	_check(one == two and app.sim.tick == 450,"real game frame accumulator parity under different host frame sizes")
	print("CLOCK ",JSON.stringify({"1x":one,"2x":two}))
