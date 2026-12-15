import os, tempfile, unittest
from unittest.mock import patch
from pathlib import Path
import server

class Tests(unittest.TestCase):
    def test_merge(self):
        with tempfile.TemporaryDirectory() as d, patch.object(server,'DB',str(Path(d)/'test.db')):
            r={'id':'card:a','kind':'card','updated':1,'word':'猫'}
            self.assertEqual(server.merge([r])['records'],[r])
            newer={**r,'updated':2,'deleted':True}
            server.merge([newer]);self.assertEqual(server.merge([r])['records'],[newer])
    def test_ollama(self):
        with patch.dict(os.environ,{'AI_PROVIDER':'ollama'}), patch.object(server,'request_json',return_value={'message':{'content':'{"cards":[{"word":"猫","reading":"ねこ","meaning":"猫","example":"猫がいる。","translation":"有猫。"}]}'}}) as mock:
            self.assertEqual(server.analyze({'text':'猫'})['cards'][0]['reading'],'ねこ')
            self.assertTrue(mock.call_args.args[0].endswith('/api/chat'))
    def test_examples(self):
        with patch.object(server,'generate',return_value={'examples':[{'example':'猫が寝ている。','translation':'猫在睡觉。'}]}):
            self.assertEqual(len(server.examples({'word':'猫','scenario':'日常会話'})['examples']),1)
    def test_invalid(self):
        with self.assertRaises(ValueError):server.examples({'word':''})
if __name__=='__main__':unittest.main()
