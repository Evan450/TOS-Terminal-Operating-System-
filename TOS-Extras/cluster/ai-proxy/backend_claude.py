# SPDX-License-Identifier: GPL-3.0-or-later
# Copyright (C) 2026 Discover! Interactive
"""Claude as the operator agent's model (ai_proxy.py --backend claude).

Needs `pip install anthropic` and credentials the SDK can find
(ANTHROPIC_API_KEY, or an `ant auth login` profile). One request per turn:
the system prompt, the conversation so far, and this turn's data and
words. The answer is held to the proxy's schema with structured output
(output_config.format), so it is always one JSON object with a reply and
one verb. Server-side fallback is on: if the model declines a turn, the
API retries it on a fallback model inside the same call.
"""

from __future__ import annotations

import json

import anthropic


class ClaudeBackend:
    name = "claude"

    def __init__(self, model: str, system: str, schema: dict, build_messages,
                 client: anthropic.Anthropic | None = None, effort: str = "medium"):
        self.model = model
        self.system = system
        self.schema = schema
        self.build_messages = build_messages
        self.client = client or anthropic.Anthropic()
        # Opus 5.5 defaults to medium; said here so a change of model keeps it.
        self.effort = effort

    def answer(self, turn: dict, history: list[dict]) -> dict:
        response = self.client.beta.messages.create(
            model=self.model,
            max_tokens=16000,
            betas=["server-side-fallback-2026-07-01"],
            fallbacks="default",
            cache_control={"type": "ephemeral"},   # the conversation prefix repeats every turn
            system=self.system,
            output_config={
                "effort": self.effort,
                "format": {"type": "json_schema", "schema": self.schema},
            },
            messages=self.build_messages(turn, history),
        )
        if response.stop_reason == "refusal":
            raise RuntimeError("the model declined this turn")
        if response.stop_reason == "max_tokens":
            raise RuntimeError("the answer was cut off (max_tokens)")
        text = next((b.text for b in response.content if b.type == "text"), None)
        if text is None:
            raise RuntimeError("the answer had no text")
        return json.loads(text)
