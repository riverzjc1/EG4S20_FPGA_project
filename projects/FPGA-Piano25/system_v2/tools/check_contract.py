"""Audit the draft only; never promote it to manufacturing/physical acceptance."""
import json
from decimal import Decimal, ROUND_CEILING
from pathlib import Path


def audit():
    folder = Path(__file__).resolve().parents[1]
    contract = json.loads((folder / "contract.json").read_text(encoding="utf-8"))
    baseline = folder.parent / "v003" / "cad" / "keys.json"
    keys = json.loads(baseline.read_text(encoding="utf-8"))
    matrix = contract["matrix"]
    assert len(keys) == 25
    assert sum(bool(k["black"]) for k in keys) == 10
    assert sorted(k["pitch"] for k in keys) == list(range(25))
    assert matrix["rows"] * matrix["columns"] == len(keys)
    assert matrix["diodes"] == len(keys)
    assert matrix["pullup_count"] == matrix["columns"]
    assert len(set(contract["fpga_j1_candidate_pins"])) == 12
    assert 11 not in contract["fpga_j1_candidate_pins"], "Never connect 5V"
    placement = []
    bounds = contract["candidate_layout_mm"]["pcb_bounds"]
    half_x, half_y = [v / 2 for v in contract["candidate_layout_mm"]["body_envelope_xy"]]
    for k in keys:
        y = contract["candidate_layout_mm"]["black_switch_y" if k["black"] else "white_switch_y"]
        x = k["x"]
        assert bounds[0] <= x - half_x <= x + half_x <= bounds[1]
        assert bounds[2] <= y - half_y <= y + half_y <= bounds[3]
        placement.append({"pitch": k["pitch"], "black": k["black"], "switch_x_mm": x,
                          "switch_y_mm": y, "row": k["pitch"] // 5, "col": k["pitch"] % 5})
    collisions = []
    for i, a in enumerate(placement):
        for b in placement[i + 1:]:
            if abs(a["switch_x_mm"] - b["switch_x_mm"]) < 2 * half_x and abs(a["switch_y_mm"] - b["switch_y_mm"]) < 2 * half_y:
                collisions.append([a["pitch"], b["pitch"]])
    assert not collisions
    switch = contract["switch"]
    def margins(tolerance):
        nominal = switch["target_compression_mm"]
        close = nominal - tolerance - switch["action_max_mm"]
        bottom = switch["bottom_out_min_mm"] - nominal - tolerance
        return {"tolerance_mm": tolerance, "action_margin_mm": round(close, 4),
                "bottom_margin_mm": round(bottom, 4), "arithmetic_window_pass": close > 0 and bottom > 0}
    sums = {name: sum(Decimal(str(item[name])) for item in contract["budget"]) for name in ("min", "max")}
    reserve = Decimal("1") + Decimal(str(contract["quote_assumptions"]["risk_reserve_fraction"]))
    result = {
        "status": "DRAFT_ARITHMETIC_ONLY_NOT_MANUFACTURING_ACCEPTANCE",
        "inherited_keys": len(keys), "white": 15, "black": 10,
        "switch_envelope_only_collision_pairs": collisions,
        "required_travel_window": margins(switch["required_stack_tolerance_mm"]),
        "negative_test_0_45mm": margins(0.45),
        "actual_tolerance_proven": False,
        "budget_cny": {n: float(v) for n, v in sums.items()},
        "budget_with_10pct_reserve_cny_rounded_up": {n: int((v * reserve).to_integral_value(rounding=ROUND_CEILING)) for n, v in sums.items()},
        "solder_joints_estimate": 25 * 2 + 25 * 2 + 5 * 2 + 12,
        "selected_row_current_upper_bound_ma": round(1000 * matrix["columns"] * matrix["voltage_v"] / matrix["pullups_ohm"], 4),
        "key_map": placement,
        "open_gates": contract["open_gates"],
        "not_checked": ["CAD geometry", "key motion", "switch housing Z datum", "footprints", "return torque", "GPIO electrical limits", "native ERC/DRC", "physical assembly"]
    }
    assert result["required_travel_window"]["arithmetic_window_pass"]
    assert not result["negative_test_0_45mm"]["arithmetic_window_pass"]
    target = folder / "tests" / "draft_contract_audit.json"
    target.parent.mkdir(parents=True, exist_ok=True)
    target.write_text(json.dumps(result, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(json.dumps({k: result[k] for k in ("status", "budget_cny", "budget_with_10pct_reserve_cny_rounded_up", "required_travel_window", "negative_test_0_45mm")}, ensure_ascii=False, indent=2))


if __name__ == "__main__":
    audit()
