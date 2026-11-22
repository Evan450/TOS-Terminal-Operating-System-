# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Discover! Interactive
"""A local model as the operator agent's model (ai_proxy.py --backend local).

For a model running in LM Studio (or anything else that serves an
OpenAI-compatible /chat/completions on this computer): no account, no cost
per turn. The answer is asked for against the proxy's JSON schema
(response_format); a model that thinks out loud first has everything before
the first "{" dropped. Plain HTTP to a local address, standard library only.
"""

from __future__ import annotations

import json
import urllib.request


class LocalBackend:
    name = "local"

    def __init__(self, base_url: str, model: str | None, system: str, schema: dict,
                 build_messages, timeout: float = 100.0, reasoning: str | None = "none"):
        self.base_url = base_url.rstrip("/")
        self.model = model or "local-model"
        self.system = system
        self.schema = schema
        self.build_messages = build_messages
        self.timeout = timeout
        # A model that thinks before answering spent 546 tokens on one turn
        # at ~6 tokens a second (Qwen3.6 in LM Studio, its GPU shared), and
        # the turn timed out with no answer written. "none" switches that off
        # (LM Studio honours reasoning_effort; chat_template_kwargs and
        # /no_think did not, measured 2026-11-22): 8 s against 57 s for a
        # one-word answer. The agent's choice is a lookup, not a puzzle.
        self.reasoning = reasoning

    def answer(self, turn: dict, history: list[dict]) -> dict:
        body = {
            "model": self.model,
            "messages": [{"role": "system", "content": self.system}]
                        + self.build_messages(turn, history),
            "response_format": {"type": "json_schema",
                                "json_schema": {"name": "answer", "strict": True, "schema": self.schema}},
            # The answer is one short JSON object; a cap makes a runaway fail
            # fast instead of holding the operator's turn until it times out.
            "max_tokens": 400,
        }
        if self.reasoning:
            body["reasoning_effort"] = self.reasoning
        req = urllib.request.Request(self.base_url + "/chat/completions",
                                     data=json.dumps(body).encode("utf-8"),
                                     headers={"Content-Type": "application/json"})
        with urllib.request.urlopen(req, timeout=self.timeout) as r:
            data = json.load(r)
        content = data["choices"][0]["message"]["content"] or ""
        start, end = content.find("{"), content.rfind("}")
        if start < 0 or end < start:
            raise RuntimeError("the model's answer had no JSON object")
        return json.loads(content[start:end + 1])
