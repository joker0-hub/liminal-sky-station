extends CanvasLayer

## The shop is optional. Visiting it from the dock borrows a dedicated camera
## and leaves the current walk, cab or free-flight camera where it was.
enum Phase { IDLE, ARRIVE, ISSUE, FRONT, TURN, BACK, LEAVE }

const FONT := preload("res://assets/fonts/booking.otf")
const FRONT := preload("res://assets/textures/ticket-front.webp")
const BACK := preload("res://assets/textures/ticket-reverse.webp")
const INK := preload("res://assets/textures/ticket-ink.png")
const PANORAMA := preload("res://assets/textures/ticket-landscape.png")
const CANCELLATION := preload("res://assets/textures/ticket-seal.png")
const EMBOSSING := preload("res://assets/textures/ticket-die.png")
const PRINT := preload("res://assets/audio/ticket-press.wav")
const PAPER := preload("res://assets/audio/ticket-turn.wav")
const WINDOW := Vector3(43.659,11.915,-3.01)
const ROLLER := Vector3(43.945,11.599,-3.232)
const COUNTER := Vector3(43.687,11.715,-2.758)
const FLIGHT := 1.64
const FLIP := .59
const LETTER_SECONDS := 5.45

var phase := Phase.IDLE
var elapsed := 0.
var _station: Node3D
var _prior: Camera3D
var _window: Camera3D
var _lean := Vector2.ZERO
var _aim := Vector2.ZERO
var _corners := PackedVector2Array()
var _touch := -1
var _touch_start := Vector2.ZERO
var _dragged := false
var _borrowed := false
var _hud_visible := true
var _started := false
var _show_back := false
var _letter_progress := 0.
var _focus := 0.
var _backdrop := ShaderMaterial.new()
var _ticket := MeshInstance2D.new()
var _shadow := MeshInstance2D.new()
var _caption := Label.new()
var _close := Button.new()
var _prompt := Button.new()
var _audio := AudioStreamPlayer.new()
var _bounds := Rect2()


func install(scene: Node3D) -> void:
	_station = scene
	name = "Booking"
	layer = 12
	scene.add_child(self)
	hide()
	_window = Camera3D.new()
	_window.name = "BookingWindow"
	_window.near = .05
	_window.far = 1600.
	_window.fov = 46.
	_window.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	scene.add_child(_window)
	_window.position = Vector3(43.549,12.014,-1.414)
	_window.look_at(Vector3(43.656,11.921,-3.414))
	var room := ColorRect.new()
	_backdrop.shader = preload("res://shaders/booking_backdrop.gdshader")
	room.material = _backdrop
	room.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(room)
	room.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var stock := _stock()
	for item: MeshInstance2D in [_shadow,_ticket]:
		var mat := ShaderMaterial.new()
		mat.shader = preload("res://shaders/souvenir_ticket.gdshader")
		mat.set_shader_parameter("recto",FRONT)
		mat.set_shader_parameter("verso",BACK)
		mat.set_shader_parameter("handwriting",INK)
		mat.set_shader_parameter("landscape",PANORAMA)
		mat.set_shader_parameter("seal",CANCELLATION)
		mat.set_shader_parameter("die",EMBOSSING)
		mat.set_shader_parameter("drop",item == _shadow)
		item.material = mat
		item.mesh = stock
		add_child(item)
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_caption.add_theme_font_override("font",FONT)
	_caption.add_theme_font_size_override("font_size",17)
	_caption.add_theme_color_override("font_color",Color("#fff2d4"))
	_caption.add_theme_color_override("font_shadow_color",Color("#140f0acc"))
	_caption.add_theme_constant_override("shadow_offset_y",2)
	_caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_caption)
	_close.text = "收起"
	_close.add_theme_font_override("font",FONT)
	_close.add_theme_font_size_override("font_size",16)
	_close.focus_mode = Control.FOCUS_NONE
	_close.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_close.custom_minimum_size = Vector2(86,38)
	scene.hud._style_pill_button(_close,false)
	add_child(_close)
	_close.pressed.connect(dismiss)
	_prompt.text = "点击购票   ·   F"
	_prompt.add_theme_font_override("font",FONT)
	_prompt.add_theme_font_size_override("font_size",16)
	_prompt.custom_minimum_size = Vector2(151,39)
	_prompt.focus_mode = Control.FOCUS_NONE
	_prompt.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	_prompt.pressed.connect(purchase)
	scene.hud._style_pill_button(_prompt,false)
	_prompt.add_theme_stylebox_override("normal",scene.hud._panel(Color("#17201fe6"),Color("#e4bd82b0"),18,Vector2(19,8)))
	_prompt.hide()
	scene.hud.chrome.add_child(_prompt)
	add_child(_audio)
	_audio.volume_db = -6.
	_audio.bus = &"StationSfx"
	get_viewport().size_changed.connect(_layout)
	get_window().mouse_exited.connect(_release_tilt)
	_layout()


