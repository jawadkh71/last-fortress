extends Control

const Data = preload("res://game/combat/catalog.gd")
const Combat = preload("res://game/combat/session.gd")
const Profile = preload("res://game/profile.gd")
const StageView = preload("res://game/battle_view.gd")
const Interface = preload("res://game/interface.gd")
const Headquarters = preload("res://game/headquarters.gd")
const Campaign = preload("res://game/progression/campaign.gd")
const Meta = preload("res://game/progression/catalog.gd")
const Worlds = preload("res://game/progression/worlds.gd")
const Collection = preload("res://game/progression/collection.gd")
const Guide = preload("res://game/field_guide.gd")
const Soundtrack = preload("res://game/soundtrack.gd")

var sim
var profile
var board
var ui
var hq
var screen := "battle"
var page := "home"
var campaign_enabled := true
var worlds_enabled := true
var production_enabled := true
var training := false
var training_name := ""
var training_finished := false
var pending_report: Dictionary = {}
var invalid_checkpoint := false
var suspended := false
var autosave_elapsed := 0.0
var overlay := ""
var speed := 1
var selected := 0
var accumulator := 0.0
var chosen_seed := -1
var note := ""
var note_time := 0.0
var audio_clips: Dictionary = {}
var audio_players: Array[AudioStreamPlayer] = []
var warning_player: AudioStreamPlayer
var audio_time: Dictionary = {}
var music: AudioStreamPlayer
var music_world := ""
var mute_audio := false
var save_fault := false
var qa_mode := false
var baseline_combat := false
var diagnostics: Array[Dictionary] = []

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var profile_name := "fortress-v1"
	var campaign_qa := false
	var worlds_qa := false
	var production_qa := false
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--seed="):
			chosen_seed = int(arg.get_slice("=", 1))
		elif arg == "--qa":
			qa_mode = OS.is_debug_build()
		elif arg == "--campaign-qa":
			campaign_qa = OS.is_debug_build()
		elif arg == "--worlds-qa":
			worlds_qa = OS.is_debug_build()
			campaign_qa = worlds_qa
		elif arg == "--stage5-qa":
			production_qa = OS.is_debug_build()
			worlds_qa = production_qa
			campaign_qa = production_qa
		elif arg == "--baseline":
			baseline_combat = OS.is_debug_build()
		elif arg == "--silent":
			mute_audio = true
	if qa_mode or campaign_qa:
		profile_name = "fortress-qa-" + str(OS.get_process_id())
	campaign_enabled = not qa_mode or campaign_qa
	worlds_enabled = (not qa_mode and not campaign_qa) or worlds_qa
	production_enabled = (not qa_mode and not campaign_qa) or production_qa
	profile = Profile.new(profile_name)
	profile.load_latest()
	if production_enabled:
		Engine.max_fps = int(profile.state.frame_rate)
	board = StageView.new()
	board.production = production_enabled
	add_child(board)
	ui = Interface.new()
	ui.game = self
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(ui)
	hq = Headquarters.new()
	hq.game = self
	hq.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(hq)
	hq.hide()
	_start_audio()
	var saved: Dictionary = profile.state.checkpoint
	if campaign_enabled:
		_collect_elapsed()
		_show_hq()
	else:
		sim = Combat.new()
		if not saved.is_empty() and chosen_seed < 0 and sim.restore(saved):
			board.sim = sim
			board.warm_wave(sim.schedule)
			overlay = "continue"
		else:
			_start_run()
	resized.connect(_layout)
	call_deferred("_layout")

func _layout() -> void:
	if ui == null or board == null:
		return
	ui.reflow()
	hq.reflow()
	board.position = ui.arena.position
	board.scale = ui.arena.size / Data.ARENA_SIZE

