@tool
class_name ArborLeaves
extends Resource

## Leaf cards: textured quads along the outermost branches, each carrying a small cluster of
## leaves drawn by ArborLeafTexture. Normals are bent toward the crown's outside so the
## canopy shades as one soft volume instead of a pile of flat cards.

enum Shape { OVAL, LOBED, NEEDLES }

@export var enabled := true:
	set(value):
		enabled = value
		emit_changed()

@export_group("Placement")
## How many of the outermost levels carry leaves. 1 is the last level only.
@export_range(1, 4, 1) var levels := 1:
	set(value):
		levels = value
		emit_changed()

## Cards per metre of branch.
@export_range(0.0, 60.0, 0.1) var per_metre := 6.0:
	set(value):
		per_metre = value
		emit_changed()

## Where along a branch the cards start, from 0 (base) to 1 (tip).
@export_range(0.0, 1.0, 0.01) var start := 0.2:
	set(value):
		start = value
		emit_changed()

## Card width in metres.
@export_range(0.05, 5.0, 0.01, "suffix:m") var size := 0.6:
	set(value):
		size = value
		emit_changed()

@export_range(0.0, 1.0, 0.01) var size_variance := 0.3:
	set(value):
		size_variance = value
		emit_changed()

## Card height compared with its width.
@export_range(0.2, 4.0, 0.01) var aspect := 1.0:
	set(value):
		aspect = value
		emit_changed()

## How much cards turn to face the sky, from 0 (random) to 1 (flat, facing up).
@export_range(0.0, 1.0, 0.01) var face_up := 0.3:
	set(value):
		face_up = value
		emit_changed()

## How far cards hang below the branch direction, in degrees.
@export_range(-90.0, 90.0, 0.1, "suffix:°") var droop := 20.0:
	set(value):
		droop = value
		emit_changed()

@export_group("Look")
@export var shape := Shape.OVAL:
	set(value):
		shape = value
		emit_changed()

## Leaves drawn on each card.
@export_range(1, 24, 1) var leaves_per_card := 5:
	set(value):
		leaves_per_card = value
		emit_changed()

## Leaf length as a share of the card.
@export_range(0.1, 1.0, 0.01) var leaf_length := 0.5:
	set(value):
		leaf_length = value
		emit_changed()

## Leaf width compared with its length.
@export_range(0.05, 1.0, 0.01) var leaf_width := 0.4:
	set(value):
		leaf_width = value
		emit_changed()

@export var colour := Color(0.24, 0.42, 0.12):
	set(value):
		colour = value
		emit_changed()

## Second colour that individual cards blend toward, for variety.
@export var colour_variant := Color(0.38, 0.5, 0.14):
	set(value):
		colour_variant = value
		emit_changed()

## Light that passes through leaves facing away from the sun.
@export_range(0.0, 1.0, 0.01) var translucency := 0.5:
	set(value):
		translucency = value
		emit_changed()

## Normals bent toward the outside of the crown, from 0 (flat cards) to 1 (a sphere).
@export_range(0.0, 1.0, 0.01) var crown_normals := 0.7:
	set(value):
		crown_normals = value
		emit_changed()

## Texture size in pixels for the leaf card.
@export_enum("128:128", "256:256", "512:512", "1024:1024") var texture_size := 256:
	set(value):
		texture_size = value
		emit_changed()
