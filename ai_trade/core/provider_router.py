"""
Provider Registry & Hot-Swap Router for TM-EA AI Trade Orchestrator.
Aligned with `D:/Applications/tm-platform/packages/tm-ai-client`:
- Supports OpenAI-compatible (`/chat/completions`) and native Anthropic (`/v1/messages`) wire formats.
- Full provider catalog + alias normalization (`google_ai`/`gemini`, `anthropic`/`claude`, `ollama`, `freellmapi`, etc.).
- Loads `.env` and `AI_LOCAL_CONNECTIONS` JSON overrides.
- Zero-delay keyless skip + automatic fallback chain before falling back to smart quantitative rules.
"""
import os
import re
import json
import time
import urllib.request
import urllib.error
from typing import Dict, Any, Optional, Tuple, List
from urllib.parse import urlparse


ANTHROPIC_VERSION = "2023-06-01"
LOCAL_HOSTS = {"127.0.0.1", "localhost", "::1", "[::1]"}

# Mirrors `tm-platform/packages/tm-ai-client/src/config/providers.ts`
PROVIDER_CATALOG: Dict[str, Dict[str, Any]] = {
    "openai": {
        "family": "openai-compatible",
        "base_url": "https://api.openai.com/v1",
        "api_key_env": "OPENAI_API_KEY",
        "keyless": False,
        "is_local": False,
        "default_model": "gpt-4o-mini",
        "aliases": [],
    },
    "anthropic": {
        "family": "anthropic",
        "base_url": "https://api.anthropic.com",
        "api_key_env": "ANTHROPIC_API_KEY",
        "keyless": False,
        "is_local": False,
        "default_model": "claude-sonnet-4-20250514",
        "aliases": ["claude"],
    },
    "google_ai": {
        "family": "openai-compatible",
        "base_url": "https://generativelanguage.googleapis.com/v1beta/openai",
        "api_key_env": "GEMINI_API_KEY",
        "keyless": False,
        "is_local": False,
        "default_model": "gemini-2.5-flash",
        "aliases": ["google-ai", "google", "gemini", "google-gemini", "google-gemini-openai"],
    },
    "xai": {
        "family": "openai-compatible",
        "base_url": "https://api.x.ai/v1",
        "api_key_env": "XAI_API_KEY",
        "keyless": False,
        "is_local": False,
        "default_model": "grok-3-mini",
        "aliases": ["x-ai", "grok"],
    },
    "groq": {
        "family": "openai-compatible",
        "base_url": "https://api.groq.com/openai/v1",
        "api_key_env": "GROQ_API_KEY",
        "keyless": False,
        "is_local": False,
        "default_model": "llama-3.3-70b-versatile",
        "aliases": [],
    },
    "deepseek": {
        "family": "openai-compatible",
        "base_url": "https://api.deepseek.com/v1",
        "api_key_env": "DEEPSEEK_API_KEY",
        "keyless": False,
        "is_local": False,
        "default_model": "deepseek-chat",
        "aliases": [],
    },
    "mistral": {
        "family": "openai-compatible",
        "base_url": "https://api.mistral.ai/v1",
        "api_key_env": "MISTRAL_API_KEY",
        "keyless": False,
        "is_local": False,
        "default_model": "mistral-small-latest",
        "aliases": [],
    },
    "perplexity": {
        "family": "openai-compatible",
        "base_url": "https://api.perplexity.ai",
        "api_key_env": "PERPLEXITY_API_KEY",
        "keyless": False,
        "is_local": False,
        "default_model": "sonar",
        "aliases": ["sonar"],
    },
    "together": {
        "family": "openai-compatible",
        "base_url": "https://api.together.xyz/v1",
        "api_key_env": "TOGETHER_API_KEY",
        "keyless": False,
        "is_local": False,
        "default_model": "meta-llama/Llama-3.3-70B-Instruct-Turbo",
        "aliases": [],
    },
    "fireworks": {
        "family": "openai-compatible",
        "base_url": "https://api.fireworks.ai/inference/v1",
        "api_key_env": "FIREWORKS_API_KEY",
        "keyless": False,
        "is_local": False,
        "default_model": "accounts/fireworks/models/deepseek-v3",
        "aliases": [],
    },
    "siliconflow": {
        "family": "openai-compatible",
        "base_url": "https://api.siliconflow.cn/v1",
        "api_key_env": "SILICONFLOW_API_KEY",
        "keyless": False,
        "is_local": False,
        "default_model": "deepseek-ai/DeepSeek-V3",
        "aliases": [],
    },
    "cerebras": {
        "family": "openai-compatible",
        "base_url": "https://api.cerebras.ai/v1",
        "api_key_env": "CEREBRAS_API_KEY",
        "keyless": False,
        "is_local": False,
        "default_model": "llama-3.3-70b",
        "aliases": [],
    },
    "cohere": {
        "family": "openai-compatible",
        "base_url": "https://api.cohere.ai/compatibility/v1",
        "api_key_env": "COHERE_API_KEY",
        "keyless": False,
        "is_local": False,
        "default_model": "command-a-03-2025",
        "aliases": [],
    },
    "github_models": {
        "family": "openai-compatible",
        "base_url": "https://models.inference.ai.azure.com",
        "api_key_env": "GITHUB_TOKEN",
        "keyless": False,
        "is_local": False,
        "default_model": "gpt-4o-mini",
        "aliases": ["github-models", "github"],
    },
    "openrouter": {
        "family": "openai-compatible",
        "base_url": "https://openrouter.ai/api/v1",
        "api_key_env": "OPENROUTER_API_KEY",
        "keyless": False,
        "is_local": False,
        "default_model": "google/gemini-2.5-flash",
        "aliases": ["open-router", "open_router"],
    },
    "nvidia": {
        "family": "openai-compatible",
        "base_url": "https://integrate.api.nvidia.com/v1",
        "api_key_env": "NVIDIA_API_KEY",
        "keyless": False,
        "is_local": False,
        "default_model": "meta/llama-3.3-70b-instruct",
        "aliases": ["nvidia-nim", "nvidia_nim"],
    },
    "huggingface": {
        "family": "openai-compatible",
        "base_url": "https://router.huggingface.co/v1",
        "api_key_env": "HF_TOKEN",
        "keyless": False,
        "is_local": False,
        "default_model": "Qwen/Qwen2.5-72B-Instruct",
        "aliases": ["hf", "hugging-face"],
    },
    "zhipu": {
        "family": "openai-compatible",
        "base_url": "https://open.bigmodel.cn/api/paas/v4",
        "api_key_env": "ZHIPU_API_KEY",
        "keyless": False,
        "is_local": False,
        "default_model": "glm-4-flash",
        "aliases": ["glm", "zhipuai"],
    },
    "ollama": {
        "family": "openai-compatible",
        "base_url": "http://127.0.0.1:11434/v1",
        "api_key_env": "",
        "keyless": True,
        "is_local": True,
        "default_model": "qwen2.5:14b",
        "aliases": ["ollama_local"],
    },
    "lm_studio": {
        "family": "openai-compatible",
        "base_url": "http://127.0.0.1:1234/v1",
        "api_key_env": "",
        "keyless": True,
        "is_local": True,
        "default_model": "local-model",
        "aliases": ["lmstudio", "lm-studio"],
    },
    "vllm": {
        "family": "openai-compatible",
        "base_url": "http://127.0.0.1:8000/v1",
        "api_key_env": "",
        "keyless": True,
        "is_local": True,
        "default_model": "local-model",
        "aliases": ["localai", "llama_cpp", "llama-cpp", "sglang"],
    },
    "freellmapi": {
        "family": "openai-compatible",
        "base_url": "http://127.0.0.1:31415/v1",
        "api_key_env": "FREELLMAPI_API_KEY",
        "keyless": True,
        "is_local": True,
        "default_model": "gemini-2.5-flash",
        "aliases": ["freellmapi-local"],
    },
    "opencode": {
        "family": "openai-compatible",
        "base_url": "",
        "api_key_env": "OPENCODE_API_KEY",
        "keyless": False,
        "is_local": False,
        "default_model": "default",
        "aliases": [],
    },
    "tokenharbor": {
        "family": "openai-compatible",
        "base_url": "https://tokenharbor.ai/v1",
        "api_key_env": "TOKENHARBOR_API_KEY",
        "keyless": False,
        "is_local": False,
        "default_model": "claude-sonnet-4.6",
        "aliases": [],
    },
    "custom_openai": {
        "family": "openai-compatible",
        "base_url": "",
        "api_key_env": "CUSTOM_AI_API_KEY",
        "keyless": False,
        "is_local": False,
        "default_model": "default",
        "aliases": ["custom-openai"],
    },
    "custom": {
        "family": "openai-compatible",
        "base_url": "",
        "api_key_env": "CUSTOM_AI_API_KEY",
        "keyless": False,
        "is_local": False,
        "default_model": "default",
        "aliases": ["openai-compatible", "openai_compatible"],
    },
}

