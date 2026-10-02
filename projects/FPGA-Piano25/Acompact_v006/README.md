# Piano25 v006 — SolidWorks mechanical prototype, PCB v005 unchanged

See [Chinese assembly guide](ASSEMBLY_zh.md) and [electrical BOM](ELECTRICAL_BOM_zh.md).

- `cad-native/piano25_functional_v006_delivery.SLDASM`: 231-component rest assembly, with 23 local native part dependencies.
- `cad-native/piano25_pressed_v006_delivery.SLDASM`: same parts at the 3mm front-travel pose.
- `cad-step/`: neutral assemblies and printable part shapes.
- `print_packet/`: 12 oriented STL types, 48 pieces; do not print purchased hardware envelopes.
- `interface_contract.json`: board size, mounting holes, module placements and key contact coordinates.
- `evidence/`: native collision, mesh, reference-path and local slicing records.
- `previews/piano25_printed_parts_preview.png`: raster rendering of actual SolidWorks-exported meshes; only printed parts are shown.

The native delivery assemblies were reopened separately, and every referenced part resolved within `cad-native`. Rest interference was zero. Motion checks explicitly classify intended spring/actuator envelope compression; all other overlap pairs were zero. Components are fixed at their recorded positions; this is not a solved hinge-mate or force simulation.

Print one `white_L0_R1`, one `black_offset0`, one `rear_cassette`, and one `base_left` first (~77g local reference) to check the actual switch, spring, 3mm axle and printer fit. Full print reference is 529.50g, including single-part supports/brims. Actual price, spring force, trigger/release, assembly tolerances and low-current contacts remain unverified.

The 57x96mm PCB Gerber and host interface remain in `../Acompact_v005/`; the plastic base holes and board placements absorb assembly clearances. No fabrication order or Git commit was made.

## Reproduction on this workstation

The scripts use the installed local SolidWorks MCP binding at `E:/FPGA_CAD/tools/SolidWorks-MCP-hjbaard/`. Run with that installation's `.venv/Scripts/python.exe`. Working models are in `E:/FPGA_CAD/Piano25_Acompact_v006/`; the builder caches existing native parts. For a clean rebuild use an empty output directory by changing its `ROOT` constant, and check the imported electrical envelopes.

Order: `build_functional_v006.py --only all` → `style_functional_native.py` → `audit_functional_v006.py` → `add_feet_v006.py` → `package_functional_refs.py`. Use `prepare_functional_print.py` for oriented meshes, then `slice_functional_reference.py` for local reference slices. `render_functional_mesh.py` renders the real exported geometry. Printer settings and support orientation are documented in the Chinese guide.

`tools/migrations` contains one-time edits already applied to the initial trial: base clearance and black-key setback. Do not reapply those to final parts. The PackAndGo probe is retained in `tools/diagnostics`; this host rejected that API call, so portable assemblies were produced and verified using `ReplaceReferencedDocument` instead.
