"""Compare the two reports from a replay of the same scripted input."""
import argparse
import json
from pathlib import Path


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('reports', type=Path, nargs=2)
    args = parser.parse_args()
    a, b = (json.loads(path.read_text(encoding='utf-8-sig')) for path in args.reports)
    for report in (a, b):
        if not (report['pass'] and report['frame'] == 480 and report['checkpoints'] == 8
                and report['rollbacks'] > 0):
            raise SystemExit('A client did not finish the requested rollback exercise')
    if a['snapshot'] != b['snapshot'] or a['confirmedHits'] != b['confirmedHits'] or not a['confirmedHits']:
        raise SystemExit('The final world or confirmed hit stream disagrees')
    print(f"480 frames, 8 matching checkpoints per seat, {a['confirmedHits']} confirmed hits per seat.")
    print(f"Rollbacks: seat 1 = {a['rollbacks']}, seat 2 = {b['rollbacks']}.")


if __name__ == '__main__':
    main()