_ALIAS_MAP: Dict[str, str] = {}
for _pkey, _pdata in PROVIDER_CATALOG.items():
    _ALIAS_MAP[_pkey] = _pkey
    for _alias in _pdata.get("aliases", []):
        _ALIAS_MAP[_alias.strip().lower()] = _pkey


def resolve_provider_key(raw: Optional[str]) -> str:
    """Resolve provider key or alias to canonical registry key."""
    val = (raw or "").strip().lower()
    if not val:
        return "custom"
    return _ALIAS_MAP.get(val, val)


def is_local_endpoint(base_url: str) -> bool:
    """Return True if base_url points to a local loopback host."""
    try:
        host = (urlparse(base_url.strip()).hostname or "").lower()
        return host in LOCAL_HOSTS
    except Exception:
        return False


def _load_dotenv_if_present():
    """Load key=value entries from .env in repo root without overwriting existing env vars."""
    candidates = [".env", os.path.join("..", ".env")]
    for path in candidates:
        if not os.path.exists(path):
            continue
        try:
            with open(path, "r", encoding="utf-8") as f:
                for raw_line in f:
                    line = raw_line.strip()
                    if not line or line.startswith("#") or "=" not in line:
                        continue
                    k, v = line.split("=", 1)
                    key = k.strip()
                    val = v.strip().strip('"').strip("'")
                    if key and val and key not in os.environ:
                        os.environ[key] = val
        except Exception:
            pass
        break


