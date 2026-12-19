#!/usr/bin/env python3
"""Automated India Post Small Savings quarterly interest rate checker.

Fetches https://www.indiapost.gov.in/banking-services/savings, extracts the
latest interest rates for SB, RD, TD (1/2/3/5 Yr), MIS, SCSS, PPF, NSC, KVP,
and SSA, compares them against rates.json (and keeps assets/data/rates.json in
sync), and updates them when a new quarter or rate change is detected.

Exits cleanly with code 0 if the India Post website is temporarily unreachable.
"""

from __future__ import annotations

import argparse
import datetime as dt
import html as html_lib
import json
import os
import re
import sys
import urllib.error
import urllib.request
from pathlib import Path

from validate_rates import (
    CANONICAL_PATH,
    ROOT_MIRROR_PATH,
    validate_rates_payload,
    write_root_mirror,
)

SAVINGS_URL = "https://www.indiapost.gov.in/banking-services/savings"
USER_AGENT = (
    "Mozilla/5.0 (compatible; PostOfficeCompanionRateChecker/1.5.0; "
    "+https://github.com/kumarsujita6/bpm-offline-companion)"
)
TIMEOUT_SECONDS = 20

REPO_ROOT = Path(__file__).resolve().parent.parent
ROOT_RATES_PATH = ROOT_MIRROR_PATH
ASSET_RATES_PATH = CANONICAL_PATH


def indian_fy_quarter_info(today: dt.date) -> tuple[str, str, str, str]:
    """Return (short_quarter, full_quarter_label, effective_from_iso, effective_to_iso)."""
    y = today.year
    m = today.month
    if 4 <= m <= 6:
        q = 1
        fy_start = y
        period = f"01 Apr {y} - 30 Jun {y}"
        eff_from, eff_to = f"{y}-04-01", f"{y}-06-30"
    elif 7 <= m <= 9:
        q = 2
        fy_start = y
        period = f"01 Jul {y} - 30 Sep {y}"
        eff_from, eff_to = f"{y}-07-01", f"{y}-09-30"
    elif 10 <= m <= 12:
        q = 3
        fy_start = y
        period = f"01 Oct {y} - 31 Dec {y}"
        eff_from, eff_to = f"{y}-10-01", f"{y}-12-31"
    else:
        q = 4
        fy_start = y - 1
        period = f"01 Jan {y} - 31 Mar {y}"
        eff_from, eff_to = f"{y}-01-01", f"{y}-03-31"

    fy_end_short = str(fy_start + 1)[-2:]
    short = f"Q{q} FY {fy_start}-{fy_end_short}"
    full = f"{short} ({period})"
    return short, full, eff_from, eff_to


def fetch_text(url: str, timeout: int = TIMEOUT_SECONDS) -> str:
    req = urllib.request.Request(url, headers={"User-Agent": USER_AGENT})
    with urllib.request.urlopen(req, timeout=timeout) as resp:
        if resp.status != 200:
            raise RuntimeError(f"HTTP {resp.status} for {url}")
        return resp.read().decode("utf-8", errors="replace")


def _clean_rate(val: float) -> float | None:
    if 0.5 <= val <= 25.0:
        return round(val, 2)
    return None


