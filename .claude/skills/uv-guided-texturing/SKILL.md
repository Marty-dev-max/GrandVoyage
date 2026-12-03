---
name: uv-guided-texturing
description: Texture a 3D asset by giving an image-editing model its actual mesh UV layout, a geometry-aware edge guide, and a style reference. Use for first-pass atlas generation, painted edge wear, optional relief and finish maps, or correcting how generated artwork wraps on a mesh.
---

# UV-guided texturing

The image model paints the surface. The 3D and image-processing tools supply geometry guides, register the images, derive any requested material maps, and verify the result on the mesh. This workflow works with an image-editing tool or API and a 3D editor that can read per-corner UVs.

## Ask two art-direction questions

Inspect the reference first. If the request depends on an unavailable image, ask for it alongside the two choices. For a new asset, ask both questions together and wait for the unanswered choices before generating. Carry explicit answers forward during revisions. If the user delegates a choice, make it from the reference and say what you chose.

1. **Surface** — “Do you want just the painted base color, or should I add normal and height for relief, plus roughness and gloss for the finish?” For mixed materials, name the finish per material, such as matte cloth with worn reflective steel plates. Honor a requested subset. A matte look is possible with either choice.
2. **Edges** — “I see [specific edge treatment] in your reference. Should I match it, use thick uneven worn brushing, or leave off painted edge accents?” Describe what matching means for this asset. The user can override the reference.

## Prepare the mesh and guides

- Work from the actual mesh that will receive the texture. Include the attached pieces, back, underside, end caps, bevels, and small return faces. For an approved asset, preserve its proportions and silhouette. A request to refit leaves calls for editing the leaves and checking contact with the fruit.
- Finish the assembly and its chamfers first. Read the evaluated per-corner UVs and physical face adjacencies from every object that will receive paint, with its final scale and orientation. Give each distinct solid piece and terrain surface its own non-overlapping UV area. A main boulder can use one sheet while ten attached rocks share a second sheet with ten uniquely packed sets of islands. Split sheets if small faces need more pixels. Keep adjoining planes connected where their paint should flow across the fold.
- Before generation, reconcile a per-object face count with the saved asset. Check finite UV area, padding, interior texels and positive-area overlap across every piece assigned to each sheet. Several scaled pieces inheriting one prototype's coordinates will fail this check. Unwrap those actual pieces before painting. For deliberately repeated transparent foliage sprites, record which cards reuse each sprite. Extend that exception to solid surfaces only when the user specifically requests reusable surface textures. Use a round checker or ring on curved motifs to catch compression before generation.
- Apply the same rule within one mesh object. A tree can contain a trunk, roots and many individually modeled boughs under one object name. Unwrap the actual taper and bends of each woody part and locate bark accents on its flutes and fork contacts. Give every side and modeled end its own place to receive paint. Leaf-card sharing applies to the leaf sprays.
- Export a **complete UV layout** with a quiet background and readable plane values. Export an **edge guide** on the identical canvas, with the same island positions, orientation, and scale. Distinguish adjacent planes by value or guide color. Mark convex turns, concave folds, and any priority ends with an explicit legend. Mark both UV copies of a split physical edge. Keep smooth seams and coplanar triangulation diagonals quiet. Save the full wireframe for inspection.
- Measure the painted accent against the local face or lobe in the reference. For example, an accent spanning 1% of a 400-pixel lobe is about four pixels wide. For worn stone, indicate the quieter width and the broader chipped width. Give the guide room for pressure changes, gaps, and strokes that cross the chamfer onto either adjoining face. For delicate fruit or watercolor, mark only the short catches visible in the reference. A wide gold spiral is pigment and keeps its own width.
- If a requested chamfer changes the topology, include the new faces in the final UV check. Carry wear around exposed tips and end faces even where there is no bevel. On a smooth surface with no requested accents, the complete layout and style reference can suffice.

