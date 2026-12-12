import unittest

from audit_inventory import classify


class InventoryTest(unittest.TestCase):
    def test_inventory_categories(self):
        for path, kind in [
            ('packages/zarvan_core/lib/src/engine.dart','source'),
            ('packages/zarvan_flutter/test_support/shader_test.dart','test'),
            ('packages/zarvan_tools/integration_test/cli/cli_test.dart','test'),
            ('packages/zarvan_core/benchmark/world.dart','benchmark'),
            ('packages/zarvan_studio/tool/package_linux.sh','script'),
            ('packages/zarvan_studio/linux/runner/main.cc','native'),
            ('packages/zarvan_studio/assets/studio_docs/docs/javascripts/rtl.js','script'),
            ('showcase_web/lib/main.dart','source'),
            ('tool/build_site.py','script'),
            ('.githooks/pre-push','script'),
            ('.github/workflows/docs.yml','workflow'),
            ('packages/zarvan_core/pubspec.yaml',None),
        ]:
            with self.subTest(path=path):
                self.assertEqual(classify(path),kind)