func _start_run(same_seed: bool = false, mode: String = "campaign", world: String = "") -> void:
	var candidate := chosen_seed if chosen_seed >= 0 else int(randi() % 1900000000)
	var c: Dictionary = profile.state.campaign
	var settings := Campaign.options(c) if campaign_enabled else {}
	if same_seed and campaign_enabled:
		var receipt: Dictionary = c.last_receipt
		candidate = int(receipt.get("seed",candidate))
		if worlds_enabled:
			mode = receipt.get("mode","campaign")
			world = receipt.get("world","")
	elif same_seed and sim != null:
		candidate = sim.seed_value - 1
	if worlds_enabled:
		if world.is_empty():
			world = str(c.world) if Worlds.unlocked(c,str(c.world)) else Worlds.FRONTIER
		elif not Worlds.unlocked(c,world):
			return
		var offer := {}
		if mode=="daily":
			world = Worlds.FRONTIER
			offer = daily_offer()
			candidate = int(offer.seed)
		settings = Campaign.world_options(c,world,mode,offer)
		if settings.is_empty():
			return
		if production_enabled:
			settings.balance_rules = Worlds.ASSAULT_BALANCE if mode=="daily" else Worlds.MOUNT_SIEGE_BALANCE
	var battle := Combat.new()
	battle.start(candidate, not baseline_combat, settings)
	if campaign_enabled:
		if profile.unreadable or not profile.state.get("active_id","").is_empty():
			return
		var next: Dictionary = profile.state.duplicate(true)
		next.active_id = Campaign.new_id()
		next.checkpoint = battle.checkpoint()
		if production_enabled and mode=="campaign":
			Guide.finish(next,"start")
		if worlds_enabled and mode!="daily":
			next.campaign.world = world
		if not _commit(next):
			_message("The run could not be saved. Try again.")
			return
	else:
		profile.state.checkpoint = battle.checkpoint()
		_save()
	_show_battle(battle)

func _show_battle(battle) -> void:
	if production_enabled and not training and battle.expanded and battle.run_mode in ["campaign","endless"]:
		var balance: int = battle.campaign_rules.get("balance_rules",4)
		if balance in [5,Worlds.RUSH_BALANCE,Worlds.ASSAULT_BALANCE]:
			battle.campaign_rules.next_balance_rules = Worlds.MOUNT_SIEGE_BALANCE
		elif balance<5 and not battle.campaign_rules.has("mount_siege_from"):
			battle.campaign_rules.mount_siege_from = maxi(Data.MOUNT_SIEGE_WAVE,battle.wave+1)
	sim = battle
	board.sim = battle
	board.select_world(battle.world_id)
	_change_track(battle.world_id)
	board.clear()
	board.warm_wave(battle.schedule)
	board.restore_effects()
	_apply_presentation_settings()
	board.show()
	ui.show()
	hq.hide()
	screen = "battle"
	selected = 0
	speed = 2 if int(profile.state.get("battle_speed",1)) == 2 and not training else 1
	accumulator = 0.0
	overlay = ""
	diagnostics.clear()
	note = ""
	note_time = 0.0
	_consume()

func _show_hq(target: String = "home") -> void:
	board.hide()
	ui.hide()
	hq.show()
	_change_track("")
	if music!=null and not suspended:
		music.stream_paused = false
	screen = "hq"
	page = target
	hq.pressed_id = ""
	hq.queue_redraw()

func _notification(what: int) -> void:
	if profile == null or ui == null:
		return
	if what == NOTIFICATION_APPLICATION_PAUSED or (what == NOTIFICATION_APPLICATION_FOCUS_OUT and OS.has_feature("mobile")):
		if suspended:
			return
		if screen == "battle" and sim != null and overlay.is_empty() and sim.phase == "battle":
			overlay = "pause"
		if music != null:
			music.stream_paused = true
		for voice in audio_players:
			voice.stop()
		if warning_player!=null:
			warning_player.stop()
		if campaign_enabled:
			_save_live()
		else:
			_save()
		suspended = true
		ui.queue_redraw()
	elif what == NOTIFICATION_APPLICATION_RESUMED or (what == NOTIFICATION_APPLICATION_FOCUS_IN and OS.has_feature("mobile")):
		accumulator = 0
		if suspended:
			suspended = false
			if music != null:
				music.stream_paused = false
			if campaign_enabled:
				_collect_elapsed()
		ui.queue_redraw()
	elif what == NOTIFICATION_WM_CLOSE_REQUEST:
		if campaign_enabled:
			if not suspended:
				_save_live()
		else:
			_save()

