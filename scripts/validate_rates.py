#!/usr/bin/env python3
"""Schema v2 validator and root-mirror drift checker for India Post rates.json.

Canonical source of truth: assets/data/rates.json
Derived summary mirror:    rates.json (kept strictly for lightweight reference/CI compatibility)

Usage:
  python scripts/validate_rates.py                # Validate canonical + check mirror drift
  python scripts/validate_rates.py --sync-root    # Regenerate root rates.json from canonical
  python scripts/validate_rates.py --check-drift  # Explicitly fail if root rates.json drifts
"""

from __future__ import annotations

import argparse
import datetime as dt
import json
import math
import re
import sys
from pathlib import Path
from typing import Any

REPO_ROOT = Path(__file__).resolve().parent.parent
CANONICAL_PATH = REPO_ROOT / "assets" / "data" / "rates.json"
ROOT_MIRROR_PATH = REPO_ROOT / "rates.json"

REQUIRED_POLICY_TYPES = (
    "santosh",
    "suraksha",
    "sumangal",
    "yugal_suraksha",
    "gram_santosh",
    "gram_suraksha",
    "gram_sumangal",
    "gram_priya",
)
REQUIRED_MODES = ("monthly", "quarterly", "half_yearly", "yearly")
VALID_TABLE_STATUSES = ("VERIFIED_OFFICIAL", "MISSING_OFFICIAL_TABLE")
ISO_DATE_RE = re.compile(r"^\d{4}-\d{2}-\d{2}$")


def _is_real_number(val: Any) -> bool:
    return isinstance(val, (int, float)) and not isinstance(val, bool) and math.isfinite(val)


def _req_dict(parent: dict[str, Any], key: str, path: str, errors: list[str]) -> dict[str, Any]:
    val = parent.get(key)
    if not isinstance(val, dict):
        errors.append(f"{path}.{key}: expected object")
        return {}
    return val


def _req_str(parent: dict[str, Any], key: str, path: str, errors: list[str]) -> str:
    val = parent.get(key)
    if not isinstance(val, str) or not val.strip():
        errors.append(f"{path}.{key}: expected non-empty string")
        return ""
    return val.strip()


def _req_num_range(
    parent: dict[str, Any],
    key: str,
    lo: float,
    hi: float,
    path: str,
    errors: list[str],
    *,
    integer_only: bool = False,
) -> None:
    val = parent.get(key)
    if not _is_real_number(val):
        errors.append(f"{path}.{key}: expected finite number, got {type(val).__name__}")
        return
    if integer_only and not isinstance(val, int):
        if float(val).is_integer():
            val = int(val)
        else:
            errors.append(f"{path}.{key}: expected integer, got {val}")
            return
    if val < lo or val > hi:
        errors.append(f"{path}.{key}: value {val} out of valid bounds [{lo}, {hi}]")


def _parse_iso_date(value: str, label: str, errors: list[str]) -> dt.date | None:
    if not ISO_DATE_RE.match(value):
        errors.append(f"{label}: expected YYYY-MM-DD, got {value!r}")
        return None
    try:
        return dt.date.fromisoformat(value)
    except ValueError:
        errors.append(f"{label}: invalid calendar date {value!r}")
        return None