# A paper grid with evenly spaced fibres. The vertex shader projects the
# curved sheet in perspective. Geometry is shared with its cast shadow.
func _stock() -> ArrayMesh:
	var positions := PackedVector2Array()
	var uv := PackedVector2Array()
	var indices := PackedInt32Array()
	const COLUMNS := 44
	const ROWS := 16
	for j in ROWS+1:
		for i in COLUMNS+1:
			var q := Vector2(float(i)/COLUMNS,float(j)/ROWS)
			var k := positions.size()
			positions.append(q-Vector2(.5,.5))
			uv.append(q)
			if i>0 and j>0:
				var a := k-COLUMNS-2
				indices.append_array(PackedInt32Array([a,a+1,k,a,k,k-1]))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = positions
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_INDEX] = indices
	var sheet := ArrayMesh.new()
	sheet.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
	return sheet


func _layout() -> void:
	var viewport := get_viewport().get_visible_rect().size
	var w := minf(1060.,minf(viewport.x*.84,viewport.y*1.50))
	var ticket_size := Vector2(w,w*.425)
	_bounds = Rect2((viewport-ticket_size)*.5,ticket_size)
	_release_tilt()
	_set_lean(Vector2.ZERO)
	_close.position = Vector2(viewport.x-114.,23.)
	_caption.size = Vector2(viewport.x,36.)
	_caption.position.y = minf(viewport.y-43.,_bounds.end.y+clampf(viewport.y*.042,14.,44.))
	_prompt.reset_size()
	_prompt.position = Vector2((viewport.x-_prompt.size.x)*.5,viewport.y*.755)
	if phase == Phase.FRONT or phase == Phase.BACK:
		_settle()


func _release_tilt() -> void:
	_aim = Vector2.ZERO
	_touch = -1


# Match the projected corners of the optical grid. A click near a raised
# corner must hit the visible paper, even outside its unrotated bounds.
func _set_lean(value: Vector2) -> void:
	_lean = value
	var a := value.y*.19
	var yaw := -value.x*.228
	_corners.clear()
	for p: Vector2 in [Vector2(-.5,-.2125),Vector2(.5,-.2125),Vector2(.5,.2125),Vector2(-.5,.2125)]:
		var x := p.x*cos(yaw) + p.y*sin(a)*sin(yaw)
		var z := -p.x*sin(yaw) + p.y*sin(a)*cos(yaw)
		var corner := Vector2(x,p.y*cos(a))*_bounds.size.x/(1.-.51*z)
		_corners.append(_bounds.get_center()+corner)
	for item: MeshInstance2D in [_ticket,_shadow]:
		item.material.set_shader_parameter("lean",value)
	_shadow.position = _ticket.position + Vector2(value.x*9.,clampf(_bounds.size.x*.018,2.,18.)+value.y*6.)


func _over_paper(at: Vector2) -> bool:
	return Geometry2D.is_point_in_polygon(at,_corners)


func _aim_at(at: Vector2) -> void:
	var relative := (at-_bounds.get_center())*2./_bounds.size
	_aim = relative.clamp(-Vector2.ONE,Vector2.ONE)


func _play(sound: AudioStream) -> void:
	if not _station.soundscape.muted:
		_audio.stream = sound
		_audio.play()


func at_window(pixel: Vector2) -> bool:
	if phase != Phase.IDLE or not _station.detail_pass.enabled:
		return false
	var cam := get_viewport().get_camera_3d()
	if not cam:
		return false
	var pos := cam.global_position
	if pos.z < WINDOW.z+.18 or pos.distance_to(WINDOW)>4.4 or absf(pos.x-WINDOW.x)>2.25:
		return false
	var ray := cam.project_ray_normal(pixel)
	if ray.z>-.3:
		return false
	var hit := pos+ray*((WINDOW.z-pos.z)/ray.z)
	return absf(hit.x-WINDOW.x)<.91 and hit.y>11.388 and hit.y<12.858


