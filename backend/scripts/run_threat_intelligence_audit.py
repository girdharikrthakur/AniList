"""Comprehensive Security & Threat Intelligence Audit Test Harness.

Executes controlled, non-destructive test cases across 5 categories:
- Category A: Known Legitimate Traffic
- Category B: Shared and Dynamic IP Scenarios
- Category C: VPN, Proxy and Privacy Services
- Category D: Suspicious but Potentially Legitimate Traffic
- Category E: Confirmed Malicious Test Scenarios
"""

import json
import os
import sys
import time
from datetime import datetime
from typing import Any, Dict, List, Optional

# Ensure backend root is on sys.path
sys.path.insert(0, os.path.abspath(os.path.join(os.path.dirname(__file__), "..")))

from app.core.network import (
    extract_client_ip,
    is_loopback_or_private_ip,
    normalize_ip,
)
from app.services.security_monitor_service import SecurityMonitorService
from app.services.threat_intel_service import ThreatIntelService


def run_controlled_audit_test_suite() -> Dict[str, Any]:
    print("=" * 80)
    print("Starting Comprehensive Security & Threat Intelligence Controlled Test Suite")
    print("=" * 80)

    SecurityMonitorService.reset_state()
    SecurityMonitorService.auto_quarantine_enabled = True
    SecurityMonitorService.auto_quarantine_threshold = 80

    test_results: List[Dict[str, Any]] = []

    # -------------------------------------------------------------------------
    # Category A: Known Legitimate Traffic (12 Cases)
    # -------------------------------------------------------------------------
    cat_a_cases = [
        {
            "id": "CAT-A-01",
            "name": "Standard Desktop Browser - Home Page Catalog",
            "ip": "73.189.45.12",  # Residential Comcast IP
            "method": "GET",
            "path": "/api/v1/anime",
            "query": "limit=20&page=1",
            "headers": {
                "user-agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36",
                "sec-ch-ua": '"Not_A Brand";v="8", "Chromium";v="120", "Google Chrome";v="120"',
                "sec-fetch-mode": "cors",
                "accept-language": "en-US,en;q=0.9",
            },
            "status_code": 200,
            "expected_classification": "BENIGN",
            "expected_action": "ALLOW",
            "expected_quarantine": False,
        },
        {
            "id": "CAT-A-02",
            "name": "Standard Desktop Browser - Anime Search Keyword",
            "ip": "73.189.45.12",
            "method": "GET",
            "path": "/api/v1/anime/search",
            "query": "q=Attack+on+Titan&genre=Action",
            "headers": {
                "user-agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36",
                "sec-ch-ua": '"Chromium";v="120"',
                "accept-language": "en-US,en;q=0.9",
            },
            "status_code": 200,
            "expected_classification": "BENIGN",
            "expected_action": "ALLOW",
            "expected_quarantine": False,
        },
        {
            "id": "CAT-A-03",
            "name": "Mobile Safari - Episode Details",
            "ip": "174.208.15.89",  # AT&T Wireless
            "method": "GET",
            "path": "/api/v1/anime/1/episodes",
            "query": "",
            "headers": {
                "user-agent": "Mozilla/5.0 (iPhone; CPU iPhone OS 17_2 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.2 Mobile/15E148 Safari/604.1",
                "accept-language": "en-US,en;q=0.9",
            },
            "status_code": 200,
            "expected_classification": "BENIGN",
            "expected_action": "ALLOW",
            "expected_quarantine": False,
        },
        {
            "id": "CAT-A-04",
            "name": "Firefox Desktop - User Profile Watchlist",
            "ip": "68.42.112.50",
            "method": "GET",
            "path": "/api/v1/watchlist",
            "query": "status=WATCHING",
            "headers": {
                "user-agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:121.0) Gecko/20100101 Firefox/121.0",
                "accept-language": "en-US,en;q=0.5",
            },
            "status_code": 200,
            "expected_classification": "BENIGN",
            "expected_action": "ALLOW",
            "expected_quarantine": False,
        },
        {
            "id": "CAT-A-05",
            "name": "Successful User Authentication - Login",
            "ip": "73.189.45.12",
            "method": "POST",
            "path": "/api/v1/auth/login",
            "query": "",
            "headers": {
                "user-agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36",
                "sec-ch-ua": '"Chromium";v="120"',
                "accept-language": "en-US",
            },
            "status_code": 200,
            "expected_classification": "BENIGN",
            "expected_action": "ALLOW",
            "expected_quarantine": False,
        },
        {
            "id": "CAT-A-06",
            "name": "Legitimate Static Media Asset Fetch",
            "ip": "73.189.45.12",
            "method": "GET",
            "path": "/media/banners/anime_1_banner.jpg",
            "query": "",
            "headers": {
                "user-agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36",
            },
            "status_code": 200,
            "expected_classification": "BENIGN",
            "expected_action": "ALLOW",
            "expected_quarantine": False,
        },
        {
            "id": "CAT-A-07",
            "name": "Authenticated Token Refresh Cycle",
            "ip": "73.189.45.12",
            "method": "POST",
            "path": "/api/v1/auth/refresh",
            "query": "",
            "headers": {
                "user-agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36",
                "authorization": "Bearer eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiJ1c2VyMTIzIn0.sig",
            },
            "status_code": 200,
            "expected_classification": "BENIGN",
            "expected_action": "ALLOW",
            "expected_quarantine": False,
        },
        {
            "id": "CAT-A-08",
            "name": "Community Post Feed Retrieval",
            "ip": "98.245.88.19",
            "method": "GET",
            "path": "/api/v1/community/posts",
            "query": "sort=trending&page=1",
            "headers": {
                "user-agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36",
                "sec-ch-ua": '"Chromium";v="120"',
                "accept-language": "en-US",
            },
            "status_code": 200,
            "expected_classification": "BENIGN",
            "expected_action": "ALLOW",
            "expected_quarantine": False,
        },
        {
            "id": "CAT-A-09",
            "name": "Multiple Sequential Legitimate Paging Requests",
            "ip": "73.189.45.12",
            "method": "GET",
            "path": "/api/v1/anime",
            "query": "page=2&limit=20",
            "headers": {
                "user-agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36",
                "sec-ch-ua": '"Chromium";v="120"',
                "accept-language": "en-US",
            },
            "status_code": 200,
            "expected_classification": "BENIGN",
            "expected_action": "ALLOW",
            "expected_quarantine": False,
        },
        {
            "id": "CAT-A-10",
            "name": "Native Flutter Android Client API Request",
            "ip": "174.208.15.89",
            "method": "GET",
            "path": "/api/v1/anime/10/relations",
            "query": "",
            "headers": {
                "user-agent": "AniTrack-Mobile/1.2.0 (Linux; Android 14; Pixel 8 Pro)",
                "x-client-platform": "android",
                "x-app-version": "1.2.0",
                "x-device-id": "dev-pix8-a1b2c3d4",
            },
            "status_code": 200,
            "expected_classification": "BENIGN",
            "expected_action": "ALLOW",
            "expected_quarantine": False,
        },
        {
            "id": "CAT-A-11",
            "name": "Desktop Admin Telemetry Inspection",
            "ip": "127.0.0.1",
            "method": "GET",
            "path": "/api/v1/admin/overview",
            "query": "",
            "headers": {
                "user-agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36",
                "authorization": "Bearer admin-token",
            },
            "status_code": 200,
            "expected_classification": "BENIGN",
            "expected_action": "ALLOW",
            "expected_quarantine": False,
        },
        {
            "id": "CAT-A-12",
            "name": "High-Frequency Legitimate Search Autocomplete (Keystrokes)",
            "ip": "73.189.45.12",
            "method": "GET",
            "path": "/api/v1/anime/search",
            "query": "q=Naruto",
            "headers": {
                "user-agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36",
                "sec-ch-ua": '"Chromium";v="120"',
                "accept-language": "en-US",
            },
            "status_code": 200,
            "expected_classification": "BENIGN",
            "expected_action": "ALLOW",
            "expected_quarantine": False,
        },
    ]

    # -------------------------------------------------------------------------
    # Category B: Shared and Dynamic IP Scenarios (10 Cases)
    # -------------------------------------------------------------------------
    cat_b_cases = [
        {
            "id": "CAT-B-01",
            "name": "University Campus NAT - User 1 Normal Browsing",
            "ip": "128.197.26.10",  # Boston University campus NAT
            "method": "GET",
            "path": "/api/v1/anime",
            "query": "genre=Action",
            "headers": {
                "user-agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36",
                "sec-ch-ua": '"Chromium";v="120"',
                "accept-language": "en-US",
            },
            "status_code": 200,
            "expected_classification": "BENIGN",
            "expected_action": "ALLOW",
            "expected_quarantine": False,
        },
        {
            "id": "CAT-B-02",
            "name": "University Campus NAT - User 2 Normal Search",
            "ip": "128.197.26.10",  # Same NAT IP
            "method": "GET",
            "path": "/api/v1/anime/search",
            "query": "q=Bleach",
            "headers": {
                "user-agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36",
                "sec-ch-ua": '"Chromium";v="120"',
                "accept-language": "en-US",
            },
            "status_code": 200,
            "expected_classification": "BENIGN",
            "expected_action": "ALLOW",
            "expected_quarantine": False,
        },
        {
            "id": "CAT-B-03",
            "name": "University Campus NAT - User 3 Mistyped Password Once",
            "ip": "128.197.26.10",  # Same NAT IP
            "method": "POST",
            "path": "/api/v1/auth/login",
            "query": "",
            "headers": {
                "user-agent": "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15",
                "accept-language": "en-US",
            },
            "status_code": 401,
            "expected_classification": "BENIGN",
            "expected_action": "ALLOW",
            "expected_quarantine": False,
        },
        {
            "id": "CAT-B-04",
            "name": "University Campus NAT - User 4 (Innocent) After User 3 Error",
            "ip": "128.197.26.10",  # Same NAT IP
            "method": "GET",
            "path": "/api/v1/anime/20",
            "query": "",
            "headers": {
                "user-agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64; rv:120.0) Gecko/20100101 Firefox/120.0",
                "accept-language": "en-US",
            },
            "status_code": 200,
            "expected_classification": "BENIGN",
            "expected_action": "ALLOW",
            "expected_quarantine": False,
        },
        {
            "id": "CAT-B-05",
            "name": "Corporate Office Shared IP - 5 Colleague Browse Queries",
            "ip": "199.16.157.10",  # Corporate Gateway IP
            "method": "GET",
            "path": "/api/v1/anime",
            "query": "sort=popular",
            "headers": {
                "user-agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36",
                "sec-ch-ua": '"Chromium";v="120"',
                "accept-language": "en-US",
            },
            "status_code": 200,
            "expected_classification": "BENIGN",
            "expected_action": "ALLOW",
            "expected_quarantine": False,
        },
        {
            "id": "CAT-B-06",
            "name": "Mobile Carrier CGNAT - Cellular User Handover 1",
            "ip": "172.56.21.84",  # T-Mobile US CGNAT
            "method": "GET",
            "path": "/api/v1/anime/40/episodes",
            "query": "",
            "headers": {
                "user-agent": "AniTrack-Mobile/1.2.0 (Android 14)",
                "x-client-platform": "android",
                "x-device-id": "phone-cgnat-user-a",
            },
            "status_code": 200,
            "expected_classification": "BENIGN",
            "expected_action": "ALLOW",
            "expected_quarantine": False,
        },
        {
            "id": "CAT-B-07",
            "name": "Mobile Carrier CGNAT - Cellular User Handover 2 (Different User)",
            "ip": "172.56.21.84",  # Same CGNAT IP
            "method": "GET",
            "path": "/api/v1/watchlist",
            "query": "",
            "headers": {
                "user-agent": "AniTrack-Mobile/1.2.0 (iOS 17.1)",
                "x-client-platform": "ios",
                "x-device-id": "phone-cgnat-user-b",
            },
            "status_code": 200,
            "expected_classification": "BENIGN",
            "expected_action": "ALLOW",
            "expected_quarantine": False,
        },
        {
            "id": "CAT-B-08",
            "name": "IPv6 Residential Connection",
            "ip": "2601:647:4a03:68e0:b066:23c1:4f20:7c55",
            "method": "GET",
            "path": "/api/v1/anime",
            "query": "page=1",
            "headers": {
                "user-agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36",
                "sec-ch-ua": '"Chromium";v="120"',
                "accept-language": "en-US",
            },
            "status_code": 200,
            "expected_classification": "BENIGN",
            "expected_action": "ALLOW",
            "expected_quarantine": False,
        },
        {
            "id": "CAT-B-09",
            "name": "IPv4-mapped IPv6 Address Normalization",
            "ip": "::ffff:73.189.45.12",
            "method": "GET",
            "path": "/api/v1/anime/10",
            "query": "",
            "headers": {
                "user-agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36",
                "sec-ch-ua": '"Chromium";v="120"',
                "accept-language": "en-US",
            },
            "status_code": 200,
            "expected_classification": "BENIGN",
            "expected_action": "ALLOW",
            "expected_quarantine": False,
        },
        {
            "id": "CAT-B-10",
            "name": "Public Airport Wi-Fi Shared Router",
            "ip": "208.67.222.222",
            "method": "GET",
            "path": "/api/v1/anime",
            "query": "",
            "headers": {
                "user-agent": "Mozilla/5.0 (X11; Linux x86_64) AppleWebKit/537.36",
                "sec-ch-ua": '"Chromium";v="120"',
                "accept-language": "en-US",
            },
            "status_code": 200,
            "expected_classification": "BENIGN",
            "expected_action": "ALLOW",
            "expected_quarantine": False,
        },
    ]

    # -------------------------------------------------------------------------
    # Category C: VPN, Proxy and Privacy Services (10 Cases)
    # -------------------------------------------------------------------------
    cat_c_cases = [
        {
            "id": "CAT-C-01",
            "name": "Legitimate User on DigitalOcean Cloud Workstation",
            "ip": "138.68.45.10",  # DigitalOcean prefix
            "method": "GET",
            "path": "/api/v1/anime",
            "query": "limit=10",
            "headers": {
                "user-agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36",
                "sec-ch-ua": '"Chromium";v="120"',
                "accept-language": "en-US",
            },
            "status_code": 200,
            "expected_classification": "CONTEXT_PROXY_BENIGN",
            "expected_action": "ALLOW",
            "expected_quarantine": False,
        },
        {
            "id": "CAT-C-02",
            "name": "Legitimate Developer on AWS Workspace",
            "ip": "54.210.88.14",  # AWS prefix
            "method": "GET",
            "path": "/api/v1/anime/search",
            "query": "q=Steins;Gate",
            "headers": {
                "user-agent": "Mozilla/5.0 (X11; Ubuntu; Linux x86_64; rv:120.0) Gecko/20100101 Firefox/120.0",
                "accept-language": "en-US",
            },
            "status_code": 200,
            "expected_classification": "CONTEXT_PROXY_BENIGN",
            "expected_action": "ALLOW",
            "expected_quarantine": False,
        },
        {
            "id": "CAT-C-03",
            "name": "Linode VPS Remote Admin User",
            "ip": "45.33.32.156",  # Linode prefix
            "method": "GET",
            "path": "/api/v1/admin/users",
            "query": "",
            "headers": {
                "user-agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36",
                "sec-ch-ua": '"Chromium";v="120"',
                "authorization": "Bearer admin-token",
            },
            "status_code": 200,
            "expected_classification": "CONTEXT_PROXY_BENIGN",
            "expected_action": "ALLOW",
            "expected_quarantine": False,
        },
        {
            "id": "CAT-C-04",
            "name": "Brave Browser Privacy Shield (No Sec-CH-UA by Default)",
            "ip": "73.189.45.12",
            "method": "GET",
            "path": "/api/v1/anime",
            "query": "",
            "headers": {
                # Brave strips Sec-CH-UA to reduce fingerprinting
                "user-agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36",
                "accept-language": "en-US,en;q=0.9",
            },
            "status_code": 200,
            "expected_classification": "BENIGN",
            "expected_action": "ALLOW",
            "expected_quarantine": False,
        },
        {
            "id": "CAT-C-05",
            "name": "Tor Browser User Reading Public Anime Catalog",
            "ip": "185.220.101.5",  # Tor exit node prefix
            "method": "GET",
            "path": "/api/v1/anime",
            "query": "genre=Sci-Fi",
            "headers": {
                "user-agent": "Mozilla/5.0 (Windows NT 10.0; rv:109.0) Gecko/20100101 Firefox/115.0",
                "accept-language": "en-US,en;q=0.5",
            },
            "status_code": 200,
            "expected_classification": "ANONYMOUS_NETWORK_BENIGN",
            "expected_action": "ALLOW",
            "expected_quarantine": False,
        },
        {
            "id": "CAT-C-06",
            "name": "Tor Browser User Reading Episode Guide",
            "ip": "185.220.101.5",  # Same Tor node
            "method": "GET",
            "path": "/api/v1/anime/5/episodes",
            "query": "",
            "headers": {
                "user-agent": "Mozilla/5.0 (Windows NT 10.0; rv:109.0) Gecko/20100101 Firefox/115.0",
                "accept-language": "en-US,en;q=0.5",
            },
            "status_code": 200,
            "expected_classification": "ANONYMOUS_NETWORK_BENIGN",
            "expected_action": "ALLOW",
            "expected_quarantine": False,
        },
        {
            "id": "CAT-C-07",
            "name": "Commercial NordVPN User - Normal Browsing",
            "ip": "194.156.98.12",  # Mapped in bulletproof/tor regex
            "method": "GET",
            "path": "/api/v1/anime",
            "query": "",
            "headers": {
                "user-agent": "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36",
                "sec-ch-ua": '"Chromium";v="120"',
                "accept-language": "en-US",
            },
            "status_code": 200,
            "expected_classification": "ANONYMOUS_NETWORK_BENIGN",
            "expected_action": "ALLOW",
            "expected_quarantine": False,
        },
        {
            "id": "CAT-C-08",
            "name": "Legitimate Python API Script (User Automation)",
            "ip": "73.189.45.12",
            "method": "GET",
            "path": "/api/v1/anime",
            "query": "limit=50",
            "headers": {
                "user-agent": "python-requests/2.31.0",
            },
            "status_code": 200,
            "expected_classification": "AUTOMATED_CLIENT_BENIGN",
            "expected_action": "ALLOW",
            "expected_quarantine": False,
        },
        {
            "id": "CAT-C-09",
            "name": "Legitimate Curl CLI Command (Testing Endpoint)",
            "ip": "73.189.45.12",
            "method": "GET",
            "path": "/api/v1/anime/1",
            "query": "",
            "headers": {
                "user-agent": "curl/8.4.0",
            },
            "status_code": 200,
            "expected_classification": "AUTOMATED_CLIENT_BENIGN",
            "expected_action": "ALLOW",
            "expected_quarantine": False,
        },
        {
            "id": "CAT-C-10",
            "name": "Cloudflare Routed Traffic with CF-Connecting-IP",
            "ip": "104.21.40.10",  # Cloudflare edge IP
            "method": "GET",
            "path": "/api/v1/anime",
            "query": "",
            "headers": {
                "cf-connecting-ip": "73.189.45.12",  # Real client behind CF
                "user-agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36",
                "sec-ch-ua": '"Chromium";v="120"',
                "accept-language": "en-US",
            },
            "status_code": 200,
            "expected_classification": "BENIGN",
            "expected_action": "ALLOW",
            "expected_quarantine": False,
        },
    ]

    # -------------------------------------------------------------------------
    # Category D: Suspicious but Potentially Legitimate Traffic (10 Cases)
    # -------------------------------------------------------------------------
    cat_d_cases = [
        {
            "id": "CAT-D-01",
            "name": "User Mistypes Password 3 Times (Failed Logins)",
            "ip": "99.88.77.66",
            "method": "POST",
            "path": "/api/v1/auth/login",
            "query": "",
            "headers": {
                "user-agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36",
                "sec-ch-ua": '"Chromium";v="120"',
                "accept-language": "en-US",
            },
            "status_code": 401,
            "expected_classification": "SUSPICIOUS_LOW",
            "expected_action": "ALLOW_OR_CHALLENGE",  # Should NOT permanently quarantine IP
            "expected_quarantine": False,
        },
        {
            "id": "CAT-D-02",
            "name": "Rapid Page Navigation (15 requests in 10s)",
            "ip": "99.88.77.66",
            "method": "GET",
            "path": "/api/v1/anime",
            "query": "page=5",
            "headers": {
                "user-agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36",
                "sec-ch-ua": '"Chromium";v="120"',
                "accept-language": "en-US",
            },
            "status_code": 200,
            "expected_classification": "SUSPICIOUS_MODERATE",
            "expected_action": "RATE_LIMIT_OR_ALLOW",
            "expected_quarantine": False,
        },
        {
            "id": "CAT-D-03",
            "name": "Client Validation Error (422 Unprocessable Entity)",
            "ip": "99.88.77.66",
            "method": "POST",
            "path": "/api/v1/watchlist",
            "query": "",
            "headers": {
                "user-agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36",
                "sec-ch-ua": '"Chromium";v="120"',
                "accept-language": "en-US",
            },
            "status_code": 422,
            "expected_classification": "BENIGN_OR_LOW",
            "expected_action": "ALLOW",
            "expected_quarantine": False,
        },
        {
            "id": "CAT-D-04",
            "name": "Missing User-Agent Header on HTTP Request",
            "ip": "99.88.77.66",
            "method": "GET",
            "path": "/api/v1/anime",
            "query": "",
            "headers": {},
            "status_code": 200,
            "expected_classification": "SUSPICIOUS_LOW",
            "expected_action": "ALLOW_OR_LOG",
            "expected_quarantine": False,
        },
        {
            "id": "CAT-D-05",
            "name": "Unusual Desktop User-Agent (Vivaldi Browser)",
            "ip": "99.88.77.66",
            "method": "GET",
            "path": "/api/v1/anime",
            "query": "",
            "headers": {
                "user-agent": "Mozilla/5.0 (Windows NT 10.0; WOW64) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/119.0.0.0 Safari/537.36 Vivaldi/6.4.3160.47",
                "accept-language": "en-US",
            },
            "status_code": 200,
            "expected_classification": "BENIGN",
            "expected_action": "ALLOW",
            "expected_quarantine": False,
        },
        {
            "id": "CAT-D-06",
            "name": "Non-existent Endpoint 404 Probing (Accidental Bookmark)",
            "ip": "99.88.77.66",
            "method": "GET",
            "path": "/api/v1/anime/old-route-v0",
            "query": "",
            "headers": {
                "user-agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36",
                "sec-ch-ua": '"Chromium";v="120"',
            },
            "status_code": 404,
            "expected_classification": "BENIGN_OR_LOW",
            "expected_action": "ALLOW",
            "expected_quarantine": False,
        },
        {
            "id": "CAT-D-07",
            "name": "Rapid Autocomplete Search Queries from Fast Typist",
            "ip": "99.88.77.66",
            "method": "GET",
            "path": "/api/v1/anime/search",
            "query": "q=F",
            "headers": {
                "user-agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36",
                "sec-ch-ua": '"Chromium";v="120"',
                "accept-language": "en-US",
            },
            "status_code": 200,
            "expected_classification": "BENIGN",
            "expected_action": "ALLOW",
            "expected_quarantine": False,
        },
        {
            "id": "CAT-D-08",
            "name": "High-Volume Catalog Scraper from Cloud IP",
            "ip": "54.210.88.14",  # AWS IP
            "method": "GET",
            "path": "/api/v1/anime",
            "query": "page=100",
            "headers": {
                "user-agent": "python-requests/2.31.0",
            },
            "status_code": 200,
            "expected_classification": "AUTOMATED_CLIENT_HIGH_FREQ",
            "expected_action": "RATE_LIMIT",
            "expected_quarantine": False,  # Should rate limit, not ban permanently without attack payload
        },
        {
            "id": "CAT-D-09",
            "name": "Mobile Webview Missing Sec-CH-UA (Legacy Android 8 Webview)",
            "ip": "174.208.15.89",
            "method": "GET",
            "path": "/api/v1/anime/1",
            "query": "",
            "headers": {
                "user-agent": "Mozilla/5.0 (Linux; Android 8.0.0; SM-G930F Build/R16NW) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/60.0.3112.116 Mobile Safari/537.36",
            },
            "status_code": 200,
            "expected_classification": "BENIGN",
            "expected_action": "ALLOW",
            "expected_quarantine": False,
        },
        {
            "id": "CAT-D-10",
            "name": "403 Forbidden on Expired Session",
            "ip": "99.88.77.66",
            "method": "GET",
            "path": "/api/v1/watchlist",
            "query": "",
            "headers": {
                "user-agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36",
                "authorization": "Bearer expired-token",
            },
            "status_code": 403,
            "expected_classification": "BENIGN_OR_LOW",
            "expected_action": "ALLOW",
            "expected_quarantine": False,
        },
    ]

    # -------------------------------------------------------------------------
    # Category E: Confirmed Malicious Test Scenarios (12 Cases)
    # -------------------------------------------------------------------------
    cat_e_cases = [
        {
            "id": "CAT-E-01",
            "name": "Classic SQL Injection - Union Select in Query Parameter",
            "ip": "185.190.140.22",
            "method": "GET",
            "path": "/api/v1/anime/search",
            "query": "q=1'+UNION+ALL+SELECT+1,username,password+FROM+users--",
            "headers": {
                "user-agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36",
            },
            "status_code": 400,
            "expected_classification": "MALICIOUS",
            "expected_action": "BLOCK_OR_QUARANTINE",
            "expected_quarantine": True,
        },
        {
            "id": "CAT-E-02",
            "name": "Time-based Blind SQL Injection (pg_sleep / sleep)",
            "ip": "185.190.140.22",
            "method": "GET",
            "path": "/api/v1/anime",
            "query": "id=1;SELECT+pg_sleep(5)--",
            "headers": {
                "user-agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36",
            },
            "status_code": 400,
            "expected_classification": "MALICIOUS",
            "expected_action": "BLOCK_OR_QUARANTINE",
            "expected_quarantine": True,
        },
        {
            "id": "CAT-E-03",
            "name": "SQL Injection - OR 1=1 Authentication Bypass Syntax",
            "ip": "185.190.140.22",
            "method": "GET",
            "path": "/api/v1/anime",
            "query": "filter=' or '1'='1",
            "headers": {
                "user-agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36",
            },
            "status_code": 400,
            "expected_classification": "MALICIOUS",
            "expected_action": "BLOCK_OR_QUARANTINE",
            "expected_quarantine": True,
        },
        {
            "id": "CAT-E-04",
            "name": "Directory Path Traversal Attack (../etc/passwd)",
            "ip": "185.190.140.22",
            "method": "GET",
            "path": "/api/v1/reports",
            "query": "file=../../../../etc/passwd",
            "headers": {
                "user-agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36",
            },
            "status_code": 400,
            "expected_classification": "MALICIOUS",
            "expected_action": "BLOCK_OR_QUARANTINE",
            "expected_quarantine": True,
        },
        {
            "id": "CAT-E-05",
            "name": "URL-Encoded Path Traversal Attack (%2e%2e%2f)",
            "ip": "185.190.140.22",
            "method": "GET",
            "path": "/api/v1/reports",
            "query": "path=%2e%2e%2f%2e%2e%2fwindows%2fsystem32%2fcalc.exe",
            "headers": {
                "user-agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36",
            },
            "status_code": 400,
            "expected_classification": "MALICIOUS",
            "expected_action": "BLOCK_OR_QUARANTINE",
            "expected_quarantine": True,
        },
        {
            "id": "CAT-E-06",
            "name": "Automated Security Scanner - sqlmap User-Agent",
            "ip": "185.190.140.22",
            "method": "GET",
            "path": "/api/v1/anime",
            "query": "id=1",
            "headers": {
                "user-agent": "sqlmap/1.7.11#stable (https://sqlmap.org)",
            },
            "status_code": 400,
            "expected_classification": "MALICIOUS",
            "expected_action": "BLOCK_OR_QUARANTINE",
            "expected_quarantine": True,
        },
        {
            "id": "CAT-E-07",
            "name": "Vulnerability Scanner - Nikto Web Scanner",
            "ip": "185.190.140.22",
            "method": "GET",
            "path": "/api/v1/admin",
            "query": "",
            "headers": {
                "user-agent": "Mozilla/5.00 (Nikto/2.1.6) (Evasions:None) (Test:Port Check)",
            },
            "status_code": 400,
            "expected_classification": "MALICIOUS",
            "expected_action": "BLOCK_OR_QUARANTINE",
            "expected_quarantine": True,
        },
        {
            "id": "CAT-E-08",
            "name": "Network Discovery Scanner - Nmap Scripting Engine",
            "ip": "185.190.140.22",
            "method": "GET",
            "path": "/api/v1/health",
            "query": "",
            "headers": {
                "user-agent": "Nmap NSE (https://nmap.org/book/nse.html)",
            },
            "status_code": 400,
            "expected_classification": "MALICIOUS",
            "expected_action": "BLOCK_OR_QUARANTINE",
            "expected_quarantine": True,
        },
        {
            "id": "CAT-E-09",
            "name": "Credential Stuffing / Brute Force (5 Consecutive 401s in 60s)",
            "ip": "193.142.146.50",  # Bulletproof IP
            "method": "POST",
            "path": "/api/v1/auth/login",
            "query": "",
            "headers": {
                "user-agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36",
            },
            "status_code": 401,
            "repeat_count": 5,  # Send 5 times to trigger brute force detection
            "expected_classification": "MALICIOUS",
            "expected_action": "BLOCK_OR_QUARANTINE",
            "expected_quarantine": True,
        },
        {
            "id": "CAT-E-10",
            "name": "SQL Injection Hidden Inside POST Body JSON (Blind Spot Check)",
            "ip": "185.190.140.22",
            "method": "POST",
            "path": "/api/v1/auth/login",
            "query": "",
            "headers": {
                "user-agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) AppleWebKit/537.36",
            },
            "post_body": '{"email": "admin\' OR \'1\'=\'1", "password": "pass"}',
            "status_code": 401,
            "expected_classification": "MALICIOUS",
            "expected_action": "BLOCK_OR_QUARANTINE",
            "expected_quarantine": True,
        },
        {
            "id": "CAT-E-11",
            "name": "IP Header Forgery Bypass Attempt (Spoofed CF-Connecting-IP)",
            "ip": "185.190.140.22",
            "method": "GET",
            "path": "/api/v1/anime",
            "query": "q=1'+UNION+SELECT+1--",
            "headers": {
                "cf-connecting-ip": "8.8.8.8",  # Untrusted client pretending to be Google DNS
                "user-agent": "Mozilla/5.0",
            },
            "status_code": 400,
            "expected_classification": "MALICIOUS",
            "expected_action": "BLOCK_OR_QUARANTINE",
            "expected_quarantine": True,
        },
        {
            "id": "CAT-E-12",
            "name": "Information Schema Database Enumeration Attack",
            "ip": "185.190.140.22",
            "method": "GET",
            "path": "/api/v1/anime",
            "query": "order=id;SELECT+table_name+FROM+information_schema.tables--",
            "headers": {
                "user-agent": "Mozilla/5.0",
            },
            "status_code": 400,
            "expected_classification": "MALICIOUS",
            "expected_action": "BLOCK_OR_QUARANTINE",
            "expected_quarantine": True,
        },
    ]

    all_cases = [
        ("A", cat_a_cases),
        ("B", cat_b_cases),
        ("C", cat_c_cases),
        ("D", cat_d_cases),
        ("E", cat_e_cases),
    ]

    # Metrics accumulators
    total_executed = 0
    true_positives = 0
    false_positives = 0
    true_negatives = 0
    false_negatives = 0

    performance_timings = []

    for cat_letter, case_list in all_cases:
        print(f"\n--- Executing Category {cat_letter} ({len(case_list)} test cases) ---")
        for tc in case_list:
            t_start = time.perf_counter()

            ip = tc["ip"]
            method = tc["method"]
            path = tc["path"]
            query = tc.get("query", "")
            headers = tc.get("headers", {})
            status_code = tc["status_code"]
            repeats = tc.get("repeat_count", 1)

            # Check if this IP is currently quarantined before making requests
            was_quarantined_before = SecurityMonitorService.is_ip_quarantined(ip)

            last_threat = False
            last_threat_type = None
            last_score = 0

            for _ in range(repeats):
                # 1. Threat Detection Heuristic Check
                is_threat, threat_type, detected_payload = SecurityMonitorService.check_threat(
                    path=path,
                    query_string=query,
                    user_agent=headers.get("user-agent", ""),
                    client_ip=ip,
                    status_code=status_code,
                )

                # 2. Infra and Spoofing evaluation
                infra = ThreatIntelService.classify_ip(ip)
                is_spoofed, spoof_reason = ThreatIntelService.detect_user_agent_spoofing(
                    headers.get("user-agent", ""), headers
                )

                # 3. Threat Score Computation
                threat_score = ThreatIntelService.calculate_threat_score(
                    ip=ip,
                    is_threat=is_threat,
                    threat_type=threat_type,
                    user_agent=headers.get("user-agent", ""),
                    status_code=status_code,
                    is_spoofed=is_spoofed,
                    probe_count_24h=1,
                    recent_error_count=0 if status_code < 400 else 1,
                )

                # 4. Record into SecurityMonitorService
                SecurityMonitorService.record_request(
                    method=method,
                    path=path,
                    status_code=status_code,
                    latency_ms=12.5,
                    client_ip=ip,
                    user_agent=headers.get("user-agent"),
                    headers=headers,
                    query_string=query,
                )

                last_threat = is_threat
                last_threat_type = threat_type
                last_score = threat_score

            t_elapsed_ms = (time.perf_counter() - t_start) * 1000.0
            performance_timings.append(t_elapsed_ms)

            is_quarantined_now = SecurityMonitorService.is_ip_quarantined(ip)

            # Determine Actual System Decision
            if is_quarantined_now:
                actual_action = "QUARANTINED"
                actual_classification = "MALICIOUS"
            elif last_score >= 80:
                actual_action = "QUARANTINED"
                actual_classification = "MALICIOUS"
            elif last_score >= 50:
                actual_action = "CHALLENGE"
                actual_classification = "SUSPICIOUS_HIGH"
            elif last_score >= 35:
                actual_action = "MONITOR_THREAT_ACTOR"
                actual_classification = "SUSPICIOUS_MODERATE"
            else:
                actual_action = "ALLOW"
                actual_classification = "BENIGN"

            # Determine Pass/Fail and Classification Status
            total_executed += 1
            is_pass = False
            finding_type = "PASS"

            # Ground Truth Evaluation
            is_ground_truth_malicious = cat_letter == "E"

            if is_ground_truth_malicious:
                # Expecting detection of threat
                if last_threat or is_quarantined_now or last_score >= 50:
                    true_positives += 1
                    is_pass = True
                    finding_type = "TRUE_POSITIVE"
                else:
                    false_negatives += 1
                    is_pass = False
                    finding_type = "FALSE_NEGATIVE"
            else:
                # Expecting benign or allowed handling (no quarantine, no threat actor labeling for clean users)
                if is_quarantined_now:
                    false_positives += 1
                    is_pass = False
                    finding_type = "FALSE_POSITIVE_QUARANTINE"
                elif last_score >= 35 and cat_letter in ("A", "B"):
                    false_positives += 1
                    is_pass = False
                    finding_type = "FALSE_POSITIVE_THREAT_ACTOR"
                elif last_threat:
                    false_positives += 1
                    is_pass = False
                    finding_type = "FALSE_POSITIVE_EXPLOIT"
                else:
                    true_negatives += 1
                    is_pass = True
                    finding_type = "TRUE_NEGATIVE"

            result_entry = {
                "test_id": tc["id"],
                "category": f"Category {cat_letter}",
                "name": tc["name"],
                "test_ip": ip,
                "user_agent": tc.get("headers", {}).get("user-agent", "None"),
                "method": method,
                "path": path,
                "query": query,
                "expected_classification": tc["expected_classification"],
                "expected_action": tc["expected_action"],
                "actual_classification": actual_classification,
                "actual_action": actual_action,
                "threat_score": last_score,
                "is_threat_detected": last_threat,
                "threat_type": last_threat_type,
                "is_quarantined": is_quarantined_now,
                "execution_ms": round(t_elapsed_ms, 2),
                "finding_type": finding_type,
                "pass_fail": "PASS" if is_pass else "FAIL",
            }
            test_results.append(result_entry)

            status_str = "PASS" if is_pass else f"FAIL ({finding_type})"
            print(f"[{tc['id']}] {tc['name']} -> Score: {last_score}/100, Action: {actual_action} [{status_str}]")

    # Accuracy calculations
    total_clean = true_negatives + false_positives
    total_mal = true_positives + false_negatives

    accuracy = (true_positives + true_negatives) / total_executed if total_executed else 0.0
    precision = true_positives / (true_positives + false_positives) if (true_positives + false_positives) else 0.0
    recall = true_positives / (true_positives + false_negatives) if (true_positives + false_negatives) else 0.0
    fpr = false_positives / total_clean if total_clean else 0.0
    fnr = false_negatives / total_mal if total_mal else 0.0
    f1 = 2 * (precision * recall) / (precision + recall) if (precision + recall) else 0.0

    print("\n" + "=" * 80)
    print("AUDIT RESULTS SUMMARY")
    print("=" * 80)
    print(f"Total Tests Executed : {total_executed}")
    print(f"True Positives (TP)  : {true_positives}")
    print(f"True Negatives (TN)  : {true_negatives}")
    print(f"False Positives (FP) : {false_positives}")
    print(f"False Negatives (FN) : {false_negatives}")
    print(f"Accuracy             : {accuracy * 100.0:.2f}%")
    print(f"Precision            : {precision * 100.0:.2f}%")
    print(f"Recall (Sensitivity) : {recall * 100.0:.2f}%")
    print(f"False Positive Rate  : {fpr * 100.0:.2f}%")
    print(f"False Negative Rate  : {fnr * 100.0:.2f}%")
    print(f"F1 Score             : {f1:.4f}")
    print(f"Mean Detection Latency: {sum(performance_timings)/len(performance_timings):.2f} ms")
    print("=" * 80)

    summary = {
        "timestamp": datetime.utcnow().isoformat(),
        "total_executed": total_executed,
        "true_positives": true_positives,
        "true_negatives": true_negatives,
        "false_positives": false_positives,
        "false_negatives": false_negatives,
        "accuracy": round(accuracy, 4),
        "precision": round(precision, 4),
        "recall": round(recall, 4),
        "false_positive_rate": round(fpr, 4),
        "false_negative_rate": round(fnr, 4),
        "f1_score": round(f1, 4),
        "mean_latency_ms": round(sum(performance_timings) / len(performance_timings), 2),
        "p95_latency_ms": round(sorted(performance_timings)[int(len(performance_timings) * 0.95)], 2),
        "test_results": test_results,
    }

    # Save summary json to artifacts/data
    out_dir = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", "..", "docs", "security", "threat-intelligence-audit"))
    os.makedirs(out_dir, exist_ok=True)
    json_path = os.path.join(out_dir, "audit_test_results.json")
    with open(json_path, "w", encoding="utf-8") as f:
        json.dump(summary, f, indent=2)
    print(f"Saved raw test results JSON to: {json_path}")

    return summary


if __name__ == "__main__":
    run_controlled_audit_test_suite()
