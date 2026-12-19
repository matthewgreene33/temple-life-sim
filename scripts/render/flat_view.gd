class_name FlatView
## Whether the flat 2D map is hidden behind the diorama. While it is, the flat map's purely visual
## nodes skip their redraws and per-frame upkeep: nobody sees them, and their _draw calls ran on
## the CPU every frame. Only drawing is skipped. The sim, clicks and positions run as before.
## DioramaView sets it; anything that only draws checks it.
static var hidden := false
