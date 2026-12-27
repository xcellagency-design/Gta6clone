class_name TireModel
extends RefCounted
## Combined-slip tyre. Longitudinal and lateral slip are normalised by their own peaks,
## merged into one demand rho, and the force curve is applied along that vector, so the
## friction-ellipse limit is respected by construction.

const FZ_REF := 3400.0

## Normalised force for normalised slip. 1 at rho = 1, falls to `falloff` when sliding.
static func curve(rho: float, falloff: float) -> float:
	if rho <= 1.0:
		return rho * (1.5 - 0.5 * rho * rho) if rho < 1.0 else 1.0
	return falloff + (1.0 - falloff) / (1.0 + 0.55 * (rho - 1.0) * (rho - 1.0))

static func friction(mu: float, load_n: float, sensitivity: float) -> float:
	return mu * clampf(1.0 - sensitivity * (load_n - FZ_REF) / FZ_REF, 0.55, 1.25)

## Surface response. Wetness 0..1 only affects paved surfaces strongly.
static func surface_grip(surface: StringName, wet: float) -> float:
	match surface:
		&"asphalt": return lerpf(1.0, 0.72, wet)
		&"concrete": return lerpf(0.96, 0.66, wet)
		&"gravel": return lerpf(0.62, 0.56, wet)
		&"grass": return lerpf(0.55, 0.36, wet)
		&"snow": return 0.28
	return lerpf(0.9, 0.65, wet)

static func surface_drag(surface: StringName) -> float:
	match surface:
		&"grass": return 0.07
		&"gravel": return 0.05
		&"snow": return 0.06
	return 0.0
