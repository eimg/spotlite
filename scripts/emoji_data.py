"""Regenerate the offline catalog with python3 scripts/emoji_data.py emoji-test.txt en.xml.
Sources: https://www.unicode.org/Public/17.0.0/emoji/emoji-test.txt
https://raw.githubusercontent.com/unicode-org/cldr/release-48/common/annotations/en.xml
Distributed under the Unicode License v3, see Resources/UNICODE-LICENSE.txt.
"""
from pathlib import Path
import sys
import xml.etree.ElementTree as ET

keywords = {a.attrib['cp']: a.text.replace(' | ', ' ')
            for a in ET.parse(sys.argv[2]).iter('annotation') if 'type' not in a.attrib}
output = Path(__file__).resolve().parents[1] / 'Sources/SpotliteCore/Resources/Emoji.tsv'
with output.open('w', encoding='utf-8') as out:
    for line in Path(sys.argv[1]).read_text().splitlines():
        if line.startswith('# group: '):
            group = line[9:]
        elif '; fully-qualified' in line:
            glyph, version, name = line.split('# ', 1)[1].split(' ', 2)
            key = glyph.replace('\ufe0f', '')
            print(group, glyph, name, keywords.get(key, ''), sep='\t', file=out)
