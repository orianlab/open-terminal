import json

from open_terminal.agents.sessions import configured_agents


def test_configured_acp_agent_parses_string_command():
    agents = configured_agents(
        json.dumps(
            {
                "lean": {
                    "name": "Lean Assistant",
                    "command": "uvx lean-agent --stdio",
                }
            }
        )
    )

    assert list(agents) == ["acp-lean"]
    assert agents["acp-lean"].NAME == "Lean Assistant"
    assert agents["acp-lean"].BINARY == "uvx"
    assert agents["acp-lean"].arguments(None) == ["lean-agent", "--stdio"]


def test_configured_acp_agent_rejects_invalid_ids_and_commands():
    agents = configured_agents(
        json.dumps(
            {
                "Uppercase": {"command": "agent"},
                "missing-command": {"command": ""},
                "bad command": {"command": "agent"},
            }
        )
    )

    assert agents == {}


def test_configured_acp_agent_handles_invalid_json():
    assert configured_agents("not-json") == {}
