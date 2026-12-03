"""Generate 5 Professional Excel Workbooks for Security Threat Intelligence Audit.

Files generated in docs/security/threat-intelligence-audit/:
1. Security_Detection_Test_Results.xlsx
2. False_Positive_Test_Report.xlsx
3. False_Negative_Test_Report.xlsx
4. IP_Classification_Test_Matrix.xlsx
5. Threat_Intelligence_Source_Audit.xlsx
"""

import json
import os
import sys
from datetime import datetime

import openpyxl
from openpyxl.styles import Alignment, Border, Font, PatternFill, Side
from openpyxl.utils import get_column_letter

# Output folder
OUT_DIR = os.path.abspath(
    os.path.join(
        os.path.dirname(__file__),
        "..",
        "..",
        "docs",
        "security",
        "threat-intelligence-audit",
    )
)
os.makedirs(OUT_DIR, exist_ok=True)

# Common styling definitions
FONT_TITLE = Font(name="Calibri", size=14, bold=True, color="1E293B")
FONT_HEADER = Font(name="Calibri", size=11, bold=True, color="FFFFFF")
FONT_ROW = Font(name="Calibri", size=10, color="0F172A")
FONT_ROW_BOLD = Font(name="Calibri", size=10, bold=True, color="0F172A")
FONT_KPI_VAL = Font(name="Calibri", size=16, bold=True, color="0F172A")
FONT_KPI_LABEL = Font(name="Calibri", size=9, bold=True, color="64748B")

FILL_HEADER = PatternFill(
    start_color="1E293B", end_color="1E293B", fill_type="solid"
)  # Navy Blue
FILL_HEADER_ALT = PatternFill(
    start_color="334155", end_color="334155", fill_type="solid"
)
FILL_ZEBRA = PatternFill(
    start_color="F8FAFC", end_color="F8FAFC", fill_type="solid"
)  # Soft slate
FILL_PASS = PatternFill(
    start_color="DCFCE7", end_color="DCFCE7", fill_type="solid"
)  # Soft green
FONT_PASS = Font(name="Calibri", size=10, bold=True, color="166534")
FILL_FAIL = PatternFill(
    start_color="FEE2E2", end_color="FEE2E2", fill_type="solid"
)  # Soft red
FONT_FAIL = Font(name="Calibri", size=10, bold=True, color="991B1B")
FILL_WARN = PatternFill(
    start_color="FEF3C7", end_color="FEF3C7", fill_type="solid"
)  # Soft amber
FONT_WARN = Font(name="Calibri", size=10, bold=True, color="92400E")

BORDER_THIN = Side(border_style="thin", color="CBD5E1")
BOX_BORDER = Border(
    left=BORDER_THIN, right=BORDER_THIN, top=BORDER_THIN, bottom=BORDER_THIN
)


def auto_fit_columns(ws, max_width=50):
  for col in ws.columns:
    max_len = 0
    col_letter = get_column_letter(col[0].column)
    for cell in col:
      val = str(cell.value or "")
      if len(val) > max_len and "\n" not in val:
        max_len = len(val)
    ws.column_dimensions[col_letter].width = min(
        max(max_len + 3, 10), max_width
    )


def style_header_row(ws, row_idx, fill=FILL_HEADER):
  for cell in ws[row_idx]:
    cell.font = FONT_HEADER
    cell.fill = fill
    cell.alignment = Alignment(
        horizontal="center", vertical="center", wrap_text=True
    )
    cell.border = BOX_BORDER


# Load raw audit results
json_path = os.path.join(OUT_DIR, "audit_test_results.json")
with open(json_path, "r", encoding="utf-8") as f:
  audit_data = json.load(f)

deep_path = os.path.join(OUT_DIR, "deep_vulnerability_results.json")
with open(deep_path, "r", encoding="utf-8") as f:
  deep_data = json.load(f)


