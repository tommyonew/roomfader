"""Fails when fewer tests ran than there are in the code: python3 scripts/count_tests.py LOG FOLDER

A test process can end early with exit code 0, and then its last tests are missing without a word.
"""

import re
import sys
from pathlib import Path

log, folder = map(Path, sys.argv[1:])
ran = sum(map(int, re.findall(r"Test run with (\d+) tests? in .* passed after", log.read_text(errors="replace"))))
written = sum(len(re.findall(r"^[^/\n]*@Test\b", file.read_text(), re.M)) for file in folder.rglob("*.swift"))
print(f"{ran} of {written} tests reported")
sys.exit(ran != written)
