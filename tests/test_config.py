from open_terminal.config import load_config


def test_explicit_config_overrides_system_config(tmp_path, monkeypatch):
    system_config = tmp_path / "system.toml"
    user_config = tmp_path / "user.toml"
    system_config.write_text('api_key = "system-key"\nterm = "system-term"\n')
    user_config.write_text('api_key = "user-key"\n')

    monkeypatch.setattr("open_terminal.config._SYSTEM_CONFIG_PATH", system_config)

    loaded = load_config(str(user_config))

    assert loaded == {"api_key": "user-key", "term": "system-term"}


def test_isolated_config_ignores_implicit_system_and_user_config(
    tmp_path, monkeypatch
):
    system_config = tmp_path / "system.toml"
    xdg_config = tmp_path / "xdg" / "open-terminal" / "config.toml"
    system_config.write_text('api_key = "system-key"\n')
    xdg_config.parent.mkdir(parents=True)
    xdg_config.write_text('api_key = "user-key"\n')
    monkeypatch.setattr("open_terminal.config._SYSTEM_CONFIG_PATH", system_config)
    monkeypatch.setenv("XDG_CONFIG_HOME", str(tmp_path / "xdg"))

    assert load_config(isolated=True) == {}


def test_invalid_explicit_config_fails_with_path(tmp_path):
    invalid_config = tmp_path / "invalid.toml"
    invalid_config.write_text("api_key = [\n")

    try:
        load_config(str(invalid_config), isolated=True)
    except SystemExit as exc:
        assert str(invalid_config) in str(exc)
    else:
        raise AssertionError("invalid explicit TOML must stop startup")
