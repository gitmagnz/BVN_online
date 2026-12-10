"""Build the asset-free AIR demo using an installed Flex SDK and airglobal.swc."""
import argparse
import shutil
import subprocess
from pathlib import Path


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('--flex-sdk', type=Path, required=True)
    parser.add_argument('--airglobal', type=Path, required=True)
    parser.add_argument('--java', default='java')
    args = parser.parse_args()
    root = Path(__file__).resolve().parents[1]
    flex = args.flex_sdk.resolve()
    airglobal = args.airglobal.resolve()
    compiler = flex / 'lib/mxmlc.jar'
    if not compiler.is_file() or not airglobal.is_file():
        parser.error('Provide a Flex SDK with mxmlc.jar and a path to airglobal.swc')
    output = root / 'build/demo'
    output.mkdir(parents=True, exist_ok=True)
    config = output / 'flex-config.xml'
    config.write_text('<flex-config><compiler><as3>true</as3></compiler></flex-config>', encoding='utf-8')
    source = root / 'client/demo/src'
    command = [
        args.java, '-Dfile.encoding=UTF-8', '-jar', str(compiler),
        f'+flexlib={flex / "frameworks"}', f'-load-config={config}',
        f'-compiler.external-library-path={airglobal}',
        f'-compiler.source-path={source}', f'-compiler.source-path+={root / "client/core/src"}',
        '-swf-version=50', '-target-player=32.0', '-static-link-runtime-shared-libraries=true',
        '-compiler.theme=', f'-output={output / "launch.swf"}', str(source / 'BvnOnlineDemo.as'),
    ]
    subprocess.run(command, check=True)
    shutil.copyfile(root / 'client/demo/application.xml', output / 'application.xml')
    print(output / 'application.xml')


if __name__ == '__main__':
    main()