**Optional Blender helper for closed, faceted meshes.** Run the bundled [guide exporter](scripts/export_guides.py) with Python, NumPy, Pillow, and Blender. Paths in the example are relative to this skill. Select only objects sharing one unique 0–1 atlas per run. For open sheets, smooth organic forms, shared UVs, or UDIMs, use the same guide principles with the asset’s own UV-export tools.

```sh
python scripts/export_guides.py prop.blend --objects Rock Chip --out guides --size 2048 --edge-width 12 --major-width 24
```

Replace the example widths with the measured treatment. Width arguments use pixels at 2048. The helper writes a shaded layout, a categorical edge guide, and a transparent inspection wire. Ivory marks convex bends, charcoal marks concave folds, and optional pink marks priority edges. These are location codes. The model still needs the brush description.

### Chamfers and fitted garments

Model a bevel where the reference has a visible turning surface. Size it against the local thickness, the adjacent face, and the intended camera distance. Use tight rolled edges on armor, soft compressed turns on cuffs, and broader irregular facets on worn stone. Evaluate or apply the bevel before unwrapping. Include its sidewalls, tips, and both seam copies in the guide. Check a clay silhouette under a raking light. Let the generated edge brush vary in width across the bevel and continue onto the adjoining face where the reference shows wear.

For classic block R15 clothes, fit the rounded stock rig first. Build thickness into collars, cuffs, hems, lames, capes and inset pockets. Spread large folds across the surface in geometry and reserve finer creases for the image model. Split moving garment sections at their supports, allow overlap where the joint bends, then unwrap every visible surface and return. Use one registered layout and edge guide per sheet with the outfit photo. Check front, back and stride on the full-size stock body. A fitted rigid costume can ship as welded pieces. A Roblox Layered Clothing accessory also needs the appropriate cages and wrap validation.

## Paint through the chosen image model

Use one edit per atlas. Supply the complete layout as the target, the registered edge guide as placement evidence, and the chosen reference as the authority for color, finish, and brushwork. Keep this input set small. Use an extra close-up only when it resolves a particular ambiguity. For an edit to approved paint, make that atlas the target and preserve its registration.

Adapt this prompt to the actual images and omit any unused roles:

> Paint the target as a flat base-color texture for [asset/material]. Keep every island, small end face, and motif at its supplied position and orientation. The edge guide marks [legend]. Match [specific palette, value grouping, and brushwork] in the style reference. Use [chosen width and rhythm relative to local surface size]. Let adjoining planes read through changes in local tone. Lighten exposed outward turns where marked. Reserve darker accents for inward folds. Carry the paint across chamfers, around tips, and through matching seams. [Describe any pigment motif separately.] Bleed the local paint into the gutters. Return only the flat atlas at the target aspect ratio. Replace the guide marks with finished paint. Leave out the atlas grid, labels, and cast shadows.

