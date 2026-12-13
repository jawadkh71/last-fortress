extends SceneTree

const Stage = preload("res://game/main.tscn")
const Worlds = preload("res://game/progression/worlds.gd")
const Runner = preload("res://game/qa/stage_four_verify.gd")
const Campaign = preload("res://game/progression/campaign.gd")
const Data = preload("res://game/combat/catalog.gd")
var app
var checks := 0
var failures := 0
var layout_only := false
var out := "res://work/stage4-visual"

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg=="--layout": layout_only=true
		elif arg.begins_with("--out="): out=arg.get_slice("=",1)
	call_deferred("_run")

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	app=Stage.instantiate()
	root.add_child(app)
	app.set_process(false)
	app.chosen_seed=7418
	await _frame()
	await _shot("01-headquarters")
	await _click("field_research")
	_check(app.page=="research","Research map pin opens real research menu")
	await _shot("02-research")
	_layout()
	await _click("nav_home")
	await _click("settings")
	await _click("reduced_motion")
	app.hq.animate(.5)
	_check(app.hq.scene_time==0 and app.profile.state.reduced_motion,"reduced motion disables ambient effects")
	await _click("reduced_motion")
	app.hq.animate(.5)
	_check(app.hq.scene_time>0,"animated interface switches back on")
	await _click("nav_home")
	await _click("worlds")
	await _click("world_dunes")
	_check(not app.hq.hits.has("world_play"),"locked world displays requirements and rejects start")
	_layout()
	await _shot("03-locked-world")
	if layout_only:
		await _click("nav_home")
		await _click("daily")
		_layout()
		await _click("nav_home")
		await _click("collection")
		_layout()
		await _click("achievements")
		_layout()
	else:
		await _full_route()
	print("STAGE FOUR VISUAL %s CHECKS / %s FAILURES" % [checks,failures])
	quit(int(failures>0))

func _check(ok: bool, label: String) -> void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL ",label)

func _frame() -> void:
	app.hq.queue_redraw()
	app.ui.queue_redraw()
	app.board.queue_redraw()
	await process_frame
	await RenderingServer.frame_post_draw

func _shot(id: String) -> void:
	await _frame()
	var img := root.get_texture().get_image()
	_check(img!=null and not img.is_empty() and img.save_png(out.path_join(id+".png"))==OK,"capture "+id)

func _tap(id: String) -> bool:
	var node = app.hq if app.screen=="hq" else app.ui
	var at: Vector2 = node.hit_center(id)
	if at.x<0: return false
	var touch := InputEventScreenTouch.new()
	touch.index=0
	touch.position=at
	touch.pressed=true
	root.push_input(touch,true)
	var release := touch.duplicate() as InputEventScreenTouch
	release.pressed=false
	root.push_input(release,true)
	return true

func _click(id: String) -> void:
	_check(_tap(id),"touch "+id)
	await _frame()

func _layout() -> void:
	var node = app.hq if app.screen=="hq" else app.ui
	for id in node.hits:
		_check(node.safe.encloses(node.hits[id].rect),"safe "+app.page+" "+id)

func _advance(stop: Callable, limit: int = 35500, style: String = "artillery") -> void:
	for i in range(limit):
		if app.screen=="hq" or stop.call(): break
		Runner.drive(app.sim,style)
		app.sim.step()
		app._consume()
		if i%7==0: app.board.animate(.23,true,1)
	await _frame()

func _retire() -> void:
	if app.sim.phase=="draft":
		await _click("power_"+app.sim.draft[0])
	await _click("pause")
	await _click("restart")
	await _click("end_run")

func _buy() -> void:
	for id in ["health","damage","tempo","capital","repair","armor","area","recruit","stagger","ward","rebate","logistics"]:
		var c: Dictionary = app.profile.state.campaign
		if Campaign.research_gate(c,id).is_empty():
			app._action(["buy_research",id,int(c.research.get(id,0))])
	if Campaign.owns_fortress(app.profile.state.campaign,"iron"):
		app._action(["equip_fortress","iron"])

func _full_route() -> void:
	await _click("nav_home")
	await _click("field_training")
	_check(app.training and app.training_name=="Archer","diorama's range opens real training")
	await _click("pause")
	await _click("exit_training")
	_check(not app.training and app.page=="armory","Armory resumes after training")
	await _click("nav_home")
	for id in Worlds.ORDER:
		var success := false
		for attempt in range(4):
			app.chosen_seed=7418+attempt*17
			await _click("worlds")
			await _click("world_"+id)
			if not app.hq.hits.has("world_play"):
				_check(false,"expected unlocked world "+id)
				return
			await _click("world_play")
			_check(app.sim.world_id==id and app.sim.wave==1,"actual world starts "+id)
			var style := "artillery" if attempt%2==0 else "control"
			await _advance(func():return app.sim.wave==10 and app.sim.enemies.any(func(e):return Data.is_boss(e.id)),9500,style)
			if app.screen=="battle" and attempt==0:
				await _shot("field-"+id)
			await _advance(func():return app.sim.cleared>=30,35500,style)
			if app.screen=="battle" and app.sim.cleared>=30:
				await _retire()
			success = Worlds.best(app.profile.state.campaign,id)>=30
			_buy()
			await _click("nav_home")
			if success: break
		_check(success,"normal play cleared "+id)
		if not success: return
	await _click("worlds")
	await _click("world_hollow")
	await _shot("04-map-complete")
	await _click("world_endless")
	_check(app.sim.wave==31 and app.sim.run_mode=="endless","touch starts unlocked Hollow Endless")
	await _advance(func():return app.sim.cleared>=36,9400,"artillery")
	if app.screen=="battle":
		await _retire()
	_check(app.profile.state.campaign.last_receipt.mode=="endless","Endless receipt settled")
	await _click("nav_home")
	await _click("daily")
	await _shot("05-daily")
	var day: Dictionary = app.daily_offer()
	await _click("daily_play")
	_check(app.sim.daily_rules.id==day.id and app.sim.seed_value-1==day.seed,"Daily touch loads the actual date's seed and modifier")
	await _advance(func():return false,18000)
	var won: Dictionary = app.profile.state.campaign.last_receipt
	_check(won.get("complete",false) and won.get("daily_seals",0)==day.reward,"played Today's Daily until it paid once")
	await _shot("06-challenge-complete")
	await _click("nav_home")
	await _click("collection")
	await _shot("07-bestiary")
	await _click("enemy_infantry")
	_check(app.page=="enemy" and app.profile.state.campaign.discovered.has("infantry"),"enemy entry opens after encounter")
	await _shot("08-field-note")
	await _click("enemy_back")
	await _click("achievements")
	await _shot("09-achievements")
	await _click("next_page")
	_check(app.hq.collection_index==1,"achievements paging fires from touch")