def validate_rates_payload(data: Any) -> list[str]:
    """Return a list of validation error strings (empty list means valid)."""
    errors: list[str] = []
    if not isinstance(data, dict):
        return ["root: expected JSON object"]

    schema = data.get("schema_version")
    if not isinstance(schema, int) or isinstance(schema, bool) or schema != 2:
        errors.append(f"schema_version: expected integer 2, got {schema!r}")

    eff_from_str = _req_str(data, "effective_from", "root", errors)
    eff_to_str = _req_str(data, "effective_to", "root", errors)
    eff_from = _parse_iso_date(eff_from_str, "root.effective_from", errors) if eff_from_str else None
    eff_to = _parse_iso_date(eff_to_str, "root.effective_to", errors) if eff_to_str else None
    if eff_from and eff_to and eff_to < eff_from:
        errors.append(f"root.effective_to ({eff_to_str}) precedes effective_from ({eff_from_str})")

    last_verified_str = _req_str(data, "last_verified_date", "root", errors)
    if last_verified_str:
        _parse_iso_date(last_verified_str, "root.last_verified_date", errors)

    _req_str(data, "quarter_label", "root", errors)
    _req_str(data, "source_circular", "root", errors)
    _req_str(data, "gst_circular_note", "root", errors)

    # small_savings block
    ss = _req_dict(data, "small_savings", "root", errors)
    for key in ("sb", "ssa", "mis", "scss", "ppf", "nsc"):
        sec = _req_dict(ss, key, "small_savings", errors)
        if sec:
            _req_num_range(sec, "rate", 0.5, 25.0, f"small_savings.{key}", errors)

    rd = _req_dict(ss, "rd_5yr", "small_savings", errors)
    if rd:
        _req_num_range(rd, "rate", 0.5, 25.0, "small_savings.rd_5yr", errors)
        reb = _req_dict(rd, "advance_rebate_per_100", "small_savings.rd_5yr", errors)
        if reb:
            _req_num_range(reb, "6_to_11_months", 0.0, 500.0, "small_savings.rd_5yr.advance_rebate_per_100", errors)
            _req_num_range(reb, "12_months", 0.0, 500.0, "small_savings.rd_5yr.advance_rebate_per_100", errors)
        _req_num_range(rd, "default_fee_per_100_per_month", 0.0, 100.0, "small_savings.rd_5yr", errors)
        _req_num_range(rd, "max_defaults_allowed", 1, 24, "small_savings.rd_5yr", errors, integer_only=True)

    td = _req_dict(ss, "td", "small_savings", errors)
    if td:
        for k in ("1_yr", "2_yr", "3_yr", "5_yr"):
            _req_num_range(td, k, 0.5, 25.0, "small_savings.td", errors)

    kvp = _req_dict(ss, "kvp", "small_savings", errors)
    if kvp:
        _req_num_range(kvp, "rate", 0.5, 25.0, "small_savings.kvp", errors)
        _req_num_range(kvp, "doubling_months", 24, 240, "small_savings.kvp", errors, integer_only=True)

    ssa = ss.get("ssa") if isinstance(ss.get("ssa"), dict) else {}
    if ssa:
        _req_num_range(ssa, "deposit_years", 1, 30, "small_savings.ssa", errors, integer_only=True)
        _req_num_range(ssa, "maturity_years", 1, 40, "small_savings.ssa", errors, integer_only=True)

    # rules block (v2)
    rules = _req_dict(data, "rules", "root", errors)
    if rules:
        td_inc = _req_dict(rules, "td_incentive_percent", "rules", errors)
        if td_inc:
            for k in ("1_yr", "2_yr", "3_yr", "5_yr"):
                _req_num_range(td_inc, k, 0.0, 20.0, "rules.td_incentive_percent", errors)
        qr = _req_dict(rules, "quick_reference", "rules", errors)
        if qr:
            for scheme in ("sb", "rd_5yr", "ssa", "td", "mis", "scss", "ppf", "nsc", "kvp"):
                item = _req_dict(qr, scheme, "rules.quick_reference", errors)
                if item:
                    for field in ("title", "limits", "tenure", "lock_in", "premature_closure", "nomination", "eligibility"):
                        _req_str(item, field, f"rules.quick_reference.{scheme}", errors)

    # pli_rpli_rules block
    pr = _req_dict(data, "pli_rpli_rules", "root", errors)
    if pr:
        gst = _req_dict(pr, "gst", "pli_rpli_rules", errors)
        if gst:
            _req_num_range(gst, "year_1_percent", 0.0, 30.0, "pli_rpli_rules.gst", errors)
            _req_num_range(gst, "year_2_plus_percent", 0.0, 30.0, "pli_rpli_rules.gst", errors)
        modal = _req_dict(pr, "modal_rebate_percent", "pli_rpli_rules", errors)
        if modal:
            for m in REQUIRED_MODES:
                _req_num_range(modal, m, 0.0, 20.0, "pli_rpli_rules.modal_rebate_percent", errors)
        high_sa = _req_dict(pr, "high_sum_assured_rebate", "pli_rpli_rules", errors)
        if high_sa:
            for k in (
                "standard_per_20000_monthly",
                "yugal_suraksha_at_40000_monthly",
                "yugal_suraksha_per_extra_10000_monthly",
            ):
                _req_num_range(high_sa, k, 0.0, 100.0, "pli_rpli_rules.high_sum_assured_rebate", errors)
        tb = _req_dict(pr, "terminal_bonus", "pli_rpli_rules", errors)
        if tb:
            _req_num_range(tb, "per_10000_sa", 0.0, 500.0, "pli_rpli_rules.terminal_bonus", errors)
            _req_num_range(tb, "max_cap", 0.0, 10000.0, "pli_rpli_rules.terminal_bonus", errors)
            _req_num_range(tb, "min_term_years", 1, 50, "pli_rpli_rules.terminal_bonus", errors, integer_only=True)
            if not isinstance(tb.get("eligible_types"), list):
                errors.append("pli_rpli_rules.terminal_bonus.eligible_types: expected list")
        yugal_diff = _req_dict(pr, "yugal_suraksha_age_diff_addition", "pli_rpli_rules", errors)
        for k, v in yugal_diff.items():
            if not k.isdigit() or not _is_real_number(v) or v < 0 or v > 30:
                errors.append(f"pli_rpli_rules.yugal_suraksha_age_diff_addition.{k}: invalid value {v!r}")

    # pli_rpli_bonus_rates block
    bonus = _req_dict(data, "pli_rpli_bonus_rates", "root", errors)
    for policy in REQUIRED_POLICY_TYPES:
        entry = _req_dict(bonus, policy, "pli_rpli_bonus_rates", errors)
        if entry:
            _req_num_range(entry, "bonus_per_1000", 0.0, 250.0, f"pli_rpli_bonus_rates.{policy}", errors)

    # pli_rpli_premium_tables block
    tables = _req_dict(data, "pli_rpli_premium_tables", "root", errors)
    for policy in REQUIRED_POLICY_TYPES:
        cfg = _req_dict(tables, policy, "pli_rpli_premium_tables", errors)
        if not cfg:
            continue
        opts = cfg.get("options")
        if not isinstance(opts, list) or not opts:
            errors.append(f"pli_rpli_premium_tables.{policy}.options: expected non-empty list")
        _req_num_range(cfg, "min_entry_age", 1, 80, f"pli_rpli_premium_tables.{policy}", errors, integer_only=True)
        _req_num_range(cfg, "max_entry_age", 1, 80, f"pli_rpli_premium_tables.{policy}", errors, integer_only=True)
        _req_num_range(cfg, "min_sum_assured", 1000, 10000000, f"pli_rpli_premium_tables.{policy}", errors, integer_only=True)
        _req_num_range(cfg, "max_sum_assured", 1000, 50000000, f"pli_rpli_premium_tables.{policy}", errors, integer_only=True)
        mode_tables = _req_dict(cfg, "tables", f"pli_rpli_premium_tables.{policy}", errors)
        for mode in REQUIRED_MODES:
            mt = _req_dict(mode_tables, mode, f"pli_rpli_premium_tables.{policy}.tables", errors)
            if not mt:
                continue
            status = mt.get("status")
            if status not in VALID_TABLE_STATUSES:
                errors.append(f"pli_rpli_premium_tables.{policy}.tables.{mode}.status: invalid {status!r}")
            rates = mt.get("rates")
            if not isinstance(rates, dict):
                errors.append(f"pli_rpli_premium_tables.{policy}.tables.{mode}.rates: expected object")
                continue
            if status == "VERIFIED_OFFICIAL" and not rates:
                errors.append(f"pli_rpli_premium_tables.{policy}.tables.{mode}.rates: empty for VERIFIED_OFFICIAL")
            for age_k, row in rates.items():
                if not age_k.isdigit() or not isinstance(row, dict):
                    errors.append(f"pli_rpli_premium_tables.{policy}.tables.{mode}.rates.{age_k}: invalid row")
                    continue
                for col_k, rate_v in row.items():
                    if not col_k.isdigit() or not _is_real_number(rate_v) or rate_v <= 0 or rate_v > 1000:
                        errors.append(
                            f"pli_rpli_premium_tables.{policy}.tables.{mode}.rates.{age_k}.{col_k}: invalid rate {rate_v!r}"
                        )

    return errors


