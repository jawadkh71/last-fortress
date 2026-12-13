extends "res://game/qa/stage_two_visual.gd"

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	app = Stage.instantiate()
	root.add_child(app)
	app.set_process(false)
	app.chosen_seed = 7418
	for test in [[36,1,60],[128,2,60],[128,0,30]]:
		await _measure(test[0],test[1],test[2])
	print("STAGE FIVE PERFORMANCE %s CHECKS / %s FAILURES" % [checks,failures])
	quit(int(failures>0))

func _measure(count: int, effects: int, limit: int) -> void:
	app._start_run()
	var s = app.sim
	s.wave = 30
	s.cleared = 29
	s.wave_length = 21000
	s.schedule.clear()
	s.hp = 3000
	s.max_hp = 3000
	s.mounts.assign([
		{"id":"lightning","power":4,"tempo":4,"fire":0,"evolution":"storm_rod"},
		{"id":"frost","power":4,"tempo":3,"fire":0,"evolution":"glacier"},
		{"id":"poison","power":3,"tempo":3,"fire":0,"evolution":"plague"},
		{"id":"flame","power":3,"tempo":3,"fire":0,"evolution":"ember_jet"}
	])
	s.powers.merge({"static_frost":1,"caustic_fire":1})
	var foes := ["armor","swarm","flying","fire_resist","shielded","burrower","healer","captain"]
	for i in range(count):
		s._spawn(foes[i%foes.size()],i/4%8,(i%5-2)*13,580+i%12*26)
	app.profile.state.effects = effects
	app.profile.state.frame_rate = limit
	app._apply_presentation_settings()
	app._consume()
	await _frame()
	await _shot("render-%s-%s" % [count,limit])
	app.speed = 2
	app.set_process(true)
	await process_frame
	var start := Time.get_ticks_usec()
	var previous := start
	var frames: Array[float] = []
	var draw_calls := 0
	var enemies := count
	var active_ticks := int(s.tick)
	while Time.get_ticks_usec()-start<6500000:
		await process_frame
		var now := Time.get_ticks_usec()
		frames.append(float(now-previous)/1000.0)
		previous = now
		draw_calls = maxi(draw_calls,int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)))
		enemies = maxi(enemies,s.enemies.size())
	app.set_process(false)
	frames.sort()
	_check(s.tick>active_ticks and enemies<=Data.MAX_ENEMIES and app.board.effects.size()<=app.board.EFFECT_LIMITS[effects],"active simulation and bounded actors/effects at %s/%s" % [count,limit])
	print("PROFILE ",JSON.stringify({"actors":enemies,"quality":effects,"frame_limit":limit,"frames":frames.size(),
		"p50_ms":snappedf(frames[frames.size()/2],.01),"p95_ms":snappedf(frames[int(frames.size()*.95)],.01),
		"max_draw_calls":draw_calls,"static_memory_mib":snappedf(OS.get_static_memory_usage()/1048576.0,.1),"ticks":s.tick-active_ticks}))
