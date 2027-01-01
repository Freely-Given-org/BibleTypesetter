"""Regression checks for paper parsing and independent single-version sources."""
import argparse
from pathlib import Path
import tempfile
import unittest

from typeset import newest_nix_sile, paired_book, paper_size, read_edition, text_direction


class PaperSizeTests(unittest.TestCase):
    def test_presets(self):
        self.assertEqual(paper_size("A4"), "a4")
        self.assertEqual(paper_size(" b5 "), "b5")
        self.assertEqual(paper_size("Letter"), "letter")

    def test_dimensions(self):
        cases = {
            "210x297mm": "210mm x 297mm",
            "210mm × 297mm": "210mm x 297mm",
            "8.5 X 11 inches": "8.5in x 11in",
            "8.5in x 11in": "8.5in x 11in",
            "6 inch x 9": "6in x 9in",
            "8.5in x 297mm": "8.5in x 297mm",
            ".5in x 9in": ".5in x 9in",
        }
        for value, expected in cases.items():
            with self.subTest(value=value):
                self.assertEqual(paper_size(value), expected)

    def test_invalid_dimensions(self):
        for value in ("", "A0", "0x10in", "-1x9in", "210x297", "8in",
                      "nanx10in", "6x9pt", "6x9in extra", "9" * 400 + "x10mm"):
            with self.subTest(value=value):
                with self.assertRaises(argparse.ArgumentTypeError):
                    paper_size(value)


class DirectionTests(unittest.TestCase):
    def test_right_to_left(self):
        for text in ("\\v 1 וַיְהִי דְּבַר־יְהוָה", "\\p\n\\v 1 \\w وصار|strong=\"H1961\" x-long-attribute=\"ignored\"\\w* قول",
                     "\\v 1 یَاہوِہ کا کلام یُوناہؔ"):
            with self.subTest(text=text):
                self.assertEqual(text_direction(text), "rtl")

    def test_left_to_right(self):
        for text in ("", "1:5–7", "\\v 1 The word קֹהֶלֶת (Kohelet) is Hebrew", "\\v 1 耶和华对约拿说", "\\v 1 यहोवा का वचन"):
            with self.subTest(text=text):
                self.assertEqual(text_direction(text), "ltr")


class VersionTests(unittest.TestCase):
    def setUp(self):
        temporary = tempfile.TemporaryDirectory()
        self.addCleanup(temporary.cleanup)
        self.root = Path(temporary.name)

    def write_source(self, edition, verses):
        directory = "translatedTexts/ReadersVersion" if edition == "RV" else "derivedTexts/auto_edited_VLT_ESFM"
        path = self.root / directory / f"OET-{edition}_MRK.ESFM"
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_text(f"\\id MRK\n\\h {edition} name\n\\mt1 {edition} title\n\\c 1\n{verses}\n", encoding="utf-8")

    def test_rv_only_does_not_require_lv(self):
        self.write_source("RV", "\\s1 Heading\n\\r Parallel passage\n\\p\n\\v 1 Readers’ text.")
        book = paired_book(self.root, "MRK", "OET-RV")
        self.assertEqual(book.get("name"), "RV name")
        self.assertEqual(book.get("version"), "OET-RV")
        self.assertEqual(book.get("body-columns"), "2")
        self.assertIsNone(book.find(".//lv"))
        self.assertEqual(book.find(".//heading/note").get("ref"), "1:1")
        self.assertEqual(book.find(".//rv/block/run").text, "Readers’ text.")

    def test_lv_only_does_not_require_rv(self):
        self.write_source("LV", "\\v 1 Literal_text.\n\\v 2")
        book = paired_book(self.root, "MRK", "OET-LV")
        self.assertEqual(book.get("name"), "LV name")
        self.assertIsNone(book.find(".//rv"))
        self.assertIsNone(book.find(".//heading"))
        self.assertEqual(len(book.findall(".//lv/block")), 2)

    def test_header_names_strip_inline_markers_without_losing_letters(self):
        path = self.root / 'header.ESFM'
        path.write_text('\\h 1 Shəmū\\sup ʼēl\\sup*/(Samuel)\n\\c 1\n\\v 1 Text.\n')
        self.assertEqual(read_edition(path, 'LV').name, '1 Shəmūʼēl/(Samuel)')

    def test_lv_joins_change_only_in_printable_text(self):
        verse = r'\v 1 a+\bd b=\+it c÷d\+it*\bd*.\f + \fr 1:1 \ft d+e=f.\f*'
        for edition in ('RV', 'LV'):
            self.write_source(edition, verse)
        book = paired_book(self.root, 'MRK')
        for side, body, note in [('rv', 'a+b=c÷d.', 'd+e=f.'), ('lv', 'a_b_c_d.', 'd_e_f.')]:
            block = book.find(f'section/{side}/block')
            self.assertEqual(''.join(r.text for r in block.findall('run')), body)
            self.assertEqual(block.find("run[@style='bd it']").text, 'c÷d' if side == 'rv' else 'c_d')
            self.assertEqual(''.join(block.find('note').itertext()), note)

    def test_default_pairs_verse_bridges(self):
        self.write_source("RV", "\\s1 Heading\n\\v 1-2 Readers’ text.")
        self.write_source("LV", "\\v 1 First.\n\\v 2 Second.")
        book = paired_book(self.root, "MRK")
        self.assertEqual(book.get("version"), "OET")
        section = book.find("section")
        self.assertEqual(len(section.find("rv")), 1)
        self.assertEqual(len(section.find("lv")), 2)

    def test_paired_coverage_validation_is_preserved(self):
        self.write_source("RV", "\\v 1 Readers’ text.")
        self.write_source("LV", "\\v 2 Literal_text.")
        with self.assertRaisesRegex(ValueError, "verse coverage differs"):
            paired_book(self.root, "MRK")


class NixSileTests(unittest.TestCase):
    def store(self, *names):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        for name in names:
            executable = Path(directory.name, name, "bin", "sile")
            executable.parent.mkdir(parents=True)
            executable.touch()
        return Path(directory.name)

    def test_newest_version_wins(self):
        store = self.store("a-sile-0.15.9-abc-flake", "b-sile-0.15.13-d079569-flake",
                           "c-sile-0.15.12-0938a45-flake")
        self.assertTrue(newest_nix_sile(store).endswith("b-sile-0.15.13-d079569-flake/bin/sile"))

    def test_ambiguous_or_missing(self):
        self.assertIsNone(newest_nix_sile(self.store("a-sile-0.15.13-x-flake", "b-sile-0.15.13-y-flake")))
        self.assertIsNone(newest_nix_sile(self.store()))


if __name__ == "__main__":
    unittest.main()