def derive_root_mirror(canonical: dict[str, Any]) -> dict[str, Any]:
    """Deterministically build the lightweight root rates.json summary from canonical."""
    quarter_label = str(canonical["quarter_label"]).strip()
    short_quarter = quarter_label.split("(", 1)[0].strip()
    ss = canonical["small_savings"]
    return {
        "schema_version": canonical["schema_version"],
        "canonical_source": "assets/data/rates.json",
        "quarter": short_quarter,
        "quarter_label": quarter_label,
        "effective_from": canonical["effective_from"],
        "effective_to": canonical["effective_to"],
        "verified_date": canonical["last_verified_date"],
        "source_url": "https://www.indiapost.gov.in/banking-services/savings",
        "source_circular": canonical["source_circular"],
        "rates": {
            "sb": ss["sb"]["rate"],
            "rd": ss["rd_5yr"]["rate"],
            "td_1yr": ss["td"]["1_yr"],
            "td_2yr": ss["td"]["2_yr"],
            "td_3yr": ss["td"]["3_yr"],
            "td_5yr": ss["td"]["5_yr"],
            "mis": ss["mis"]["rate"],
            "scss": ss["scss"]["rate"],
            "ppf": ss["ppf"]["rate"],
            "nsc": ss["nsc"]["rate"],
            "kvp": ss["kvp"]["rate"],
            "kvp_doubling_months": ss["kvp"]["doubling_months"],
            "ssa": ss["ssa"]["rate"],
        },
    }