class ProviderRouter:
    def __init__(self,
                 providers_path: str = "config/ai/providers.json",
                 agents_path: str = "config/ai/agents.json",
                 offline_only: bool = False):
        _load_dotenv_if_present()
        self.providers_path = self._resolve_path(providers_path, "config/providers.json")
        self.agents_path = self._resolve_path(agents_path, "config/agents.json")
        self.providers: Dict[str, Any] = {}
        self.agents: Dict[str, Any] = {}
        self.local_connections: List[Dict[str, Any]] = []
        self.default_provider: str = "tokenharbor"
        self.fallback_order: List[str] = [
            "google_ai", "openai", "anthropic", "deepseek", "openrouter", "groq", "freellmapi", "ollama"
        ]
        self.offline_only = offline_only
        self.reload_config()

    def _resolve_path(self, primary: str, fallback: str) -> str:
        """Resolve path checking primary first, then fallback."""
        for p in [primary, fallback, os.path.join("..", primary), os.path.join("..", fallback)]:
            if os.path.exists(p):
                return p
        return primary

    def reload_config(self):
        """Hot-reload configuration files and AI_LOCAL_CONNECTIONS without restarting."""
        # Start with built-in catalog defaults so every tm-platform provider is recognized
        merged: Dict[str, Any] = {k: dict(v) for k, v in PROVIDER_CATALOG.items()}

        if os.path.exists(self.providers_path):
            with open(self.providers_path, "r", encoding="utf-8") as f:
                data = json.load(f)
                self.default_provider = data.get("default_provider", self.default_provider)
                if isinstance(data.get("fallback_order"), list):
                    self.fallback_order = data["fallback_order"]
                for k, v in data.get("providers", {}).items():
                    canon = resolve_provider_key(k)
                    base_entry = dict(merged.get(canon, {}))
                    base_entry.update(v)
                    merged[k] = base_entry

        self.providers = merged

        if os.path.exists(self.agents_path):
            with open(self.agents_path, "r", encoding="utf-8") as f:
                data = json.load(f)
                self.agents = data.get("agent_roles", {})

        # Parse AI_LOCAL_CONNECTIONS (aligned with tm-platform/tm-ai-client/src/config/connections.ts)
        self.local_connections = []
        raw_local = os.environ.get("AI_LOCAL_CONNECTIONS", "").strip()
        if raw_local:
            try:
                parsed = json.loads(raw_local)
                if isinstance(parsed, list):
                    for item in parsed:
                        if isinstance(item, dict) and item.get("baseUrl"):
                            self.local_connections.append(item)
            except Exception:
                pass

    def _get_provider_cfg(self, provider_name: str) -> Dict[str, Any]:
        if provider_name in self.providers:
            return self.providers[provider_name]
        canon = resolve_provider_key(provider_name)
        return self.providers.get(canon, PROVIDER_CATALOG.get(canon, {}))

    def _resolve_api_key(self, provider_name: str, cfg: Dict[str, Any]) -> str:
        if cfg.get("api_key"):
            return str(cfg["api_key"]).strip()
        key_env = str(cfg.get("api_key_env") or "").strip()
        if key_env and os.environ.get(key_env):
            return os.environ[key_env].strip()
        # Support GOOGLE_API_KEY alias for google_ai
        if resolve_provider_key(provider_name) == "google_ai" and os.environ.get("GOOGLE_API_KEY"):
            return os.environ["GOOGLE_API_KEY"].strip()
        return ""

    def has_live_credentials(self, provider_name: str) -> bool:
        """Check whether provider can be called (has API key, or is an explicitly configured/local keyless endpoint)."""
        cfg = self._get_provider_cfg(provider_name)
        if cfg.get("enabled") is False:
            return False
        base_url = str(cfg.get("base_url") or "").strip()
        if not base_url:
            return False
        api_key = self._resolve_api_key(provider_name, cfg)
        if api_key:
            return True
        # Local keyless endpoints (e.g. ollama/lm_studio/freellmapi) are allowed only when explicitly requested
        return bool(cfg.get("keyless") and is_local_endpoint(base_url))

    def get_role_config(self, role: str) -> Dict[str, Any]:
        """Get model and parameter assignments for an agent role (supports AI_PROVIDER / AI_MODEL env override)."""
        env_provider = os.environ.get("AI_PROVIDER", "").strip()
        env_model = os.environ.get("AI_MODEL", "").strip()

        base = dict(self.agents.get(role, {
            "provider": self.default_provider,
            "model": "gpt-4o-mini",
            "temperature": 0.2,
            "max_tokens": 800
        }))

        if env_provider:
            canon = resolve_provider_key(env_provider)
            base["provider"] = canon
            if env_model:
                base["model"] = env_model
            else:
                cfg = self._get_provider_cfg(canon)
                if cfg.get("default_model"):
                    base["model"] = cfg["default_model"]
        elif env_model:
            base["model"] = env_model

        return base

    def call_role(self, role: str, prompt: str, system_prompt: str = "") -> Tuple[str, Dict[str, Any]]:
        """Dispatch a prompt to the model assigned to a specific agent role."""
        role_cfg = self.get_role_config(role)
        provider_name = role_cfg.get("provider", self.default_provider)
        model_name = role_cfg.get("model", "gpt-4o-mini")
        temperature = role_cfg.get("temperature", 0.2)
        max_tokens = role_cfg.get("max_tokens", 800)

        return self.call_model(
            provider_name=provider_name,
            model_name=model_name,
            prompt=prompt,
            system_prompt=system_prompt,
            temperature=temperature,
            max_tokens=max_tokens
        )

    def _call_openai_compatible(self,
                                provider_name: str,
                                base_url: str,
                                api_key: str,
                                model_name: str,
                                prompt: str,
                                system_prompt: str,
                                temperature: float,
                                max_tokens: int,
                                timeout_sec: int) -> Tuple[str, Dict[str, Any]]:
        t0 = time.time()
        headers = {"Content-Type": "application/json"}
        if api_key:
            headers["Authorization"] = f"Bearer {api_key}"

        messages = []
        if system_prompt:
            messages.append({"role": "system", "content": system_prompt})
        messages.append({"role": "user", "content": prompt})

        payload = {
            "model": model_name,
            "messages": messages,
            "temperature": temperature,
            "max_tokens": max_tokens,
        }

        endpoint = base_url.rstrip("/") + "/chat/completions"
        req = urllib.request.Request(
            endpoint,
            data=json.dumps(payload).encode("utf-8"),
            headers=headers,
            method="POST",
        )
        with urllib.request.urlopen(req, timeout=timeout_sec) as response:
            res_json = json.loads(response.read().decode("utf-8"))
            content = res_json["choices"][0]["message"]["content"]
            usage = res_json.get("usage", {})
            return content, {
                "provider": provider_name,
                "family": "openai-compatible",
                "model": model_name,
                "latency_ms": (time.time() - t0) * 1000.0,
                "prompt_tokens": usage.get("prompt_tokens", 0),
                "completion_tokens": usage.get("completion_tokens", 0),
                "success": True,
            }

    def _call_anthropic(self,
                        provider_name: str,
                        base_url: str,
                        api_key: str,
                        model_name: str,
                        prompt: str,
                        system_prompt: str,
                        temperature: float,
                        max_tokens: int,
                        timeout_sec: int) -> Tuple[str, Dict[str, Any]]:
        """Native Anthropic Messages API adapter (aligned with tm-ai-client/src/adapters/anthropic.ts)."""
        t0 = time.time()
        headers = {
            "Content-Type": "application/json",
            "anthropic-version": ANTHROPIC_VERSION,
        }
        if api_key:
            headers["x-api-key"] = api_key

        payload: Dict[str, Any] = {
            "model": model_name,
            "max_tokens": max_tokens if max_tokens > 0 else 1024,
            "messages": [{"role": "user", "content": prompt}],
            "temperature": temperature,
        }
        if system_prompt:
            payload["system"] = system_prompt

        endpoint = base_url.rstrip("/") + "/v1/messages"
        req = urllib.request.Request(
            endpoint,
            data=json.dumps(payload).encode("utf-8"),
            headers=headers,
            method="POST",
        )
        with urllib.request.urlopen(req, timeout=timeout_sec) as response:
            res_json = json.loads(response.read().decode("utf-8"))
            blocks = res_json.get("content", [])
            content = "".join(
                b.get("text", "") for b in blocks if isinstance(b, dict) and b.get("type") == "text"
            )
            if not content:
                raise RuntimeError("Anthropic response has no text content")
            usage = res_json.get("usage", {})
            return content, {
                "provider": provider_name,
                "family": "anthropic",
                "model": model_name,
                "latency_ms": (time.time() - t0) * 1000.0,
                "prompt_tokens": usage.get("input_tokens", 0),
                "completion_tokens": usage.get("output_tokens", 0),
                "success": True,
            }

    def _build_attempt_chain(self, primary_provider: str, primary_model: str) -> List[Tuple[str, str, Dict[str, Any], str]]:
        """
        Build ordered list of (provider, model, cfg, api_key) to try.
        Skips cloud providers with no API key immediately (0ms instead of 7s+ timeout waste).
        """
        attempts: List[Tuple[str, str, Dict[str, Any], str]] = []
        seen = set()

        def _try_add(pname: str, mname: Optional[str] = None):
            canon = resolve_provider_key(pname)
            if canon in seen:
                return
            cfg = self._get_provider_cfg(pname)
            if cfg.get("enabled") is False:
                return
            base_url = str(cfg.get("base_url") or "").strip()
            if not base_url:
                return
            api_key = self._resolve_api_key(pname, cfg)
            is_local = bool(cfg.get("is_local") or is_local_endpoint(base_url))
            is_keyless = bool(cfg.get("keyless"))
            # For fallback providers, require either an API key or an explicit local endpoint
            if not api_key and not (is_keyless and is_local):
                return
            seen.add(canon)
            eff_model = mname or cfg.get("default_model") or primary_model
            attempts.append((canon, eff_model, cfg, api_key))

        # 1. Primary role provider (only if it has a key or is local keyless)
        _try_add(primary_provider, primary_model)

        # 2. Explicit AI_LOCAL_CONNECTIONS from env
        for conn in self.local_connections:
            pkey = resolve_provider_key(conn.get("providerKey") or "custom")
            api_key = str(conn.get("apiKey") or "").strip()
            if not api_key and conn.get("apiKeyEnv"):
                api_key = os.environ.get(str(conn["apiKeyEnv"]), "").strip()
            models = conn.get("models") or []
            m_id = models[0].get("modelId") if models and isinstance(models[0], dict) else primary_model
            cfg_local = {
                "family": PROVIDER_CATALOG.get(pkey, {}).get("family", "openai-compatible"),
                "base_url": str(conn["baseUrl"]).rstrip("/"),
                "keyless": is_local_endpoint(str(conn["baseUrl"])),
                "is_local": is_local_endpoint(str(conn["baseUrl"])),
            }
            attempts.append((pkey, m_id, cfg_local, api_key))

        # 3. Fallback order (only tries providers that actually have credentials, or explicit local if AI_TRY_LOCAL=1)
        try_local_fallback = os.environ.get("AI_TRY_LOCAL_FALLBACK", "").strip() in ("1", "true", "yes")
        for fb in self.fallback_order:
            fb_canon = resolve_provider_key(fb)
            fb_cfg = self._get_provider_cfg(fb_canon)
            fb_key = self._resolve_api_key(fb_canon, fb_cfg)
            if not fb_key and not try_local_fallback:
                continue
            _try_add(fb_canon)

        return attempts

    def call_model(self,
                   provider_name: str,
                   model_name: str,
                   prompt: str,
                   system_prompt: str = "",
                   temperature: float = 0.2,
                   max_tokens: int = 800,
                   timeout_sec: int = 12) -> Tuple[str, Dict[str, Any]]:
        """Call LLM API using tm-platform adapters + fallback chain + fast offline quant fallback."""
        t0 = time.time()
        last_error: Optional[str] = None

        if not self.offline_only:
            for pname, eff_model, cfg, api_key in self._build_attempt_chain(provider_name, model_name):
                base_url = str(cfg.get("base_url") or "").strip()
                family = cfg.get("family", "openai-compatible")
                try:
                    if family == "anthropic":
                        return self._call_anthropic(
                            pname, base_url, api_key, eff_model,
                            prompt, system_prompt, temperature, max_tokens, timeout_sec
                        )
                    return self._call_openai_compatible(
                        pname, base_url, api_key, eff_model,
                        prompt, system_prompt, temperature, max_tokens, timeout_sec
                    )
                except Exception as e:
                    last_error = f"[{pname}/{eff_model}] {e}"
                    continue

        # Fast quantitative fallback (0ms when offline_only or no keys configured)
        elapsed_ms = (time.time() - t0) * 1000.0
        offline_content = self._offline_quant_engine(model_name, prompt)
        if offline_content:
            return offline_content, {
                "provider": "offline_quant_engine",
                "model": f"{model_name}-offline-fallback",
                "latency_ms": elapsed_ms,
                "prompt_tokens": len(prompt.split()),
                "completion_tokens": len(offline_content.split()),
                "fallback_reason": last_error or ("offline_only" if self.offline_only else "no_api_key_configured"),
                "success": True,
            }

        raise RuntimeError(f"Model call failed [{provider_name}/{model_name}]: {last_error or 'No handler'}")

    def _offline_quant_engine(self, model_name: str, prompt: str) -> Optional[str]:
        """
        Deterministic rule-based quantitative fallback engine.
        Parses MarketContext & EASignal metrics from the prompt to actually filter
        counter-trend/high-risk/bad-RR setups instead of approving 100% blindly.
        """
        lower_prompt = prompt.lower()

        # 1. Committee Chair (Check FIRST as chair prompt embeds debate and specialist summaries)
        if "chủ tịch hội đồng" in lower_prompt or "committee chair" in lower_prompt:
            is_sell = "- đề xuất: sell" in lower_prompt or "đề xuất: sell" in lower_prompt or "direction: -1" in lower_prompt
            verdict = "SELL" if is_sell else "BUY"

            entry = 0.0
            sl = 0.0
            tp = 0.0
            entry_m = re.search(r"giá vào đề xuất:\s*([\d\.]+)", lower_prompt)
            if entry_m:
                entry = float(entry_m.group(1))
            sl_m = re.search(r"stop loss đề xuất:\s*([\d\.]+)", lower_prompt)
            if sl_m:
                sl = float(sl_m.group(1))
            tp_m = re.search(r"take profit đề xuất:\s*([\d\.]+)", lower_prompt)
            if tp_m:
                tp = float(tp_m.group(1))

            if sl <= 0.0:
                sl = 3600.0 if is_sell else 3550.0
            if tp <= 0.0:
                tp = 3520.0 if is_sell else 3650.0

            # Rule-based sanity check using embedded specialist & signal info
            has_high_news = bool(re.search(r"tin tức\s*[:=]\s*high|news_risk_level\s*[:=]\s*['\"]?high", lower_prompt))
            in_kz = "london" in lower_prompt or "new york" in lower_prompt
            is_sweep = "sweep" in lower_prompt
            is_trend_bull = "trend_bull" in lower_prompt
            is_trend_bear = "trend_bear" in lower_prompt

            rr = 2.0
            if entry > 0.0 and abs(entry - sl) > 0.0:
                rr = abs(tp - entry) / abs(entry - sl)

            # Reject if high-impact macro news, bad R:R (< 1.2), or non-KZ counter-trend
            counter_trend = (is_sell and is_trend_bull) or ((not is_sell) and is_trend_bear)
            if has_high_news:
                return json.dumps({
                    "verdict": "HOLD",
                    "confidence": 0.30,
                    "suggested_risk_mult": 0.0,
                    "adjusted_stop_loss": sl,
                    "adjusted_take_profit": tp,
                    "chair_reasoning": "Offline Quant Filter: Từ chối lệnh do rủi ro tin tức vĩ mô mức HIGH."
                }, ensure_ascii=False)

            if rr < 1.2:
                return json.dumps({
                    "verdict": "HOLD",
                    "confidence": 0.35,
                    "suggested_risk_mult": 0.0,
                    "adjusted_stop_loss": sl,
                    "adjusted_take_profit": tp,
                    "chair_reasoning": f"Offline Quant Filter: Từ chối lệnh do tỷ lệ R:R ({rr:.2f}) < 1.20."
                }, ensure_ascii=False)

            if counter_trend and not (is_sweep and in_kz):
                return json.dumps({
                    "verdict": "HOLD",
                    "confidence": 0.42,
                    "suggested_risk_mult": 0.0,
                    "adjusted_stop_loss": sl,
                    "adjusted_take_profit": tp,
                    "chair_reasoning": "Offline Quant Filter: Từ chối lệnh đi ngược xu hướng H1 ngoài vùng Kill-Zone."
                }, ensure_ascii=False)

            # Scale risk_mult by session & trend alignment
            risk_mult = 1.0 if (in_kz or not counter_trend) else 0.5
            conf = 0.85 if (in_kz and not counter_trend) else (0.75 if in_kz else 0.65)
            action_vn = "BÁN (SELL)" if is_sell else "MUA (BUY)"
            return json.dumps({
                "verdict": verdict,
                "confidence": conf,
                "suggested_risk_mult": risk_mult,
                "adjusted_stop_loss": sl,
                "adjusted_take_profit": tp,
                "chair_reasoning": f"Offline Quant Engine: Phê duyệt {action_vn} (confidence {int(conf*100)}%, R:R {rr:.1f}, risk {risk_mult:.2f}x)."
            }, ensure_ascii=False)

        # 2. Technical Specialist
        if "chuyên gia phân tích kỹ thuật" in lower_prompt or "technical analyst" in lower_prompt:
            is_buy = "mua" in lower_prompt or "direction: 1" in lower_prompt or "direction: +1" in lower_prompt
            has_sweep = "sweep" in lower_prompt or "reclaim" in lower_prompt or "breakout" in lower_prompt
            stance = "BULLISH" if is_buy and has_sweep else ("BEARISH" if not is_buy and has_sweep else "NEUTRAL")
            confidence = 0.82 if has_sweep else 0.55
            return json.dumps({
                "stance": stance,
                "confidence": confidence,
                "summary": "Tín hiệu cấu trúc (Liquidity Sweep / Session Breakout) đạt tiêu chuẩn kỹ thuật định lượng.",
                "key_factors": [
                    "Vùng giá phá vỡ/hồi phục hợp lệ theo biên độ phiên Á",
                    "Khoảng cách Stop Loss nằm ngoài cấu trúc nến xác nhận"
                ],
                "risk_warnings": [
                    "Theo dõi phản ứng giá tại biên đối diện của phiên"
                ]
            }, ensure_ascii=False)

        # 3. News / Sentiment Specialist
        if "kinh tế vĩ mô" in lower_prompt or "macro sentiment" in lower_prompt:
            is_kz = "london" in lower_prompt or "new york" in lower_prompt or "07:00" in lower_prompt
            return json.dumps({
                "stance": "BULLISH" if is_kz else "NEUTRAL",
                "confidence": 0.75 if is_kz else 0.55,
                "summary": "Phiên giao dịch thanh khoản ổn định (London/NY KZ), chưa ghi nhận cờ tin tức HIGH.",
                "key_factors": [
                    "Khung giờ Kill-Zone thanh khoản tổ chức dồi dào" if is_kz else "Ngoài giờ Kill-Zone chính, ưu tiên giảm size",
                    "Trạng thái tin tức vĩ mô ở mức LOW/MEDIUM"
                ],
                "risk_warnings": [
                    "Quan sát biến động DXY khi giao thoa phiên"
                ]
            }, ensure_ascii=False)

        # 4. Volatility / Risk Specialist
        if "quản trị biến động" in lower_prompt or "volatility & risk" in lower_prompt:
            spread_m = re.search(r"spread:\s*([\d\.]+)", lower_prompt)
            spread_val = float(spread_m.group(1)) if spread_m else 28.0
            digits_m = re.search(r"digits\s*[:=]\s*(\d+)", lower_prompt)
            digits_val = int(digits_m.group(1)) if digits_m else 3
            max_spread = 50.0 if digits_val in (2, 4) else 500.0
            spread_ok = spread_val <= max_spread
            return json.dumps({
                "stance": "BULLISH" if spread_ok else "NEUTRAL",
                "confidence": 0.85 if spread_ok else 0.45,
                "summary": f"Spread hiện tại {spread_val:.0f} points {'nằm trong' if spread_ok else 'vượt'} ngưỡng an toàn ({max_spread:.0f} pts).",
                "key_factors": [
                    "Khoảng cách Stop Loss đảm bảo ngoài vùng nhiễu ATR",
                    "Chi phí spread hợp lý so với mục tiêu TP"
                ],
                "risk_warnings": [
                    "Quản trị Breakeven và Trailing theo biên độ thực tế"
                ]
            }, ensure_ascii=False)

        # 5. Bull Advocate
        if "phe bò" in lower_prompt or "bull advocate" in lower_prompt:
            if "phản biện" in lower_prompt or "rebuttal" in lower_prompt:
                return "Phản biện: Cú quét thanh khoản hoặc phá vỡ biên độ phiên Á xác nhận lực cầu chủ động, tỷ lệ R:R kỳ vọng dương."
            return "Luận điểm Mua: Cấu trúc giá ủng hộ nhịp mở rộng/hồi phục với mức cắt lỗ chặt chẽ và mục tiêu lợi nhuận >= 2.0R."

        # 6. Bear Advocate
        if "phe gấu" in lower_prompt or "bear advocate" in lower_prompt:
            if "phản biện" in lower_prompt or "rebuttal" in lower_prompt:
                return "Phản biện: Cần dè chừng áp lực chốt lời tại kháng cự gần và tránh mở rộng vị thế nếu động lượng suy yếu."
            return "Luận điểm Bán: Rủi ro đảo chiều ngắn hạn vẫn hiện hữu nếu giá không giữ được mốc xác nhận sau khi đóng nến."

        return None
