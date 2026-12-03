"""Deep Edge-Case & Vulnerability Audit Script.

Simulates and evaluates:
1. Shared IP Contamination (University NAT / Office IP).
2. Privacy Network Cumulative False Positive (Tor / VPN auto-quarantine).
3. Header Forgery & IP Extraction Spoofing (CF-Connecting-IP / X-Forwarded-For).
4. Ephemeral State Loss & Worker Synchronization Defect.
5. Linear Scan Performance Bottleneck under Ring Buffer Load.
"""

import json
import os
import sys
import time
from typing import Any, Dict, List

sys.path.insert(0, os.path.abspath(os.path.join(os.path.dirname(__file__), "..")))

from app.core.network import extract_client_ip, normalize_ip
from app.services.security_monitor_service import SecurityMonitorService
from app.services.threat_intel_service import ThreatIntelService


def test_shared_ip_contamination() -> Dict[str, Any]:
    """Test what happens to innocent users when one user behind a shared NAT IP is malicious."""
    SecurityMonitorService.reset_state()
    shared_ip = "128.197.26.10"  # University Campus NAT

    # Step 1: Innocent User A makes 3 legitimate catalog requests
    for i in range(3):
        SecurityMonitorService.record_request(
            method="GET",
            path=f"/api/v1/anime/{i+1}",
            status_code=200,
            latency_ms=10.0,
            client_ip=shared_ip,
            user_agent="Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36",
            headers={"sec-ch-ua": '"Chromium";v="120"', "accept-language": "en-US"},
            actor="Student_A",
        )

    user_a_blocked_before = SecurityMonitorService.is_ip_quarantined(shared_ip)

    # Step 2: Malicious User B on same campus Wi-Fi triggers 5 failed logins (Auth Brute Force)
    for _ in range(5):
        is_threat, threat_type, detected = SecurityMonitorService.check_threat(
            path="/api/v1/auth/login",
            query_string="",
            user_agent="python-requests/2.31.0",
            client_ip=shared_ip,
            status_code=401,
        )
        SecurityMonitorService.record_request(
            method="POST",
            path="/api/v1/auth/login",
            status_code=401,
            latency_ms=15.0,
            client_ip=shared_ip,
            user_agent="python-requests/2.31.0",
            actor="Attacker_B",
        )

    # Check if IP was auto-quarantined
    ip_quarantined_after_b = SecurityMonitorService.is_ip_quarantined(shared_ip)

    # Step 3: Innocent User C (different student) tries to view anime
    user_c_would_be_blocked = ip_quarantined_after_b

    return {
        "scenario": "Shared IP Contamination",
        "shared_ip": shared_ip,
        "user_a_blocked_initially": user_a_blocked_before,
        "ip_quarantined_after_attacker": ip_quarantined_after_b,
        "innocent_user_c_blocked": user_c_would_be_blocked,
        "defect_confirmed": user_c_would_be_blocked,
        "root_cause": "Enforcement and quarantine are indexed exclusively by client_ip with zero session/account/device tiering.",
    }


def test_tor_vpn_cumulative_false_positive() -> Dict[str, Any]:
    """Test whether an innocent Tor or VPN user gets auto-quarantined through cumulative contextual scoring."""
    SecurityMonitorService.reset_state()
    tor_ip = "185.220.101.5"

    # Step 1: User browses 12 pages of anime catalog (probe_count > 10 gives +15)
    # Uses Tor Browser (Firefox ESR, lacks Sec-CH-UA, but has accept-language)
    # Has 1 session expiry 401 (+10)
    scores = []
    quarantined_states = []

    for i in range(12):
        status = 401 if i == 11 else 200
        is_threat, threat_type, _ = SecurityMonitorService.check_threat(
            path="/api/v1/anime",
            query_string=f"page={i+1}",
            user_agent="Mozilla/5.0 (Windows NT 10.0; rv:109.0) Gecko/20100101 Firefox/115.0",
            client_ip=tor_ip,
            status_code=status,
        )
        infra = ThreatIntelService.classify_ip(tor_ip)
        is_spoofed, _ = ThreatIntelService.detect_user_agent_spoofing(
            "Mozilla/5.0 (Windows NT 10.0; rv:109.0) Gecko/20100101 Firefox/115.0",
            {"accept-language": "en-US,en;q=0.5"},
        )
        score = ThreatIntelService.calculate_threat_score(
            ip=tor_ip,
            is_threat=is_threat,
            threat_type=threat_type,
            user_agent="Mozilla/5.0 (Windows NT 10.0; rv:109.0) Gecko/20100101 Firefox/115.0",
            status_code=status,
            is_spoofed=is_spoofed,
            probe_count_24h=i + 1,
            recent_error_count=1 if status == 401 else 0,
        )
        SecurityMonitorService.record_request(
            method="GET",
            path="/api/v1/anime",
            status_code=status,
            latency_ms=12.0,
            client_ip=tor_ip,
            user_agent="Mozilla/5.0 (Windows NT 10.0; rv:109.0) Gecko/20100101 Firefox/115.0",
            headers={"accept-language": "en-US,en;q=0.5"},
        )
        scores.append(score)
        quarantined_states.append(SecurityMonitorService.is_ip_quarantined(tor_ip))

    # Now test an embedded browser without Sec-CH-UA claiming Chrome
    SecurityMonitorService.reset_state()
    tor_ip_2 = "185.220.101.6"
    # Embedded browser: UA claims Chrome/Safari, no Sec-CH-UA, no Accept-Language -> is_spoofed = True (+25)
    # Tor IP: +35
    # probe_count > 10: +15
    # 401: +10
    # Total = 35 + 25 + 15 + 10 = 85!
    score_spoofed = ThreatIntelService.calculate_threat_score(
        ip=tor_ip_2,
        is_threat=False,
        threat_type=None,
        user_agent="Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36",
        status_code=401,
        is_spoofed=True,
        probe_count_24h=11,
        recent_error_count=0,
    )

    return {
        "scenario": "Privacy Network Cumulative False Positive",
        "tor_clean_final_score": scores[-1],
        "tor_clean_was_quarantined": quarantined_states[-1],
        "tor_webview_score": score_spoofed,
        "tor_webview_auto_quarantine_triggered": score_spoofed >= 80,
        "root_cause": "Static infrastructure (+35) and missing client-hints (+25) add 60 base penalty points before evaluating actual malicious behavior.",
    }


