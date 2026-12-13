extends SceneTree

const Stage = preload("res://game/main.tscn")
const Data = preload("res://game/combat/catalog.gd")
const Balance = preload("res://game/qa/balance.gd")

var app
var out := "res://work/visual"
var checks := 0
var failures := 0
var family := "cannon"
var movie := false
var matrix_only := false
var benchmark := false
var captures: Dictionary = {}
var frame_samples: Array[float] = []
var frame_started := 0
var last_tick := -1
var last_click := -999
var draft_wait := 0
var last_draft := -1

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.get_slice("=", 1)
		elif arg == "--movie":
			movie = true
		elif arg == "--matrix":
			matrix_only = true
		elif arg == "--benchmark":
			benchmark = true
		elif arg == "--frost":
			family = "frost"
	call_deferred("_run")

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	app = Stage.instantiate()
	root.add_child(app)
	if movie:
		await _record()
	elif benchmark:
		await _benchmark()
	elif matrix_only:
		await _matrix()
	else:
		await _walkthrough()
	print("VISUAL RESULT %s CHECKS / %s FAILURES" % [checks, failures])
	quit(int(failures > 0))

func _verify(valid: bool, message: String) -> void:
	checks += 1
	if not valid:
		failures += 1
		printerr("FAIL ", message)

func _wait_draw() -> void:
	await process_frame
	await RenderingServer.frame_post_draw

func _shot(name: String) -> void:
	await _wait_draw()
	var path := out.path_join(name + ".png")
	var img := root.get_texture().get_image()
	_verify(img != null and not img.is_empty() and img.save_png(path) == OK, "capture " + name)

func _tap(id: String, touch: bool = false) -> bool:
	var at: Vector2 = app.ui.hit_center(id)
	if at.x < 0:
		return false
	if touch:
		var event := InputEventScreenTouch.new()
		event.index = 0
		event.position = at
		event.pressed = true
		root.push_input(event, true)
		var up := event.duplicate() as InputEventScreenTouch
		up.pressed = false
		root.push_input(up, true)
	else:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = at
		event.pressed = true
		root.push_input(event, true)
		var up := event.duplicate() as InputEventMouseButton
		up.pressed = false
		root.push_input(up, true)
	return true

func _advance_to(should_stop: Callable, limit: int = 21000, play_policy: bool = true) -> void:
	for i in range(limit):
		if should_stop.call():
			break
		if play_policy:
			Balance.drive(app.sim, family)
		app.sim.step()
		app._consume()
		if i % 9 == 0:
			app.board.animate(.3, true, 1)
	app.ui.queue_redraw()
	await _wait_draw()

