"""Run one seat of the demo with an installed AIR Debug Launcher."""
import argparse
import json
import shutil
import subprocess
import tempfile
from pathlib import Path
from xml.etree import ElementTree


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--adl', required=True, type=Path)
    parser.add_argument('--profile', required=True, type=Path)
    parser.add_argument('--report', type=Path)
    args = parser.parse_args()
    root = Path(__file__).resolve().parents[1]
    build = root / 'build/demo'
    application = build / 'application.xml'
    binary = build / 'launch.swf'
    if not binary.is_file() or not application.is_file():
        parser.error('Build the demo first with tools/build_demo.py')
    slot = json.loads(args.profile.read_text(encoding='utf-8-sig')).get('slot')
    if type(slot) is not int or slot not in (1, 2):
        parser.error('The profile must specify seat 1 or 2')
    with tempfile.TemporaryDirectory(prefix=f'seat{slot}-', dir=build.parent) as temp:
        directory = Path(temp)
        shutil.copyfile(binary, directory / binary.name)
        descriptor = directory / application.name
        tree = ElementTree.parse(application)
        namespace = tree.getroot().tag.split('}')[0][1:]
        ElementTree.register_namespace('', namespace)
        app_id = tree.find(f'{{{namespace}}}id')
        app_id.text += f'.seat{slot}'
        tree.write(descriptor, encoding='utf-8', xml_declaration=True)
        command = [str(args.adl.resolve()), str(descriptor), '--', str(args.profile.resolve())]
        if args.report:
            command.append(str(args.report.resolve()))
        subprocess.run(command, check=True)


if __name__ == '__main__':
    main()
