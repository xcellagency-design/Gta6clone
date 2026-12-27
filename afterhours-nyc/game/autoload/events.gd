extends Node
## Global signal bus. Systems announce here instead of reaching into each other.

signal vehicle_reset(vehicle: Node3D)
signal vehicle_impact(vehicle: Node3D, impulse: float)
signal wetness_changed(value: float)
signal street_changed(street: String)
signal race_state_changed(state: Dictionary)
signal notify(text: String, seconds: float)
