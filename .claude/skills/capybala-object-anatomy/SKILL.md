---
name: capybala-object-anatomy
description: Use Capybala's component and proportion references to block out buildings, street scenes, furniture, cars, cameras, watches, fans, and vessels before mesh construction. Use for a recognizable object whose silhouette, assemblies, or relative dimensions need to match a reference.
---

# Object anatomy for Blender

Choose the subject sheet under `assets/anatomy`. The detailed upstream references are in Traditional Chinese.

| Subject | Local source |
|---|---|
| Office, residential, Japanese, European or headquarters buildings | [Building index](assets/anatomy/buildings/_INDEX.md) |
| Classrooms and Japanese streets | [Classroom](assets/anatomy/spaces/classroom.md) · [Street](assets/anatomy/spaces/japanese_street.md) |
| Vehicles, cameras and watches | [Car](assets/anatomy/car.md) · [Camera](assets/anatomy/camera.md) · [Watch](assets/anatomy/watch.md) |
| Fan assemblies, cups, vases and bowls | [Fan](assets/anatomy/fan.md) · [Vessels](assets/anatomy/vessel.md) |

1. Set a measured overall dimension and units. Identify the components visible in the supplied views. Mark inferred dimensions separately in the working brief.
2. Consult the relevant sheet and [proportion helpers](assets/proportions_lib.py). These plain Python functions give starting dimensions for vehicles, people, furniture, stairs, doors and containers. Prefer measurements of the actual subject whenever available.
3. Establish the large masses, component clearances and silhouette in Blender. Compare the blockout against the reference at matching angles. Add small components and materials after the principal dimensions agree.
4. Use the project's chosen mesh, UV-guided texture and game-export skills to finish the asset. [Upstream](UPSTREAM.md) identifies the original collection and its extended examples.
