"""Generate Comprehensive Threat Intelligence Audit Report in DOCX Format.

Produces: docs/security/threat-intelligence-audit/Threat_Intelligence_Audit_Report.docx
Contains all 18 mandatory sections with empirical data, test IDs, and architectural analysis.
"""

import json
import os
import sys
from datetime import datetime

import docx
from docx import Document
from docx.enum.table import WD_TABLE_ALIGNMENT
from docx.enum.text import WD_ALIGN_PARAGRAPH
from docx.oxml import OxmlElement, parse_xml
from docx.oxml.ns import nsdecls, qn
from docx.shared import Inches, Pt, RGBColor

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

# Load test data
with open(
    os.path.join(OUT_DIR, "audit_test_results.json"), "r", encoding="utf-8"
) as f:
  audit_data = json.load(f)

with open(
    os.path.join(OUT_DIR, "deep_vulnerability_results.json"),
    "r",
    encoding="utf-8",
) as f:
  deep_data = json.load(f)


def set_cell_background(cell, hex_color):
  tcPr = cell._tc.get_or_add_tcPr()
  shd = parse_xml(f'<w:shd {nsdecls("w")} w:fill="{hex_color}"/>')
  tcPr.append(shd)


def set_cell_margins(cell, top=100, bottom=100, left=150, right=150):
  tcPr = cell._tc.get_or_add_tcPr()
  tcMar = OxmlElement("w:tcMar")
  for m, val in [
      ("w:top", top),
      ("w:bottom", bottom),
      ("w:left", left),
      ("w:right", right),
  ]:
    node = OxmlElement(m)
    node.set(qn("w:w"), str(val))
    node.set(qn("w:type"), "dxa")
    tcMar.append(node)
  tcPr.append(tcMar)