func purchase() -> void:
	if phase!=Phase.IDLE or _station.opening_active or _station.entrance_active:
		return
	if not _station.detail_pass.enabled:
		_station._notice("按 P 开启细节精修")
		return
	_prior = get_viewport().get_camera_3d()
	var screen := get_viewport().get_visible_rect()
	var center := screen.get_center()
	_borrowed = not (at_window(center) and screen.grow(-45.).has_point(_prior.unproject_position(ROLLER))
		and screen.grow(-25.).has_point(_prior.unproject_position(COUNTER)))
	_hud_visible = _station.hud.visible
	_station.hud.hide()
	_station.walker.set_process(false)
	_station.walker.set_physics_process(false)
	_station.walker.velocity = Vector3.ZERO
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_prompt.hide()
	_ticket.hide()
	_shadow.hide()
	_caption.hide()
	_close.hide()
	_show_back = false
	_release_tilt()
	_set_lean(Vector2.ZERO)
	_started = false
	_focus = 0.
	_backdrop.set_shader_parameter("focus",0.)
	_backdrop.set_shader_parameter("cut",0.)
	elapsed = 0.
	phase = Phase.ARRIVE if _borrowed else Phase.ISSUE
	show()


func _pose(point: Vector2, width: float, pitch: float, roll: float, bend: float, turn: float) -> void:
	for item: MeshInstance2D in [_ticket,_shadow]:
		var mat := item.material as ShaderMaterial
		mat.set_shader_parameter("span",width)
		mat.set_shader_parameter("pitch",pitch)
		mat.set_shader_parameter("bank",roll)
		mat.set_shader_parameter("bend",bend)
		mat.set_shader_parameter("turning",turn)
		item.position = point
	_shadow.position += Vector2(0.,clampf(width*.018,2.,18.))


func _issue(t: float) -> void:
	var cam := get_viewport().get_camera_3d()
	var origin := cam.unproject_position(ROLLER)
	var sill := cam.unproject_position(COUNTER)
	var finish := _bounds.get_center()
	var sw := origin.distance_to(cam.unproject_position(ROLLER+.105*Vector3.RIGHT))
	var release := smoothstep(.10,.45,t)
	var arc := smoothstep(.29,1.,t)
	var wind := sin(PI*arc)
	var pos := origin.lerp(sill,release).lerp(finish,arc)
	pos.y -= _bounds.size.y*(.23*wind+.093*sin(PI*release))
	pos.x += _bounds.size.x*.058*wind
	var pitch := lerpf(-1.21,-.63,release)*(1.-arc)
	var width := lerpf(sw*(1.+.58*release),_bounds.size.x,arc)
	_pose(pos,width,pitch,-.093*sin(TAU*arc)+.067*sin(PI*release),wind*.19,0.)
	_ticket.show()
	_ticket.modulate.a = smoothstep(.08,.18,t)
	_shadow.visible = t>.24
	_shadow.modulate.a = smoothstep(.24,.64,t)
	_focus = smoothstep(.41,.96,t)
	_backdrop.set_shader_parameter("focus",_focus)


func _settle() -> void:
	_pose(_bounds.get_center(),_bounds.size.x,0.,0.,0.,1. if _show_back else 0.)
	if _show_back:
		_letter_hint()
	else:
		_caption.text = "轻触读信" if DisplayServer.is_touchscreen_available() else "移动鼠标倾斜车票  ·  点击读信"
	_caption.show()
	_close.show()
	phase = Phase.BACK if _show_back else Phase.FRONT


func _letter_hint() -> void:
	_caption.text = "点击车票  ·  显示全文" if _letter_progress < 1. else "点击车票  ·  翻回正面"


func _write_letter(progress: float) -> void:
	_letter_progress = minf(progress,1.)
	_ticket.material.set_shader_parameter("letter_progress",_letter_progress)
	if _letter_progress == 1.:
		_letter_hint()


func flip() -> void:
	if phase not in [Phase.FRONT,Phase.BACK]:
		return
	if phase == Phase.BACK and _letter_progress < 1.:
		_write_letter(1.)
		return
	if phase == Phase.FRONT:
		# Clear the ink before the back comes into view. Keep it visible on return.
		_write_letter(0.)
	_release_tilt()
	_play(PAPER)
	_caption.hide()
	phase = Phase.TURN
	elapsed = 0.


func dismiss() -> void:
	if phase in [Phase.IDLE,Phase.LEAVE]:
		return
	_release_tilt()
	phase = Phase.LEAVE
	elapsed = 0.
	_caption.hide()
	_close.hide()
	_audio.stop()
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	# The HUD can only be clicked with a free cursor. Reacquire on the
	# dismissal gesture itself, while the browser still grants pointer lock.
	if _station.walker.walking:
		_station.walker.begin_mouse_capture()