func _process(delta: float) -> void:
	if suspended:
		return
	if note_time > 0:
		note_time = maxf(0, note_time - delta)
	if campaign_enabled:
		autosave_elapsed += delta
		if autosave_elapsed >= 30.0:
			autosave_elapsed = 0.0
			_save_live()
	if screen == "hq" or sim == null:
		hq.animate(delta)
		if music != null:
			music.stream_paused = false
		return
	var running: bool = overlay.is_empty() and sim.phase == "battle"
	if running:
		accumulator += minf(delta, 0.14) * speed
		var slice := 1.0 / Data.HZ
		while accumulator + 0.000001 >= slice and sim.phase == "battle":
			accumulator -= slice
			sim.step()
		_consume()
	else:
		accumulator = 0.0
	if screen != "battle":
		return
	if music != null:
		music.stream_paused = overlay in ["pause", "continue", "settings", "confirm", "end_confirm", "training_done"]
	board.reduced = profile.state.reduced_motion
	board.animate(delta, running or sim.phase == "dead", speed)
	ui.queue_redraw()

func _unhandled_key_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	if screen == "hq" or sim == null:
		if event.keycode == KEY_ESCAPE and page != "home" and pending_report.is_empty():
			_action(["page","home"])
		return
	if event.keycode == KEY_ESCAPE or event.keycode == KEY_P:
		if overlay in ["pause", "settings","recruit","evolution"] or (overlay.is_empty() and sim.phase == "battle"):
			_action(["pause"])
			get_viewport().set_input_as_handled()
	elif event.keycode == KEY_SPACE and sim.phase == "dead":
		_action(["retry"])
		get_viewport().set_input_as_handled()

func _action(command: Array) -> void:
	if command.is_empty() or suspended:
		return
	if command[0]=="guide_dismiss":
		_finish_tip(command[1])
		return
	if command[0]=="guide_replay" and production_enabled and (page=="settings" if screen=="hq" else overlay=="settings"):
		var next: Dictionary = profile.state.duplicate(true)
		next.guide = {"enabled":true,"seen":{}}
		if _commit(next):
			_message("Hints reset. Start a new run to see the opening steps.",4)
			hq.queue_redraw()
			ui.queue_redraw()
		return
	if campaign_enabled and screen == "hq":
		_hq_action(command)
		hq.queue_redraw()
		return
	match command[0]:
		"pause":
			if overlay in ["recruit","evolution"]:
				overlay = ""
			elif overlay == "settings":
				overlay = "pause"
			elif sim.phase == "battle":
				overlay = "" if overlay == "pause" else "pause"
		"settings":
			overlay = "settings"
		"resume":
			overlay = ""
		"confirm":
			overlay = "end_confirm" if campaign_enabled else "confirm"
		"cancel_restart":
			overlay = "pause"
		"hq_return":
			if training:
				training = false
				training_finished = false
				sim = null
				board.sim = null
				_show_hq("armory")
			elif _save_live():
				_show_hq()
			else:
				_message("The run could not be saved. Try again.")
		"end_run":
			if overlay == "end_confirm":
				_finish_run(true)
		"retry":
			_start_run()
		"same_seed":
			_start_run(true)
		"speed":
			if profile.state.speed_unlocked and not training and overlay.is_empty() and sim.phase == "battle":
				speed = 3 - speed
				if campaign_enabled:
					var next: Dictionary = profile.state.duplicate(true)
					next.battle_speed = speed
					next.checkpoint = sim.checkpoint()
					if production_enabled:
						Guide.finish(next,"speed")
					_commit(next)
				_message("Combat speed %s×" % speed, 1.55)
		"select":
			selected = int(command[1])
		"recruit_view":
			if sim.phase == "battle" and selected >= sim.mounts.size():
				overlay = "recruit"
		"evolution_view":
			if sim.phase == "battle" and selected < sim.mounts.size():
				overlay = "evolution"
		"evolve":
			if sim.evolve(command[1],command[2]):
				overlay = ""
		"buy_mount":
			var slot: int = command[2]
			if sim.buy_mount(command[1], slot):
				selected = slot
				overlay = ""
		"rank":
			sim.buy_rank(command[1], command[2], command[3])
		"repair":
			sim.repair(command[1])
		"power":
			sim.choose(command[1])
		"reroll":
			sim.reroll_draft(command[1])
		"setting":
			_change_setting(command)
	if sim != null and screen == "battle":
		_consume()
	ui.queue_redraw()