def _parse_posb_json_items(raw_text: str) -> dict[str, float | int]:
    """Parse structured POSB Interest Rates table JSON embedded in Next.js chunk/HTML."""
    parsed: dict[str, float | int] = {}
    # Match either escaped JSON.parse('[{...}]') or direct JSON list containing "1 Year Time Deposit".
    candidates = re.findall(
        r"(\[\s*\{\s*\"slNo\"\s*:\s*\"01\.\".*?\}\s*\])",
        raw_text,
        flags=re.DOTALL,
    )
    for raw_json in candidates:
        try:
            rows = json.loads(raw_json)
        except json.JSONDecodeError:
            # Handle JS string literal escaping if needed.
            try:
                rows = json.loads(raw_json.encode("utf-8").decode("unicode_escape"))
            except Exception:
                continue
        if not isinstance(rows, list):
            continue

        for row in rows:
            if not isinstance(row, dict):
                continue
            name = str(row.get("instrument", "")).lower()
            rate_str = str(row.get("interestRate", ""))
            m_rate = re.search(r"(\d+(?:\.\d+)?)\s*%", rate_str)
            if not m_rate:
                continue
            rate = _clean_rate(float(m_rate.group(1)))
            if rate is None:
                continue

            if "savings account" in name:
                parsed["sb"] = rate
            elif "1 year time deposit" in name:
                parsed["td_1yr"] = rate
            elif "2 year time deposit" in name:
                parsed["td_2yr"] = rate
            elif "3 year time deposit" in name:
                parsed["td_3yr"] = rate
            elif "5 year time deposit" in name:
                parsed["td_5yr"] = rate
            elif "recurring deposit" in name:
                parsed["rd"] = rate
            elif "senior citizen" in name:
                parsed["scss"] = rate
            elif "monthly income" in name:
                parsed["mis"] = rate
            elif "national savings certificate" in name:
                parsed["nsc"] = rate
            elif "public provident fund" in name:
                parsed["ppf"] = rate
            elif "kisan vikas patra" in name:
                parsed["kvp"] = rate
                m_months = re.search(r"(\d+)\s*months", rate_str, flags=re.IGNORECASE)
                if m_months:
                    months = int(m_months.group(1))
                    if 24 <= months <= 240:
                        parsed["kvp_doubling_months"] = months
            elif "sukanya samriddhi" in name:
                parsed["ssa"] = rate

    return parsed


def _parse_html_cards(page_html: str) -> dict[str, float | int]:
    """Extract headline scheme rates directly from the rendered HTML cards."""
    text = re.sub(r"<[^>]+>", " ", page_html)
    text = html_lib.unescape(re.sub(r"\s+", " ", text))

    parsed: dict[str, float | int] = {}
    card_patterns = {
        "sb": r"Post Office Savings Account \(SB\)\s*Rate of Interest:\s*(\d+(?:\.\d+)?)\s*%",
        "rd": r"National Savings Recurring Deposit Account \(RD\)\s*Rate of Interest:\s*(\d+(?:\.\d+)?)\s*%",
        "mis": r"Post Office Monthly Income Scheme Account \(MIS\)\s*Rate of Interest:\s*(\d+(?:\.\d+)?)\s*%",
        "scss": r"Senior Citizens Savings Scheme Account \(SCSS\)\s*Rate of Interest:\s*(\d+(?:\.\d+)?)\s*%",
        "ppf": r"Public Provident Fund Account \(PPF\)\s*Rate of Interest:\s*(\d+(?:\.\d+)?)\s*%",
        "ssa": r"Sukanya Samriddhi Account \(SSA\)\s*Rate of Interest:\s*(\d+(?:\.\d+)?)\s*%",
        "kvp": r"Kisan Vikas Patra \(KVP\)\s*Rate of Interest:\s*(\d+(?:\.\d+)?)\s*%",
        "nsc": r"National Savings Certificates.*?NSC\)\s*Rate of Interest:\s*(\d+(?:\.\d+)?)\s*%",
    }
    for key, pattern in card_patterns.items():
        m = re.search(pattern, text, flags=re.IGNORECASE)
        if m:
            rate = _clean_rate(float(m.group(1)))
            if rate is not None:
                parsed[key] = rate

    m_kvp_months = re.search(
        r"Kisan Vikas Patra.*?doubles in\s*(\d+)\s*months",
        text,
        flags=re.IGNORECASE,
    )
    if m_kvp_months:
        months = int(m_kvp_months.group(1))
        if 24 <= months <= 240:
            parsed["kvp_doubling_months"] = months

    # Direct TD bullet list fallback if rendered directly in HTML text.
    for yr in (1, 2, 3, 5):
        m_td = re.search(
            rf"{yr}\s*year\s*TD\s*Account\s*:\s*Rate of interest\s*[-–:]?\s*(\d+(?:\.\d+)?)\s*%",
            text,
            flags=re.IGNORECASE,
        )
        if m_td:
            rate = _clean_rate(float(m_td.group(1)))
            if rate is not None:
                parsed[f"td_{yr}yr"] = rate

    return parsed


