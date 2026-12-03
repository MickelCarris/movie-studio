"""Tests for the make_film action and related helpers."""

import unittest
from backend.brain import (
    ACTIONS,
    ActionName,
    BrainAction,
    BrainContext,
    validate_action,
)


class TestMakeFilmAction(unittest.TestCase):
    """make_film is in the action vocabulary and passes validation."""

    def _context(self) -> BrainContext:
        return BrainContext()

    def test_make_film_in_actions_dict(self):
        self.assertIn("make_film", ACTIONS)

    def test_make_film_in_action_name_literal(self):
        # ActionName is a Literal; check the __args__ on its annotation
        import typing
        args = typing.get_args(ActionName)
        self.assertIn("make_film", args)

    def test_make_film_validates_no_args(self):
        action = BrainAction(action="make_film")  # type: ignore[arg-type]
        result = validate_action(action, self._context())
        # Should come back unchanged (not a clarify)
        self.assertEqual(result.action, "make_film")

    def test_make_film_validates_regardless_of_story(self):
        ctx_no_story = BrainContext(has_story=False)
        ctx_with_story = BrainContext(has_story=True)
        for ctx in (ctx_no_story, ctx_with_story):
            with self.subTest(has_story=ctx.has_story):
                action = BrainAction(action="make_film")  # type: ignore[arg-type]
                result = validate_action(action, ctx)
                self.assertEqual(result.action, "make_film")

    def test_make_film_in_system_prompt(self):
        from backend.brain import SYSTEM_PROMPT
        self.assertIn("make_film", SYSTEM_PROMPT)

    def test_make_film_examples_present(self):
        from backend.brain import EXAMPLES
        make_film_examples = [
            (text, acts)
            for text, acts in EXAMPLES
            if any(a.get("action") == "make_film" for a in acts)
        ]
        self.assertGreaterEqual(
            len(make_film_examples), 2, "Expected at least 2 make_film worked examples"
        )


if __name__ == "__main__":
    unittest.main()