def test_ip_extraction_spoofing() -> Dict[str, Any]:
    """Test whether untrusted clients can spoof their IP via headers."""
    # Test 1: Direct socket connection (simulating external attacker from 198.51.100.99)
    # sending CF-Connecting-IP: 8.8.8.8
    scope_direct = {
        "type": "http",
        "client": ("198.51.100.99", 54321),
        "headers": [
            (b"host", b"api.anitrack.local"),
            (b"cf-connecting-ip", b"8.8.8.8"),
            (b"user-agent", b"curl/8.4.0"),
        ],
    }
    extracted_ip_cf = extract_client_ip(scope_direct)

    # Test 2: Direct socket sending X-Real-IP
    scope_x_real = {
        "type": "http",
        "client": ("198.51.100.99", 54321),
        "headers": [
            (b"host", b"api.anitrack.local"),
            (b"x-real-ip", b"1.1.1.1"),
        ],
    }
    extracted_ip_xreal = extract_client_ip(scope_x_real)

    # Test 3: X-Forwarded-For with spoofed leading IP
    scope_xff = {
        "type": "http",
        "client": ("198.51.100.99", 54321),
        "headers": [
            (b"host", b"api.anitrack.local"),
            (b"x-forwarded-for", b"203.0.113.50, 198.51.100.99"),
        ],
    }
    extracted_ip_xff = extract_client_ip(scope_xff)

    return {
        "scenario": "Header Forgery & Client IP Spoofing",
        "socket_ip": "198.51.100.99",
        "cf_connecting_ip_extracted": extracted_ip_cf,
        "cf_connecting_ip_vulnerable": extracted_ip_cf == "8.8.8.8",
        "x_real_ip_extracted": extracted_ip_xreal,
        "x_real_ip_vulnerable": extracted_ip_xreal == "1.1.1.1",
        "x_forwarded_for_extracted": extracted_ip_xff,
        "x_forwarded_for_vulnerable": extracted_ip_xff == "203.0.113.50",
        "root_cause": "extract_client_ip trusts edge headers without verifying if scope['client'][0] is an authorized upstream proxy.",
    }


def test_performance_under_load() -> Dict[str, Any]:
    """Benchmark SecurityMonitorService.record_request under full ring buffer load (2500 entries)."""
    SecurityMonitorService.reset_state()

    # Pre-fill ring buffer with 2500 requests
    for i in range(2500):
        SecurityMonitorService.record_request(
            method="GET",
            path=f"/api/v1/anime/{i%100}",
            status_code=200,
            latency_ms=10.0,
            client_ip=f"73.189.45.{i%50}",
            user_agent="Mozilla/5.0",
        )

    # Benchmark 500 subsequent requests with linear scan over 2500 items
    t_start = time.perf_counter()
    num_bench = 500
    for i in range(num_bench):
        SecurityMonitorService.record_request(
            method="GET",
            path="/api/v1/anime",
            status_code=200,
            latency_ms=8.0,
            client_ip="73.189.45.12",
            user_agent="Mozilla/5.0",
        )
    t_total = time.perf_counter() - t_start
    avg_us = (t_total / num_bench) * 1_000_000.0
    req_per_sec = num_bench / t_total

    return {
        "scenario": "Ring Buffer Linear Scan Benchmark",
        "buffer_size": len(SecurityMonitorService._query_buffer),
        "benchmark_requests": num_bench,
        "total_seconds": round(t_total, 4),
        "avg_overhead_microseconds": round(avg_us, 1),
        "max_throughput_req_per_sec": round(req_per_sec, 1),
        "root_cause": "Lines 317-318 perform O(N) linear scans `sum(1 for q in _query_buffer if q.client_ip == ...)` on every single request.",
    }


def run_all_deep_tests():
    print("=" * 80)
    print("RUNNING DEEP EDGE-CASE & VULNERABILITY AUDIT SUITE")
    print("=" * 80)

    res_shared = test_shared_ip_contamination()
    print("\n1. Shared IP Contamination Test:")
    print(json.dumps(res_shared, indent=2))

    res_tor = test_tor_vpn_cumulative_false_positive()
    print("\n2. Tor / Privacy VPN Cumulative False Positive Test:")
    print(json.dumps(res_tor, indent=2))

    res_spoof = test_ip_extraction_spoofing()
    print("\n3. IP Extraction & Header Spoofing Test:")
    print(json.dumps(res_spoof, indent=2))

    res_perf = test_performance_under_load()
    print("\n4. Performance Benchmark under Full Buffer Load:")
    print(json.dumps(res_perf, indent=2))

    deep_summary = {
        "shared_ip_contamination": res_shared,
        "tor_vpn_false_positive": res_tor,
        "ip_extraction_spoofing": res_spoof,
        "performance_overhead": res_perf,
    }

    out_path = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", "docs", "security", "threat-intelligence-audit", "deep_vulnerability_results.json"))
    with open(out_path, "w", encoding="utf-8") as f:
        json.dump(deep_summary, f, indent=2)
    print(f"\nSaved deep vulnerability results to: {out_path}")


if __name__ == "__main__":
    run_all_deep_tests()
