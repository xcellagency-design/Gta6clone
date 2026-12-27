class_name PlayerInput
extends Node
## Turns keyboard or controller actions into the controller's analogue inputs. Digital steering is
## ramped; stick steering is shaped by the player's dead zone and linearity settings.

var car: VehicleController
var enabled := true
var _kb := 0.0

func _physics_process(dt: float) -> void:
	if car == null: return
	if not enabled: car.throttle = 0.0; car.brake = 0.0; car.steer = 0.0; car.handbrake = 0.0; return
	car.throttle = Input.get_action_strength("throttle"); car.brake = Input.get_action_strength("brake"); car.handbrake = Input.get_action_strength("handbrake")
	var stick := 0.0
	for d in Input.get_connected_joypads():
		var a := Input.get_joy_axis(d, JOY_AXIS_LEFT_X)
		if absf(a) > absf(stick): stick = a
	var kb := float(Input.is_physical_key_pressed(_key("steer_right"))) - float(Input.is_physical_key_pressed(_key("steer_left")))
	if absf(stick) < 0.001: kb = Input.get_axis("steer_left", "steer_right")
	_kb = move_toward(_kb, kb, dt * (3.6 if signf(kb) == signf(_kb) or _kb == 0.0 else 7.5) if kb != 0.0 else dt * 5.5)
	car.steer = shape(stick, Settings.get_value("dead_zone"), Settings.get_value("linearity")) if absf(stick) > absf(_kb) else _kb

static func shape(v: float, dead: float, linearity: float) -> float:
	var m := clampf((absf(v) - dead) / (0.98 - dead), 0.0, 1.0)
	return signf(v) * pow(m, linearity)

func _key(action: String) -> Key:
	for e in InputMap.action_get_events(action):
		if e is InputEventKey: return e.physical_keycode
	return KEY_NONE

func _unhandled_input(e: InputEvent) -> void:
	if car == null or not enabled: return
	if e.is_action_pressed("reset_car"): car.recover()
	elif e.is_action_pressed("toggle_gearbox"):
		car.drive.auto = not car.drive.auto; Events.notify.emit("Gearbox: " + ("automatic" if car.drive.auto else "manual"), 1.6)
	elif not car.drive.auto and e.is_action_pressed("shift_up"): car.drive.request_gear(car.drive.gear + 1)
	elif not car.drive.auto and e.is_action_pressed("shift_down"): car.drive.request_gear(maxi(-1, car.drive.gear - 1))