def write_root_mirror(canonical: dict[str, Any], path: Path = ROOT_MIRROR_PATH) -> None:
    derived = derive_root_mirror(canonical)
    path.write_text(json.dumps(derived, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")


def main() -> int:
    parser = argparse.ArgumentParser(description="Validate rates.json schema v2 and check mirror drift.")
    parser.add_argument("--sync-root", action="store_true", help="Regenerate root rates.json from canonical assets/data/rates.json.")
    parser.add_argument("--check-drift", action="store_true", help="Fail if root rates.json differs from derived canonical summary.")
    parser.add_argument("--file", type=Path, default=CANONICAL_PATH, help="Path to canonical rates JSON file.")
    args = parser.parse_args()

    if not args.file.exists():
        print(f"ERROR: Canonical file not found: {args.file}", file=sys.stderr)
        return 1

    canonical = json.loads(args.file.read_text(encoding="utf-8"))
    errors = validate_rates_payload(canonical)
    if errors:
        print(f"VALIDATION FAILED ({len(errors)} error(s)):", file=sys.stderr)
        for err in errors:
            print(f"  - {err}", file=sys.stderr)
        return 1

    if args.sync_root:
        write_root_mirror(canonical, ROOT_MIRROR_PATH)
        print(f"Synced {ROOT_MIRROR_PATH.name} deterministically from {args.file.relative_to(REPO_ROOT)}.")

    if args.check_drift or not args.sync_root:
        if not ROOT_MIRROR_PATH.exists():
            print("DRIFT ERROR: root rates.json is missing. Run with --sync-root.", file=sys.stderr)
            return 1
        actual_root = json.loads(ROOT_MIRROR_PATH.read_text(encoding="utf-8"))
        expected_root = derive_root_mirror(canonical)
        if actual_root != expected_root:
            print(
                "DRIFT ERROR: root rates.json diverges from canonical assets/data/rates.json. "
                "Run `python scripts/validate_rates.py --sync-root`.",
                file=sys.stderr,
            )
            return 1

    print(
        f"OK: {args.file.name} (schema v{canonical['schema_version']}, "
        f"{canonical['quarter_label']}, {canonical['effective_from']}..{canonical['effective_to']}) "
        "passed validation and mirror drift check."
    )
    return 0


if __name__ == "__main__":
    sys.exit(main())
