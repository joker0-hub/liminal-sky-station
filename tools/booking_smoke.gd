extends SceneTree

# Run with a display, --fixed-fps 30 and -- followed by an optional capture directory.
var scene
var booking
var out := ""
var failed := false

func _initialize() -> void:
	call_deferred("test")


func verify(ok: bool, label: String) -> void:
	if not ok:
		failed = true
		push_error(label)
	else:
		print("PASS ", label)


func draw(count: int) -> void:
	for i in count:
		await RenderingServer.frame_post_draw


func snap(label: String) -> void:
	if out.is_empty():
		return
	var path := out.path_join(label+".png")
	var result := root.get_texture().get_image().save_png(path)
	verify(result==OK,"capture "+label)


func hover(point: Vector2) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	root.push_input(motion,true)


func turn(dragging: bool, over_hud := false) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = scene.hud.toggle_button.get_global_rect().get_center() if over_hud else root.get_visible_rect().get_center()
	motion.relative = Vector2(48., -6.)
	motion.screen_relative = motion.relative
	if dragging:
		motion.button_mask = MOUSE_BUTTON_MASK_LEFT
	root.push_input(motion, true)


func click(point: Vector2) -> void:
	hover(point)
	for pressed in [true,false]:
		var event := InputEventMouseButton.new()
		event.button_index = MOUSE_BUTTON_LEFT
		event.position = point
		event.global_position = point
		event.pressed = pressed
		root.push_input(event,true)
		await process_frame


func key(code: Key) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	root.push_input(event,true)
	await process_frame


