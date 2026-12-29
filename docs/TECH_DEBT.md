# Tech debt

- **`ArborTree3D` shows no impostor.** Only exported scenes hold the card; a placed tree keeps its far mesh until `hide_distance`.
- **Impostors don't sway or tilt.** They have no wind, look flat from high above, and jump between their 16 views.

- **Rock collision follows the camera.** A field with a view distance has no rocks, and no collision, far from the camera. That affects distant physics or AI and dedicated servers. Workaround: give the placement an area size and set the view distance to 0.
- **Cells fill on the main thread.** Each field may use about 3 ms per frame (`ArborCells.BUDGET_USEC`), plus the overrun of its last cell, and several fields add up. Terrain3D sampling could move to a worker thread; physics raycasts can't.
- **Dense grass overruns the frame budget.** One cell can't be split across frames, and at a density of 30 it takes about 6 ms, nearly all of it in `ArborPlacement.place()`.
- **Replanning is slow at long grass distances.** `ArborCells._plan()` searches the queue array for every cell: about 18 ms at 300 m, each time the camera changes cell while the field is still filling. A dictionary would fix it.
- **Display settings refill the field.** Changing shadows, the far mesh distance or the grass shape places everything again, though nothing moves.
- **Rock variants are built when first needed**, 4 to 50 ms each. Trees can be baked to a file; rocks can't yet.
- **No tree scattering node.** `ArborPlacement` can place trees from a script, but there is no `ArborForest3D`.
- **Only the first editor viewport counts.** With a split 3D view, fields fill around the first viewport's camera.
- **No automated tests in the repository.** The 0.3.0 checks ran in a throwaway project.