def fetch_india_post_rates() -> dict[str, float | int]:
    """Fetch India Post savings page (and linked Next.js chunks) to extract rates."""
    page_html = fetch_text(SAVINGS_URL)
    rates = _parse_html_cards(page_html)
    rates.update(_parse_posb_json_items(page_html))

    needed_td = {"td_1yr", "td_2yr", "td_3yr", "td_5yr"}
    if not needed_td.issubset(rates.keys()):
        chunk_paths = re.findall(r'src="(/_next/static/chunks/[^"]+\.js)"', page_html)
        prioritized = [
            c
            for c in dict.fromkeys(chunk_paths)
            if not any(
                skip in c
                for skip in ("webpack", "main-app", "framework", "polyfills", "layout-", "error-")
            )
        ]
        for chunk_path in prioritized:
            try:
                js_text = fetch_text(f"https://www.indiapost.gov.in{chunk_path}", timeout=12)
            except Exception:
                continue
            if "Time Deposit" in js_text or "Post Office Savings Account" in js_text:
                chunk_rates = _parse_posb_json_items(js_text)
                for k, v in chunk_rates.items():
                    rates[k] = v
                if needed_td.issubset(rates.keys()):
                    break

    return rates


def write_github_output(changed: bool, quarter: str) -> None:
    gh_out = os.environ.get("GITHUB_OUTPUT")
    if not gh_out:
        return
    branch_slug = re.sub(r"[^a-z0-9]+", "-", quarter.lower()).strip("-")
    with open(gh_out, "a", encoding="utf-8") as f:
        f.write(f"changed={'true' if changed else 'false'}\n")
        f.write(f"quarter={quarter}\n")
        f.write(f"branch_slug={branch_slug}\n")


