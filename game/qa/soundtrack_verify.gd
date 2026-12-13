extends "res://game/qa/stage_four_visual.gd"

const Score = preload("res://game/soundtrack.gd")

func _run() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out))
	app = Stage.instantiate()
	root.add_child(app)
	app.set_process(false)
	AudioServer.set_bus_mute(0,true)
	var bus := AudioServer.get_bus_index("Music")
	var battle := AudioServer.get_bus_index("Battle")
	var capture := AudioEffectCapture.new()
	capture.buffer_length = 0.7
	AudioServer.add_bus_effect(bus,capture)
	await _frame()
	_check(app.music_world==Worlds.FRONTIER and app.music.playing,"Headquarters starts the bundled soundtrack")
	var known := {}
	for world in Worlds.ORDER:
		app._change_track(world)
		var stream: AudioStreamWAV = app.music.stream
		if stream==null:
			_check(false,"Missing soundtrack for "+world)
			continue
		_check(stream.resource_path==Score.path_for(world) and stream.loop_mode == AudioStreamWAV.LOOP_FORWARD and not known.has(stream.resource_path),world+" uses a unique looping WAV track")
		known[stream.resource_path] = true
		_check(absf(stream.get_length()-12.0)<0.2,world+" plays a twelve-second loop")
		capture.clear_buffer()
		app.music.play(stream.get_length()*.30)
		await create_timer(.34).timeout
		var buffer := capture.get_buffer(capture.get_frames_available())
		var peak := 0.0
		for frame in buffer: peak = maxf(peak,maxf(absf(frame.x),absf(frame.y)))
		_check(buffer.size()>1500 and peak>.0005 and peak<.44,world+" decodes audible audio on the Music bus with headroom")
		print("TRACK ",world," duration=",snappedf(stream.get_length(),.1)," capture_peak=",snappedf(peak,.0001))
		app.music.play(stream.get_length()-.09)
		await create_timer(.34).timeout
		_check(app.music.playing and app.music.get_playback_position()<2,world+" loops back to the beginning at the end")
	app._change_track("")
	await _frame()
	await _click("settings")
	for i in range(4): await _click("music_less")
	_check(AudioServer.is_bus_mute(bus) and not AudioServer.is_bus_mute(battle),"music can be muted without muting battle sounds")
	await _click("music_more")
	_check(not AudioServer.is_bus_mute(bus),"raising the music setting restores playback")
	_layout()
	await _shot("sound-settings")
	app._notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	_check(app.music.stream_paused,"music pauses in the background")
	app._notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	_check(not app.music.stream_paused,"music resumes in the foreground")
	print("SOUNDTRACK %s CHECKS / %s FAILURES" % [checks,failures])
	quit(int(failures>0))
