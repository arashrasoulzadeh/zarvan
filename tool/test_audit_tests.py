import json
from pathlib import Path
import tempfile
import unittest

from audit_tests import summarize


class TestAudit(unittest.TestCase):
    def test_skip_path_and_incomplete_report(self):
        with tempfile.TemporaryDirectory() as tmp:
            report = Path(tmp)/'test.jsonl'
            events = [
                {'type':'suite','suite':{'id':0,'path':'test/example_test.dart','platform':'vm'}},
                {'type':'testStart','test':{'id':1,'suiteID':0,'name':'skip me','metadata':{'skip':True,'skipReason':'needs device'}}},
                {'type':'testDone','testID':1,'skipped':True,'hidden':False,'result':'success'},
                {'type':'testStart','test':{'id':2,'suiteID':0,'name':'normal'}},
                {'type':'testDone','testID':2,'skipped':False,'hidden':False,'result':'success'},
            ]
            report.write_text('\n'.join(map(json.dumps,events)))
            self.assertFalse(summarize(report)['complete'])
            with report.open('a') as output:
                output.write('\n'+json.dumps({'type':'done','success':True}))
            result = summarize(report)
            self.assertTrue(result['complete'])
            self.assertEqual(result['counts'], {'passed':1,'failed':0,'skipped':1})
            self.assertEqual(result['skips'][0]['path'], 'test/example_test.dart')
            self.assertEqual(result['skips'][0]['metadata']['skipReason'], 'needs device')