func test() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		out = args[0]
		DirAccess.make_dir_recursive_absolute(out)
	scene = load("res://station.tscn").instantiate()
	root.add_child(scene)
	await process_frame
	scene.enter_station()
	scene._finish_entrance_cinematic(true)
	scene.set_time_mode(1,true,true)
	booking=scene.booking
	await draw(19)
	var start: Camera3D = root.get_camera_3d()
	var hud=scene.hud
	var center:=root.get_visible_rect().get_center()
	snap("01_dock")
	verify(hud.purchase_button.is_visible_in_tree(),"purchase action available")
	await click(hud.purchase_button.get_global_rect().get_center())
	await draw(15)
	verify(root.get_camera_3d()==booking._window,"real ticket office camera")
	snap("02_counter")
	await draw(24)
	snap("03_flight")
	await draw(31)
	verify(booking.phase==booking.Phase.FRONT,"ticket arrives")
	verify(booking._ticket.position.distance_to(center)<.5,"ticket centred")
	snap("04_ticket")
	var size: Vector2 = booking._bounds.size
	hover(center + size*Vector2(-.398,-.274))
	await draw(18)
	verify(booking._lean.x<-.73 and booking._lean.y<-.49,"tilt toward upper left")
	snap("04a_crystal")
	hover(center+size*Vector2(.398,.313))
	await draw(22)
	verify(booking._lean.x>.75 and booking._lean.y>.56,"turn toward lower right")
	var held: Vector2 = booking._lean
	await draw(6)
	verify(booking._lean==held,"no idle sway")
	snap("04b_amber")
	hover(Vector2(15.,15.))
	await draw(20)
	verify(booking._lean==Vector2.ZERO,"leaving the print resets it")
	hover(center+size*Vector2(.41,-.25))
	await draw(14)
	await click(center+size*Vector2(.41,-.25))
	await draw(4)
	verify(booking._letter_progress == 0.,"paper turns before the ink appears")
	snap("05_turn")
	await draw(19)
	verify(booking.phase==booking.Phase.BACK,"click reveals project")
	verify(booking._letter_progress>0. and booking._letter_progress<.08,"salutation starts on the back")
	snap("06a_greeting")
	hover(center+size*Vector2(-.38,.25))
	await draw(70)
	verify(booking._letter_progress>.41 and booking._letter_progress<.55,"letter reaches midpoint")
	snap("06b_writing")
	verify(booking._lean==Vector2.ZERO,"letter stays flat")
	await draw(96)
	verify(booking._letter_progress==1.,"signature complete within six seconds")
	snap("06_about")
	await click(center)
	await draw(21)
	verify(booking.phase==booking.Phase.FRONT,"return to face")
	var touch := InputEventScreenTouch.new()
	touch.pressed = true
	touch.position = center
	root.push_input(touch,true)
	var drag := InputEventScreenDrag.new()
	drag.position = center + size*Vector2(.395,-.23)
	root.push_input(drag,true)
	await draw(17)
	verify(booking._lean.x > .70, "drag changes perspective")
	touch.pressed = false
	touch.position = drag.position
	root.push_input(touch,true)
	await draw(21)
	verify(booking.phase==booking.Phase.FRONT and booking._lean==Vector2.ZERO, "releasing a drag does not flip")
	var direction := start.rotation
	turn(true)
	verify(start.rotation.is_equal_approx(direction),"ticket owns look input while open")
	await click(booking._close.get_global_rect().get_center())
	turn(true)
	verify(not start.rotation.is_equal_approx(direction),"first platform drag works during the return fade")
	await draw(18)
	verify(root.get_camera_3d()==start and not booking.visible and hud.visible,"close and restore")
	await key(KEY_HOME)
	verify(start.rotation.is_equal_approx(direction),"Home restores the platform view")
	await key(KEY_F)
	await draw(12)
	await key(KEY_ESCAPE)
	await draw(16)
	verify(not booking.visible and root.get_camera_3d()==start,"interrupt and restore")
	var foot:=Vector3(43.66,10.536,-1.72)
	scene.walker.enter(foot,(booking.WINDOW-(foot+Vector3.UP*1.6)).normalized())
	scene._update_hud()
	await draw(12)
	var eye: Camera3D=scene.walker.eye
	verify(booking.at_window(center),"walk up to window")
	snap("07_walk")
	var pos: Vector3=scene.walker.position
	var sign_pos:=eye.unproject_position(Vector3(42.988,11.87,-3.015))
	await click(sign_pos)
	await draw(66)
	verify(booking.phase==booking.Phase.FRONT and root.get_camera_3d()==eye,"buy in place")
	verify(pos.distance_to(scene.walker.position)<.01,"walking suspended")
	await key(KEY_SPACE)
	await draw(20)
	verify(booking.phase==booking.Phase.BACK,"keyboard flip")
	verify(booking._letter_progress<.06,"new reading starts with fresh paper")
	await click(center)
	verify(booking.phase==booking.Phase.BACK and booking._letter_progress==1.,"skip shows full letter without turning")
	var before: Vector2 = scene.walker.target_look
	await click(booking._close.get_global_rect().get_center())
	verify(Input.mouse_mode == Input.MOUSE_MODE_CAPTURED,"closing from a free cursor resumes walking capture")
	turn(false)
	verify(not scene.walker.target_look.is_equal_approx(before),"first mouse movement on foot reaches the walker")
	await draw(18)
	verify(scene.walker.walking and not booking.visible and eye.current,"resume on foot")
	verify(absf(angle_difference(eye.rotation.y,before.y))>.05,"walker turns without a second click")
	before = scene.walker.target_look
	turn(false, true)
	verify(not scene.walker.target_look.is_equal_approx(before),"locked movement over a HUD button still turns")
	await key(KEY_F)
	await draw(12)
	await key(KEY_ESCAPE)
	await draw(16)
	verify(Input.mouse_mode == Input.MOUSE_MODE_CAPTURED and not booking.visible,"Escape restores a captured walk")
	await key(KEY_ESCAPE)
	verify(Input.mouse_mode == Input.MOUSE_MODE_VISIBLE,"Escape still releases the mouse afterwards")
	scene.soundscape.stop_all()
	await create_timer(.5).timeout
	scene.queue_free()
	await draw(6)
	print("RESULT ", "FAIL" if failed else "PASS")
	quit(int(failed))