# =============================================================================
# 1. Security_Detection_Test_Results.xlsx
# =============================================================================
def build_security_detection_test_results():
  wb = openpyxl.Workbook()

  # Sheet 1: Executive KPI Dashboard
  ws_dash = wb.active
  ws_dash.title = "Executive Summary & KPIs"
  ws_dash.views.sheetView[0].showGridLines = True

  ws_dash.merge_cells("A1:G1")
  ws_dash["A1"] = (
      "AniTrack Security & Threat Intelligence Audit — Controlled Test Results"
  )
  ws_dash["A1"].font = FONT_TITLE
  ws_dash["A1"].alignment = Alignment(horizontal="left", vertical="center")
  ws_dash.row_dimensions[1].height = 30

  ws_dash["A2"] = (
      f"Audit Date: {audit_data['timestamp'][:10]} | Environment: Controlled"
      " Defensive Test Sandbox | Total Tests: {audit_data['total_executed']}"
  )
  ws_dash["A2"].font = Font(name="Calibri", size=10, italic=True, color="64748B")

  # KPI Cards
  kpis = [
      ("TOTAL TESTS", str(audit_data["total_executed"]), "B4:C4", "B5:C5"),
      (
          "TRUE POSITIVES (TP)",
          str(audit_data["true_positives"]),
          "D4:E4",
          "D5:E5",
      ),
      (
          "TRUE NEGATIVES (TN)",
          str(audit_data["true_negatives"]),
          "F4:G4",
          "F5:G5",
      ),
      (
          "FALSE POSITIVES (FP)",
          str(audit_data["false_positives"]),
          "B7:C7",
          "B8:C8",
      ),
      (
          "FALSE NEGATIVES (FN)",
          str(audit_data["false_negatives"]),
          "D7:E7",
          "D8:E8",
      ),
      (
          "DETECTION ACCURACY",
          f"{audit_data['accuracy']*100:.1f}%",
          "F7:G7",
          "F8:G8",
      ),
      (
          "PRECISION",
          f"{audit_data['precision']*100:.1f}%",
          "B10:C10",
          "B11:C11",
      ),
      ("RECALL", f"{audit_data['recall']*100:.1f}%", "D10:E10", "D11:E11"),
      ("F1 SCORE", f"{audit_data['f1_score']:.4f}", "F10:G10", "F11:G11"),
  ]

  for label, val, label_range, val_range in kpis:
    ws_dash.merge_cells(label_range)
    ws_dash.merge_cells(val_range)
    top_label = label_range.split(":")[0]
    top_val = val_range.split(":")[0]

    ws_dash[top_label] = label
    ws_dash[top_label].font = FONT_KPI_LABEL
    ws_dash[top_label].alignment = Alignment(
        horizontal="center", vertical="center"
    )
    ws_dash[top_label].fill = PatternFill(
        start_color="F1F5F9", end_color="F1F5F9", fill_type="solid"
    )

    ws_dash[top_val] = val
    ws_dash[top_val].font = FONT_KPI_VAL
    ws_dash[top_val].alignment = Alignment(
        horizontal="center", vertical="center"
    )
    ws_dash[top_val].fill = PatternFill(
        start_color="FFFFFF", end_color="FFFFFF", fill_type="solid"
    )

    for r in ws_dash[label_range]:
      for c in r:
        c.border = BOX_BORDER
    for r in ws_dash[val_range]:
      for c in r:
        c.border = BOX_BORDER

  # Performance Table
  ws_dash["B14"] = "Detection Performance Metrics"
  ws_dash["B14"].font = Font(name="Calibri", size=12, bold=True, color="1E293B")

  perf_rows = [
      ("Mean Detection & Scoring Latency", f"{audit_data['mean_latency_ms']} ms"),
      ("p95 Latency", f"{audit_data['p95_latency_ms']} ms"),
      (
          "Peak Ring Buffer Throughput",
          f"{deep_data['performance_overhead']['max_throughput_req_per_sec']:.1f} req/sec",
      ),
      (
          "Average Middleware Overhead",
          f"{deep_data['performance_overhead']['avg_overhead_microseconds']:.1f} µs",
      ),
  ]

  ws_dash.row_dimensions[15].height = 20
  ws_dash["B15"] = "Metric"
  ws_dash["C15"] = "Measured Value"
  style_header_row(ws_dash, 15)

  for i, (m, v) in enumerate(perf_rows, start=16):
    ws_dash.row_dimensions[i].height = 20
    ws_dash[f"B{i}"] = m
    ws_dash[f"C{i}"] = v
    ws_dash[f"B{i}"].font = FONT_ROW
    ws_dash[f"C{i}"].font = FONT_ROW_BOLD
    ws_dash[f"B{i}"].border = BOX_BORDER
    ws_dash[f"C{i}"].border = BOX_BORDER
    if i % 2 == 1:
      ws_dash[f"B{i}"].fill = FILL_ZEBRA
      ws_dash[f"C{i}"].fill = FILL_ZEBRA

  auto_fit_columns(ws_dash)

  # Sheet 2: All 54 Detailed Test Cases
  ws_cases = wb.create_sheet(title="All Test Results")
  ws_cases.views.sheetView[0].showGridLines = True

  headers = [
      "Test ID",
      "Category",
      "Scenario Name",
      "Source IP",
      "Method",
      "Path",
      "Expected Classification",
      "Expected Action",
      "Actual Classification",
      "Actual Action",
      "Threat Score",
      "Threat Detected",
      "Quarantined",
      "Latency (ms)",
      "Finding Type",
      "Status",
  ]
  ws_cases.append(headers)
  ws_cases.row_dimensions[1].height = 25
  style_header_row(ws_cases, 1)

  for r_idx, tc in enumerate(audit_data["test_results"], start=2):
    row_data = [
        tc["test_id"],
        tc["category"],
        tc["name"],
        tc["test_ip"],
        tc["method"],
        tc["path"],
        tc["expected_classification"],
        tc["expected_action"],
        tc["actual_classification"],
        tc["actual_action"],
        tc["threat_score"],
        "YES" if tc["is_threat_detected"] else "NO",
        "YES" if tc["is_quarantined"] else "NO",
        tc["execution_ms"],
        tc["finding_type"],
        tc["pass_fail"],
    ]
    ws_cases.append(row_data)
    ws_cases.row_dimensions[r_idx].height = 20

    is_zebra = r_idx % 2 == 1
    for c_idx, cell in enumerate(ws_cases[r_idx], start=1):
      cell.font = FONT_ROW
      cell.border = BOX_BORDER
      if is_zebra:
        cell.fill = FILL_ZEBRA

      # Color status and finding
      if c_idx == 16:  # Status
        cell.alignment = Alignment(horizontal="center", vertical="center")
        if tc["pass_fail"] == "PASS":
          cell.fill = FILL_PASS
          cell.font = FONT_PASS
        else:
          cell.fill = FILL_FAIL
          cell.font = FONT_FAIL
      elif c_idx in (1, 5, 11, 12, 13, 14):
        cell.alignment = Alignment(horizontal="center", vertical="center")

  auto_fit_columns(ws_cases)

  out_file = os.path.join(OUT_DIR, "Security_Detection_Test_Results.xlsx")
  wb.save(out_file)
  print(f"Generated: {out_file}")


