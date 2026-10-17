from app.services import openai_service


def test_suggest_category_matches_known_keyword():
    assert openai_service.suggest_category("Grab Malaysia") == "transport"
    assert openai_service.suggest_category("KFC Sunway") == "food"


def test_suggest_category_is_case_insensitive():
    assert openai_service.suggest_category("STARBUCKS KLCC") == "food"


def test_suggest_category_falls_back_to_others_when_unmatched():
    assert openai_service.suggest_category("Some Random Shop Pte Ltd") == "others"


def test_suggest_category_returns_a_valid_category_for_every_keyword():
    # Every value the fallback table can produce must be one of the 11
    # categories the rest of the app actually supports (NFR-11a/b) — a typo
    # here would silently produce an unrecognized categoryID downstream.
    for category in openai_service._KEYWORD_CATEGORY_MAP.values():
        assert category in openai_service.VALID_CATEGORIES


def test_history_section_empty_when_no_history():
    assert openai_service._history_section(None) == ""
    assert openai_service._history_section([]) == ""


def test_history_section_renders_user_and_assistant_turns():
    history = [
        {"role": "user", "content": "can I afford a nasi lemak?"},
        {"role": "assistant", "content": "Yes, go for it."},
    ]
    section = openai_service._history_section(history)
    assert "User: can I afford a nasi lemak?" in section
    assert "Assistant: Yes, go for it." in section
