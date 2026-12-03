from app.core.database import expected_migration_heads, migration_heads_match


def test_current_repository_migration_heads_exist():
    assert expected_migration_heads()


def test_readiness_requires_exact_head_set():
    expected = frozenset({"head_a", "head_b"})
    assert migration_heads_match(("head_b", "head_a"), expected)
    assert not migration_heads_match(("head_a",), expected)
    assert not migration_heads_match(("head_a", "head_b", "old"), expected)
    assert not migration_heads_match((), frozenset())