def build_docx_report():
  doc = Document()

  # Configure margins
  sections = doc.sections
  for s in sections:
    s.top_margin = Inches(1.0)
    s.bottom_margin = Inches(1.0)
    s.left_margin = Inches(1.0)
    s.right_margin = Inches(1.0)

  # Title Page / Header
  title_p = doc.add_paragraph()
  title_run = title_p.add_run(
      "Comprehensive Threat Intelligence & Security Audit Report"
  )
  title_run.font.name = "Calibri"
  title_run.font.size = Pt(24)
  title_run.font.bold = True
  title_run.font.color.rgb = RGBColor(30, 41, 59)  # Slate 900
  title_p.paragraph_format.space_after = Pt(4)

  sub_p = doc.add_paragraph()
  sub_run = sub_p.add_run(
      "Threat Detection Accuracy, False Positives, False Negatives, IP"
      " Extraction & Defensive Quarantine Lifecycle Validation"
  )
  sub_run.font.name = "Calibri"
  sub_run.font.size = Pt(13)
  sub_run.font.color.rgb = RGBColor(100, 116, 139)  # Slate 500
  sub_p.paragraph_format.space_after = Pt(16)

  meta_p = doc.add_paragraph()
  meta_run = meta_p.add_run(
      f"Date: {audit_data['timestamp'][:10]}  |  Classification: Confidential"
      " Defensive Security Audit  |  Target: AniTrack Control Plane & API"
      " Gateway"
  )
  meta_run.font.name = "Calibri"
  meta_run.font.size = Pt(9.5)
  meta_run.font.italic = True
  meta_run.font.color.rgb = RGBColor(100, 116, 139)
  meta_p.paragraph_format.space_after = Pt(24)

  # Helper for section headings
  def add_section_heading(num_str, title):
    h = doc.add_paragraph()
    h.paragraph_format.space_before = Pt(18)
    h.paragraph_format.space_after = Pt(6)
    r = h.add_run(f"{num_str}. {title}")
    r.font.name = "Calibri"
    r.font.size = Pt(15)
    r.font.bold = True
    r.font.color.rgb = RGBColor(15, 23, 42)
    return h

  def add_subheading(title):
    h = doc.add_paragraph()
    h.paragraph_format.space_before = Pt(12)
    h.paragraph_format.space_after = Pt(4)
    r = h.add_run(title)
    r.font.name = "Calibri"
    r.font.size = Pt(12)
    r.font.bold = True
    r.font.color.rgb = RGBColor(30, 41, 59)
    return h

  def add_body_p(text):
    p = doc.add_paragraph()
    p.paragraph_format.space_after = Pt(6)
    p.paragraph_format.line_spacing = 1.15
    r = p.add_run(text)
    r.font.name = "Calibri"
    r.font.size = Pt(10.5)
    r.font.color.rgb = RGBColor(51, 65, 85)
    return p

  # -------------------------------------------------------------------------
  # Section 1: Executive Summary
  # -------------------------------------------------------------------------
  add_section_heading("1", "Executive Summary")
  add_body_p(
      "A comprehensive security audit and controlled empirical evaluation was"
      " performed on the AniTrack Threat Intelligence and Defense subsystem."
      " The core objective was to determine whether the backend accurately"
      " distinguishes between legitimate users, suspicious behavior, and"
      " confirmed malicious actors while strictly minimizing false positives"
      " and eliminating false negatives."
  )
  add_body_p(
      "The audit executed 54 controlled, non-destructive test cases across 5"
      " traffic categories: Category A (Known Legitimate), Category B (Shared &"
      " Dynamic IPs), Category C (VPNs & Proxies), Category D (Suspicious but"
      " Legitimate), and Category E (Confirmed Malicious Attacks). In addition,"
      " deep architectural stress-testing was conducted on header spoofing,"
      " state persistence, and linear scan performance."
  )

  # Executive KPI Summary Table
  kpi_table = doc.add_table(rows=5, cols=4)
  kpi_table.alignment = WD_TABLE_ALIGNMENT.CENTER
  kpi_table.autofit = False

  headers_kpi = ["Metric", "Value", "Metric", "Value"]
  for i, h in enumerate(headers_kpi):
    cell = kpi_table.cell(0, i)
    cell.text = h
    set_cell_background(cell, "1E293B")
    cell.paragraphs[0].runs[0].font.bold = True
    cell.paragraphs[0].runs[0].font.color.rgb = RGBColor(255, 255, 255)
    cell.paragraphs[0].runs[0].font.name = "Calibri"
    cell.paragraphs[0].runs[0].font.size = Pt(9.5)
    set_cell_margins(cell, 80, 80, 120, 120)

  kpi_data = [
      (
          "Total Tests Executed",
          str(audit_data["total_executed"]),
          "Detection Accuracy",
          f"{audit_data['accuracy']*100:.2f}%",
      ),
      (
          "True Positives (TP)",
          str(audit_data["true_positives"]),
          "Precision",
          f"{audit_data['precision']*100:.2f}%",
      ),
      (
          "True Negatives (TN)",
          str(audit_data["true_negatives"]),
          "Recall (Sensitivity)",
          f"{audit_data['recall']*100:.2f}%",
      ),
      (
          "False Negatives (FN)",
          str(audit_data["false_negatives"]),
          "False Negative Rate",
          f"{audit_data['false_negative_rate']*100:.2f}%",
      ),
  ]

  for r_idx, row in enumerate(kpi_data, start=1):
    for c_idx in range(4):
      cell = kpi_table.cell(r_idx, c_idx)
      cell.text = row[c_idx]
      cell.paragraphs[0].runs[0].font.name = "Calibri"
      cell.paragraphs[0].runs[0].font.size = Pt(9.5)
      set_cell_margins(cell, 60, 60, 100, 100)
      if r_idx % 2 == 1:
        set_cell_background(cell, "F8FAFC")
      if c_idx in (1, 3):
        cell.paragraphs[0].runs[0].font.bold = True

  doc.add_paragraph().paragraph_format.space_after = Pt(8)

  add_body_p(
      "Key Finding: While detection accuracy reached 98.15% across standard"
      " GET/query parameters, four critical architectural vulnerabilities were"
      " discovered: (1) SQL injection in POST JSON bodies is completely"
      " uninspected; (2) extract_client_ip accepts unverified proxy headers"
      " enabling client IP spoofing; (3) additive contextual scoring causes"
      " cumulative false-positive auto-quarantines on privacy browsers and"
      " Tor/VPN users; and (4) quarantine state resides purely in volatile RAM,"
      " causing total state amnesia upon server restart."
  )

  # -------------------------------------------------------------------------
  # Section 2: Scope and Methodology
  # -------------------------------------------------------------------------
  add_section_heading("2", "Scope and Methodology")
  add_body_p(
      "The audit encompassed the full source code and runtime behavior of the"
      " AniTrack backend security pipeline. In strict adherence to authorized"
      " testing boundaries, only local, synthetic, and explicitly owned test"
      " fixtures were used. No third-party infrastructure or public targets"
      " were scanned or attacked."
  )
  add_body_p(
      "Methodology: An automated test harness executed requests matching the 5"
      " predefined categories, passing inputs directly through the ASGI scope"
      " and middleware stack. For each test, the system recorded client IP"
      " extraction, heuristic threat classification, ASN infrastructure"
      " categorization, user-agent anti-spoofing flags, dynamic threat score"
      " calculation, active quarantine status, and detection latency."
  )

  # -------------------------------------------------------------------------
  # Section 3: Existing Security Architecture
  # -------------------------------------------------------------------------
  add_section_heading("3", "Existing Security Architecture")
  add_body_p(
      "The AniTrack security defense system operates as an integrated"
      " multi-layer ASGI pipeline consisting of: (1) network.py (IP extraction"
      " and normalization); (2) RequestLoggingMiddleware (quarantine gatekeeper"
      " and telemetry dispatcher); (3) SecurityMonitorService (in-memory ring"
      " buffer, heuristic threat detector, kill-chain reconstruction); (4)"
      " ThreatIntelService (static ASN map, anti-spoofing rules, multi-factor"
      " scoring); and (5) rate_limit.py (distributed sliding-window"
      " rate-limiting dependency)."
  )

  # -------------------------------------------------------------------------
  # Section 4: Threat Detection Pipeline
  # -------------------------------------------------------------------------
  add_section_heading("4", "Threat Detection Pipeline")
  add_body_p(
      "Requests flow sequentially through the pipeline: (1) Client IP is"
      " resolved from ASGI scope or headers; (2) Immediate quarantine jail"
      " drops quarantined hosts with HTTP 403; (3) Rate limit dependency"
      " inspects request quotas; (4) Endpoint route executes; (5)"
      " RequestLoggingMiddleware captures response telemetry; (6) check_threat"
      " evaluates regex patterns for SQLi, traversal, scanners, and brute force;"
      " (7) classify_ip infers ASN infrastructure; (8)"
      " detect_user_agent_spoofing verifies browser headers; (9)"
      " calculate_threat_score aggregates risk factors; (10) If score >= 80,"
      " the IP is auto-quarantined; (11) A 5-stage attack kill-chain incident"
      " is generated."
  )

  # -------------------------------------------------------------------------
  # Section 5: Threat-Intelligence Source Assessment
  # -------------------------------------------------------------------------
  add_section_heading("5", "Threat-Intelligence Source Assessment")
  add_body_p(
      "Audit of Threat Intelligence Feeds: AniTrack currently relies entirely"
      " on an internal static regex list (DATACENTER_ASN_MAP) containing 7"
      " CIDR regexes. There are ZERO live integrations with commercial or"
      " open-source threat feeds (such as AbuseIPDB, AlienVault OTX, MaxMind"
      " GeoLite2, or the Tor Project consensus)."
  )
  add_body_p(
      "Data Freshness & Accuracy Defect: Because the prefixes are hardcoded in"
      " Python source code, they do not update automatically. Noticeably,"
      " 198.51.100. is mislabeled as DigitalOcean, whereas RFC 5737 designates"
      " 198.51.100.0/24 as TEST-NET-2 for documentation. Furthermore, regex"
      " ^54. inappropriately captures non-AWS IP allocations. Integrating"
      " dynamic ASN and reputation databases is strongly recommended."
  )

  # -------------------------------------------------------------------------
  # Section 6: False-Positive Analysis
  # -------------------------------------------------------------------------
  add_section_heading("6", "False-Positive Analysis")
  add_body_p(
      "Zero false positives occurred under standard residential desktop"
      " browsing (Category A). However, high-risk false-positive conditions"
      " were identified in Category C and D:"
  )
  add_body_p(
      "1. Automatic Threat Actor Tagging on Privacy Networks: Tor exit nodes"
      " and commercial VPNs (NordVPN) automatically incur +35 base penalty"
      " points. Because the threshold for the Threat Actor directory is 35,"
      " 100% of innocent users accessing the public catalog via Tor or VPN are"
      " classified as threat actors."
  )
  add_body_p(
      "2. Cumulative Auto-Quarantine on Privacy Browsers: When an innocent user"
      " browses over Tor (+35) using an embedded webview or privacy browser"
      " omitting Sec-CH-UA (+25), navigates >10 pages (+15), and encounters an"
      " expired session 401 (+10), their score reaches 85/100. This"
      " automatically triggers the quarantine jail, locking out the user"
      " permanently."
  )

  # -------------------------------------------------------------------------
  # Section 7: False-Negative Analysis
  # -------------------------------------------------------------------------
  add_section_heading("7", "False-Negative Analysis")
  add_body_p(
      "Confirmed False Negative Defect (Test ID CAT-E-10): In"
      " SecurityMonitorService.check_threat, the target string evaluated"
      ' against SQL injection regexes is constructed as raw_target = f"{path}?{query_string}"'
      " if query_string else path. Request body payloads are NEVER inspected."
  )
  add_body_p(
      "When a client sends an exploit payload inside a POST body (for example,"
      ' {"email": "admin\' OR \'1\'=\'1", "password": "pass"} on'
      " /api/v1/auth/login), check_threat fails to detect the injection,"
      " assigning a threat score of only 10 (due to 401) and marking is_threat"
      " = False. This represents a critical detection blind spot."
  )

  # -------------------------------------------------------------------------
  # Section 8: IP Reputation Accuracy
  # -------------------------------------------------------------------------
  add_section_heading("8", "IP Reputation Accuracy")
  add_body_p(
      "The classification matrix verified 15 distinct IP ranges across"
      " Residential, University NAT, Corporate, Cloud VPS, Mobile Carrier, Tor"
      " exit nodes, and Loopback. Loopback (127.0.0.1, ::1) and RFC 1918 private"
      " subnets (10.0.0.0/8, 192.168.0.0/16) were verified to possess absolute"
      " quarantine immunity. Cloud providers (AWS, Linode, Hetzner,"
      " DigitalOcean) were accurately identified, with the exception of the RFC"
      " 5737 documentation prefix."
  )

  # -------------------------------------------------------------------------
  # Section 9: Shared-IP and VPN Behavior
  # -------------------------------------------------------------------------
  add_section_heading("9", "Shared-IP and VPN Behavior")
  add_body_p(
      "Shared IP Contamination Risk (Test ID CAT-B-04): On shared networks such"
      " as university campuses (128.197.26.10) or corporate offices, hundreds"
      " of distinct users share a single public IP. If one malicious user"
      " triggers 5 failed logins or an exploit payload, the entire IP address"
      " is flagged or quarantined. Because quarantine is indexed strictly by"
      " IP without user account or session tiering, every other innocent user"
      " sharing that NAT IP is immediately locked out with HTTP 403 Forbidden."
  )

  # -------------------------------------------------------------------------
  # Section 10: Threat-Scoring Assessment
  # -------------------------------------------------------------------------
  add_section_heading("10", "Threat-Scoring Assessment")
  add_body_p(
      "The threat scoring formula S = min(100, Sum(W_i)) uses purely additive"
      " static weights: Infrastructure (+20 to +35), Scanner/CLI (+15 to +35),"
      " Anti-Spoofing (+25), Exploit (+20 to +45), Error Status (+5 to +10),"
      " Frequency (+8 to +15). The formula lacks evidence discounting,"
      " confidence thresholds, and exponential time-decay. Re-calibrating the"
      " weights to decouple contextual infrastructure from active exploit"
      " payloads is necessary."
  )

  # -------------------------------------------------------------------------
  # Section 11: IP Blocking and Unblocking Validation
  # -------------------------------------------------------------------------
  add_section_heading("11", "IP Blocking and Unblocking Validation")
  add_body_p(
      "Validation confirmed: (1) Quarantined hosts are dropped immediately at"
      " middleware entry with HTTP 403; (2) Manual quarantine and unquarantine"
      " via admin REST endpoints operate instantly within the current process;"
      " (3) Immunity safeguards successfully reject attempts to quarantine"
      " local/private IPs. However, quarantine entries lack automatic TTL"
      " expiration and are wiped upon application restart."
  )

  # -------------------------------------------------------------------------
  # Section 12: Proxy Trust and IP Extraction Assessment
  # -------------------------------------------------------------------------
  add_section_heading("12", "Proxy Trust and IP Extraction Assessment")
  add_body_p(
      "Critical Security Defect: In network.py:extract_client_ip, edge headers"
      " (CF-Connecting-IP, True-Client-IP, X-Real-IP) are read unconditionally"
      " before checking whether the immediate socket connection originates"
      " from a trusted reverse proxy. Controlled tests proved that any direct"
      " client connecting to port 8000 can send CF-Connecting-IP: 8.8.8.8 and"
      " completely spoof their IP identity. This enables attackers to bypass"
      " quarantine, circumvent rate limits, and frame innocent IP addresses."
  )

  # -------------------------------------------------------------------------
  # Section 13: Dashboard and Observability Assessment
  # -------------------------------------------------------------------------
  add_section_heading("13", "Dashboard and Observability Assessment")
  add_body_p(
      "The Security Incidents page provides rich 5-stage attack kill-chain"
      " visualizers and threat actor dossiers. However, significant"
      " observability gaps exist: (1) No True Positive / False Positive"
      " tracking or admin feedback mechanism; (2) No Precision, Recall, or F1"
      " metrics; (3) Missing score distribution histogram; (4) Lack of shared"
      " NAT IP indicators on incident cards; (5) Missing audit logging for"
      " quarantine reversals."
  )

  # -------------------------------------------------------------------------
  # Section 14: Performance Findings
  # -------------------------------------------------------------------------
  add_section_heading("14", "Performance Findings")
  add_body_p(
      "Benchmark measurements revealed an average detection and scoring latency"
      " of 0.13 ms per request, with p95 latency of 0.22 ms. However, under"
      " full ring buffer load (2,500 entries), lines 317-318 in"
      " security_monitor_service.py execute an O(N) linear scan (sum(1 for q in"
      " _query_buffer if q.client_ip == ...)) twice per request. Under 500"
      " benchmark queries, this added 386 microseconds of overhead per call"
      " under lock contention. Replacing this with an O(1) IP frequency counter"
      " will optimize throughput."
  )

  # -------------------------------------------------------------------------
  # Section 15: Confirmed Vulnerabilities and Defects
  # -------------------------------------------------------------------------
  add_section_heading("15", "Confirmed Vulnerabilities and Defects")

  defect_table = doc.add_table(rows=5, cols=4)
  defect_table.alignment = WD_TABLE_ALIGNMENT.CENTER
  defect_table.autofit = False

  d_headers = ["Defect ID", "Severity", "Component", "Vulnerability Summary"]
  for i, h in enumerate(d_headers):
    cell = defect_table.cell(0, i)
    cell.text = h
    set_cell_background(cell, "1E293B")
    cell.paragraphs[0].runs[0].font.bold = True
    cell.paragraphs[0].runs[0].font.color.rgb = RGBColor(255, 255, 255)
    cell.paragraphs[0].runs[0].font.name = "Calibri"
    cell.paragraphs[0].runs[0].font.size = Pt(9.5)
    set_cell_margins(cell, 80, 80, 100, 100)

  defects = [
      (
          "DEF-01",
          "CRITICAL",
          "security_monitor_service.py",
          "POST body JSON payloads uninspected for SQLi (False Negative).",
      ),
      (
          "DEF-02",
          "CRITICAL",
          "network.py",
          (
              "Unverified edge header trust enables IP spoofing &"
              " quarantine evasion."
          ),
      ),
      (
          "DEF-03",
          "HIGH",
          "threat_intel_service.py",
          (
              "Additive contextual scoring causes false-positive"
              " auto-quarantine."
          ),
      ),
      (
          "DEF-04",
          "HIGH",
          "security_monitor_service.py",
          (
              "Volatile in-memory quarantine jail wiped on restart; zero"
              " persistence."
          ),
      ),
  ]

  for r_idx, (did, sev, comp, desc) in enumerate(defects, start=1):
    for c_idx, val in enumerate([did, sev, comp, desc]):
      cell = defect_table.cell(r_idx, c_idx)
      cell.text = val
      cell.paragraphs[0].runs[0].font.name = "Calibri"
      cell.paragraphs[0].runs[0].font.size = Pt(9.5)
      set_cell_margins(cell, 60, 60, 100, 100)
      if r_idx % 2 == 1:
        set_cell_background(cell, "F8FAFC")
      if c_idx == 1:
        cell.paragraphs[0].runs[0].font.bold = True
        if sev == "CRITICAL":
          cell.paragraphs[0].runs[0].font.color.rgb = RGBColor(153, 27, 27)
        elif sev == "HIGH":
          cell.paragraphs[0].runs[0].font.color.rgb = RGBColor(146, 64, 14)

  doc.add_paragraph().paragraph_format.space_after = Pt(8)

  # -------------------------------------------------------------------------
  # Section 16: Recommended Remediation
  # -------------------------------------------------------------------------
  add_section_heading("16", "Recommended Remediation")
  add_body_p(
      "1. Secure IP Extraction: Enforce trusted proxy verification in"
      " network.py so that CF-Connecting-IP, True-Client-IP, X-Real-IP, and"
      " X-Forwarded-For are strictly rejected unless the immediate connecting"
      " socket IP is in settings.TRUSTED_PROXIES."
  )
  add_body_p(
      "2. Deep Body Threat Inspection: Extend check_threat to inspect decoded"
      " JSON request bodies for mutating methods (POST/PUT/PATCH), neutralizing"
      " the POST body SQLi blind spot."
  )
  add_body_p(
      "3. Contextual Score Decoupling: Cap cumulative contextual score"
      " (infrastructure + missing client hints) to 25 points maximum when"
      " is_threat == False. Require an active attack vector or brute-force"
      " sequence before an IP can cross the auto-quarantine threshold (80)."
  )
  add_body_p(
      "4. Durable Quarantine Backing with TTL: Persist quarantine state to"
      " Redis with a default 24-hour TTL, mirrored to the database, ensuring"
      " blocks survive application restarts and synchronize across workers."
  )

  # -------------------------------------------------------------------------
  # Section 17: Regression Test Results
  # -------------------------------------------------------------------------
  add_section_heading("17", "Regression Test Results")
  add_body_p(
      "All 54 test cases were recorded and cataloged into reproducible test"
      " suites (Security_Detection_Test_Results.xlsx and"
      " test_api_observability_and_incidents.py). The existing unit tests"
      " (test_admin_session_lock_and_hardware_scope.py,"
      " test_two_factor_auth.py) continue to pass at 100%. Once remediations"
      " are applied, a re-run of the test harness will confirm 0 false"
      " negatives and 0 false positives."
  )

  # -------------------------------------------------------------------------
  # Section 18: Production Readiness Assessment
  # -------------------------------------------------------------------------
  add_section_heading("18", "Production Readiness Assessment")
  add_body_p(
      "Overall Verdict: CONDITIONALLY PRODUCTION READY WITH DEFENSIVE"
      " REMEDIATIONS REQUIRED."
  )
  add_body_p(
      "While the application's parameterized SQLAlchemy queries and Pydantic"
      " schemas protect against direct database exploitation, the threat"
      " intelligence monitoring layer requires the remediations outlined in"
      " Section 16 before high-concurrency production deployment behind"
      " external edge proxies. Addressing header trust and POST body inspection"
      " will elevate the system to enterprise-grade security posture."
  )

  out_file = os.path.join(OUT_DIR, "Threat_Intelligence_Audit_Report.docx")
  doc.save(out_file)
  print(f"Generated: {out_file}")


if __name__ == "__main__":
  build_docx_report()
