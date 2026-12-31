import unittest

from ledger import rounding


class T(unittest.TestCase):
    def test_cents(self):
        self.assertEqual(rounding.cents(1.5), 150)


if __name__ == "__main__":
    unittest.main()