func _walkthrough() -> void:
	app.set_process(false)
	await _wait_draw()
	_verify(app.sim.mounts.size() == 1 and app.sim.gold == 0, "fresh visible journey")
	await _advance_to(func() -> bool: return app.sim.tick >= 225, 400, false)
	await _shot("01-opening")
	await _advance_to(func() -> bool: return app.sim.gold >= 24, 400, false)
	_verify(_tap("rank_power", true) and app.sim.mounts[0].power == 1, "touch buys first rank")
	await _advance_to(func() -> bool: return app.sim.wave >= 3 and app.sim.gold >= 60, 2000, false)
	_verify(_tap("mount_1"), "select unlocked mount II")
	await _wait_draw()
	await _shot("02-recruit")
	_verify(_tap("recruit_" + family, true) and app.sim.recruit == family, "buy second weapon using touch")
	await _wait_draw()
	_verify(_tap("pause") and app.overlay == "pause", "pause button")
	var before: int = app.sim.tick
	app._process(.20)
	_verify(app.sim.tick == before, "paused game tick remains fixed")
	await _wait_draw()
	_verify(_tap("settings") and app.overlay == "settings", "settings accessible")
	await _wait_draw()
	_verify(_tap("reduced_motion") and app.profile.state.reduced_motion, "reduced motion toggle")
	await _shot("03-settings")
	_verify(_tap("reduced_motion") and not app.profile.state.reduced_motion, "reduced motion reversible")
	await _wait_draw()
	_verify(_tap("pause_menu") and app.overlay == "pause", "settings exits to pause")
	await _wait_draw()
	_verify(_tap("resume", true) and app.overlay.is_empty(), "touch resumes combat")
	await _advance_to(func() -> bool: return app.sim.phase == "draft")
	_verify(app.sim.wave == 5 and app.sim.draft.size() == 3, "fifth wave opens three options")
	await _shot("04-power-draft")
	var power := Balance.pick(app.sim, family)
	_verify(_tap("power_" + power) and app.sim.wave == 6, "pick power from rendered draft")
	await _advance_to(func() -> bool: return app.sim.enemies.any(func(enemy: Dictionary) -> bool: return enemy.id == "boss" and enemy.state == "brace") or app.sim.phase == "dead" or app.sim.wave > 10 or app.sim.wave == 10 and app.sim.phase == "draft")
	_verify(app.sim.wave == 10 and app.sim.metrics.boss1 >= 0 and app.sim.phase != "dead", "first boss telegraph reached")
	await _shot("05-boss")
	await _advance_to(func() -> bool: return app.sim.wave >= 11 or app.sim.phase == "dead")
	_verify(app.sim.metrics.boss_kills == 1 and app.profile.state.speed_unlocked, "boss victory unlocks 2×")
	_verify(_tap("speed") and app.speed == 2, "2× button works")
	await _wait_draw()
	app.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	_verify(app.overlay == "pause", "background notification pauses play")
	await _wait_draw()
	app.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	_verify(_tap("resume") and app.overlay.is_empty(), "foreground resumes by input")
	await _advance_to(func() -> bool: return app.sim.wave == 20 and app.sim.enemies.any(func(enemy: Dictionary) -> bool: return enemy.id == "boss" and enemy.state == "brace") or app.sim.phase == "dead" or app.sim.wave > 20 or app.sim.wave == 20 and app.sim.phase == "draft")
	_verify(app.sim.wave == 20 and app.sim.metrics.boss2 >= 0 and app.sim.phase != "dead", "second boss arrives through full run")
	await _shot("06-double-siege")
	await _advance_to(func() -> bool: return app.sim.wave >= 25 and app.sim.enemies.size() > 44 or app.sim.phase == "dead")
	await _shot("07-flank-assault")
	await _advance_to(func() -> bool: return app.sim.phase == "dead")
	_verify(app.sim.phase == "dead" and app.sim.metrics.boss_kills == 2, "defeat and two boss kills")
	_verify(app.sim.tick >= 540 * Data.HZ and app.sim.tick <= 660 * Data.HZ, "defeat in ten-minute target band")
	await _shot("08-results")
	_write_report()
	var record: int = app.profile.state.best
	_verify(_tap("retry", true) and app.sim.wave == 1 and app.sim.gold == 0 and app.sim.mounts.size() == 1 and app.profile.state.best == record, "instant replay resets run and keeps best")

func _matrix() -> void:
	app.set_process(false)
	await _wait_draw()
	await _advance_to(func() -> bool: return app.sim.tick >= 325, 900, false)
	var source := root.size
	var label := "%sx%s" % [source.x, source.y]
	_verify(app.ui.arena.size.x > 200 and app.ui.safe.encloses(app.ui.arena), "whole battlefield in safe region")
	for key in app.ui.hits:
		_verify(app.ui.safe.encloses(app.ui.hits[key].rect), "button in safe region " + key)
	await _shot("layout-" + label)
	_verify(_tap("pause", true) and app.overlay == "pause", "touch opens pause on " + label)
	await _wait_draw()
	_verify(_tap("resume", true) and app.overlay.is_empty(), "touch resumes on " + label)

func _benchmark() -> void:
	app.set_process(false)
	await _wait_draw()
	await _advance_to(func() -> bool: return app.sim.wave == 26 and app.sim.enemies.size() >= 48)
	_verify(app.sim.wave == 26 and app.sim.enemies.size() >= 48, "normal simulation reaches crowded benchmark wave")
	app.speed = 2
	app.set_process(true)
	var start := Time.get_ticks_usec()
	var previous := start
	var loop_ms: Array[float] = []
	var draw_calls := 0
	var peak_enemies := 0
	while Time.get_ticks_usec() - start < 6000000:
		await process_frame
		var now := Time.get_ticks_usec()
		frame_samples.append(float(now - previous) / 1000)
		loop_ms.append(float(Performance.get_monitor(Performance.TIME_PROCESS)) * 1000)
		draw_calls = maxi(draw_calls, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))
		peak_enemies = maxi(peak_enemies, app.sim.enemies.size())
		previous = now
	loop_ms.sort()
	var report := {"frames":_frametimes(), "process_p95_ms":loop_ms[int(loop_ms.size() * .95)], "seconds":6, "speed":app.speed,
		"peak_enemies":peak_enemies, "peak_draw_calls":draw_calls, "peak_static_mb":Performance.get_monitor(Performance.MEMORY_STATIC_MAX) / 1048576}
	print("PERFORMANCE ", JSON.stringify(report))

