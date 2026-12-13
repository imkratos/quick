"""Check language selection and compatibility using the production settings and views."""
from pathlib import Path
import subprocess
import tempfile
import sys

root = Path(__file__).resolve().parents[1]
subprocess.run(["swift", "package", "resolve"], cwd=root, check=True)
framework = next((root / ".build/artifacts").glob("sparkle/Sparkle/Sparkle.xcframework/macos-arm64_x86_64"))
sources = sorted(str(p) for p in (root / "Sources").glob("*.swift") if p.name != "main.swift")
with tempfile.TemporaryDirectory(prefix="quick-language-check-") as directory:
    work = Path(directory)
    main = work / "main.swift"
    main.write_text((root / "checks/localization-check.swift").read_text())
    binary = work / "check"
    subprocess.run(["swiftc", "-swift-version", "5", "-disable-sandbox", "-F", str(framework), "-framework", "Sparkle", "-Xlinker", "-rpath", "-Xlinker", str(framework), *sources, str(main), "-o", str(binary)], check=True)
    subprocess.run([str(binary), *sys.argv[1:]], check=True)