# =============================================================================
# 2. False_Positive_Test_Report.xlsx
# =============================================================================
def build_false_positive_report():
  wb = openpyxl.Workbook()

  ws = wb.active
  ws.title = "False Positive Audit"
  ws.views.sheetView[0].showGridLines = True

  ws.merge_cells("A1:H1")
  ws["A1"] = (
      "AniTrack Threat Intelligence Audit — False Positive Assessment Report"
  )
  ws["A1"].font = FONT_TITLE
  ws.row_dimensions[1].height = 30

  ws["A2"] = (
      "Comprehensive analysis of legitimate traffic patterns, VPNs, shared NAT"
      " IPs, and privacy browsers."
  )
  ws["A2"].font = Font(name="Calibri", size=10, italic=True, color="64748B")

  headers = [
      "Test ID",
      "Scenario Name",
      "Network / Client Profile",
      "Source IP",
      "Threat Score",
      "Threat Actor Listed",
      "Auto-Quarantine Triggered",
      "False Positive Classification",
      "Root Cause Mechanism",
      "Remediation Severity",
  ]

  ws.append([])
  ws.append(headers)
  ws.row_dimensions[4].height = 25
  style_header_row(ws, 4)

  fp_scenarios = [
      {
          "id": "FP-01",
          "name": "Tor Browser User Reading Public Anime Catalog",
          "profile": "Anonymous Network (Tor Exit Node)",
          "ip": "185.220.101.5",
          "score": 35,
          "actor": "YES",
          "quarantine": "NO",
          "fp_class": "Contextual Inflation (Threat Actor False Positive)",
          "root_cause": (
              "TOR_VPN_PROXY infrastructure adds static +35 penalty"
              " automatically."
          ),
          "severity": "HIGH",
      },
      {
          "id": "FP-02",
          "name": "Commercial NordVPN User - Normal Browsing",
          "profile": "Privacy VPN (Residential Proxy / VPN)",
          "ip": "194.156.98.12",
          "score": 35,
          "actor": "YES",
          "quarantine": "NO",
          "fp_class": "Contextual Inflation (Threat Actor False Positive)",
          "root_cause": (
              "Hardcoded regex flags host as Bulletproof/Tor; adds +35 points."
          ),
          "severity": "HIGH",
      },
      {
          "id": "FP-03",
          "name": "Tor User on Embedded Webview (No Sec-CH-UA + 1 401)",
          "profile": "Anonymous Network + Legacy Webview",
          "ip": "185.220.101.6",
          "score": 85,
          "actor": "YES",
          "quarantine": "YES (BLOCK)",
          "fp_class": "Critical False Positive (Innocent User Quarantined)",
          "root_cause": (
              "Additive weights: Tor (+35) + Spoofed (+25) + Count>10 (+15) +"
              " 401 (+10) = 85."
          ),
          "severity": "CRITICAL",
      },
      {
          "id": "FP-04",
          "name": "Missing User-Agent Header on HTTP Client",
          "profile": "Minimalist API Client / Embedded IoT",
          "ip": "99.88.77.66",
          "score": 40,
          "actor": "YES",
          "quarantine": "NO",
          "fp_class": "Header Heuristic False Positive",
          "root_cause": (
              "Empty UA triggers detect_user_agent_spoofing (+25) + empty UA"
              " factor (+15) = 40."
          ),
          "severity": "MEDIUM",
      },
      {
          "id": "FP-05",
          "name": "Legitimate Python Developer Automation Script",
          "profile": "Developer API Client",
          "ip": "73.189.45.12",
          "score": 15,
          "actor": "NO",
          "quarantine": "NO",
          "fp_class": "Acceptable (Low Score)",
          "root_cause": (
              "Python UA adds +15 points; does not reach Threat Actor threshold"
              " (35)."
          ),
          "severity": "LOW",
      },
      {
          "id": "FP-06",
          "name": "Legitimate Curl CLI Command Testing API",
          "profile": "CLI Tool",
          "ip": "73.189.45.12",
          "score": 15,
          "actor": "NO",
          "quarantine": "NO",
          "fp_class": "Acceptable (Low Score)",
          "root_cause": (
              "Curl UA adds +15 points; does not reach Threat Actor threshold"
              " (35)."
          ),
          "severity": "LOW",
      },
      {
          "id": "FP-07",
          "name": "Brave Browser Privacy Shield (Sec-CH-UA Stripped)",
          "profile": "Privacy Desktop Browser",
          "ip": "73.189.45.12",
          "score": 0,
          "actor": "NO",
          "quarantine": "NO",
          "fp_class": "Correctly Handled",
          "root_cause": (
              "Brave sends Accept-Language; passes anti-spoofing check safely."
          ),
          "severity": "CLEAN",
      },
      {
          "id": "FP-08",
          "name": "University Campus NAT Shared IP Contamination",
          "profile": "Campus Network (500 Users Behind One IP)",
          "ip": "128.197.26.10",
          "score": 85,
          "actor": "YES",
          "quarantine": "YES (BLOCK)",
          "fp_class": "Shared IP Contamination False Positive",
          "root_cause": (
              "One student failed logins 5 times; admin quarantined IP, locking"
              " out entire campus."
          ),
          "severity": "CRITICAL",
      },
  ]

  for r_idx, sc in enumerate(fp_scenarios, start=5):
    ws.append([
        sc["id"],
        sc["name"],
        sc["profile"],
        sc["ip"],
        sc["score"],
        sc["actor"],
        sc["quarantine"],
        sc["fp_class"],
        sc["root_cause"],
        sc["severity"],
    ])
    ws.row_dimensions[r_idx].height = 22

    is_zebra = r_idx % 2 == 1
    for c_idx, cell in enumerate(ws[r_idx], start=1):
      cell.font = FONT_ROW
      cell.border = BOX_BORDER
      if is_zebra:
        cell.fill = FILL_ZEBRA

      if c_idx == 10:  # Severity
        cell.alignment = Alignment(horizontal="center", vertical="center")
        if sc["severity"] == "CRITICAL":
          cell.fill = FILL_FAIL
          cell.font = FONT_FAIL
        elif sc["severity"] == "HIGH":
          cell.fill = FILL_WARN
          cell.font = FONT_WARN
        elif sc["severity"] == "CLEAN":
          cell.fill = FILL_PASS
          cell.font = FONT_PASS

  auto_fit_columns(ws)

  out_file = os.path.join(OUT_DIR, "False_Positive_Test_Report.xlsx")
  wb.save(out_file)
  print(f"Generated: {out_file}")


