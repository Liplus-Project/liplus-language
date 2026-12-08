from __future__ import annotations

import re
import unittest
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]

CONTRACT_PATTERNS = {
    "adapter": {
        "built_in_agent_no_definition_file": (
            r"Li\+ ships no Codex agent definition file\. Every subagent spawns as the built-in agent: "
            r"its role\s+arrives in the spawn prompt, and its `model` and `reasoning_effort` at the spawn call\."
        ),
        "implementation_role_literal_verbatim": (
            r"Implementation-delegate spawn: the prompt carries `skills/task-subagent-prompt/SKILL\.md`\s+"
            r"Role literal: implementation delegate verbatim, as on every host\."
        ),
        "explicit_effort_context_and_no_omission": (
            r"Every subagent spawn must set `reasoning_effort` and `fork_turns` "
            r"explicitly\. Omitting either is prohibited\."
        ),
        "non_brake_model_and_context": (
            r"Normal non-brake spawn: select `model` for the work that spawn carries, or omit it "
            r'to inherit the\s+parent model, and set `fork_turns="none"`\.'
        ),
        "brake_model_context_and_prompt": (
            r"Brake evaluator spawn: set `model` explicitly under the existing "
            r'evaluator policy, set\s+`reasoning_effort="low"` independently of that model floor, '
            r'set `fork_turns="none"`,\s+and pass all evaluation material in a self-contained prompt\.'
        ),
        "implementation_selected": (
            r"Implementation-delegate spawns select `reasoning_effort` "
            r"for the work they\s+carry\. No role fixes the value "
            r"\(`skills/task-subagent-spawn/SKILL\.md` Selection criteria\)\."
        ),
        "bounded_read_only_selects": (
            r'A bounded read-only investigation selects `reasoning_effort="low"`, '
            r'`"medium"`, or `"high"`\s+for its purpose\. It does not omit the argument '
            r"to inherit the parent value\."
        ),
        "supported_value_only": (
            r"Pass only a `reasoning_effort` value supported by the model selected for that spawn\. "
            r"Do not\s+guess a fallback when the model does not expose the requested value\."
        ),
        "bounded_decimal_string": (
            r"The only positive form allowed is a decimal string such as "
            r'`fork_turns="3"`, and only when the\s+bounded dialogue segment itself '
            r"is required as evaluation material\."
        ),
        "all_prohibited": (
            r'Full-history inheritance via `fork_turns="all"` is normally prohibited\.'
        ),
        "per_spawn_not_toml": (
            r"Keep these bindings at the spawn call\. Do not add an agent definition file that sets\s+"
            r"`model_reasoning_effort`: an agent-file value overrides the resolved per-launch value\."
        ),
        "preserved_contracts": (
            r"This host-specific binding does not change the L3 context-isolation semantics, "
            r"the independent `model`\s+policy, or the evaluator model floor / N / M / P / "
            r"self-contained-prompt contracts\."
        ),
    },
}


def contract_violations(text: str, surface: str) -> list[str]:
    return [
        name
        for name, pattern in CONTRACT_PATTERNS[surface].items()
        if re.search(pattern, text) is None
    ]


class CodexSubagentContextContractTest(unittest.TestCase):
    def setUp(self) -> None:
        self.adapter = (ROOT / "adapter" / "codex" / "AGENTS.md").read_text(encoding="utf-8")

    def test_adapter_encodes_the_complete_contract(self) -> None:
        self.assertEqual(contract_violations(self.adapter, "adapter"), [])

    def test_no_codex_agent_definition_source_exists(self) -> None:
        self.assertFalse((ROOT / "adapter" / "codex" / "agents").exists())

    def test_reversed_adapter_semantics_are_rejected(self) -> None:
        mutations = {
            "omission_allowed": ("Omitting either is prohibited.", "Omitting either is allowed."),
            "all_allowed": (
                'Full-history inheritance via `fork_turns="all"` is normally prohibited.',
                'Full-history inheritance via `fork_turns="all"` is normally allowed.',
            ),
            "non_brake_model_pinned": (
                "select `model` for the work that spawn carries, or omit it to inherit the",
                "set `model` to the value this role fixes rather than choosing it, and inherit the",
            ),
            "non_brake_full_history": (
                'parent model, and set `fork_turns="none"`',
                'parent model, and set `fork_turns="all"`',
            ),
            "role_fixes_the_delegate_effort": (
                "spawns select `reasoning_effort` for the work they\n    carry. No role fixes the value",
                'spawns set `reasoning_effort="high"`. The role fixes the value',
            ),
            "brake_model_omitted": (
                "set `model` explicitly under the existing evaluator policy",
                "omit `model` under the existing evaluator policy",
            ),
            "brake_effort_omitted": (
                'set\n    `reasoning_effort="low"` independently of that model floor',
                "omit reasoning effort and inherit the parent",
            ),
            "brake_prompt_not_self_contained": (
                "pass all evaluation material in a self-contained prompt",
                "inherit evaluation material from the parent history",
            ),
            "bounded_value_not_a_decimal_string": (
                'a decimal string such as `fork_turns="3"`',
                "a numeric value such as `fork_turns=3`",
            ),
            "binding_moved_to_definition_file": (
                "Do not add an agent definition file that sets",
                "Add an agent definition file that sets",
            ),
            "role_moved_to_definition_file": (
                "Li+ ships no Codex agent definition file. Every subagent spawns as the built-in agent",
                "Li+ ships a Codex agent definition file per role. Every subagent spawns as that agent",
            ),
            "implementation_role_literal_rewritten": (
                "Role literal: implementation delegate verbatim, as on every host.",
                "a Codex-specific rewrite of the implementation delegate role.",
            ),
            "context_isolation_changed": (
                "does not change the L3 context-isolation semantics",
                "changes the L3 context-isolation semantics",
            ),
            "model_policy_changed": (
                "the independent `model`\n  policy",
                "a replacement `model`\n  policy",
            ),
            "evaluator_floor_changed": (
                "the evaluator model floor / N / M / P / self-contained-prompt contracts",
                "the evaluator model ceiling / N / M / P / self-contained-prompt contracts",
            ),
            "evaluator_dimensions_changed": (
                "the evaluator model floor / N / M / P / self-contained-prompt contracts",
                "the evaluator model floor / self-contained-prompt contracts",
            ),
        }
        for name, (original, replacement) in mutations.items():
            with self.subTest(name=name):
                mutated = self.adapter.replace(original, replacement, 1)
                self.assertNotEqual(mutated, self.adapter)
                self.assertNotEqual(contract_violations(mutated, "adapter"), [])


if __name__ == "__main__":
    unittest.main()