func _live_purchase() -> void:
	var sim = app.sim
	if sim.mounts[0].power == 0:
		if _tap("rank_power", true):
			last_click = sim.tick
		return
	if sim.repairs < 3 and sim.hp <= sim.max_hp * .57 and _tap("repair", true):
		last_click = sim.tick
		return
	if sim.mounts.size() < sim.available_slots():
		var slot: int = sim.mounts.size()
		if sim.gold >= sim.recruit_cost():
			if app.selected != slot:
				_tap("mount_%s" % slot, true)
			else:
				var id := family if slot < 3 else "archer"
				if _tap("recruit_" + id, true):
					last_click = sim.tick
		return
	if sim.mounts.size() == 1:
		return
	var best_slot := 0
	var best_stat := "power"
	var best_score := 0.0
	for slot in range(sim.mounts.size()):
		var mount: Dictionary = sim.mounts[slot]
		for stat in ["power", "tempo"]:
			if mount[stat] >= Data.rank_cap():
				continue
			var cost := Data.upgrade_cost(mount, stat)
			var score := (1.21 if stat == "power" else 1.0) * (1.14 if slot == 1 else 1.0) / float(cost)
			if score > best_score and sim.gold >= cost:
				best_slot = slot
				best_stat = stat
				best_score = score
	if best_score > 0:
		if app.selected != best_slot:
			_tap("mount_%s" % best_slot, true)
		elif _tap("rank_" + best_stat, true):
			last_click = sim.tick

func _record() -> void:
	for frame in range(23500):
		await process_frame
		var now := Time.get_ticks_usec()
		if frame > 100 and app.sim.enemies.size() >= 36 and frame_started > 0:
			frame_samples.append(float(now - frame_started) / 1000.0)
		frame_started = now
		var s = app.sim
		if s.phase == "dead":
			if not captures.has("dead"):
				captures.dead = frame
				await _shot("recorded-results")
			if frame > captures.dead + 190:
				_verify(s.metrics.boss_kills >= 2, "recorded run kills both bosses")
				_verify(s.tick >= 540 * 30 and s.tick <= 660 * 30, "recorded run ends in 9–11 active minutes")
				_write_report()
				return
			continue
		if s.phase == "draft":
			if last_draft != s.wave:
				last_draft = s.wave
				draft_wait = frame + 105
			if frame >= draft_wait:
				_tap("power_" + Balance.pick(s, family), true)
			continue
		if s.tick != last_tick and s.tick - last_click >= 15:
			last_tick = s.tick
			_live_purchase()
	_verify(false, "recorded run reached its frame ceiling")
	_write_report()

func _write_report() -> void:
	var report: Dictionary = app.sim.metrics.duplicate()
	report.merge({"wave":app.sim.wave, "active_seconds":float(app.sim.tick) / Data.HZ, "kills":app.sim.kills,
		"best":app.profile.state.best, "seed":app.sim.seed_value - 1, "family":family, "checks":checks, "failures":failures,
		"movie_capture_timing_ms":_frametimes(), "memory_static_mb":float(OS.get_static_memory_usage()) / 1048576})
	var file := FileAccess.open(out.path_join("journey.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(report, "  "))
	print("JOURNEY ", JSON.stringify(report))

func _frametimes() -> Dictionary:
	if frame_samples.is_empty():
		return {}
	frame_samples.sort()
	var index := mini(frame_samples.size() - 1, int(frame_samples.size() * .95))
	return {"samples":frame_samples.size(), "p50":frame_samples[frame_samples.size() / 2], "p95":frame_samples[index]}