func _restore() -> void:
	_prior.make_current()
	_station.walker.set_process(true)
	_station.walker.set_physics_process(true)
	_station.hud.visible = _hud_visible
	_station._update_hud()
	hide()
	phase = Phase.IDLE
	_prior = null


func _process(delta: float) -> void:
	if phase==Phase.IDLE:
		_prompt.visible = _station.walker.walking and not _station.entrance_active and at_window(get_viewport().get_visible_rect().get_center())
		return
	elapsed += minf(delta,.0667)
	match phase:
		Phase.ARRIVE:
			var darkness := smoothstep(0.,.2,elapsed)-smoothstep(.2,.44,elapsed)
			_backdrop.set_shader_parameter("cut",darkness)
			if elapsed>=.2 and not _window.current:
				_window.make_current()
			if elapsed>=.44:
				phase = Phase.ISSUE
				elapsed = 0.
		Phase.ISSUE:
			if not _started:
				_started = true
				_play(PRINT)
			_issue(minf(1.,elapsed/FLIGHT))
			if elapsed>=FLIGHT:
				_settle()
		Phase.FRONT:
			if _lean != _aim:
				var next := _lean.lerp(_aim,1.-exp(-16.*minf(delta,.07)))
				_set_lean(_aim if next.distance_squared_to(_aim)<.000002 else next)
		Phase.BACK:
			if _letter_progress < 1.:
				_write_letter(_letter_progress + delta/LETTER_SECONDS)
		Phase.TURN:
			if _lean != Vector2.ZERO:
				_set_lean(_lean*(1.-smoothstep(.0,FLIP*.34,elapsed)))
			var t := smoothstep(0.,FLIP,elapsed)
			var curve := sin(PI*t)
			_pose(_bounds.get_center(),_bounds.size.x*(1.-.052*curve),0.,-.022*curve,0.,1.-t if _show_back else t)
			if elapsed>=FLIP:
				_show_back = not _show_back
				_settle()
		Phase.LEAVE:
			var fade := 1.-smoothstep(0.,.19,elapsed)
			_ticket.modulate.a = minf(_ticket.modulate.a,fade)
			_shadow.modulate.a = minf(_shadow.modulate.a,fade)
			_backdrop.set_shader_parameter("focus",fade*_focus)
			if _borrowed:
				_backdrop.set_shader_parameter("cut",smoothstep(.0,.20,elapsed)-smoothstep(.20,.41,elapsed))
				if elapsed>=.2 and not _prior.current:
					_prior.make_current()
			if elapsed>=(.41 if _borrowed else .19):
				_restore()


func _input(event: InputEvent) -> void:
	if phase==Phase.IDLE:
		return
	if phase == Phase.LEAVE:
		# Accept the first turn during the fade, but never pass the close
		# click through to the ticket window or the controls behind it.
		if event is InputEventMouseMotion:
			_station._camera_input(event)
		get_viewport().set_input_as_handled()
		return
	if event is InputEventScreenTouch and phase in [Phase.FRONT,Phase.BACK]:
		if event.pressed and _over_paper(event.position) and _touch == -1:
			_touch = event.index
			_touch_start = event.position
			_dragged = false
		elif not event.pressed and event.index == _touch:
			_release_tilt()
			if not _dragged and not event.canceled:
				flip()
		elif event.pressed and _touch == -1:
			dismiss()
	elif event is InputEventScreenDrag and event.index == _touch:
		_dragged = _dragged or event.position.distance_to(_touch_start)>9.
		if _dragged and phase==Phase.FRONT:
			_aim_at(event.position)
	elif event is InputEventMouseMotion and _touch == -1:
		var pointer := phase in [Phase.FRONT,Phase.BACK] and _over_paper(event.position)
		if phase == Phase.FRONT:
			if pointer:
				_aim_at(event.position)
			else:
				_release_tilt()
		Input.set_default_cursor_shape(Input.CURSOR_POINTING_HAND if pointer else Input.CURSOR_ARROW)
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_ESCAPE: dismiss()
			KEY_SPACE,KEY_ENTER: flip()
	if event is InputEventMouseButton and event.pressed and _touch == -1:
		if event.button_index==MOUSE_BUTTON_LEFT and phase in [Phase.FRONT,Phase.BACK]:
			if _over_paper(event.position):
				flip()
			else:
				dismiss()
		elif event.button_index==MOUSE_BUTTON_RIGHT:
			dismiss()
	if _close.visible and event is InputEventMouse and _close.get_global_rect().has_point(event.position):
		return
	get_viewport().set_input_as_handled()
