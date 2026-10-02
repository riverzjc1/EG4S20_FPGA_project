# System v2 / piano-look pushbuttons

SUPERSEDED / REJECTED FOR CURRENT REQUIREMENTS (2026-09-29): user requires
every PCB <=100x100 mm and whole first build around100 CNY. This version's
330x100 PCB / 278–439 CNY estimate fail those constraints. Preserve as history;
do not manufacture its quote ZIP. Current entry: ../system_v3/README.md.
Old tests are evidence for old geometry only, not the new design.

Status: DESIGN_DRAFT_NOT_FOR_ORDER. Not the historical mechanical v002.

Latest requirements: 25 piano-looking keys, simple direct assembly, low cost; no piano-action feel, dual contacts or velocity sensing. One normally-open keyboard switch per key, 5x5 diode-isolated matrix, no external MCU.

Core specification: `docs/25键钢琴_v2低成本直装方案_2026-09-29.md` at repository root.

`contract.json` is a draft, not a manufacturing definition. `tools/check_contract.py` verifies inherited key positions, matrix coverage, budget arithmetic and the switch-travel window. A nominal check is not tolerance-stack or CAD acceptance. Results deliberately leave physical, native CAD, electrical and procurement gates open.

Reference PDFs include rejected optical and dual-contact candidates from earlier research. Their presence does not put them in the BOM. The only proposed key switch is HanElectricity CPG151101D70 (not Kailh despite the CPG prefix). Do not use another manufacturer's dimensional/electrical specifications for it.

Native work is isolated in `E:/FPGA_CAD/Piano25_system_v2`: five revised key types,
three revised frames, a slotted board envelope, two switch contact/body proxies,
and an M3x6 screw envelope exist as SLDPRT/STEP/STL. Twelve mesh/origin checks and
501 nominal kinematic samples per key type passed; see `tests/mechanical_parts_audit.json`.
The latest 357-component assembly includes nominal switch pegs, electrical
terminals, diodes, resistors, JST and conservative plug/harness reserves.
Static and four nominal whole-keyboard poses (all half/down, white/black down)
all pass with zero interference, as does restored saved rest. All 357 transforms
and isolated paths are read back. See `tests/electrical_fit_audit.json` and
`tests/native_motion_screening.json`. The current 104 hash-verified artifacts are
in `cad-electrical-fit/`; `cad/` preserves the older 193-component screening.
This is complete NOMINAL PROXY screening, not exact vendor geometry, tolerance
or physical acceptance. CAD has 207 holes; the 46 small interlayer PTH are only
in the actual 253-hole Gerber, not mechanically significant CAD holes.
The first builder guard failure was caused by transient SolidWorks lock files;
independent verification confirms all 21 real baseline part hashes unchanged.

Native EasyEDA project `FPGA-Piano25-System-v002` now contains 56 parts,
37 audited nets and a routed 330x100 mm two-layer board. PCB UUID is
`ceb704bcceaab0c7`; project UUID `cd0695b1e3e44e708a7b33054faefcf6`.
Native DRC is zero errors/zero warnings; schematic ERC is zero errors and one
classified GND single-pin warning (only J1.1 on this passive board). Five ROW
duplicate-name groups and one resistor supplier-metadata group were corrected;
all 37 named-net memberships / 122 pins stayed unchanged. Do not call it ERC-clean.
`pcb/Piano25_v2_DRC0_ARTWORK_DRAFT.zip` is the latest actual Gerber, not a renamed
v1 file. `tools/audit_gerber.mjs` checks 30 closed cutouts, ten mounts, 253 drills,
646 actual copper segments and 0.25 mm width. `tests/gerber_export_audit.json`
contains hashes. Actual top/bottom artwork has been rendered and visually
screened, revealing and repairing 35 text records (diode labels in cutouts,
key labels near board edge); see `tests/gerber_artwork_review.json` and
`tests/native_silkscreen_repair.json`. This is not manufacturer CAM acceptance.
`pcb/native_readback_20260929.json` is a primitive snapshot, NOT a complete
restorable .epro2 project backup. The complete native package is now
`pcb/Piano25_System_v2_native_ERC1_20260929.epro2`; ZIP CRC, embedded libraries,
latest parts/text and routing are checked by `tools/audit_native_backup.py`.
It has NOT been re-imported into a fresh project: content verification is not
restore testing. See `tests/native_project_backup_audit.json`.
Reproduce the updated placement contract with `tools/prepare_scan_board.py`.
Existing baseline files and unrelated FPGA changes remain unchanged.

`tools/check_switch_footprint.py` screens the actual Han drawing's terminal
coordinates against the frame rails. Default orientation conflicts with one
terminal per switch. A candidate 270-degree world rotation clears an assumed
D2.5 solder envelope by at least 1.21 mm nominally. Native PCB mapping now
verifies a +90 native rotation as -90 world rotation, including the footprint's
offset center. Native pads use the library 3.81 mm terminal offset versus the
manufacturer drawing's 3.80 mm (0.01 mm difference).
One auxiliary peg per switch originally conflicted with a support rail. Native
refinement now cuts seven D2.4 reliefs in each of the three frame types, drills
the board and preserves stem rotation during motion. All nominal fit checks
now pass; the prior timeout/failed logs and pre-refinement backup remain.
Four multibody STL exports contain exact zero-area separator facets; raw files
are preserved in `cad-electrical-fit/raw-stl/`, and exchange copies remove ONLY
these separators. No native surface or geometry was changed to pass the audit.

`quote_packet/` contains nine latest print STLs / 35 pieces, rigidly reoriented
and volume/closure checked, plus ten-hole wood SVG/JSON and nominal hardware
counts (M3x6/x12/x16 each10, nuts30, washers40). No v2 sliced weight or G-code.
`Piano25_System_v2_询价草稿.zip` combines these, assembly STEP, epro2 and current
Gerber with evidence/instructions. It is QUOTE ONLY, NOT ORDER RELEASE.
Current detailed status: repository `docs/25键钢琴_v2数字装配与制板复核_2026-09-29.md`.
Manufacturing release review (including the classified ERC warning), actual return/tolerance,
physical pin mapping/voltage, wire bending, scanner RTL and board tests remain open.
