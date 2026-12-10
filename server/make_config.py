"""Create local runtime settings and two player profiles outside tracked files."""
import argparse
import json
import secrets
from pathlib import Path


def write_private(path, data):
    with path.open('x', encoding='utf-8') as output:
        json.dump(data, output, indent=2)
        output.write('\n')


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--out', type=Path, default=Path('local/demo'))
    parser.add_argument('--host', default='127.0.0.1', help='Endpoint used by the clients')
    parser.add_argument('--port', type=int, default=39410)
    parser.add_argument('--tls', action='store_true')
    parser.add_argument('--ca', type=Path, help='Optional DER-format CA certificate for AIR')
    parser.add_argument('--scripted', action='store_true', help='Generate deterministic test inputs')
    parser.add_argument('--delay-ms', type=int, default=0, help='Extra inbound input delay for the demo')
    args = parser.parse_args()
    if not 1 <= args.port <= 65535 or not 0 <= args.delay_ms <= 150:
        parser.error('Port or delay is outside the supported range')
    if not args.tls and args.host not in ('127.0.0.1', 'localhost'):
        parser.error('A non-loopback endpoint must use TLS')
    args.out.mkdir(parents=True, exist_ok=False)
    tokens = {str(slot): secrets.token_hex(32) for slot in (1, 2)}
    room = 'demo'
    configuration = {
        'admin': secrets.token_hex(32),
        'allowRemoteShutdown': False,
        'reusableRooms': True,
        'pairTimeout': 90,
        'rooms': [{'id': room, 'tokens': tokens}],
    }
    write_private(args.out / 'relay.json', configuration)
    session = secrets.token_hex(16)
    for slot in (1, 2):
        profile = dict(room=room, slot=slot, token=tokens[str(slot)], session=session,
                       host=args.host, port=args.port, tls=args.tls, delayMs=args.delay_ms)
        if args.ca:
            profile['ca'] = str(args.ca.resolve())
        if args.scripted:
            profile['testFrames'] = 480
        write_private(args.out / f'player{slot}.json', profile)
    print('Wrote relay.json, player1.json and player2.json.')


if __name__ == '__main__':
    main()