func _hq_action(command: Array) -> void:
	match command[0]:
		"page":
			if pending_report.is_empty():
				page = command[1]
				note_time = 0
				if production_enabled:
					var topic: String = {"research":"research","armory":"armory","fortress":"fortresses","worlds":"worlds","daily":"daily"}.get(page,"")
					_finish_tip(topic)
		"start":
			if profile.state.get("active_id","").is_empty():
				_start_run()
			elif not invalid_checkpoint:
				var battle := Combat.new()
				if battle.restore(profile.state.checkpoint):
					_show_battle(battle)
				else:
					invalid_checkpoint = true
					page = "repair_save"
		"same_seed":
			_start_run(true)
		"world_card":
			if Worlds.WORLDS.has(command[1]):
				hq.world_card = command[1]
		"world_start":
			_start_run(false,command[2],command[1])
		"daily_start":
			_start_run(false,"daily",Worlds.FRONTIER)
		"collection_page":
			hq.collection_page = command[1]
			hq.collection_index = 0
		"collection_index":
			hq.collection_index = command[1]
		"enemy_card":
			if Collection.FIELD_NOTES.has(command[1]):
				hq.enemy_card = command[1]
				page = "enemy"
		"research_tab":
			hq.research_tab = command[1]
		"armory_family":
			hq.armory_family = command[1]
		"fortress_card":
			hq.fortress_card = command[1]
		"buy_research", "equip_fortress", "equip_starter", "claim":
			_change_campaign(command)
		"training":
			_train(command[1])
		"setting":
			_change_setting(command)
		"save_receipt":
			if not pending_report.is_empty():
				_commit_receipt()
		"discard_checkpoint":
			if page == "repair_save" and invalid_checkpoint:
				var next: Dictionary = profile.state.duplicate(true)
				next.active_id = ""
				next.checkpoint = {}
				if _commit(next):
					invalid_checkpoint = false
					_show_hq()
		"reset":
			if page == "reset":
				_reset_progress()

func daily_offer() -> Dictionary:
	return Worlds.daily(Worlds.offered_day(profile.state.campaign,int(Time.get_unix_time_from_system())))

func _change_campaign(command: Array) -> void:
	var next: Dictionary = profile.state.duplicate(true)
	var c: Dictionary = next.campaign
	var copy := ""
	match command[0]:
		"buy_research":
			if not Campaign.research(c,command[1],command[2]):
				return
			if production_enabled:
				Guide.finish(next,"research")
				Guide.finish(next,"research_buy")
			copy = "%s · Rank %s" % [Meta.RESEARCH[command[1]].name, c.research[command[1]]]
		"equip_fortress":
			if not Campaign.owns_fortress(c,command[1]):
				return
			c.fortress = command[1]
			copy = Meta.FORTRESSES[c.fortress].name + " equipped for your next run."
		"equip_starter":
			if command[1] not in Campaign.starters(c):
				return
			c.starter = command[1]
			copy = Data.WEAPONS[c.starter].name + " equipped for your next run."
		"claim":
			if not Campaign.claim_offline(c,command[1],command[2]):
				return
			copy = "+%s Royal Seals" % command[1]
	if _commit(next):
		_play("reward" if command[0]=="claim" and production_enabled else "buy")
		_message(copy,3.5)
	else:
		_message("Could not save this change. Try again.")

func _change_setting(command: Array) -> void:
	var key: String = command[1]
	if key not in ["music","sfx","haptics","reduced_motion","effects","frame_rate","camera_shake","guide"]:
		return
	var next: Dictionary = profile.state.duplicate(true)
	if key in ["music","sfx"]:
		next[key] = clampf(float(next[key]) + int(command[2]) * .2,0,1)
	elif key=="effects":
		next.effects = posmod(int(next.effects)+1,3)
	elif key=="frame_rate":
		next.frame_rate = 30 if int(next.frame_rate)==60 else 60
	elif key=="guide":
		next.guide.enabled = not next.guide.enabled
	else:
		next[key] = not next[key]
	if _commit(next):
		_update_audio_mix()
		_apply_presentation_settings()

func _apply_presentation_settings() -> void:
	board.reduced = profile.state.reduced_motion
	if production_enabled:
		Engine.max_fps = int(profile.state.frame_rate)
		board.set_effect_level(int(profile.state.effects))
		board.camera_shake = profile.state.camera_shake

