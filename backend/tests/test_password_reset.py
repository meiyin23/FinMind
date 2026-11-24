from datetime import datetime, timedelta, timezone

from app.core.password_reset import (
    CODE_LENGTH,
    REQUEST_COOLDOWN_SECONDS,
    can_request_new_code,
    generate_code,
    hash_code,
    is_expired,
)


def test_generate_code_has_expected_length():
    assert len(generate_code()) == CODE_LENGTH


def test_generate_code_is_digits_only():
    assert generate_code().isdigit()


def test_generate_code_varies_across_calls():
    codes = {generate_code() for _ in range(20)}
    assert len(codes) > 1


def test_hash_code_is_deterministic():
    assert hash_code("123456") == hash_code("123456")


def test_hash_code_differs_for_different_codes():
    assert hash_code("123456") != hash_code("654321")


def test_is_expired_false_before_expiry():
    now = datetime(2026, 6, 15, tzinfo=timezone.utc)
    expires_at = now + timedelta(minutes=1)
    assert is_expired(expires_at, now) is False


def test_is_expired_true_at_expiry():
    now = datetime(2026, 6, 15, tzinfo=timezone.utc)
    assert is_expired(now, now) is True


def test_is_expired_true_after_expiry():
    now = datetime(2026, 6, 15, tzinfo=timezone.utc)
    expires_at = now - timedelta(minutes=1)
    assert is_expired(expires_at, now) is True


def test_can_request_new_code_true_when_no_prior_request():
    now = datetime(2026, 6, 15, tzinfo=timezone.utc)
    assert can_request_new_code(None, now) is True


def test_can_request_new_code_false_within_cooldown():
    now = datetime(2026, 6, 15, tzinfo=timezone.utc)
    created_at = now - timedelta(seconds=REQUEST_COOLDOWN_SECONDS - 1)
    assert can_request_new_code(created_at, now) is False


def test_can_request_new_code_true_after_cooldown():
    now = datetime(2026, 6, 15, tzinfo=timezone.utc)
    created_at = now - timedelta(seconds=REQUEST_COOLDOWN_SECONDS)
    assert can_request_new_code(created_at, now) is True