def sync_rates(today: dt.date) -> int:
    if not ASSET_RATES_PATH.exists():
        print(f"Error: {ASSET_RATES_PATH} not found.", file=sys.stderr)
        return 1

    with open(ASSET_RATES_PATH, "r", encoding="utf-8") as f:
        asset_data = json.load(f)

    existing_quarter = str(asset_data.get("quarter_label", "")).split("(", 1)[0].strip()
    ss = asset_data.get("small_savings", {})
    existing_rates = {
        "sb": ss.get("sb", {}).get("rate"),
        "rd": ss.get("rd_5yr", {}).get("rate"),
        "ssa": ss.get("ssa", {}).get("rate"),
        "td_1yr": ss.get("td", {}).get("1_yr"),
        "td_2yr": ss.get("td", {}).get("2_yr"),
        "td_3yr": ss.get("td", {}).get("3_yr"),
        "td_5yr": ss.get("td", {}).get("5_yr"),
        "mis": ss.get("mis", {}).get("rate"),
        "scss": ss.get("scss", {}).get("rate"),
        "ppf": ss.get("ppf", {}).get("rate"),
        "nsc": ss.get("nsc", {}).get("rate"),
        "kvp": ss.get("kvp", {}).get("rate"),
        "kvp_doubling_months": ss.get("kvp", {}).get("doubling_months"),
    }

    try:
        scraped = fetch_india_post_rates()
    except (urllib.error.URLError, TimeoutError, OSError, RuntimeError) as exc:
        print(
            f"Warning: India Post website temporarily unreachable ({exc}). Exiting cleanly.",
            file=sys.stdout,
        )
        write_github_output(changed=False, quarter=existing_quarter)
        return 0

    if not scraped:
        print(
            "Warning: Could not parse rates from India Post page structure. Exiting cleanly.",
            file=sys.stdout,
        )
        write_github_output(changed=False, quarter=existing_quarter)
        return 0

    print("Fetched India Post rates:", json.dumps(scraped, sort_keys=True))

    short_quarter, full_quarter_label, eff_from, eff_to = indian_fy_quarter_info(today)

    rate_changes: list[str] = []
    updated_rates = dict(existing_rates)
    for k, new_val in scraped.items():
        old_val = existing_rates.get(k)
        if old_val != new_val:
            rate_changes.append(f"{k}: {old_val} -> {new_val}")
            updated_rates[k] = new_val

    quarter_changed = existing_quarter != short_quarter
    if not quarter_changed and not rate_changes:
        print(f"No changes detected (still {short_quarter}, all rates match).")
        write_github_output(changed=False, quarter=short_quarter)
        return 0

    verified_iso = today.isoformat()
    asset_data["schema_version"] = 2
    asset_data["effective_from"] = eff_from
    asset_data["effective_to"] = eff_to
    asset_data["quarter_label"] = full_quarter_label
    asset_data["last_verified_date"] = verified_iso
    if "sb" in updated_rates and "sb" in ss:
        ss["sb"]["rate"] = updated_rates["sb"]
    if "rd" in updated_rates and "rd_5yr" in ss:
        ss["rd_5yr"]["rate"] = updated_rates["rd"]
    if "ssa" in updated_rates and "ssa" in ss:
        ss["ssa"]["rate"] = updated_rates["ssa"]
    if "td" in ss:
        for yr in ("1", "2", "3", "5"):
            key = f"td_{yr}yr"
            if key in updated_rates:
                ss["td"][f"{yr}_yr"] = updated_rates[key]
    if "mis" in updated_rates and "mis" in ss:
        ss["mis"]["rate"] = updated_rates["mis"]
    if "scss" in updated_rates and "scss" in ss:
        ss["scss"]["rate"] = updated_rates["scss"]
    if "ppf" in updated_rates and "ppf" in ss:
        ss["ppf"]["rate"] = updated_rates["ppf"]
    if "nsc" in updated_rates and "nsc" in ss:
        ss["nsc"]["rate"] = updated_rates["nsc"]
    if "kvp" in ss:
        if "kvp" in updated_rates:
            ss["kvp"]["rate"] = updated_rates["kvp"]
        if "kvp_doubling_months" in updated_rates:
            ss["kvp"]["doubling_months"] = updated_rates["kvp_doubling_months"]
            qr_kvp = asset_data.get("rules", {}).get("quick_reference", {}).get("kvp")
            if isinstance(qr_kvp, dict):
                qr_kvp["tenure"] = f"Doubles in {updated_rates['kvp_doubling_months']} months"

    validation_errors = validate_rates_payload(asset_data)
    if validation_errors:
        print("Error: Updated payload failed schema v2 validation:", file=sys.stderr)
        for err in validation_errors:
            print(f"  - {err}", file=sys.stderr)
        return 1

    with open(ASSET_RATES_PATH, "w", encoding="utf-8") as f:
        json.dump(asset_data, f, indent=2, ensure_ascii=False)
        f.write("\n")

    # Deterministically regenerate derived root mirror so duplicates never drift.
    write_root_mirror(asset_data, ROOT_RATES_PATH)

    print(
        f"Updated canonical assets/data/rates.json and synced root rates.json for "
        f"{short_quarter} (quarter_changed={quarter_changed}, "
        f"rate_changes={rate_changes or 'none'})."
    )
    write_github_output(changed=True, quarter=short_quarter)
    return 0


def main() -> int:
    parser = argparse.ArgumentParser(
        description="Check India Post Small Savings interest rates and update rates.json."
    )
    parser.add_argument(
        "--date",
        help="Optional override date (YYYY-MM-DD) for testing quarter transitions.",
    )
    args = parser.parse_args()
    today = dt.date.fromisoformat(args.date) if args.date else dt.date.today()
    return sync_rates(today)


if __name__ == "__main__":
    sys.exit(main())
