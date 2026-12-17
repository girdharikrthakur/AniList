"""LLM Client for AI Content Creation & Intelligence Studio.

Supports Local Ollama (default http://localhost:11434), Google Gemini API,
OpenAI-compatible endpoints, and a high-fidelity local template fallback generator.
"""

from __future__ import annotations

from contextvars import ContextVar, Token
import json
import logging
import os
import re
import time
from typing import Any, Dict, List, Optional
import httpx
from pydantic import BaseModel, Field
from app.services.sync.http_pool import build_ssl_context

logger = logging.getLogger("anitrack.content_studio.llm_client")

_generation_trace_var: ContextVar[Optional[Dict[str, str]]] = ContextVar("cs_gen_trace", default=None)


def begin_generation_trace() -> Token[Optional[Dict[str, str]]]:
    """Starts a per-coroutine generation trace to record whether LLM or fallback was used."""
    return _generation_trace_var.set({"mode": "llm", "provider": "unknown"})


def get_generation_trace() -> Dict[str, str]:
    """Returns the current coroutine's generation mode metadata."""
    return dict(_generation_trace_var.get() or {})


def reset_generation_trace(token: Token[Optional[Dict[str, str]]]) -> None:
    """Restores the prior generation trace ContextVar token."""
    _generation_trace_var.reset(token)


class LLMConfig(BaseModel):
    provider: str = Field(default="ollama", description="ollama | openai_compatible | gemini | openai | anthropic | fallback")
    endpoint: Optional[str] = Field(default=None, description="Custom API endpoint or base URL")
    api_key: Optional[str] = Field(default=None, description="API key if required")
    model: str = Field(default="", description="Selected model identifier discovered from provider API")
    temperature: float = Field(default=0.7, ge=0.0, le=2.0)
    max_tokens: int = Field(default=4096, ge=128, le=32768)
    timeout_seconds: float = Field(default=30.0, ge=2.0, le=180.0)


def extract_json(raw_text: str) -> Any:
    """Safely extracts JSON from an LLM response string."""
    if not raw_text or not raw_text.strip():
        raise ValueError("Empty response text from LLM")

    text = raw_text.strip()

    # 1. Direct parse attempt
    try:
        return json.loads(text)
    except Exception:
        pass

    # 2. Extract from markdown code fences ```json ... ``` or ``` ... ```
    fence_pattern = re.compile(r"```(?:json)?\s*([\s\S]*?)\s*```", re.IGNORECASE)
    matches = fence_pattern.findall(text)
    for match in matches:
        cleaned = match.strip()
        try:
            return json.loads(cleaned)
        except Exception:
            pass

    # 3. Locate balanced JSON object { ... } or array [ ... ]
    start_bracket = text.find("[")
    start_brace = text.find("{")

    if start_brace != -1 and (start_bracket == -1 or start_brace < start_bracket):
        end_brace = text.rfind("}")
        if end_brace != -1 and end_brace > start_brace:
            candidate = text[start_brace : end_brace + 1]
            try:
                return json.loads(candidate)
            except Exception:
                # Attempt minor sanitization (remove trailing commas)
                sanitized = re.sub(r",\s*([}\]])", r"\1", candidate)
                try:
                    return json.loads(sanitized)
                except Exception:
                    pass

    if start_bracket != -1:
        end_bracket = text.rfind("]")
        if end_bracket != -1 and end_bracket > start_bracket:
            candidate = text[start_bracket : end_bracket + 1]
            try:
                return json.loads(candidate)
            except Exception:
                sanitized = re.sub(r",\s*([}\]])", r"\1", candidate)
                try:
                    return json.loads(sanitized)
                except Exception:
                    pass

    raise ValueError(f"Could not parse valid JSON from LLM response: {raw_text[:200]}...")