func _finish_tip(id: String) -> void:
	if not production_enabled or not Guide.TOPICS.has(id) or not Guide.active(profile.state,id):
		return
	var next: Dictionary = profile.state.duplicate(true)
	Guide.finish(next,id)
	_commit(next)

func battle_tip() -> String:
	return Guide.battle(profile.state,sim,overlay) if production_enabled and not training and sim!=null else ""

func headquarters_tip() -> String:
	return Guide.headquarters(profile.state,page) if production_enabled else ""

func _train(entry: String) -> void:
	var family: String = Data.EVOLUTIONS.get(entry,{}).get("family",entry)
	if not Data.WEAPONS.has(family):
		return
	var battle := Combat.new()
	battle.start(307,true)
	battle.mounts[0].id = family
	if entry != family:
		battle.mounts[0].evolution = entry
	battle.mounts[0].power = 2
	battle.mounts[0].tempo = 2
	battle.max_hp = 420
	battle.hp = 420
	battle.gold = 100
	battle.wave_length = 19*Data.HZ
	battle.schedule.clear()
	for i in range(9):
		battle._schedule_enemy(["infantry","scout","armor","swarm"][i%4],16+i*39,[1,1,3,3,5,5,7,7,1][i],(i%3-1)*20)
	training = true
	training_finished = false
	training_name = Data.EVOLUTIONS[entry].name if entry != family else Data.WEAPONS[family].name
	_show_battle(battle)

func _reset_progress() -> void:
	if profile.unreadable and not profile.allow_confirmed_recovery():
		_message("The save could not be archived. Try again.")
		return
	var next: Dictionary = profile.state.duplicate(true)
	next.campaign = Campaign.empty()
	if production_enabled:
		next.guide.seen = {}
	next.best = 0
	next.speed_unlocked = false
	next.battle_speed = 1
	next.checkpoint = {}
	next.active_id = ""
	if _commit(next):
		invalid_checkpoint = false
		sim = null
		board.sim = null
		hq.research_tab = 0
		hq.armory_family = "archer"
		hq.fortress_card = "wooden"
		_show_hq()
		_message("Progress reset.")

func _message(value: String, seconds: float = 2.4) -> void:
	note = value
	note_time = seconds

