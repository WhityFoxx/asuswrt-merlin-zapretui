import unittest

from geosite import catalog, compile_lists


class GeoSiteTests(unittest.TestCase):
    def test_nested_rules(self):
        groups = compile_lists({
            'root': 'include:one\ninclude:two\nfull:example.org',
            'one': 'include:two\nDomain:Example.ORG. # test\nfull:only.example.org',
            'two': 'include:leaf\n*.test.org\n127.0.0.1\nkeyword:abc\nregexp:bad.com\ntld',
            'leaf': 'leaf.example.org @cn\nFULL:other.example.org',
        })
        self.assertEqual(groups['root']['hosts'], [
            '^only.example.org', '^other.example.org', 'example.org', 'leaf.example.org',
        ])
        self.assertEqual(groups['root']['skip'], 5)

    def test_attribute_filters(self):
        groups = compile_lists({
            'mix': 'one.test @ads\ntwo.test @ads @!cn\nthree.test',
            'ads': 'include:mix @ads',
            'filtered': 'include:ads @-!cn',
        })
        self.assertEqual(groups['ads']['hosts'], ['one.test', 'two.test'])
        self.assertEqual(groups['filtered']['hosts'], ['one.test'])

    def test_invalid_graph(self):
        for files in [{'a': 'include:b'}, {'a': 'include:b', 'b': 'include:a'}]:
            with self.assertRaises(ValueError):
                compile_lists(files)

    def test_bundled_google(self):
        groups, files = catalog()
        names = groups['google']['hosts']
        self.assertEqual(len(names), 1097)
        self.assertEqual(groups['google']['skip'], 16)
        self.assertTrue({'android.com', 'googlevideo.com', 'youtube.com',
                         '^aicode.clients.google.com'}.issubset(names))
        self.assertIn(b'@google 1097 16\n', files['runtime/geosite.txt'])
        self.assertTrue(files['runtime/geosite.txt'].endswith(b'@end-of-catalog.\n'))
