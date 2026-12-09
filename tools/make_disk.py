"""Create the C64 release disk and verify every file by extracting it again."""
import argparse
import hashlib
import json
from pathlib import Path
import subprocess

ROOT = Path(__file__).resolve().parents[1]

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--c1541', type=Path,
                        default=ROOT.parent / 'GTK3VICE-3.10-win64/bin/c1541.exe')
    args = parser.parse_args()
    build = ROOT / 'build'
    disk = build / 'myscheme.d64'
    disk.unlink(missing_ok=True)
    def run(*options):
        return subprocess.run([str(args.c1541), *map(str, options)], check=True,
                              capture_output=True, text=True,
                              creationflags=getattr(subprocess, 'CREATE_NO_WINDOW', 0)).stdout
    run('-format', 'myscheme,sc', 'd64', disk)
    files = [(build / 'myscheme.prg', 'myscheme', 'PRG'),
             (build / 'myscheme-turbo.prg', 'myscheme-turbo', 'PRG')]
    files += [(path, path.name, 'SEQ') for path in sorted((ROOT / 'examples').glob('*.scm'))]
    roundtrip = build / 'disk-roundtrip'
    roundtrip.mkdir(exist_ok=True)
    records = []
    for source, name, kind in files:
        assert len(name) <= 16 and name == name.lower()
        # Lowercase host arguments become plain uppercase PETSCII filenames.
        run('-attach', disk, '-write', source, name + (',s' if kind == 'SEQ' else ''))
        extracted = roundtrip / source.name
        extracted.unlink(missing_ok=True)
        run('-attach', disk, '-read', name + (',s' if kind == 'SEQ' else ''), extracted)
        assert extracted.read_bytes() == source.read_bytes(), name + ': disk mismatch'
        records.append(dict(name=name, type=kind, passed=True,
                            bytes=source.stat().st_size,
                            sha256=hashlib.sha256(source.read_bytes()).hexdigest()))
    report = dict(program_sha256=records[0]['sha256'],
                  turbo_program_sha256=records[1]['sha256'],
                  disk_sha256=hashlib.sha256(disk.read_bytes()).hexdigest(),
                  engine='VICE c1541 / D64 creation and byte-exact extraction',
                  passed=len(records), total=len(records), tests=records)
    (build / 'disk-roundtrip-results.json').write_text(json.dumps(report, indent=2) + '\n')
    print(run('-attach', disk, '-list'))
    print(json.dumps(report, indent=2))

if __name__ == '__main__':
    main()