func _consume() -> void:
	var events: Array[Dictionary] = sim.take_events()
	board.react(events)
	var milestone := false
	var checkpoint_dirty := false
	var boss_seen := false
	for event in events:
		var d: Dictionary = event.data
		if event.type in ["wave", "purchase", "draft", "reroll", "power", "boss_kill", "checkpoint", "mount_hit"]:
			checkpoint_dirty = true
		match event.type:
			"wave":
				board.warm_wave(sim.schedule)
				if production_enabled and d.wave>1 and d.wave%5!=0:
					_play("wave")
				if d.wave == 3:
					_message("Second mount open · choose a new weapon.", 5.0)
				elif d.wave in [6, 11]:
					_message("New mount available.", 3.5)
				elif d.wave == int(sim.campaign_rules.get("mount_siege_from",Data.MOUNT_SIEGE_WAVE)) and Worlds.has_mount_siege(sim):
					_message("Gatebreakers target weapons · two hits cause a jam.", 4.5)
				else:
					var assault := Worlds.assault_for(sim)
					if not assault.is_empty(): _message(assault.notice,4.0)
			"spawn":
				if worlds_enabled and not training and not profile.state.campaign.discovered.has(d.id):
					checkpoint_dirty = true
			"shot":
				_play(d.id if d.id != "archer" else "arrow")
			"impact":
				if d.id == "archer":
					_play("hit")
				elif d.id in ["cannon","mortar"]:
					_play("blast")
			"beam":
				if d.primary and d.id != "heal":
					_play(d.id)
			"cone":
				_play("flame")
			"reaction":
				_play("reaction")
			"notice":
				_message(d.text,2.6)
			"freeze":
				_play("freeze")
			"kill":
				if sim.wave <= 5:
					_play("coin")
			"purchase":
				_play("rank" if production_enabled and d.kind in ["power","tempo"] else "buy")
				_vibrate(15)
				match d.kind:
					"mount": _message(Data.WEAPONS[d.id].name + " mounted")
					"power": _message("Damage increased")
					"tempo": _message("Fire rate increased")
					"repair": _message("Fortress repaired")
					"evolution":
						_play("evolution")
						_message(Data.EVOLUTIONS[d.id].name + " evolved")
			"fortress_hit":
				_play("gate")
				if d.id == "boss":
					_vibrate(36)
			"mount_targeted":
				_play("warning")
				if note_time<=0:
					_message("Gatebreaker aiming at %s" % Data.WEAPONS[sim.mounts[d.slot].id].name,2.0)
			"mount_hit":
				_play("gate")
				if d.jammed:
					_vibrate(26)
					_message("%s jammed · resumes automatically" % Data.WEAPONS[sim.mounts[d.slot].id].name, 2.5)
			"boss":
				_play("warning")
				_message(Data.ENEMIES[d.id].name + " · watch the marked lane.", 3.4)
			"warning":
				_play("warning")
				_vibrate(22)
			"stagger":
				_play("buy")
				_message("Ram staggered · charge interrupted!")
			"boss_kill":
				var first: bool = not training and not profile.state.speed_unlocked
				boss_seen = not training
				if not campaign_enabled:
					profile.state.speed_unlocked = true
					_save()
				_play("victory")
				_vibrate(26)
				_message("Boss defeated · 2× speed unlocked" if first else "Boss defeated · +%s gold" % d.gold, 5.0)
			"power":
				_play("buy")
				_message(Data.POWERS[d.id].name + " equipped")
			"checkpoint":
				if not campaign_enabled:
					profile.state.best = maxi(int(profile.state.best), sim.cleared)
					profile.state.checkpoint = sim.checkpoint()
					_save()
			"clear":
				if worlds_enabled and d.wave==30 and sim.run_mode=="campaign":
					_message("World conquered · continue into Endless or end and collect.",5)
			"complete":
				_play("victory")
				_vibrate(26)
			"dead":
				if not campaign_enabled:
					profile.state.best = maxi(int(profile.state.best), sim.cleared)
					profile.state.checkpoint = {}
					_save()
				_play("defeat")
				_vibrate(49)
		if event.type in ["wave", "purchase", "draft", "power", "boss", "boss_kill", "stagger", "dead"] and diagnostics.size() < 1400:
			diagnostics.append({"tick":sim.tick, "type":event.type, "data":d})
			milestone = true
	if milestone and OS.has_feature("android") and OS.is_debug_build():
		var trace := FileAccess.open("user://stage1-diagnostics.json", FileAccess.WRITE)
		if trace != null:
			trace.store_string(JSON.stringify({"seed":sim.seed_value - 1, "wave":sim.wave, "phase":sim.phase, "gold":sim.gold,
				"mounts":sim.mounts, "metrics":sim.metrics, "events":diagnostics}))
	if training:
		if sim.phase == "dead" or sim.cleared >= 1:
			training_finished = true
			overlay = "training_done"
	elif campaign_enabled:
		if sim.phase in ["dead","complete"]:
			_finish_run()
		elif checkpoint_dirty:
			_save_live(boss_seen)

func _save() -> void:
	save_fault = not profile.commit()

func _commit(next: Dictionary) -> bool:
	if campaign_enabled:
		var utc := int(Time.get_unix_time_from_system())
		Campaign.heartbeat(next.campaign,utc)
		if worlds_enabled:
			next.campaign.daily_day = Worlds.offered_day(next.campaign,utc)
	save_fault = not profile.commit(next)
	if not save_fault:
		autosave_elapsed = 0
	return not save_fault

func _save_live(boss_seen: bool = false) -> bool:
	if profile.unreadable:
		return false
	var next: Dictionary = profile.state.duplicate(true)
	if screen == "battle" and not training and sim != null and sim.phase not in ["dead","complete"] and not next.get("active_id","").is_empty():
		next.speed_unlocked = next.speed_unlocked or ((boss_seen or int(sim.metrics.boss_kills) > 0) and sim.run_mode!="daily")
		next.checkpoint = sim.checkpoint()
		if worlds_enabled:
			Collection.discover(next.campaign,sim.seen_enemies,sim.defeated_enemies)
		if production_enabled and sim.run_mode=="campaign":
			Guide.infer_battle_actions(next,sim)
	return _commit(next)