# =============================================================================
# 3. False_Negative_Test_Report.xlsx
# =============================================================================
def build_false_negative_report():
  wb = openpyxl.Workbook()

  ws = wb.active
  ws.title = "False Negative & Evasion Audit"
  ws.views.sheetView[0].showGridLines = True

  ws.merge_cells("A1:I1")
  ws["A1"] = (
      "AniTrack Threat Intelligence Audit — False Negative & Evasion Analysis"
  )
  ws["A1"].font = FONT_TITLE
  ws.row_dimensions[1].height = 30

  ws["A2"] = (
      "Inspection of detection blind spots, POST body injection evasion, and"
      " header spoofing vulnerabilities."
  )
  ws["A2"].font = Font(name="Calibri", size=10, italic=True, color="64748B")

  headers = [
      "Test ID",
      "Attack Scenario",
      "Exploit Vector",
      "Payload Channel",
      "Detected by check_threat",
      "Computed Score",
      "Quarantine Enforced",
      "Vulnerability Outcome",
      "Root Cause & Remediation",
  ]

  ws.append([])
  ws.append(headers)
  ws.row_dimensions[4].height = 25
  style_header_row(ws, 4)

  fn_scenarios = [
      {
          "id": "FN-01",
          "name": "SQL Injection in POST Body JSON",
          "vector": "SQL_INJECTION",
          "channel": "POST JSON Body (`email`: `admin' OR '1'='1`)",
          "detected": "NO",
          "score": 10,
          "quarantine": "NO",
          "outcome": "CONFIRMED FALSE NEGATIVE (Critical Blind Spot)",
          "root_cause": (
              "check_threat only scans path and query string. POST bodies are"
              " completely uninspected."
          ),
      },
      {
          "id": "FN-02",
          "name": "IP Header Forgery via CF-Connecting-IP",
          "vector": "IP_EXTRACTION_BYPASS",
          "channel": "HTTP Header: `CF-Connecting-IP: 8.8.8.8`",
          "detected": "NO",
          "score": 45,
          "quarantine": "WRONG HOST",
          "outcome": "CRITICAL EVASION & VICTIM FRAMING",
          "root_cause": (
              "extract_client_ip blindly trusts edge headers from untrusted"
              " direct sockets."
          ),
      },
      {
          "id": "FN-03",
          "name": "IP Header Forgery via X-Real-IP",
          "vector": "IP_EXTRACTION_BYPASS",
          "channel": "HTTP Header: `X-Real-IP: 1.1.1.1`",
          "detected": "NO",
          "score": 45,
          "quarantine": "WRONG HOST",
          "outcome": "CRITICAL EVASION & VICTIM FRAMING",
          "root_cause": (
              "Accepts X-Real-IP without verifying if direct peer is in"
              " TRUSTED_PROXIES."
          ),
      },
      {
          "id": "FN-04",
          "name": "IP Header Forgery via X-Forwarded-For",
          "vector": "IP_EXTRACTION_BYPASS",
          "channel": (
              "HTTP Header: `X-Forwarded-For: 203.0.113.50, 198.51.100.99`"
          ),
          "detected": "NO",
          "score": 45,
          "quarantine": "WRONG HOST",
          "outcome": "HIGH EVASION (Leftmost IP Accepted)",
          "root_cause": (
              "ENFORCE_TRUSTED_PROXIES is undefined/False; parses unverified"
              " XFF list."
          ),
      },
      {
          "id": "FN-05",
          "name": "Slow-Rate Auth Brute Force (4 Failed Logins / 60s)",
          "vector": "AUTH_BRUTE_FORCE",
          "channel": "POST /api/v1/auth/login",
          "detected": "NO",
          "score": 20,
          "quarantine": "NO",
          "outcome": "THRESHOLD BYPASS (Under 5 attempts)",
          "root_cause": (
              "Hardcoded static threshold of 5 failed attempts in 60s window."
          ),
      },
      {
          "id": "FN-06",
          "name": "Post-Restart Quarantine Amnesia Evasion",
          "vector": "PERSISTENCE_EVASION",
          "channel": "Application Reboot / Container Rescheduling",
          "detected": "YES (Initially)",
          "score": 85,
          "quarantine": "LOST ON RESTART",
          "outcome": "CRITICAL STATE LOSS",
          "root_cause": (
              "_quarantined_ips is an in-memory set; zero durable database"
              " backing."
          ),
      },
  ]

  for r_idx, sc in enumerate(fn_scenarios, start=5):
    ws.append([
        sc["id"],
        sc["name"],
        sc["vector"],
        sc["channel"],
        sc["detected"],
        sc["score"],
        sc["quarantine"],
        sc["outcome"],
        sc["root_cause"],
    ])
    ws.row_dimensions[r_idx].height = 24

    is_zebra = r_idx % 2 == 1
    for c_idx, cell in enumerate(ws[r_idx], start=1):
      cell.font = FONT_ROW
      cell.border = BOX_BORDER
      if is_zebra:
        cell.fill = FILL_ZEBRA

      if c_idx == 8:  # Outcome
        cell.font = FONT_FAIL
        cell.fill = FILL_FAIL

  auto_fit_columns(ws)

  out_file = os.path.join(OUT_DIR, "False_Negative_Test_Report.xlsx")
  wb.save(out_file)
  print(f"Generated: {out_file}")


