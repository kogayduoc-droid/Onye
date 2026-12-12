#!/usr/bin/env python3
"""Đếm ô checklist; không ước lượng phần trăm hoàn thành chức năng."""
from pathlib import Path
import re
import sys


def summarize(text: str) -> dict[int, tuple[int, int]]:
    stages = {}
    current = None
    for line in text.splitlines():
        heading = re.match(r'^## Chặng (\d+)\b', line)
        if heading:
            current = int(heading.group(1))
            if current in stages:
                raise ValueError(f'Trùng số chặng {current}')
            stages[current] = [0, 0]
            continue
        if line.startswith('## '):
            current = None
        task = re.match(r'^- \[([ x])\] ', line)
        if task and current is not None:
            stages[current][1] += 1
            if task.group(1) == 'x':
                stages[current][0] += 1
    if not stages or any(total == 0 for _, total in stages.values()):
        raise ValueError('Thiếu chặng hoặc chặng không có đầu việc')
    return {stage: (done, total) for stage, (done, total) in stages.items()}


def main() -> int:
    path = Path(__file__).resolve().parents[2] / 'CHECKLIST.md'
    try:
        stages = summarize(path.read_text(encoding='utf-8'))
    except (OSError, ValueError) as exc:
        print(f'Không thể đọc checklist: {exc}', file=sys.stderr)
        return 1
    done = sum(x for x, _ in stages.values())
    total = sum(y for _, y in stages.values())
    for number, (completed, count) in stages.items():
        print(f'Chặng {number}: {completed}/{count} ({100 * completed / count:.1f}%)')
    print(f'Danh sách: {done}/{total} ({100 * done / total:.1f}%) — không phải % hoàn thành ứng dụng.')
    return 0


if __name__ == '__main__':
    sys.exit(main())