func _collect_elapsed() -> void:
	if profile.unreadable:
		return
	var next: Dictionary = profile.state.duplicate(true)
	Campaign.accrue(next.campaign,int(Time.get_unix_time_from_system()))
	_commit(next)

func _finish_run(retired: bool = false) -> void:
	if pending_report.is_empty() and not profile.state.get("active_id","").is_empty():
		pending_report = sim.run_report(retired)
		_commit_receipt()
		_show_hq("receipt")

func _commit_receipt() -> void:
	var next: Dictionary = profile.state.duplicate(true)
	if Campaign.finalize(next,next.get("active_id",""),pending_report):
		next.speed_unlocked = next.speed_unlocked or (int(pending_report.bosses)>0 and pending_report.mode!="daily")
		if production_enabled and pending_report.mode=="campaign" and sim!=null:
			Guide.infer_battle_actions(next,sim)
		if _commit(next):
			pending_report.clear()
			note_time = 0

func _start_audio() -> void:
	if mute_audio:
		return
	for bus in ["Music","Battle"]:
		if AudioServer.get_bus_index(bus)<0:
			AudioServer.add_bus()
			AudioServer.set_bus_name(AudioServer.bus_count-1,bus)
	for id in ["arrow", "hit", "cannon", "blast", "frost", "freeze", "coin", "buy", "warning", "gate", "victory", "defeat",
			"lightning","flame","poison","mortar","laser","reaction","evolution"]:
		audio_clips[id] = load("res://game/assets/audio/%s.wav" % id)
	if production_enabled:
		for id in ["rank","wave","reward"]:
			audio_clips[id] = load("res://game/assets/audio/stage5/%s.wav" % id)
		warning_player = AudioStreamPlayer.new()
		warning_player.bus = "Battle"
		warning_player.volume_db = -2.0
		add_child(warning_player)
	for index in range(12):
		var voice := AudioStreamPlayer.new()
		voice.bus = "Battle"
		add_child(voice)
		audio_players.append(voice)
	music = AudioStreamPlayer.new()
	music.bus = "Music"
	add_child(music)
	_update_audio_mix()
	_change_track("")

func _change_track(world: String) -> void:
	var key := world if Worlds.WORLDS.has(world) else Worlds.FRONTIER
	if music == null or music_world == key:
		return
	var stream := load(Soundtrack.path_for(key)) as AudioStreamWAV
	if stream == null:
		return
	stream.loop_end = roundi(stream.get_length() * stream.mix_rate)
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	music.stream = stream
	music_world = key
	music.play()

func _update_audio_mix() -> void:
	if mute_audio:
		return
	for item in [["Music", "music"], ["Battle", "sfx"]]:
		var index := AudioServer.get_bus_index(item[0])
		var ratio: float = profile.state[item[1]]
		AudioServer.set_bus_mute(index, ratio < .01)
		AudioServer.set_bus_volume_db(index, linear_to_db(maxf(.001, ratio)))

func _exit_tree() -> void:
	for voice in audio_players:
		voice.stop()
		voice.stream = null
	if warning_player!=null:
		warning_player.stop()
		warning_player.stream = null
	if music!=null:
		music.stop()
		music.stream = null
	audio_clips.clear()

func _play(id: String) -> void:
	if mute_audio or suspended or float(profile.state.sfx)<.01 or not audio_clips.has(id):
		return
	var now := Time.get_ticks_msec()
	var spacing := 52
	if id in ["coin", "gate", "warning"]:
		spacing = 250
	if now - int(audio_time.get(id, -1000)) < spacing:
		return
	audio_time[id] = now
	if warning_player!=null and id in ["warning","victory","defeat","reward"]:
		warning_player.stream = audio_clips[id]
		warning_player.play()
		return
	for voice in audio_players:
		if not voice.playing:
			voice.stream = audio_clips[id]
			voice.pitch_scale = 1.0 + (float(now % 7) - 3) * .015 if id in ["arrow", "hit", "coin"] else 1.0
			voice.volume_db = -10.0 if id in ["arrow", "hit", "coin"] else -3.0
			voice.play()
			return

func _vibrate(duration: int) -> void:
	if profile.state.haptics and OS.has_feature("mobile") and not qa_mode:
		Input.vibrate_handheld(duration)