Choose a backend that can condition on actual images. In a built-in editor, attach the files with their roles. With **Gemini / Nano Banana**, send the target and references as image inputs alongside the same art direction. With **Replicate**, look up the chosen model/version’s current input schema and supported image count, map the roles to its fields, wait for the prediction to finish, and save the returned image. Record the actual model, version if exposed, input order, prompt, and untouched output. [Gemini image guide](https://ai.google.dev/gemini-api/docs/image-generation) · [Replicate prediction guide](https://replicate.com/docs/topics/predictions/create-a-prediction)

**Stonefield high-resolution preference.** For large assets intended for close-ups, such as the main cliff, prefer Nano Banana 2.1 on Replicate when the projected face needs more native texels than the built-in editor delivered. Use `google/nano-banana-2.1` with the ordered images in `image_input`, `resolution: 4K`, `aspect_ratio: 1:1` for a square atlas, and `output_format: png`. Keep the mesh guides at the intended working resolution. Check the downloaded dimensions and compare the same close-up at the intended camera distance. Record native painted resolution separately from any resized runtime file. Other projects may choose their own provider. [Replicate model settings](https://replicate.com/google/nano-banana-2.1)

For a two-image limit, combine the edge cues into the UV layout at their original coordinates and keep the style reference separate. For a single-image editor, use a registered guide as the edit target and translate the inspected style into concrete text; disclose that the backend received the reference through that description. If direct visual matching is required, use an available multi-image editor. A text-only model cannot perform a UV-guided edit. Keep the prompt and inputs portable if no suitable backend is available.

## Apply the chosen finish

**Base color only.** Use the generated atlas as sRGB base color with simple material values chosen from the reference. Skip relief generation and extra map files.

**Additional layers.** Use the accepted color atlas as the exact target of a second image edit. Ask for an aligned grayscale height source showing named raised and recessed surface features, with white raised, black recessed, and broad painted tones near neutral. Keep motifs printed on smooth skin flat unless the reference shows a raised detail. Inspect alignment before deriving maps.

Build the material response that the surface and destination support. Regular image editors and image-conditioned APIs can supply the aligned height edit from the approved paint. Keep the raw source. After registering, scale height in scene units and derive an OpenGL or DirectX tangent normal as required. Separate micro-bump and broad relief by frequency if both feed the same shader. A switch between equivalent height and normal representations also preserves their intended amplitude.

- **Finish and reflections.** Choose a useful roughness range for each material and measure its variation over occupied UVs. Gloss is the inverse when a smoothness workflow requires it. For exposed metal, map metalness, roughness, and any distinct coating, oxidation or leather. For plastics, cloth and stone, use a dielectric IOR or specular response. A constant is physically appropriate for a homogeneous property. Vary roughness with rubbed ridges, molded grain or worn recesses where the reference supports it. Reflections must move under a light sweep.
- **Other physical channels.** Bake occlusion from the assembled geometry where contact matters and the destination uses AO. For cutouts preserve alpha. Use transmission, thickness, subsurface or coat where the reference actually shows that behavior. Keep albedo in sRGB and all scalar/vector data in non-color space. In glTF, use tangent normals, occlusion in R when packed, roughness in G and metalness in B. Deliver a separate physical height map and scale for engines that accept bump or displacement. Check which maps the destination reads.
- **Strength on the model.** Judge normal slope, highlight width and depth at gameplay distance and in a close-up under a grazing key. Record measured middle-90% height span in real units, a normal-tilt statistic and roughness percentiles on occupied UVs. A nominal strength or a map file alone can hide an almost flat output. Compare base only, previous finish and revised finish with a locked camera and exposure. Orbit the key or asset and inspect the highlight travel. Check for amplified noise, inverted grooves and doubled bumps. Reopen the export and verify that the final channels are bound to the intended material.

## Verify the painted asset

1. Overlay the wire read back from the saved mesh on the untouched generated atlas. Check coverage per object and face, especially small caps, tips, seam copies and child pieces. Then check the raw color on both sides of physical ridges and recesses. Record where wear has the requested sign, width and variation, including weak and unmeasurable edges. Filled UV footprints alone establish only coverage. Preserve the first pass before a retry.
2. Apply the atlas and render the real asset from the front and back. Inspect the problem edge or motif up close. A round swirl that develops corners only on the mesh points to UV distortion. Correct its mapping across the existing curved surface. If a leaf dips into the body, test blade/body intersections and preserve its attachment at the stem.
3. If an edge was missed in the raw paint, strengthen that location in the guide and request a focused image edit. Keep an accurate first-pass result when the user is testing first-try reliability. Use the generated paint directly; limit deterministic processing to registration, padding, and material-map derivation.
4. Deliver the textured asset and a same-scale comparison of the guide, generated atlas, and on-mesh render. Make the exact inputs and prompt available. For revisions, use the same camera and lighting so the user can judge the change. Reopen the exported asset and check its UVs, assigned textures, and active material channels.
