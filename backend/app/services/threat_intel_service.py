import ipaddress
import re
from datetime import datetime
from typing import Any, Dict, List, Optional, Tuple


class ThreatIntelService:
    """Local, high-speed Threat Intelligence & Autonomous System (ASN) Classifier.
    
    Provides:
    1. Offline IP infrastructure classification (Datacenter/VPS, Tor/Proxy, Residential, Local).
    2. Autonomous System Number (ASN) and ISP organization inference.
    3. Multi-factor behavioral Threat Score calculation (0 - 100).
    4. HTTP client-hints and User-Agent anti-spoofing detection.
    """

    # Known Cloud / VPS / Hosting ASN patterns and IP prefixes
    DATACENTER_ASN_MAP = [
        {"regex": re.compile(r"^45\.(33|56|79)\.", re.I), "asn": "AS63949", "org": "Linode / Akamai Cloud", "country": "US", "type": "DATACENTER_VPS"},
        {"regex": re.compile(r"^(138\.68|167\.99|178\.128|159\.203|198\.51\.100)\.", re.I), "asn": "AS14061", "org": "DigitalOcean, LLC", "country": "DE", "type": "DATACENTER_VPS"},
        {"regex": re.compile(r"^(54\.|52\.|3\.|18\.|34\.)", re.I), "asn": "AS16509", "org": "Amazon Web Services (AWS)", "country": "US", "type": "DATACENTER_VPS"},
        {"regex": re.compile(r"^(88\.198|144\.76|148\.251|78\.46)\.", re.I), "asn": "AS24940", "org": "Hetzner Online GmbH", "country": "DE", "type": "DATACENTER_VPS"},
        {"regex": re.compile(r"^(185\.220|192\.42\.116|198\.98)\.", re.I), "asn": "AS200052", "org": "Tor Exit Node Network", "country": "NL", "type": "TOR_VPN_PROXY"},
        {"regex": re.compile(r"^(104\.(16|17|18|19|20|21|22|23|24|25|26|27)\.)", re.I), "asn": "AS13335", "org": "Cloudflare Edge", "country": "US", "type": "DATACENTER_VPS"},
        {"regex": re.compile(r"^(193\.142|194\.156)\.", re.I), "asn": "AS39351", "org": "Bulletproof Hosting Cluster", "country": "RU", "type": "TOR_VPN_PROXY"},
    ]

    @classmethod
    def classify_ip(cls, ip: str) -> Dict[str, Any]:
        """Classify an IP address by infrastructure type, ASN, organization, and country."""
        # 1. Check local/private/loopback addresses
        try:
            ip_obj = ipaddress.ip_address(ip)
            if ip_obj.is_loopback or ip_obj.is_private or ip_obj.is_link_local:
                return {
                    "ip": ip,
                    "infrastructure_type": "LOCAL_NETWORK",
                    "asn": "AS-PRIVATE",
                    "organization": "Local Loopback / Private Network",
                    "country_code": "LOCAL",
                    "country_name": "Internal Network",
                    "is_cloud_vps": False,
                    "is_tor_proxy": False,
                }
        except ValueError:
            pass

        # 2. Check known hosting / datacenter prefixes
        for entry in cls.DATACENTER_ASN_MAP:
            if entry["regex"].search(ip):
                return {
                    "ip": ip,
                    "infrastructure_type": entry["type"],
                    "asn": entry["asn"],
                    "organization": entry["org"],
                    "country_code": entry["country"],
                    "country_name": "Germany" if entry["country"] == "DE" else "Netherlands" if entry["country"] == "NL" else "United States",
                    "is_cloud_vps": entry["type"] == "DATACENTER_VPS",
                    "is_tor_proxy": entry["type"] == "TOR_VPN_PROXY",
                }

        # 3. Default inference: Standard Public ISP / Residential
        return {
            "ip": ip,
            "infrastructure_type": "RESIDENTIAL_ISP",
            "asn": "AS7922",
            "organization": "Public Commercial ISP",
            "country_code": "US",
            "country_name": "United States",
            "is_cloud_vps": False,
            "is_tor_proxy": False,
        }

    @classmethod
    @classmethod
    def detect_user_agent_spoofing(
        cls,
        user_agent: str,
        headers: Optional[Dict[str, str]] = None,
    ) -> Tuple[bool, Optional[str]]:
        """Detect automated crawlers attempting to disguise themselves as modern desktop browsers."""
        ua = (user_agent or "").strip()
        if not ua:
            return False, None

        ua_lower = ua.lower()

        # Direct scanner user-agents (no spoofing attempted, straightforward tools)
        if any(tool in ua_lower for tool in ["sqlmap", "nikto", "dirbuster", "acunetix", "nmap", "gobuster"]):
            return False, None

        # Script engines
        if any(tool in ua_lower for tool in ["python-requests", "curl/", "wget/", "go-http-client", "aiohttp", "urllib"]):
            return False, None

        # Native mobile clients
        h_keys = [k.lower() for k in (headers or {}).keys()]
        if any(k in h_keys for k in ("x-client-platform", "x-device-id", "x-app-version")):
            return False, None

        # Check for spoofed Chrome/Safari desktop signatures
        is_claiming_chrome = "chrome" in ua_lower and "safari" in ua_lower and "mozilla" in ua_lower
        if is_claiming_chrome and headers:
            has_sec_ch_ua = any(k in ("sec-ch-ua", "sec-fetch-mode", "sec-fetch-site") for k in h_keys)
            has_accept_lang = "accept-language" in h_keys
            if not has_sec_ch_ua and not has_accept_lang:
                return True, "Spoofed Browser Signature (Missing Sec-CH-UA / Accept-Language)"

        return False, None

    @classmethod
    def calculate_threat_score(
        cls,
        ip: str,
        is_threat: bool,
        threat_type: Optional[str] = None,
        user_agent: Optional[str] = None,
        status_code: int = 200,
        is_spoofed: bool = False,
        probe_count_24h: int = 1,
        recent_error_count: int = 0,
    ) -> int:
        """Calculate dynamic threat risk score from 0 (harmless) to 100 (critical active threat).
        
        When is_threat is False, contextual signals (VPN/proxy, cloud host, missing client hints)
        are capped at 25 points to eliminate false-positive auto-quarantines.
        """
        infra = cls.classify_ip(ip)
        ua_lower = (user_agent or "").lower()

        if is_threat:
            # Active attack detected: combine attack vector with infrastructure risk
            score = 0
            if threat_type == "SQL_INJECTION":
                score += 45
            elif threat_type == "PATH_TRAVERSAL":
                score += 35
            elif threat_type == "AUTH_BRUTE_FORCE":
                score += 35
            elif threat_type == "AUTOMATED_SCANNER":
                score += 35
            elif threat_type == "IDOR_ENUMERATION":
                score += 30
            else:
                score += 20

            # Infrastructure adversary weight
            if infra["infrastructure_type"] == "TOR_VPN_PROXY":
                score += 35
            elif infra["infrastructure_type"] == "DATACENTER_VPS":
                score += 20

            # Scanner or scripting tool factor
            if any(s in ua_lower for s in ["sqlmap", "nikto", "acunetix", "nmap", "dirbuster"]):
                score += 35
            elif any(s in ua_lower for s in ["python", "curl", "wget", "go-http"]):
                score += 15

            if is_spoofed:
                score += 20

            if status_code in (400, 401, 403):
                score += 10

            if probe_count_24h > 10:
                score += 15
            elif probe_count_24h > 3:
                score += 8

            if recent_error_count > 5:
                score += 10

            return max(0, min(100, score))

        # Non-threat requests: contextual and behavioral anomaly evaluation
        contextual_score = 0
        if infra["infrastructure_type"] == "TOR_VPN_PROXY":
            contextual_score += 15
        elif infra["infrastructure_type"] == "DATACENTER_VPS":
            contextual_score += 10

        if any(s in ua_lower for s in ["python", "curl", "wget", "go-http"]):
            contextual_score += 10
        elif not user_agent or not user_agent.strip():
            contextual_score += 10

        if is_spoofed:
            contextual_score += 10

        # Cap pure contextual signals at 25 max for clean requests
        contextual_score = min(25, contextual_score)

        # Behavioral anomalies (errors and high frequency)
        behavioral_score = 0
        if status_code in (401, 403):
            behavioral_score += 10
        elif status_code == 422:
            behavioral_score += 5

        if probe_count_24h > 10:
            behavioral_score += 8
        elif probe_count_24h > 3:
            behavioral_score += 4

        if recent_error_count > 5:
            behavioral_score += 8

        # Cap total non-threat score at 45 to protect legitimate users from auto-quarantine
        total_score = min(45, contextual_score + behavioral_score)
        return max(0, total_score)