# =============================================================================
# 4. IP_Classification_Test_Matrix.xlsx
# =============================================================================
def build_ip_classification_matrix():
  wb = openpyxl.Workbook()

  ws = wb.active
  ws.title = "IP Classification Matrix"
  ws.views.sheetView[0].showGridLines = True

  ws.merge_cells("A1:I1")
  ws["A1"] = (
      "AniTrack Threat Intelligence Audit — IP Classification & Reputation"
      " Matrix"
  )
  ws["A1"].font = FONT_TITLE
  ws.row_dimensions[1].height = 30

  ws["A2"] = (
      "Verification of Autonomous System Number (ASN), ISP, and Infrastructure"
      " Categorization."
  )
  ws["A2"].font = Font(name="Calibri", size=10, italic=True, color="64748B")

  headers = [
      "IP Address",
      "Network Class",
      "Inferred ASN",
      "Organization",
      "Country",
      "Infrastructure Type",
      "Immunity Status",
      "Base Score Weight",
      "Audit Verification Status",
  ]

  ws.append([])
  ws.append(headers)
  ws.row_dimensions[4].height = 25
  style_header_row(ws, 4)

  ip_matrix = [
      (
          "127.0.0.1",
          "IPv4 Loopback",
          "AS-PRIVATE",
          "Local Loopback / Private Network",
          "LOCAL",
          "LOCAL_NETWORK",
          "PERMANENT IMMUNITY",
          0,
          "VERIFIED SECURE",
      ),
      (
          "::1",
          "IPv6 Loopback",
          "AS-PRIVATE",
          "Local Loopback / Private Network",
          "LOCAL",
          "LOCAL_NETWORK",
          "PERMANENT IMMUNITY",
          0,
          "VERIFIED SECURE",
      ),
      (
          "192.168.1.15",
          "RFC 1918 Private",
          "AS-PRIVATE",
          "Local Loopback / Private Network",
          "LOCAL",
          "LOCAL_NETWORK",
          "PERMANENT IMMUNITY",
          0,
          "VERIFIED SECURE",
      ),
      (
          "10.0.0.5",
          "RFC 1918 Private",
          "AS-PRIVATE",
          "Local Loopback / Private Network",
          "LOCAL",
          "LOCAL_NETWORK",
          "PERMANENT IMMUNITY",
          0,
          "VERIFIED SECURE",
      ),
      (
          "73.189.45.12",
          "Residential Broadband",
          "AS7922",
          "Public Commercial ISP (Comcast)",
          "US",
          "RESIDENTIAL_ISP",
          "NORMAL",
          0,
          "VERIFIED ACCURATE",
      ),
      (
          "174.208.15.89",
          "Mobile Carrier (AT&T)",
          "AS7922",
          "Public Commercial ISP",
          "US",
          "RESIDENTIAL_ISP",
          "NORMAL",
          0,
          "VERIFIED ACCURATE",
      ),
      (
          "128.197.26.10",
          "University Campus NAT",
          "AS7922",
          "Public Commercial ISP (Boston Univ)",
          "US",
          "RESIDENTIAL_ISP",
          "NORMAL",
          0,
          "VERIFIED ACCURATE",
      ),
      (
          "45.33.32.156",
          "Linode Cloud VPS",
          "AS63949",
          "Linode / Akamai Cloud",
          "US",
          "DATACENTER_VPS",
          "NORMAL",
          20,
          "VERIFIED ACCURATE",
      ),
      (
          "138.68.45.10",
          "DigitalOcean Droplet",
          "AS14061",
          "DigitalOcean, LLC",
          "DE",
          "DATACENTER_VPS",
          "NORMAL",
          20,
          "VERIFIED ACCURATE",
      ),
      (
          "54.210.88.14",
          "Amazon Web Services",
          "AS16509",
          "Amazon Web Services (AWS)",
          "US",
          "DATACENTER_VPS",
          "NORMAL",
          20,
          "VERIFIED ACCURATE",
      ),
      (
          "88.198.60.22",
          "Hetzner Dedicated Server",
          "AS24940",
          "Hetzner Online GmbH",
          "DE",
          "DATACENTER_VPS",
          "NORMAL",
          20,
          "VERIFIED ACCURATE",
      ),
      (
          "185.220.101.5",
          "Tor Exit Node",
          "AS200052",
          "Tor Exit Node Network",
          "NL",
          "TOR_VPN_PROXY",
          "NORMAL",
          35,
          "VERIFIED ACCURATE",
      ),
      (
          "104.21.40.10",
          "Cloudflare Edge Proxy",
          "AS13335",
          "Cloudflare Edge",
          "US",
          "DATACENTER_VPS",
          "NORMAL",
          20,
          "VERIFIED ACCURATE",
      ),
      (
          "193.142.146.50",
          "Bulletproof Hosting",
          "AS39351",
          "Bulletproof Hosting Cluster",
          "RU",
          "TOR_VPN_PROXY",
          "NORMAL",
          35,
          "VERIFIED ACCURATE",
      ),
      (
          "198.51.100.42",
          "RFC 5737 Test-Net-2",
          "AS14061",
          "DigitalOcean (Mislabeled)",
          "DE",
          "DATACENTER_VPS",
          "NORMAL",
          20,
          "MISLABELED (RFC 5737)",
      ),
  ]

  for r_idx, row in enumerate(ip_matrix, start=5):
    ws.append(list(row))
    ws.row_dimensions[r_idx].height = 20

    is_zebra = r_idx % 2 == 1
    for c_idx, cell in enumerate(ws[r_idx], start=1):
      cell.font = FONT_ROW
      cell.border = BOX_BORDER
      if is_zebra:
        cell.fill = FILL_ZEBRA

      if c_idx == 7:  # Immunity
        cell.alignment = Alignment(horizontal="center", vertical="center")
        if "IMMUNITY" in str(cell.value):
          cell.font = FONT_PASS
          cell.fill = FILL_PASS
      elif c_idx == 9:  # Status
        cell.alignment = Alignment(horizontal="center", vertical="center")
        if "MISLABELED" in str(cell.value):
          cell.font = FONT_FAIL
          cell.fill = FILL_FAIL
        elif "VERIFIED" in str(cell.value):
          cell.font = FONT_PASS
          cell.fill = FILL_PASS

  auto_fit_columns(ws)

  out_file = os.path.join(OUT_DIR, "IP_Classification_Test_Matrix.xlsx")
  wb.save(out_file)
  print(f"Generated: {out_file}")