def _parse_json_response(resp: httpx.Response, provider_label: str) -> Any:
    """Safely parse JSON from a probe response, rejecting empty 204/non-JSON bodies clearly."""
    status_code = getattr(resp, "status_code", 200)
    raw = getattr(resp, "text", None)
    if status_code == 204 or (isinstance(raw, str) and not raw.strip()):
        raise ValueError(
            f"{provider_label} endpoint returned HTTP {status_code} with an empty response body."
        )
    try:
        return resp.json()
    except ValueError as exc:
        raise ValueError(
            f"{provider_label} endpoint returned invalid non-JSON response (HTTP {status_code})."
        ) from exc


class LLMClient:
    """Client for generating content using Ollama, Gemini, OpenAI, or Template Fallbacks."""

    def __init__(self, config: Optional[LLMConfig] = None):
        if config is None:
            # Auto-detect from environment
            provider = os.getenv("CONTENT_STUDIO_LLM_PROVIDER", "ollama").lower()
            endpoint = os.getenv("CONTENT_STUDIO_LLM_ENDPOINT")
            api_key = os.getenv("CONTENT_STUDIO_LLM_API_KEY") or os.getenv("GEMINI_API_KEY") or os.getenv("OPENAI_API_KEY") or os.getenv("ANTHROPIC_API_KEY")
            model = os.getenv("CONTENT_STUDIO_LLM_MODEL", "")
            self.config = LLMConfig(
                provider=provider,
                endpoint=endpoint,
                api_key=api_key,
                model=model,
            )
        else:
            self.config = config

    def configure(
        self,
        provider: Optional[str] = None,
        endpoint: Optional[str] = None,
        api_key: Optional[str] = None,
        model: Optional[str] = None,
        temperature: Optional[float] = None,
        max_tokens: Optional[int] = None,
    ) -> None:
        """Updates active LLM provider configuration at runtime."""
        if provider is not None and provider.strip():
            self.config.provider = provider.strip().lower()
        if endpoint is not None:
            self.config.endpoint = endpoint.strip() or None
        if api_key is not None:
            self.config.api_key = api_key.strip() or None
        if model is not None:
            self.config.model = model.strip()
        if temperature is not None:
            self.config.temperature = max(0.0, min(2.0, float(temperature)))
        if max_tokens is not None:
            self.config.max_tokens = max(128, min(32768, int(max_tokens)))

    async def test_connection(self, override_config: Optional[LLMConfig] = None) -> Dict[str, Any]:
        """Tests connectivity and model discovery against any supported local or cloud LLM API."""
        cfg = override_config or self.config
        provider = (cfg.provider or "ollama").lower()
        t0 = time.perf_counter()

        try:
            async with httpx.AsyncClient(
                timeout=8.0, follow_redirects=False, verify=build_ssl_context()
            ) as client:
                if provider == "ollama":
                    base_url = (cfg.endpoint or "http://localhost:11434").rstrip("/")
                    resp = await client.get(f"{base_url}/api/tags")
                    resp.raise_for_status()
                    payload = _parse_json_response(resp, "Ollama")
                    raw_models = payload.get("models", []) if isinstance(payload, dict) else []
                    models = [m.get("name") for m in raw_models if isinstance(m, dict) and m.get("name")]
                    latency_ms = int((time.perf_counter() - t0) * 1000)
                    return {
                        "success": True,
                        "provider": provider,
                        "endpoint": base_url,
                        "model": cfg.model,
                        "latency_ms": latency_ms,
                        "models_available": models,
                        "message": f"Connected to Ollama ({len(models)} local models available).",
                        "error_detail": None,
                    }

                if provider in {"openai", "openai_compatible"}:
                    default_ep = "http://localhost:1234/v1" if provider == "openai_compatible" else "https://api.openai.com/v1"
                    base_url = (cfg.endpoint or default_ep).rstrip("/")
                    if provider == "openai" and not cfg.api_key and base_url == "https://api.openai.com/v1":
                        return {
                            "success": False,
                            "provider": provider,
                            "endpoint": base_url,
                            "model": cfg.model,
                            "latency_ms": 0,
                            "models_available": [],
                            "message": "API key is required for official OpenAI API.",
                            "error_detail": "Missing API key",
                        }
                    headers: Dict[str, str] = {}
                    if cfg.api_key:
                        headers["Authorization"] = f"Bearer {cfg.api_key}"
                    resp = await client.get(f"{base_url}/models", headers=headers)
                    resp.raise_for_status()
                    payload = _parse_json_response(resp, "OpenAI-compatible API")
                    raw_models = payload.get("data", []) if isinstance(payload, dict) else []
                    models = [m.get("id") for m in raw_models if isinstance(m, dict) and m.get("id")][:50]
                    latency_ms = int((time.perf_counter() - t0) * 1000)
                    return {
                        "success": True,
                        "provider": provider,
                        "endpoint": base_url,
                        "model": cfg.model,
                        "latency_ms": latency_ms,
                        "models_available": models,
                        "message": f"Connected to OpenAI-compatible API ({len(models)} models discovered).",
                        "error_detail": None,
                    }

                if provider == "gemini":
                    base_url = (cfg.endpoint or "https://generativelanguage.googleapis.com").rstrip("/")
                    if not cfg.api_key:
                        return {
                            "success": False,
                            "provider": provider,
                            "endpoint": base_url,
                            "model": cfg.model,
                            "latency_ms": 0,
                            "models_available": [],
                            "message": "Gemini API key is required.",
                            "error_detail": "Missing API key",
                        }
                    resp = await client.get(f"{base_url}/v1beta/models?key={cfg.api_key}")
                    resp.raise_for_status()
                    payload = _parse_json_response(resp, "Gemini API")
                    raw_models = payload.get("models", []) if isinstance(payload, dict) else []
                    models = [
                        str(m.get("name", "")).replace("models/", "")
                        for m in raw_models
                        if isinstance(m, dict)
                        and m.get("name")
                        and (
                            not m.get("supportedGenerationMethods")
                            or "generateContent" in m.get("supportedGenerationMethods", [])
                        )
                    ][:100]
                    latency_ms = int((time.perf_counter() - t0) * 1000)
                    return {
                        "success": True,
                        "provider": provider,
                        "endpoint": base_url,
                        "model": cfg.model,
                        "latency_ms": latency_ms,
                        "models_available": models,
                        "message": f"Connected to Google Gemini API ({len(models)} models available).",
                        "error_detail": None,
                    }

                if provider == "anthropic":
                    base_url = (cfg.endpoint or "https://api.anthropic.com").rstrip("/")
                    if not cfg.api_key:
                        return {
                            "success": False,
                            "provider": provider,
                            "endpoint": base_url,
                            "model": cfg.model,
                            "latency_ms": 0,
                            "models_available": [],
                            "message": "Anthropic API key is required.",
                            "error_detail": "Missing API key",
                        }
                    resp = await client.get(
                        f"{base_url}/v1/models",
                        headers={
                            "x-api-key": cfg.api_key,
                            "anthropic-version": "2023-06-01",
                        },
                    )
                    resp.raise_for_status()
                    payload = _parse_json_response(resp, "Anthropic API")
                    raw_models = payload.get("data", []) if isinstance(payload, dict) else []
                    models = [m.get("id") for m in raw_models if isinstance(m, dict) and m.get("id")][:50]
                    latency_ms = int((time.perf_counter() - t0) * 1000)
                    return {
                        "success": True,
                        "provider": provider,
                        "endpoint": base_url,
                        "model": cfg.model,
                        "latency_ms": latency_ms,
                        "models_available": models,
                        "message": f"Connected to Anthropic Claude API ({len(models)} models available).",
                        "error_detail": None,
                    }

                return {
                    "success": True,
                    "provider": provider,
                    "endpoint": cfg.endpoint,
                    "model": "deterministic-engine",
                    "latency_ms": 0,
                    "models_available": [],
                    "message": "Deterministic template fallback engine active.",
                    "error_detail": None,
                }
        except Exception as exc:
            latency_ms = int((time.perf_counter() - t0) * 1000)
            scrubbed = re.sub(r"([?&](?:key|api_key)=)[^&\s'\"]+", r"\1REDACTED", str(exc))
            return {
                "success": False,
                "provider": provider,
                "endpoint": cfg.endpoint,
                "model": cfg.model,
                "latency_ms": latency_ms,
                "models_available": [],
                "message": f"Connection failed for {provider}: {scrubbed}",
                "error_detail": scrubbed,
            }

    async def check_health(self) -> Dict[str, Any]:
        """Verifies connectivity to the configured provider."""
        provider = self.config.provider.lower()
        endpoint = self.config.endpoint

        if provider == "ollama":
            url = endpoint or "http://localhost:11434"
            try:
                async with httpx.AsyncClient(timeout=3.0, verify=build_ssl_context()) as client:
                    resp = await client.get(f"{url.rstrip('/')}/api/tags")
                    raw = getattr(resp, "text", None)
                    if resp.status_code == 200 and (raw is None or (isinstance(raw, str) and raw.strip())):
                        payload = _parse_json_response(resp, "Ollama")
                        models = payload.get("models", []) if isinstance(payload, dict) else []
                        return {
                            "status": "online",
                            "provider": "ollama",
                            "endpoint": url,
                            "models_available": [m.get("name") for m in models if isinstance(m, dict)],
                        }
                    return {
                        "status": "offline",
                        "provider": "ollama",
                        "endpoint": url,
                        "error": f"Unexpected HTTP {resp.status_code} response from Ollama.",
                        "fallback_active": True,
                    }
            except Exception as e:
                return {
                    "status": "offline",
                    "provider": "ollama",
                    "endpoint": url,
                    "error": str(e),
                    "fallback_active": True,
                }

        elif provider == "gemini":
            has_key = bool(self.config.api_key)
            return {
                "status": "configured" if has_key else "missing_key",
                "provider": "gemini",
                "endpoint": endpoint or "https://generativelanguage.googleapis.com",
                "model": self.config.model,
                "fallback_active": not has_key,
            }

        elif provider == "anthropic":
            has_key = bool(self.config.api_key)
            return {
                "status": "configured" if has_key else "missing_key",
                "provider": "anthropic",
                "endpoint": endpoint or "https://api.anthropic.com",
                "model": self.config.model,
                "fallback_active": not has_key,
            }

        elif provider in {"openai", "openai_compatible"}:
            has_key = bool(self.config.api_key)
            is_local_compat = provider == "openai_compatible"
            return {
                "status": "configured" if (has_key or is_local_compat) else "missing_key",
                "provider": provider,
                "endpoint": endpoint or ("http://localhost:1234/v1" if is_local_compat else "https://api.openai.com/v1"),
                "model": self.config.model,
                "fallback_active": not (has_key or is_local_compat),
            }

        return {
            "status": "ready",
            "provider": "fallback",
            "model": "deterministic-engine",
            "fallback_active": True,
        }

    async def generate(
        self,
        prompt: str,
        system_instruction: Optional[str] = None,
        json_mode: bool = False,
        temperature: Optional[float] = None,
    ) -> str:
        """Dispatches generation request to active provider or falls back gracefully."""
        temp = temperature if temperature is not None else self.config.temperature
        provider = self.config.provider.lower()
        trace = _generation_trace_var.get()

        def _mark(mode: str) -> None:
            if trace is not None:
                trace["mode"] = mode
                trace["provider"] = provider

        if provider == "ollama":
            try:
                out = await self._generate_ollama(prompt, system_instruction, json_mode, temp)
                _mark("llm")
                return out
            except Exception as e:
                logger.warning(f"Ollama generation failed ({e}), falling back to deterministic template engine.")
                _mark("fallback")
                return self._generate_fallback(prompt, json_mode)

        elif provider == "gemini":
            if not self.config.api_key:
                logger.info("Gemini API key not configured, falling back to deterministic template engine.")
                _mark("fallback")
                return self._generate_fallback(prompt, json_mode)
            try:
                out = await self._generate_gemini(prompt, system_instruction, json_mode, temp)
                _mark("llm")
                return out
            except Exception as e:
                logger.warning(f"Gemini generation failed ({e}), falling back to deterministic template engine.")
                _mark("fallback")
                return self._generate_fallback(prompt, json_mode)

        elif provider in {"openai", "openai_compatible"}:
            default_ep = "http://localhost:1234/v1" if provider == "openai_compatible" else "https://api.openai.com/v1"
            eff_ep = (self.config.endpoint or default_ep).rstrip("/")
            if provider == "openai" and not self.config.api_key and eff_ep == "https://api.openai.com/v1":
                logger.info("OpenAI API key not configured, falling back to deterministic template engine.")
                _mark("fallback")
                return self._generate_fallback(prompt, json_mode)
            try:
                out = await self._generate_openai(prompt, system_instruction, json_mode, temp)
                _mark("llm")
                return out
            except Exception as e:
                logger.warning(f"{provider} generation failed ({e}), falling back to deterministic template engine.")
                _mark("fallback")
                return self._generate_fallback(prompt, json_mode)

        elif provider == "anthropic":
            if not self.config.api_key:
                logger.info("Anthropic API key not configured, falling back to deterministic template engine.")
                _mark("fallback")
                return self._generate_fallback(prompt, json_mode)
            try:
                out = await self._generate_anthropic(prompt, system_instruction, json_mode, temp)
                _mark("llm")
                return out
            except Exception as e:
                logger.warning(f"Anthropic generation failed ({e}), falling back to deterministic template engine.")
                _mark("fallback")
                return self._generate_fallback(prompt, json_mode)

        _mark("fallback")
        return self._generate_fallback(prompt, json_mode)

    async def generate_json(
        self,
        prompt: str,
        system_instruction: Optional[str] = None,
        temperature: Optional[float] = None,
    ) -> Any:
        """Generates and parses structured JSON output."""
        augmented_prompt = prompt
        if "json" not in prompt.lower():
            augmented_prompt += "\n\nRespond ONLY with a valid, clean JSON object matching the requested schema."

        raw = await self.generate(
            prompt=augmented_prompt,
            system_instruction=system_instruction,
            json_mode=True,
            temperature=temperature,
        )
        return extract_json(raw)

    async def _resolve_model(self) -> str:
        """Returns configured model or dynamically discovers the first live model from the provider."""
        if self.config.model and self.config.model.strip():
            return self.config.model.strip()
        probe = await self.test_connection(self.config)
        models = probe.get("models_available") or []
        if models:
            return str(models[0])
        raise ValueError(f"No model selected or discovered for provider '{self.config.provider}'")

    async def _generate_ollama(
        self,
        prompt: str,
        system_instruction: Optional[str],
        json_mode: bool,
        temperature: float,
    ) -> str:
        base_url = (self.config.endpoint or "http://localhost:11434").rstrip("/")
        model = await self._resolve_model()
        payload: Dict[str, Any] = {
            "model": model,
            "prompt": prompt,
            "stream": False,
            "options": {
                "temperature": temperature,
                "num_predict": self.config.max_tokens,
            },
        }
        if system_instruction:
            payload["system"] = system_instruction
        if json_mode:
            payload["format"] = "json"

        async with httpx.AsyncClient(
            timeout=self.config.timeout_seconds, verify=build_ssl_context()
        ) as client:
            resp = await client.post(f"{base_url}/api/generate", json=payload)
            resp.raise_for_status()
            data = resp.json()
            return data.get("response", "").strip()

    async def _generate_gemini(
        self,
        prompt: str,
        system_instruction: Optional[str],
        json_mode: bool,
        temperature: float,
    ) -> str:
        base_url = self.config.endpoint or "https://generativelanguage.googleapis.com"
        model = await self._resolve_model()
        api_key = self.config.api_key or ""
        url = f"{base_url.rstrip('/')}/v1beta/models/{model}:generateContent?key={api_key}"

        contents: List[Dict[str, Any]] = []
        if system_instruction:
            contents.append({
                "role": "user",
                "parts": [{"text": f"[System Instruction]: {system_instruction}"}],
            })
            contents.append({
                "role": "model",
                "parts": [{"text": "Understood. I will strictly follow all system constraints."}],
            })
        contents.append({
            "role": "user",
            "parts": [{"text": prompt}],
        })

        generation_config: Dict[str, Any] = {
            "temperature": temperature,
            "maxOutputTokens": self.config.max_tokens,
        }
        if json_mode:
            generation_config["responseMimeType"] = "application/json"

        payload = {
            "contents": contents,
            "generationConfig": generation_config,
        }

        async with httpx.AsyncClient(
            timeout=self.config.timeout_seconds, verify=build_ssl_context()
        ) as client:
            resp = await client.post(url, json=payload)
            resp.raise_for_status()
            data = resp.json()
            candidates = data.get("candidates", [])
            if candidates:
                parts = candidates[0].get("content", {}).get("parts", [])
                if parts:
                    return parts[0].get("text", "").strip()
            return ""

    async def _generate_openai(
        self,
        prompt: str,
        system_instruction: Optional[str],
        json_mode: bool,
        temperature: float,
    ) -> str:
        default_ep = "http://localhost:1234/v1" if self.config.provider == "openai_compatible" else "https://api.openai.com/v1"
        base_url = (self.config.endpoint or default_ep).rstrip("/")
        model = await self._resolve_model()
        headers: Dict[str, str] = {"Content-Type": "application/json"}
        if self.config.api_key:
            headers["Authorization"] = f"Bearer {self.config.api_key}"
        messages: List[Dict[str, str]] = []
        if system_instruction:
            messages.append({"role": "system", "content": system_instruction})
        messages.append({"role": "user", "content": prompt})

        payload: Dict[str, Any] = {
            "model": model,
            "messages": messages,
            "temperature": temperature,
            "max_tokens": self.config.max_tokens,
        }
        if json_mode:
            payload["response_format"] = {"type": "json_object"}

        async with httpx.AsyncClient(
            timeout=self.config.timeout_seconds, verify=build_ssl_context()
        ) as client:
            resp = await client.post(f"{base_url}/chat/completions", headers=headers, json=payload)
            if resp.status_code in {400, 422} and "response_format" in payload:
                payload.pop("response_format", None)
                resp = await client.post(f"{base_url}/chat/completions", headers=headers, json=payload)
            resp.raise_for_status()
            data = resp.json()
            choices = data.get("choices", [])
            if choices:
                return choices[0].get("message", {}).get("content", "").strip()
            return ""

    async def _generate_anthropic(
        self,
        prompt: str,
        system_instruction: Optional[str],
        json_mode: bool,
        temperature: float,
    ) -> str:
        base_url = (self.config.endpoint or "https://api.anthropic.com").rstrip("/")
        model = await self._resolve_model()
        headers = {
            "x-api-key": self.config.api_key or "",
            "anthropic-version": "2023-06-01",
            "Content-Type": "application/json",
        }
        sys_text = system_instruction or ""
        if json_mode:
            sys_text = (sys_text + "\nRespond ONLY with valid JSON.").strip()

        payload: Dict[str, Any] = {
            "model": model,
            "max_tokens": self.config.max_tokens,
            "temperature": temperature,
            "messages": [{"role": "user", "content": prompt}],
        }
        if sys_text:
            payload["system"] = sys_text

        async with httpx.AsyncClient(
            timeout=self.config.timeout_seconds, verify=build_ssl_context()
        ) as client:
            resp = await client.post(f"{base_url}/v1/messages", headers=headers, json=payload)
            resp.raise_for_status()
            data = resp.json()
            content_blocks = data.get("content", [])
            text_parts = [
                block.get("text", "")
                for block in content_blocks
                if isinstance(block, dict) and block.get("type") == "text"
            ]
            return "".join(text_parts).strip()

    def _generate_fallback(self, prompt: str, json_mode: bool) -> str:
        """Deterministic high-quality fallback generator when external LLM is offline or unconfigured."""
        if not json_mode:
            return f"Generated analytical content for: {prompt[:120]}"

        # Parse key hints from prompt
        lower = prompt.lower()
        if "title" in lower:
            topic_match = re.search(r"topic[:\s]+([^\n,\.]+)", prompt, re.IGNORECASE)
            topic = topic_match.group(1).strip() if topic_match else "Anime Highlights"
            return json.dumps({
                "titles": [
                    {"style": "Curiosity", "title": f"The Dark Truth Behind {topic} That Nobody Talks About"},
                    {"style": "Educational", "title": f"How {topic} Actually Works: The Complete Lore Breakdown"},
                    {"style": "Search-intent", "title": f"{topic} Release Date, Powers & Everything Confirmed So Far"},
                    {"style": "Comparison", "title": f"{topic} vs Top Tier: Who Actually Wins in a Real Battle?"},
                    {"style": "Ranking", "title": f"Top 10 Most Powerful Moments in {topic} Ranked"},
                    {"style": "Question", "title": f"Can Anyone in the Series Actually Counter {topic}?"},
                    {"style": "Storytelling", "title": f"The Tragic Fall and Secret Awakening of {topic}"},
                    {"style": "News", "title": f"Confirmed: Major {topic} Update Drops Ahead of Schedule"},
                    {"style": "Emotional", "title": f"The One Heartbreaking Detail About {topic} You Never Noticed"},
                ]
            })

        if "youtube" in lower and "shorts" not in lower:
            return json.dumps({
                "title": "The Complete Analysis & Hidden Lore Breakdown",
                "hook": "What if the biggest secret in this season was hidden in plain sight since episode 1?",
                "outline": [
                    "Introduction & The Core Mystery",
                    "Deep Dive into Manga Clues vs Anime Adaptations",
                    "Character Dynamics and Tactical Breakdown",
                    "Predictions for the Upcoming Climax",
                    "Community Verdict & Final Takeaways",
                ],
                "full_script": (
                    "[INTRO]\n"
                    "What if the biggest secret in this season was hidden in plain sight since episode 1?\n"
                    "Today we're dissecting every single clue, narrative foreshadowing, and studio detail that fans missed.\n\n"
                    "[ACT 1: THE CORE CONFLICT]\n"
                    "To understand the stakes, we have to look back at the original setup. Notice how the lighting shifts "
                    "every time the protagonist questions their allegiance. This wasn't an artistic whim—it directly mirrors "
                    "the source material's visual motifs.\n\n"
                    "[ACT 2: MANGA VS ANIME DETAILS]\n"
                    "In chapter 42, the creator included a subtle background panel that the anime adaptation expanded into "
                    "a full 3-minute confrontation. Let's compare the tactical decisions side by side.\n\n"
                    "[OUTRO & CTA]\n"
                    "Do you think this theory holds up? Drop your predictions below, and subscribe for weekly anime deep dives."
                ),
                "chapters": [
                    {"time": "00:00", "title": "The Hidden Secret"},
                    {"time": "01:45", "title": "Manga Foreshadowing Explained"},
                    {"time": "05:10", "title": "Tactical Breakdown"},
                    {"time": "08:30", "title": "What Happens Next?"},
                ],
                "description": "Comprehensive anime breakdown analyzing the latest revelations, hidden details, and upcoming arcs.",
                "thumbnail_concept": "High contrast split-screen showing the protagonist's eyes with chromatic aberration and bold yellow text: 'THEY LIED TO US'.",
                "tags": ["anime", "analysis", "lore", "theory", "breakdown", "otaku"],
                "cta": "Subscribe for deeper anime analysis and join our community debate in the comments!",
            })

        if "shorts" in lower or "reels" in lower or "tiktok" in lower:
            return json.dumps({
                "title": "3 Insane Facts You Missed!",
                "hook": "You 100% missed this detail in episode 5!",
                "duration_seconds": 45,
                "scene_breakdown": [
                    {
                        "time_range": "0:00 - 0:05",
                        "visual": "Fast zoom onto the protagonist's talisman with glowing outline",
                        "voiceover": "You 100% missed this detail in episode 5!",
                        "on_screen_text": "WAIT FOR IT...",
                    },
                    {
                        "time_range": "0:05 - 0:25",
                        "visual": "Side-by-side comparison with the manga volume 3 color spread",
                        "voiceover": "Notice the kanji inscribed on the blade? It translates directly to the ancient prophecy revealed 50 chapters later.",
                        "on_screen_text": "HIDDEN PROPHECY REVEALED",
                    },
                    {
                        "time_range": "0:25 - 0:40",
                        "visual": "Dramatic slow-motion frame of the confrontation",
                        "voiceover": "The studio even re-timed the soundtrack beat to hit the exact moment the seal breaks.",
                        "on_screen_text": "STUDIO FORESHADOWING",
                    },
                    {
                        "time_range": "0:40 - 0:45",
                        "visual": "Channel watermark and follow animation",
                        "voiceover": "Did you catch this? Follow for more anime secrets!",
                        "on_screen_text": "DROP A FOLLOW",
                    },
                ],
                "sound_cue": "Fast-tempo phk bass phonk with sharp transition riser at 0:05",
                "hashtags": ["#anime", "#animereels", "#animetiktok", "#animefacts", "#foryou"],
            })

        if "carousel" in lower or "instagram" in lower:
            return json.dumps({
                "title": "5 Hidden Details You Missed",
                "hook_slide": {
                    "headline": "Did You Catch These 5 Secrets?",
                    "subheadline": "Swipe to see the foreshadowing most fans completely missed ->",
                    "design_notes": "Dark gradient background, centered high-res character silhouette, bold white display font with amber accent.",
                },
                "slides": [
                    {
                        "slide_number": 1,
                        "title": "The Ancient Inscription",
                        "body": "The symbols on the protagonist's sword aren't gibberish—they foreshadow the true villain's identity.",
                        "swipe_cue": "Swipe for secret #2 ->",
                    },
                    {
                        "slide_number": 2,
                        "title": "Color Palette Symbolism",
                        "body": "Every scene set in the past uses desaturated cyan, signaling an unreliable narrator.",
                        "swipe_cue": "Next clue is wild ->",
                    },
                    {
                        "slide_number": 3,
                        "title": "The Manga Contrast",
                        "body": "In the manga, this dialogue happened alone. The anime added witnesses to increase tension.",
                        "swipe_cue": "Swipe to see the finale clue ->",
                    },
                    {
                        "slide_number": 4,
                        "title": "Audio Easter Egg",
                        "body": "The background audio plays the main theme reversed right before the betrayal.",
                        "swipe_cue": "Save this post for later ->",
                    },
                ],
                "caption": "Which of these details blew your mind the most? Drop your thoughts below and save this post so you don't lose it!\n\n#anime #anitrack #animecommunity #mangalove",
            })

        # Generic default JSON response
        return json.dumps({
            "status": "success",
            "topic": "Anime Insights",
            "summary": "Generated analytical breakdown for the provided topic.",
            "points": [
                "Fact-checked canonical lore vs anime original scenes",
                "High audience retention hooks crafted for target platforms",
                "Actionable talking points and community engagement prompts",
            ],
        })


# Default shared singleton instance
default_llm_client = LLMClient()
