"""Core launcher synthetic controls; never invokes work.sh or product code."""
import contextlib
import errno
import importlib.util
import io
import json
import os
from pathlib import Path
import subprocess
import sys
import tempfile
from types import SimpleNamespace
import unittest
from unittest.mock import patch


ROOT = Path(__file__).resolve().parents[2]
SOURCE = ROOT / 'issue-work/scripts/observed_work.py'
OBSERVER = ROOT / 'issue-loop/scripts/pipeline_observer.py'


def load(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    module = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(module)
    return module


launcher = load('launcher_test', SOURCE)
obs = load('entry_collector_test', OBSERVER)
RID = '11111111-1111-4111-8111-111111111111'
OLD = '33333333-3333-4333-8333-333333333333'
CID = '22222222-2222-4222-8222-222222222222'


class ObservedWorkTests(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory(); self.addCleanup(self.tmp.cleanup)
        self.root = Path(self.tmp.name); self.store = self.root / 'store'
        self.env = {'GH_REPO': 'faberline/core', 'ISSUE_WORK_OWNER': 'unchanged-owner'}
        self.helper = self.root / 'synthetic-helper'
        self.helper.write_text('#!' + sys.executable + '\nimport os,sys,json\n'
                               'print(json.dumps({"args":sys.argv[1:],"repo":os.getenv("GH_REPO"),'
                               '"owner":os.getenv("ISSUE_WORK_OWNER"),"run":os.getenv("ISSUE_OBSERVATION_RUN_ID"),'
                               '"store":os.getenv("ISSUE_OBSERVATION_DIR"),"cid":os.getenv("ISSUE_OBSERVATION_CONVERSATION_ID")}))\n'
                               'sys.exit(int(os.getenv("FIXTURE_EXIT","0")))\n')
        self.helper.chmod(0o700)
    def argv(self, *args):
        return ['--store', str(self.store), '--run-id', RID, '--'] + list(args or ['next'])
    def launch(self, argv=None, **kw):
        return launcher.launch(self.argv() if argv is None else argv, environ=self.env,
                               expected_store=self.store, helper=self.helper,
                               observer=OBSERVER, **kw)
    def events(self):
        return [json.loads(p.read_text()) for p in self.store.glob('runs/*/events/*.json')]
    def test_lost_export_replaced_by_invocation_context(self):
        seen = []
        self.launch(exec_fn=lambda *a: seen.append(a))
        path, args, env = seen[0]
        self.assertEqual(path, str(self.helper)); self.assertEqual(args, [str(self.helper), 'next'])
        self.assertEqual(env['ISSUE_OBSERVATION_RUN_ID'], RID)
        self.assertEqual(env['ISSUE_OBSERVATION_DIR'], str(self.store))
        self.assertEqual(env['ISSUE_WORK_OWNER'], self.env['ISSUE_WORK_OWNER'])
        self.assertNotIn('ISSUE_OBSERVATION_RUN_ID', self.env)
        self.assertEqual([e['stage'] for e in self.events()], ['helper_entry'])
    def test_missing_context_still_executes_helper(self):
        seen = []; self.launch(['--', 'finish', '9', 'HARMLESS-summary'], exec_fn=lambda *a:seen.append(a))
        self.assertEqual(seen[0][1][1:], ['finish','9','HARMLESS-summary'])
        self.assertFalse(self.store.exists())
    def test_no_delimiter_does_not_invent_helper_action(self):
        seen=[]; self.launch(['next'], exec_fn=lambda *a:seen.append(a))
        self.assertEqual(seen[0][1][1:],['next']); self.assertFalse(self.store.exists())
    def test_helper_double_dash_without_wrapper_options_preserves_all_arguments(self):
        for argv in (['finish','9','--'],['next','--','x'],['block','9','--store','--']):
            with self.subTest(argv=argv):
                seen=[];self.launch(argv,exec_fn=lambda *a:seen.append(a))
                self.assertEqual(seen[0][1][1:],argv)
        self.assertFalse(self.store.exists())
    def test_invalid_context_cannot_reuse_stale_run_or_CID(self):
        self.env.update(ISSUE_OBSERVATION_RUN_ID=OLD, ISSUE_OBSERVATION_DIR='old',
                        ISSUE_OBSERVATION_CONVERSATION_ID=CID)
        seen=[]; self.launch(['--run-id','bad','--store',str(self.store),'--','next'],exec_fn=lambda *a:seen.append(a))
        for key in launcher.OBSERVATION_KEYS:self.assertNotIn(key,seen[0][2])
        self.assertEqual(seen[0][2]['GH_REPO'],'faberline/core'); self.assertFalse(self.store.exists())
    def test_correct_context_also_discards_stale_CID(self):
        self.env['ISSUE_OBSERVATION_CONVERSATION_ID']=CID
        seen=[];self.launch(exec_fn=lambda *a:seen.append(a))
        self.assertNotIn('ISSUE_OBSERVATION_CONVERSATION_ID',seen[0][2])
    def test_wrong_repo_or_store_or_duplicate_options_disable_only_observation(self):
        cases=[['--store',str(self.root/'wrong'),'--run-id',RID,'--','next'],
               ['--run-id',RID,'--run-id',OLD,'--','next']]
        for argv in cases:
            seen=[];self.launch(argv,exec_fn=lambda *a:seen.append(a));self.assertEqual(seen[0][1][1:],['next'])
        self.env['GH_REPO']='faberline/relay';self.launch(exec_fn=lambda *a:None)
        self.assertFalse(self.store.exists())
    def test_entry_is_not_worker_start_or_success(self):
        self.launch(exec_fn=lambda *a:None)
        result=obs.collect(self.store,RID)
        self.assertEqual(result['worker_state'],'unknown');self.assertFalse(result['terminal_observed'])
        self.assertEqual(result['qualification'],'unknown');self.assertFalse(result['gate_authority'])
        self.assertEqual(len(result['helper_entry_reports']),1)
    def test_exact_run_join_without_guessing_CID(self):
        self.launch(exec_fn=lambda *a:None)
        obs.append(self.store,obs.event(RID,'faberline/core','conversation',origin='dispatch_wrapper',
            conversation_id=CID,lane='agy_scheduler',evidence_source='scheduler_event',
            independently_verified=True,receipt_sha256='a'*64))
        result=obs.collect(self.store,RID)
        self.assertEqual(result['helper_entry_reports'][0]['run_id'],RID)
        self.assertNotIn('conversation_id',result['helper_entry_reports'][0])
        self.assertEqual(result['events'][-1]['conversation_id'],CID)
    def test_observer_load_failure_cannot_suppress_helper(self):
        seen=[]
        with patch.object(launcher.importlib.util,'spec_from_file_location',side_effect=PermissionError('HARMLESS-secret')):
            self.launch(exec_fn=lambda *a:seen.append(a))
        self.assertEqual(len(seen),1);self.assertFalse(self.store.exists())
    def test_receipt_write_denial_cannot_suppress_helper_or_print_exception(self):
        seen=[]
        spec=SimpleNamespace(loader=SimpleNamespace(exec_module=lambda module:None))
        with patch.object(launcher.importlib.util,'spec_from_file_location',return_value=spec),patch.object(launcher.importlib.util,'module_from_spec',return_value=obs),patch.object(obs,'append',side_effect=PermissionError('HARMLESS-secret')) as append,contextlib.redirect_stdout(io.StringIO()) as out,contextlib.redirect_stderr(io.StringIO()) as err:
            self.launch(exec_fn=lambda *a:seen.append(a))
            append.assert_called_once()
        self.assertEqual(len(seen),1);self.assertEqual(out.getvalue()+err.getvalue(),'')
    def test_launch_error_is_observed_error_not_unknown_success(self):
        code=self.launch(exec_fn=lambda *a:(_ for _ in ()).throw(PermissionError(errno.EACCES,'HARMLESS-secret')))
        self.assertEqual(code,126)
        self.assertEqual({e['stage'] for e in self.events()},{'helper_entry','helper_launch_error'})
        error=next(e for e in self.events() if e['stage']=='helper_launch_error')
        self.assertEqual((error['outcome'],error['reason']),('fail','permission_denied'))
        self.assertEqual(obs.collect(self.store,RID)['worker_state'],'unknown')
    def test_missing_executable_uses_shell_launch_code(self):
        self.assertEqual(self.launch(exec_fn=lambda *a:(_ for _ in ()).throw(FileNotFoundError(errno.ENOENT,'HARMLESS'))),127)
    def test_raw_arguments_or_output_not_recorded(self):
        self.launch(self.argv('finish','9','HARMLESS-command-and-content'),exec_fn=lambda *a:None)
        text=''.join(p.read_text() for p in self.store.rglob('*.json'))
        self.assertNotIn('HARMLESS',text);self.assertNotIn('args',text);self.assertNotIn('command',text)
    def subprocess_fixture(self, argv, env):
        code=('import importlib.util,json;from pathlib import Path;'
              's=importlib.util.spec_from_file_location("fixture_launcher",'+repr(str(SOURCE))+');'
              'm=importlib.util.module_from_spec(s);s.loader.exec_module(m);'
              'raise SystemExit(m.launch('+repr(argv)+',environ='+repr(env)+',expected_store=Path('+repr(str(self.store))+'),helper=Path('+repr(str(self.helper))+'),observer=Path('+repr(str(OBSERVER))+')))')
        return subprocess.run([sys.executable,'-B','-c',code],capture_output=True,text=True,cwd=self.root)
    def test_real_exec_preserves_zero_refusal_busy_and_argument_bytes(self):
        for code in (0,2,3):
            with self.subTest(code=code):
                r=self.subprocess_fixture(self.argv('next','literal space','$(HARMLESS) ;'),dict(self.env,FIXTURE_EXIT=str(code)))
                self.assertEqual(r.returncode,code,r.stderr)
                child=json.loads(r.stdout)
                self.assertEqual(child['args'],['next','literal space','$(HARMLESS) ;'])
                self.assertEqual(child['run'],RID);self.assertEqual(child['owner'],'unchanged-owner')
    def test_helper_module_load_failure_has_entry_but_no_worker_start(self):
        self.helper.write_text('#!'+sys.executable+'\nraise ImportError("HARMLESS synthetic module failure")\n')
        result=self.subprocess_fixture(self.argv(),self.env)
        self.assertEqual(result.returncode,1)
        self.assertEqual([e['stage'] for e in self.events()],['helper_entry'])
        self.assertEqual(obs.collect(self.store,RID)['worker_state'],'unknown')
    def test_omitted_invocation_creates_no_false_entry(self):
        self.assertEqual(obs.collect(self.store,RID)['helper_entry_reports'],[])
        self.assertFalse(self.store.exists())


if __name__=='__main__':unittest.main()
