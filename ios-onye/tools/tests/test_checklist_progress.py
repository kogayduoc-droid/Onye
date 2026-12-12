import importlib.util
from pathlib import Path
import unittest

spec = importlib.util.spec_from_file_location('onye_checklist_progress', Path(__file__).resolve().parents[1] / 'checklist_progress.py')
progress = importlib.util.module_from_spec(spec)
spec.loader.exec_module(progress)


class ChecklistProgressTests(unittest.TestCase):
    def test_counts_only_stage_tasks(self):
        text = '# C\n- [x] Outside\n## Chặng 1 — A\n- [x] One\n- [ ] Two\n## Chặng 2 — B\n- [ ] Three\n'
        self.assertEqual(progress.summarize(text), {1: (1, 2), 2: (0, 1)})

    def test_refuses_missing_empty_or_duplicate_stages(self):
        for text in ('# Empty', '## Chặng 1 — A\n', '## Chặng 1 — A\n- [x] A\n## Chặng 1 — B\n- [ ] B'):
            with self.subTest(text=text), self.assertRaises(ValueError):
                progress.summarize(text)

    def test_heading_ends_stage_scope(self):
        text = '## Chặng 1 — A\n- [x] A\n## Ghi chú\n- [x] Outside\n'
        self.assertEqual(progress.summarize(text), {1: (1, 1)})


if __name__ == '__main__':
    unittest.main()
