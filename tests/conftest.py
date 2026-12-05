"""Shared, isolated settings for the API tests."""

import os


# main.py intentionally refuses to start without an API key. Keep tests isolated
# from operator credentials and disable features that would start host services.
os.environ.setdefault("OPEN_TERMINAL_API_KEY", "open-terminal-test-key")
os.environ.setdefault("OPEN_TERMINAL_ENABLE_BROWSER", "false")
os.environ.setdefault("OPEN_TERMINAL_ENABLE_DESKTOP", "false")
os.environ.setdefault("OPEN_TERMINAL_ENABLE_NOTEBOOKS", "false")
os.environ.setdefault("OPEN_TERMINAL_ENABLE_TERMINAL", "false")
os.environ.setdefault("OPEN_TERMINAL_ENABLE_SYSTEM_PROMPT", "true")
os.environ.setdefault("DISPLAY", ":99")
