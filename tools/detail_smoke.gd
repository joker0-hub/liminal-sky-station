extends SceneTree

# Run with the normal renderer and --audio-driver Dummy for a silent loopback test.
var failed := false
var s
var peak_duck := 0.0
var peak_bus := -100.0
var peak_speed := 0.0
var peak_wake := 0.
var peak_power := 0.
var low_brake := 1.


func _initialize() -> void:
	call_deferred("run")


func check(condition: bool, label: String) -> void:
	if not condition:
		failed = true
		push_error(label)
	else:
		print("PASS ", label)


func run() -> void:
	if OS.get_cmdline_user_args().has("--logic"):
		root.disable_3d = true
	s = load("res://station.tscn").instantiate()
	root.add_child(s)
	await process_frame
	var a = s.soundscape
	var detail = s.detail_pass
	check(a != null and a.active, "sound buses ready")
	check(detail.enabled and detail._ornaments.size() == 28 and detail._lenses.size() == 2, "original fixtures and headlamps")
	check(detail._seats.size() > 0 and detail._surfaces.size() > 3, "materials found")
	var clouds: ShaderMaterial = s.native_cloud.material_override
	var relief: ImageTexture3D = clouds.get_shader_parameter("billow_field")
	check(relief != null and relief.get_depth() == 64 and relief.get_width() == 64, "billow volume loaded")
	var total := 0
	for batch in detail._rivets.get_children():
		total += batch.multimesh.instance_count
	print("RIVETS ", total)
	check(total > 0 and detail._rivets.get_parent() == s.train, "train-local rivets")
	var attachments = [detail._ironwork, detail._gear, detail._cab, detail._car, detail._waiting, detail._track]
	# Web geometry optimization can split the tactile surface into two primitives.
	for title in ["精修｜轨头", "精修｜轨腰", "精修｜盲道 ｜砂面"]:
		var found := false
		for track in detail._track_materials:
			if track.new.resource_name.begins_with(title):
				found = true
		check(found, title)
	check(detail._mechanism.size() == 8 and detail._lamp != null, "cab hands, controls and light")
	check(detail._wind_materials.size() >= 4, "flowers, cloth and dust use passing air")
	var life: Node3D = detail.platform_life.group
	var additions := {}
	for part in life.get_children():
		if part is MultiMeshInstance3D:
			var title := String(part.name).get_slice("_", 0)
			additions[title] = additions.get(title, 0) + part.multimesh.instance_count
			if title in ["Steam", "News"]:
				check(part.material_override in detail._wind_materials, title + " shares station wind")
	check(additions.get("News") == 2 and additions.get("Steam") == 1, "two folded newspapers and a hot cup")
	check(additions.has_all(["Kiosk", "Counter", "EnamelSigns", "Office", "Parasol", "Cafe",
			"Porcelain", "Binding", "Pages", "Post", "Letters"]), "complete east kiosk and reading corner")
	var baked := false
	for stone: ShaderMaterial in s.stone_surfaces.values():
		var map := stone.get_shader_parameter("platform_bounce") as Texture2D
		baked = baked or (map != null and map.get_width() == 4096 and map.get_height() == 310)
	check(baked, "Cycles indirect and contact survey is bound")
	check(s.world_env.fog_enabled and not s.world_env.ssr_enabled, "distance haze and single deck reflection")
	check(s.get_node("SunAperture").layers == 8, "sun optics excluded from mirrored view")
	if RenderingServer.get_current_rendering_method() == "forward_plus":
		check(s.framing.attributes == s.walker.eye.attributes and s.framing.attributes != null, "shared optical focus")
		check(s.world_env.ssao_enabled and s.world_env.ssil_enabled, "contact and bounced light")
	check(detail._dial_poses.size() == 2, "seconds subdial on both clock faces")
	for tick in [0, 15, 30, 45, 60]:
		detail.tick_clock(tick)
		var valid := true
		for j in detail._dial_poses.size():
			var pose: Transform3D = detail._second_hands.get_instance_transform(j)
			var original: Transform3D = detail._dial_poses[j]
			var expected := Vector3(sin(tick * TAU / 60.0), cos(tick * TAU / 60.0), 0)
			valid = valid and pose.origin.is_equal_approx(original.origin) and (pose.basis.y - original.basis * expected).length() < .001
		var face := Vector3(0,cos(tick * TAU / 60.),sin(tick * TAU / 60.))
		check((detail._mechanism.Tick.basis.y - face).length() < .001, "cab clock %d" % tick)
		check(valid, "clock hands tick %d" % tick)
	detail.tick_clock(s.station_clock.last_seconds)
	for group in attachments:
		var count := 0
		for batch: MultiMeshInstance3D in group.get_children():
			count += batch.multimesh.instance_count
			if String(batch.name).begins_with("Web_"):
				check(batch.material_override in s.wheel_surfaces.values(), "wheel web uses the original tread shader")
		var counts := {"Ironwork":508, "RunningGear":40, "DrivingDesk":13, "CarriageDetails":84, "WaitingArea":26, "TrackFittings":359}
		check(count == counts[String(group.name)], "fittings %s %s" % [group.name, count])
		check(group.get_parent() == (s.station if group in [detail._ironwork, detail._waiting, detail._track] else s.train), "correct parent")
	var capture := AudioEffectRecord.new()
	AudioServer.add_bus_effect(0, capture)
	capture.set_recording_active(true)
	s.enter_station()
	var limit := Time.get_ticks_msec() + 90000
	while s.train_in_motion and Time.get_ticks_msec() < limit:
		peak_speed = maxf(peak_speed, detail._speed)
		peak_wake = maxf(peak_wake, detail._wake.y)
		peak_power = maxf(peak_power, detail._power)
		low_brake = minf(low_brake, detail._brake)
		peak_duck = maxf(peak_duck, a.music_duck_db)
		peak_bus = maxf(peak_bus, a._bus_peak(0))
		await process_frame
	check(s.doors_open and not s.train_in_motion and is_zero_approx(s.train.position.x), "arrival and boarding")
	check(peak_speed > 2.0 and detail._speed < 0.05, "speedometer in motion and back at rest")
	print("Controls: current ", peak_power, " low pressure ", low_brake, " final ", detail._brake, " power ", detail._power)
	check(peak_power > .25 and low_brake < .10 and detail._brake > .98 and detail._power < .01, "release, draw current and brake")
	check(peak_wake > .55 and absf(detail._wake.y) < .04, "wake decays after arrival")
	check(peak_duck > 0.1 and peak_bus > -55., "audio and automatic music ducking")
	print("Peak dB ", peak_bus, " maximum duck dB ", peak_duck)
	s.select_view(3, true)
	await create_timer(1.25).timeout
	check(a.interior_mix > .95 and a.door_mix > .88, "outdoor to open carriage mix")
	await s.request_door()
	await create_timer(.5).timeout
	check(not s.doors_open and a.door_mix < .1, "door attenuation")
	capture.set_recording_active(false)
	var recording := capture.get_recording()
	var args := OS.get_cmdline_user_args()
	if not args.is_empty() and not args[0].begins_with("--"):
		check(recording.save_to_wav(args[0]) == OK, "master recording")
	AudioServer.remove_bus_effect(0, AudioServer.get_bus_effect_count(0) - 1)
	a.play_clock_chime(false)
	s.toggle_mute()
	await create_timer(.23).timeout
	check(AudioServer.is_bus_mute(a.event_bus) and not a.clock_player.playing, "silence ongoing chime")
	s.toggle_mute()
	s.toggle_ambience()
	check(AudioServer.is_bus_mute(AudioServer.get_bus_index(a.BUS_WIND)) and not AudioServer.is_bus_mute(AudioServer.get_bus_index(a.BUS_BGM)), "independent ambience")
	s.toggle_ambience()
	var music_index := AudioServer.get_bus_index(a.BUS_BGM)
	var playhead: float = a.bgm_player.get_playback_position()
	s.toggle_bgm()
	await create_timer(.16).timeout
	check(AudioServer.is_bus_mute(music_index), "independent music")
	s.toggle_bgm()
	s.toggle_bgm()
	s.toggle_bgm()
	await create_timer(.2).timeout
	check(not AudioServer.is_bus_mute(music_index) and a.bgm_player.get_playback_position() > playhead, "rapid unmute preserves the music timeline")
	var view := root
	var before_taa: bool = view.use_taa
	var before_msaa: int = view.msaa_3d
	if RenderingServer.get_current_rendering_method() == "forward_plus":
		check(not before_taa and before_msaa >= Viewport.MSAA_2X and view.screen_space_aa == Viewport.SCREEN_SPACE_AA_FXAA, "stable multisampling with filtered highlights")
	s.select_view(0, true)
	s._spawn_walker()
	check(view.use_taa == before_taa and view.msaa_3d == before_msaa, "no antialiasing switch on entering a walk")
	s.walker.head_bob_offset = Vector3.UP * .01
	for i in 75:
		s.walker._process(1.0 / 30.0)
	check(s.walker.head_bob_offset == Vector3.ZERO, "stationary platform camera stops moving")
	s.walker.target_look.x = 1.15
	for i in 75:
		s.walker._process(1.0 / 30.0)
	check(absf(s.walker.head_bob_offset.y) < .00001, "idle upward view settles")
	s.select_view(3, true)
	check(view.use_taa == before_taa and view.msaa_3d == before_msaa, "restore framed camera antialiasing")
	var pose: Transform3D = s.framing.transform
	var key := InputEventKey.new()
	key.keycode = KEY_P
	key.pressed = true
	for value in [false, true]:
		s._unhandled_input(key)
		for i in 10: await process_frame
		check(clouds.get_shader_parameter("fine_detail") == value, "cloud relief switch")
		for wind in detail._wind_materials:
			check(wind.get_shader_parameter("fine_air") == value, "air switch")
		check(detail.enabled == value and detail._rivets.visible == value and a.fine_detail == value, "switch visuals and sound %s" % value)
		check(life.visible == value and life.get_node("TicketOfficeLamp").is_visible_in_tree() == value,
				"platform and lamp visibility")
		var physics: PhysicsDirectSpaceState3D = s.get_world_3d().direct_space_state
		for location: Vector3 in [Vector3(43.66,11.53,-2.02),Vector3(28.605,11.04,-1.52),Vector3(32.45,11.,-3.)]:
			var query := PhysicsRayQueryParameters3D.create(location, location + Vector3.FORWARD)
			var hit := physics.intersect_ray(query)
			check((hit.get("collider") == life.get_node("Fixtures")) == value, "collision switch %s" % location)
		var passage := PhysicsRayQueryParameters3D.create(Vector3(42.,11.,-1.81), Vector3(45.4,11.,-1.81))
		check(physics.intersect_ray(passage).is_empty(), "passage between counter and bench")
		var aisle := PhysicsShapeQueryParameters3D.new()
		var capsule := CapsuleShape3D.new()
		capsule.height = 1.58
		capsule.radius = .205
		aisle.shape = capsule
		aisle.transform = Transform3D(Basis.IDENTITY, Vector3(42.,11.325,-1.82))
		aisle.motion = Vector3(3.49,0,0)
		check(physics.cast_motion(aisle)[0] >= .999, "full player capsule clears counter")
		aisle.transform.origin = Vector3(43.66,11.325,-1.82)
		aisle.motion = Vector3(0,0,-1.4)
		var fraction := physics.cast_motion(aisle)[0]
		check((fraction < .7) == value, "cannot enter closed ticket office")
		for group in attachments:
			check(group.visible == value, "%s visibility" % group.name)
		for mat: ShaderMaterial in s.wheel_surfaces.values():
			if mat.shader == detail.Visuals.TRAIN_WHEEL:
				check(mat.get_shader_parameter("fine_detail") == value, "axle mapping switch")
		check(s.framing.transform.is_equal_approx(pose), "same framing")
		for track in detail._track_materials:
			check(track.part.get_surface_override_material(track.index) == (track.new if value else track.old), "track materials follow switch")
		for seat in detail._seats:
			if seat.part.get_surface_override_material(seat.index) != (seat.new if value else seat.old):
				check(false, "seat override")
				break
	key.keycode = KEY_5
	s._unhandled_input(key)
	check(s.active_view == 4 and not s.walker.walking and s.framing.position.is_equal_approx(s.CAB_EYE), "cab shortcut")
	var zoom := InputEventMouseButton.new()
	zoom.button_index = MOUSE_BUTTON_WHEEL_UP
	zoom.pressed = true
	s._unhandled_input(zoom)
	check(s.framing.fov < s.CAB_FOV, "inspect dial")
	key.keycode = KEY_HOME
	s._unhandled_input(key)
	check(is_equal_approx(s.framing.fov, s.CAB_FOV), "reset driver's view")
	check(s.hud.shot_buttons.size() == 5, "cab HUD")
	var space: PhysicsDirectSpaceState3D = s.get_world_3d().direct_space_state
	var probe := PhysicsRayQueryParameters3D.create(Vector3(15.7, 12.15, 5.57), Vector3(16.72, 12.15, 5.57))
	var wall := space.intersect_ray(probe)
	check(not wall.is_empty() and absf(wall.position.x - 16.275) < .02, "driver seat protected by bulkhead")
	check(s.walkable.ramps[0].disabled != s.doors_open, "boarding ramp matches doors")
	s.set_time_mode(2, true, true)
	s.run_train_cycle()
	var follows := true
	var moved := false
	while s.train_in_motion:
		await process_frame
		if s.train.position.x < -10.:
			moved = true
			follows = follows and absf(s.framing.position.x - s.train.position.x - s.CAB_EYE.x) < .01
	check(moved and follows and a.cab_mix > .98, "camera and interior follow the moving train")
	check(is_equal_approx(detail._lamplight, 1.), "night instrument illumination")
	check(s.optics._night_seconds > 1. and not s.get_node("SunAperture").visible, "moving night sky without sun halo")
	check(s.doors_open and not s.train_in_motion and is_zero_approx(s.train.position.x), "night departure and return")
	a.stop_all()
	await create_timer(0.45).timeout
	s.queue_free()
	for i in 8: await process_frame
	print("RESULT ", "FAIL" if failed else "PASS")
	quit(int(failed))
