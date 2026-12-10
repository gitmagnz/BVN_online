"""Audit the exact Git index before publishing it."""
import ipaddress
import re
import subprocess
from pathlib import Path, PurePosixPath


ROOT = Path(__file__).resolve().parents[1]
ALLOWED_ROOTS = {'client', 'server', 'tools', 'docs'}
ALLOWED_AT_ROOT = {'.gitattributes', '.gitignore', 'LICENSE', 'README.md'}
TEXT_SUFFIXES = {'.as', '.py', '.xml', '.md'}
FORBIDDEN = (
    ('key material', re.compile(r'-----BEGIN [^\n-]*(?:PRIVATE|ENCRYPTED) KEY-----|PuTTY-User-' r'Key-File-')),
    ('token format', re.compile(r'\b(?:gh[pousr]_[A-Za-z0-9]{20,}|github_pat_[A-Za-z0-9_]{20,}|AKIA[A-Z0-9]{16})\b')),
    ('credential literal', re.compile(r'''(?i)\b["']?(?:token|password|secret|api_key)["']?\s*[:=]\s*["'][A-Za-z0-9_+=/-]{24,}["']''')),
    ('personal workspace path', re.compile(r'(?i)[A-Z]:[/\\](?:Users|procedurebody)[/\\]|(?:[~/]|\\)\.ssh[/\\]')),
)
IPV4 = re.compile(r'(?<![\d.])\d{1,3}(?:\.\d{1,3}){3}(?![\d.])')
LEGACY_VERSION = '.'.join(map(str, (3, 8, 8, 5)))


def git(*args):
    return subprocess.check_output(['git', *args], cwd=ROOT)


def main():
    entries = git('ls-files', '--stage', '-z').split(b'\0')
    count = 0
    errors = []
    for entry in filter(None, entries):
        metadata, path_bytes = entry.split(b'\t', 1)
        name = path_bytes.decode('utf-8')
        path = PurePosixPath(name)
        allowed = name in ALLOWED_AT_ROOT or (
            path.parts[0] in ALLOWED_ROOTS and path.suffix in TEXT_SUFFIXES
        )
        if not allowed or metadata.split()[0] != b'100644' or path.is_absolute() or '..' in path.parts:
            errors.append((name, 'unexpected path or file type'))
            continue
        try:
            data = git('show', ':' + name).decode('utf-8')
        except UnicodeError:
            errors.append((name, 'entry is not UTF-8 text'))
            continue
        if '\0' in data or len(data) > 150_000:
            errors.append((name, 'possible embedded artifact'))
        for label, pattern in FORBIDDEN:
            if pattern.search(data):
                errors.append((name, label))
        for match in IPV4.finditer(data):
            if (name == 'README.md' and match.group() == LEGACY_VERSION
                    and data[max(0, match.start()-4):match.start()] == 'BVN '):
                continue
            try:
                addr = ipaddress.IPv4Address(match.group())
            except ValueError:
                continue
            if not addr.is_loopback:
                errors.append((name, 'literal non-loopback IPv4 address'))
                break
        count += 1
    for name, reason in errors:
        print(f'{name} · {reason}')
    if not count or errors:
        raise SystemExit('Public index audit failed')
    print(f'Audited {count} staged source and documentation files.')


if __name__ == '__main__':
    main()