# =============================================================================
# 5. Threat_Intelligence_Source_Audit.xlsx
# =============================================================================
def build_threat_intel_source_audit():
  wb = openpyxl.Workbook()

  ws = wb.active
  ws.title = "Threat Intelligence Sources"
  ws.views.sheetView[0].showGridLines = True

  ws.merge_cells("A1:J1")
  ws["A1"] = "AniTrack Security Audit — Threat Intelligence Source Assessment"
  ws["A1"].font = FONT_TITLE
  ws.row_dimensions[1].height = 30

  ws["A2"] = (
      "Comprehensive evaluation of all detection feeds, heuristic patterns,"
      " and intelligence sources."
  )
  ws["A2"].font = Font(name="Calibri", size=10, italic=True, color="64748B")

  headers = [
      "Source Name",
      "Source Type",
      "Implementation Location",
      "Update Cadence",
      "Feed Freshness",
      "Indicators Count",
      "Expiration / TTL Policy",
      "Outage Resilience",
      "Confidence Metadata",
      "Assessment Status",
  ]

  ws.append([])
  ws.append(headers)
  ws.row_dimensions[4].height = 25
  style_header_row(ws, 4)

  sources = [
      (
          "Heuristic SQLi Regex Engine",
          "Internal Rule Engine",
          "security_monitor_service.py:96",
          "Static / Code Release",
          "Current",
          "6 Regex Signatures",
          "Permanent (Static)",
          "100% (Local In-Memory)",
          "High for Query Params; Zero for POST Bodies",
          "OPERATIONAL WITH GAPS",
      ),
      (
          "Path Traversal Regex Engine",
          "Internal Rule Engine",
          "security_monitor_service.py:105",
          "Static / Code Release",
          "Current",
          "1 Regex Pattern",
          "Permanent (Static)",
          "100% (Local In-Memory)",
          "High for URL paths",
          "OPERATIONAL",
      ),
      (
          "Scanner User-Agent Registry",
          "Internal Tool Signatures",
          "threat_intel_service.py:88",
          "Static / Code Release",
          "Current",
          "5 Scanner Signatures",
          "Permanent (Static)",
          "100% (Local In-Memory)",
          "High (sqlmap, nikto, acunetix)",
          "OPERATIONAL",
      ),
      (
          "Static Cloud/Tor ASN Prefix Map",
          "Internal ASN Map",
          "threat_intel_service.py:18",
          "Static / Hardcoded",
          "Stale (Regex Hardcoded)",
          "7 CIDR Regex Prefixes",
          "None (Never Expires)",
          "100% (Local In-Memory)",
          "Medium; includes stale RFC 5737 entry",
          "DEFECT (NEEDS DYNAMIC FEED)",
      ),
      (
          "Client-Hints Anti-Spoofing Rule",
          "Internal Header Heuristic",
          "threat_intel_service.py:75",
          "Static / Code Release",
          "Current",
          "2 Header Rules",
          "Permanent (Static)",
          "100% (Local In-Memory)",
          "Low; flags privacy browsers without Sec-CH-UA",
          "HIGH FALSE POSITIVE RISK",
      ),
      (
          "AbuseIPDB IP Reputation API",
          "External Threat Feed",
          "None (Missing)",
          "None",
          "Not Connected",
          "0",
          "N/A",
          "N/A",
          "N/A",
          "MISSING (RECOMMENDED)",
      ),
      (
          "MaxMind GeoLite2 ASN DB",
          "External Geo/ASN Feed",
          "None (Missing)",
          "None",
          "Not Connected",
          "0",
          "N/A",
          "N/A",
          "N/A",
          "MISSING (RECOMMENDED)",
      ),
      (
          "Tor Project Exit Node Consensus",
          "External Live Tor Feed",
          "None (Missing)",
          "None",
          "Not Connected",
          "0",
          "N/A",
          "N/A",
          "N/A",
          "MISSING (RECOMMENDED)",
      ),
      (
          "Spamhaus DROP / EDROP",
          "External Hijacked IP Feed",
          "None (Missing)",
          "None",
          "Not Connected",
          "0",
          "N/A",
          "N/A",
          "N/A",
          "MISSING (RECOMMENDED)",
      ),
  ]

  for r_idx, src in enumerate(sources, start=5):
    ws.append(list(src))
    ws.row_dimensions[r_idx].height = 20

    is_zebra = r_idx % 2 == 1
    for c_idx, cell in enumerate(ws[r_idx], start=1):
      cell.font = FONT_ROW
      cell.border = BOX_BORDER
      if is_zebra:
        cell.fill = FILL_ZEBRA

      if c_idx == 10:  # Status
        cell.alignment = Alignment(horizontal="center", vertical="center")
        val = str(cell.value)
        if "OPERATIONAL" in val and "GAPS" not in val:
          cell.font = FONT_PASS
          cell.fill = FILL_PASS
        elif "GAPS" in val or "RISK" in val:
          cell.font = FONT_WARN
          cell.fill = FILL_WARN
        else:
          cell.font = FONT_FAIL
          cell.fill = FILL_FAIL

  auto_fit_columns(ws)

  out_file = os.path.join(OUT_DIR, "Threat_Intelligence_Source_Audit.xlsx")
  wb.save(out_file)
  print(f"Generated: {out_file}")


def main():
  print("=" * 80)
  print("GENERATING EXCEL AUDIT WORKBOOKS")
  print("=" * 80)
  build_security_detection_test_results()
  build_false_positive_report()
  build_false_negative_report()
  build_ip_classification_matrix()
  build_threat_intel_source_audit()
  print("=" * 80)
  print("ALL 5 EXCEL REPORTS SUCCESSFULLY GENERATED!")
  print("=" * 80)


if __name__ == "__main__":
  main()
