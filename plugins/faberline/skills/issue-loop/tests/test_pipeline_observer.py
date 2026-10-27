"""Isolated observation controls: no models, network, product binaries or Git writes."""
import contextlib
import importlib.util
import io
import json
import os
from pathlib import Path
import subprocess
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[2]
def load(name, path):
    spec = importlib.util.spec_from_file_location(name, path)
    module = importlib.util.module_from_spec(spec); spec.loader.exec_module(module)
    return module
obs = load('observer_test', ROOT / 'issue-loop/scripts/pipeline_observer.py')
work = load('worker_observer_test', ROOT / 'issue-work/scripts/work.py')
RID = '11111111-1111-4111-8111-111111111111'
CID = '22222222-2222-4222-8222-222222222222'
AT = '2026-10-27T12:00:00Z'
REPO = 'faberline/relay'

class ObservationTests(unittest.TestCase):
    def setUp(self):
        self.temp = tempfile.TemporaryDirectory(); self.addCleanup(self.temp.cleanup)
        self.root = Path(self.temp.name); self.store = self.root / 'store'
    def ev(self, stage='worker_start', **kw):
        return obs.event(RID, REPO, stage, at=AT, **kw)
    def put(self, stage='worker_start', **kw):
        value = self.ev(stage, **kw); obs.append(self.store, value); return value
    def report(self, **kw):
        return obs.collect(self.store, RID, at=AT, **kw)
    def test_closed_schema_discards_no_secret_by_accident(self):
        for field in ('token', 'prompt', 'body', 'error', 'message', 'owner'):
            with self.subTest(field=field), self.assertRaises(ValueError): self.ev(**{field:'SECRET'})
    def test_unsafe_evidence_urls(self):
        for url in ('https://github.com/faberline/core/issues/1', 'https://github.com/faberline/relay/issues/1?token=SECRET', 'https://evil.test/', 'https://x@y.test/'):
            with self.subTest(url=url), self.assertRaises(ValueError): self.ev(evidence=[url])
    def test_identity_constraints(self):
        for fields in ({'head':'main'}, {'issue':True}, {'pr':0}, {'conversation_id':'SECRET'}, {'task_id':'arbitrary-secret'}):
            with self.subTest(fields=fields), self.assertRaises(ValueError): self.ev(**fields)
    def test_head_stages_require_binding(self):
        for stage in ('ci','review','merge'):
            with self.subTest(stage=stage), self.assertRaises(ValueError): self.ev(stage)
    def test_digest_tampering(self):
        value = self.ev(); value['reason']='network'
        with self.assertRaises(ValueError): obs.append(self.store,value)
    def test_append_requires_digest(self):
        value=self.ev(); del value['event_id']
        with self.assertRaises(ValueError): obs.append(self.store,value)
    def test_dedup_and_atomic_file_mode(self):
        value=self.put('idle',outcome='idle',reason='no_work'); path=obs.append(self.store,value)
        (path.parent/'duplicate.json').write_bytes(path.read_bytes())
        receipt=self.report(); self.assertEqual(receipt['event_count'],1); self.assertEqual(receipt['duplicates'],1)
        self.assertEqual(path.stat().st_mode & 0o777,0o600)
    def test_out_of_order_arrival(self):
        self.put('finish',outcome='submitted',issue=7,pr=103,head='a'*40)
        obs.append(self.store,obs.event(RID,REPO,'worker_start',at='2026-10-27T11:59:59Z'))
        self.assertEqual(self.report()['worker_state'],'finish')
    def test_crash_partial(self):
        self.put(); self.assertEqual(self.report()['worker_state'],'unknown'); self.assertIn('partial',self.report()['reasons'])
    def test_partial_write_is_not_success(self):
        value=self.put('finish',outcome='submitted'); path=obs.append(self.store,value)
        (path.parent/'.partial-crashed').write_text('{')
        self.assertFalse(self.report()['terminal_observed'])
    def test_missing(self): self.assertIn('missing',self.report()['reasons'])
    def test_stale(self):
        self.put('idle',outcome='idle'); result=obs.collect(self.store,RID,at='2026-10-27T14:00:00Z')
        self.assertEqual(result['worker_state'],'unknown'); self.assertIn('stale',result['reasons'])
    def test_future(self):
        self.put('idle',outcome='idle'); self.assertIn('invalid',obs.collect(self.store,RID,at='2026-10-27T11:00:00Z')['reasons'])
    def test_dispatch_is_not_worker_or_ci(self):
        self.put('conversation',conversation_id=CID)
        receipt=self.report(); self.assertTrue(receipt['conversation_created']); self.assertEqual(receipt['worker_state'],'unknown')
        self.assertEqual(receipt['qualification'],'unknown'); self.assertFalse(receipt['gate_authority'])
    def test_model_or_external_pass_not_qualification(self):
        self.put('ci',outcome='pass',pr=103,head='a'*40)
        self.assertEqual(self.report()['qualification'],'unknown')
    def test_context_drift_not_collapsed(self):
        self.put('ci',outcome='pass',pr=103,head='a'*40)
        self.put('review',outcome='pass',pr=103,head='b'*40)
        self.assertIn('head_mismatch',self.report()['reasons'])
    def test_invalid_file(self):
        path=obs.append(self.store,self.ev()); (path.parent/'broken.json').write_text('bad')
        self.assertIn('invalid',self.report()['reasons'])
    def test_symlink_event_rejected(self):
        path=obs.append(self.store,self.ev()); (path.parent/'linked.json').symlink_to(path)
        self.assertIn('invalid',self.report()['reasons'])
    def test_disabled_worker_does_nothing(self):
        with patch.dict(os.environ,{},clear=True), patch.object(obs,'append') as append:
            self.assertFalse(obs.worker_event('worker_start')); append.assert_not_called()
    def test_unwritable_worker_observation_cannot_raise(self):
        with patch.dict(os.environ,ISSUE_OBSERVATION_DIR=str(self.store),ISSUE_OBSERVATION_RUN_ID=RID,GH_REPO=REPO),patch.object(obs,'append',side_effect=PermissionError('SECRET')):
            self.assertFalse(obs.worker_event('worker_start'))
    def test_prepare_never_invokes_model_or_files(self):
        with patch.object(obs.subprocess,'run') as runner:
            result=obs.prepare_run(REPO); runner.assert_not_called()
        self.assertFalse(self.store.exists()); self.assertEqual(result['external_model_cli'],'disabled')
        self.assertFalse(result['live_wiring']); self.assertEqual(result['worker_result'],'unknown')
    def test_aw_automation_refused(self):
        with self.assertRaises(ValueError): obs.prepare_run('faberline/aw')
    def test_no_executable_dispatch_interface(self):
        self.assertFalse(hasattr(obs,'dispatch'))
        with contextlib.redirect_stderr(io.StringIO()),self.assertRaises(SystemExit): obs.main(['dispatch'])
    def test_symlink_store_ancestor_refused(self):
        target=self.root/'target'; target.mkdir(); alias=self.root/'alias'; alias.symlink_to(target,target_is_directory=True)
        with self.assertRaises(ValueError): obs.append(alias/'store',self.ev())
        self.assertIn('invalid',obs.collect(alias/'store',RID,at=AT)['reasons'])
        with self.assertRaises(ValueError): obs.write_receipt(alias/'store',{'run_id':RID})
    def test_fresh_ci_does_not_refresh_old_terminal(self):
        obs.append(self.store,obs.event(RID,REPO,'finish',outcome='submitted',at='2026-10-27T09:00:00Z'))
        self.put('ci',outcome='observed',pr=103,head='a'*40)
        self.assertIn('stale',self.report()['reasons']); self.assertEqual(self.report()['worker_state'],'unknown')
    def test_finish_head_and_ci_mismatch(self):
        self.put('finish',outcome='submitted',pr=103,head='a'*40)
        self.put('ci',outcome='observed',pr=103,head='b'*40)
        self.assertIn('head_mismatch',self.report()['reasons'])
    def reader(self, checks=None, merged=False):
        pull={'number':103,'head':{'sha':'a'*40},'base':{'repo':{'full_name':REPO}},'merged':merged}
        def read(endpoint):
            if '/check-runs?' in endpoint: return {'total_count':len(checks or []),'check_runs':checks or []}
            return pull
        return read
    def test_github_empty_checks_unknown(self):
        value=obs.snapshot_pr(self.store,REPO,103,RID,self.reader())
        self.assertEqual(value['check_count'],0); self.assertFalse(value['required_checks_verified'])
        self.assertEqual(value['qualification'],'unknown')
    def test_github_actual_merge_is_observation_only(self):
        value=obs.snapshot_pr(self.store,REPO,103,RID,self.reader([{'head_sha':'a'*40,'status':'completed','conclusion':'success'}],True))
        self.assertTrue(value['merged']); self.assertEqual(value['qualification'],'unknown')
    def test_github_wrong_head_rejected(self):
        value=obs.snapshot_pr(self.store,REPO,103,RID,self.reader([{'head_sha':'b'*40}]))
        self.assertEqual(value['outcome'],'unknown'); self.assertEqual(self.report()['ci_review_merge_reports'],[])
    def test_github_partial_inventory_rejected(self):
        read=self.reader()
        def reader(endpoint):
            if '/check-runs?' in endpoint: return {'total_count':2,'check_runs':[]}
            return read(endpoint)
        self.assertEqual(obs.snapshot_pr(self.store,REPO,103,RID,reader)['outcome'],'unknown')
    def test_github_denial_no_raw_error(self):
        def read(endpoint): raise PermissionError('SECRET')
        value=obs.snapshot_pr(self.store,REPO,103,RID,read)
        self.assertEqual(value['outcome'],'unknown'); self.assertNotIn('SECRET',json.dumps(value))
    def test_equal_lifecycle_timestamps_unknown(self):
        self.put('worker_start'); self.put('finish',outcome='submitted')
        self.assertEqual(self.report()['worker_state'],'unknown'); self.assertIn('partial',self.report()['reasons'])
    def test_malformed_sidecar_shapes_unknown(self):
        config=self.root/'config.json'
        for value in ([],None,'bad'):
            config.write_text(json.dumps({'sidecars':{'issue-work-relay':value}}))
            self.assertEqual(obs.snapshot_sidecars(config,self.root,self.store,[REPO])[0]['worker_state'],'unknown')
    def test_malformed_source_shapes_unknown(self):
        source=self.root/'runtime/issue-work-relay/events'; source.mkdir(parents=True)
        config=self.root/'config.json'; config.write_text(json.dumps({'sidecars':{'issue-work-relay':{'enabled':True}}}))
        for value in ([],None,'bad'):
            (source/'a.json').write_text(json.dumps(value))
            self.assertEqual(obs.snapshot_sidecars(config,self.root/'runtime',self.store,[REPO])[0]['worker_state'],'unknown')
    def test_equivalent_timestamp_ties_unknown(self):
        self.put('worker_start')
        obs.append(self.store,obs.event(RID,REPO,'finish',outcome='submitted',at='2026-10-27T12:00:00.000000+00:00'))
        self.assertIn('partial',self.report()['reasons'])
    def test_parent_traversal_rejected(self):
        with self.assertRaises(ValueError): obs.append(self.root/'child/../store',self.ev())
        self.assertIn('invalid',obs.collect(self.root/'child/../store',RID,at=AT)['reasons'])
    def test_github_malformed_shapes_unknown(self):
        read=self.reader()
        for value in ([],None,{'total_count':1,'check_runs':[None]}, {'total_count':1,'check_runs':['bad']}):
            def reader(endpoint):
                return value if '/check-runs?' in endpoint else read(endpoint)
            result=obs.snapshot_pr(self.store,REPO,103,RID,reader)
            self.assertEqual(result['outcome'],'unknown')
    def test_snapshot_source_ancestor_symlink_rejected(self):
        real=self.root/'actual';real.mkdir();alias=self.root/'alias';alias.symlink_to(real,target_is_directory=True)
        config=real/'config.json';config.write_text('{}')
        with self.assertRaises(ValueError): obs.snapshot_sidecars(alias/'config.json',real,self.store,[REPO])
    def test_native_candidates_are_not_agy_execution_or_ci(self):
        self.put('local_candidate',lane='native_codex_worker',evidence_source='parent_attestation',independently_verified=False,controls_count=53,issue=73)
        receipt=self.report(); self.assertEqual(receipt['lanes'],['native_codex_worker'])
        self.assertEqual(len(receipt['candidate_reports']),1); self.assertEqual(receipt['worker_state'],'unknown')
        self.assertEqual(receipt['qualification'],'unknown'); self.assertFalse(receipt['candidate_reports'][0]['independently_verified'])
    def test_provenance_types_and_enums(self):
        for fields in ({'lane':'unknown-cli'}, {'evidence_source':'SECRET'}, {'independently_verified':'yes'}, {'controls_count':True}):
            with self.subTest(fields=fields),self.assertRaises(ValueError):self.ev(**fields)
    def test_native_dispatch_hooks_only_record_observed_result(self):
        with patch.object(obs.subprocess,'run') as invoke:
            contract=obs.begin_native_dispatch(self.store,REPO)
            self.assertTrue(obs.end_native_dispatch(self.store,contract,CID,0)); invoke.assert_not_called()
        receipt=obs.collect(self.store,contract['run_id'])
        self.assertTrue(receipt['conversation_created']); self.assertEqual(receipt['worker_state'],'unknown')
    def test_native_dispatch_hooks_fail_without_changing_caller_exit(self):
        with patch.object(obs,'append',side_effect=PermissionError('SECRET')):
            contract=obs.begin_native_dispatch(self.store,REPO)
            self.assertFalse(contract['observation_recorded'])
            self.assertFalse(obs.end_native_dispatch(self.store,contract,None,17))
    def test_native_dispatch_bad_result_unknown_no_retry(self):
        contract=obs.begin_native_dispatch(self.store,REPO)
        self.assertTrue(obs.end_native_dispatch(self.store,contract,'not-a-uuid',0))
        receipt=obs.collect(self.store,contract['run_id'])
        self.assertFalse(receipt['conversation_created']); self.assertEqual(receipt['qualification'],'unknown')
    def core_setup(self):
        events=self.root/'.gemini/antigravity/sidecar_data/issue-work-core/events';events.mkdir(parents=True)
        prompt=self.root/'prompt.txt';prompt.write_text('SECRET original Core task')
        executable=self.root/'.gemini/antigravity/bin/agentapi';executable.parent.mkdir(parents=True);executable.write_text('fixture only')
        return events,prompt
    def core_runner(self,events,code=0,ids=(CID,),include_marker=True):
        def run(args,**kwargs):
            self.assertEqual(args[1],'new-conversation')
            for index,cid in enumerate(ids):
                value={'timestampMs':'1793102400000','error':'','payload':{'newConversation':{'conversationId':cid,'prompt':args[2] if include_marker else 'unrelated SECRET'}}}
                (events/(str(index)+'.json')).write_text(json.dumps(value))
            return subprocess.CompletedProcess(args,code)
        return run
    def test_core_dryrun_never_dispatches(self):
        events,prompt=self.core_setup()
        with patch.object(obs.Path,'home',return_value=self.root),patch.object(obs.subprocess,'run') as run:
            value,code=obs.dispatch_core_sidecar(self.store,prompt,events);run.assert_not_called()
        self.assertEqual(code,0);self.assertFalse(value['model_invoked']);self.assertFalse(self.store.exists())
    def test_core_requires_managed_context(self):
        events,prompt=self.core_setup()
        with patch.object(obs.Path,'home',return_value=self.root),patch.dict(os.environ,{},clear=True),patch.object(obs.subprocess,'run') as run,self.assertRaises(ValueError):
            obs.dispatch_core_sidecar(self.store,prompt,events,True)
        run.assert_not_called()
    def test_core_actual_event_binds_correlation_without_copying_prompt(self):
        events,prompt=self.core_setup()
        with patch.object(obs.Path,'home',return_value=self.root),patch.dict(os.environ,ANTIGRAVITY_EXECUTABLE_DATA_DIR=str(events.parent/'data')):
            value,code=obs.dispatch_core_sidecar(self.store,prompt,events,True,self.core_runner(events))
        self.assertEqual(code,0);self.assertEqual(value['conversation_id'],CID)
        receipt=obs.collect(self.store,value['run_id'],at=AT)
        self.assertTrue(receipt['conversation_created']);self.assertEqual(receipt['worker_state'],'unknown')
        self.assertNotIn('SECRET',''.join(p.read_text() for p in self.store.rglob('*.json')))
    def test_core_nonzero_exit_preserved_and_no_retry(self):
        events,prompt=self.core_setup();calls=[];run=self.core_runner(events,17)
        def runner(*a,**kw):calls.append(a);return run(*a,**kw)
        with patch.object(obs.Path,'home',return_value=self.root),patch.dict(os.environ,ANTIGRAVITY_EXECUTABLE_DATA_DIR=str(events.parent/'data')):
            value,code=obs.dispatch_core_sidecar(self.store,prompt,events,True,runner)
        self.assertEqual(code,17);self.assertEqual(len(calls),1)
    def test_core_unmatched_event_does_not_invent_mapping(self):
        events,prompt=self.core_setup()
        with patch.object(obs.Path,'home',return_value=self.root),patch.dict(os.environ,ANTIGRAVITY_EXECUTABLE_DATA_DIR=str(events.parent/'data')):
            value,code=obs.dispatch_core_sidecar(self.store,prompt,events,True,self.core_runner(events,include_marker=False))
        self.assertEqual(code,0);self.assertIsNone(value['conversation_id'])
    def test_core_ambiguous_event_does_not_invent_mapping(self):
        events,prompt=self.core_setup()
        with patch.object(obs.Path,'home',return_value=self.root),patch.dict(os.environ,ANTIGRAVITY_EXECUTABLE_DATA_DIR=str(events.parent/'data')):
            value,code=obs.dispatch_core_sidecar(self.store,prompt,events,True,self.core_runner(events,ids=(CID,RID)))
        self.assertEqual(code,0);self.assertIsNone(value['conversation_id'])
    def test_core_missing_app_interface_no_fallback(self):
        events,prompt=self.core_setup();(self.root/'.gemini/antigravity/bin/agentapi').unlink()
        with patch.object(obs.Path,'home',return_value=self.root),patch.dict(os.environ,ANTIGRAVITY_EXECUTABLE_DATA_DIR=str(events.parent/'data')),patch.object(obs.subprocess,'run') as run,self.assertRaises(ValueError):
            obs.dispatch_core_sidecar(self.store,prompt,events,True)
        run.assert_not_called()
    def test_core_other_repo_event_path_refused(self):
        events,prompt=self.core_setup()
        with patch.object(obs.Path,'home',return_value=self.root),self.assertRaises(ValueError):
            obs.dispatch_core_sidecar(self.store,prompt,events.parent.parent/'issue-work-relay/events')
    def hook_setup(self):
        core=self.root/'core';core.mkdir();(core/'.git').mkdir()
        payload={'conversationId':CID,'workspacePaths':[str(core)],'transcriptPath':'/DO-NOT-READ/SECRET','modelName':'SECRET','artifactDirectoryPath':'/SECRET'}
        return core,payload
    def put_core_conversation(self):
        obs.append(self.store,obs.event(RID,'faberline/core','conversation',conversation_id=CID,at=AT,origin='dispatch_wrapper',lane='agy_scheduler',evidence_source='scheduler_event',independently_verified=True,receipt_sha256='a'*64))
    def test_native_hook_no_environment_inheritance_required(self):
        core,payload=self.hook_setup();self.put_core_conversation()
        with patch.dict(os.environ,{},clear=True),patch.object(obs,'now',return_value=AT):
            self.assertEqual(obs.core_native_hook(self.store,'SessionStart',payload,core),{})
        receipt=self.report();self.assertEqual(receipt['model_task_state'],'start_observed_no_stop')
        self.assertEqual(receipt['worker_state'],'unknown');self.assertEqual(receipt['qualification'],'unknown')
    def test_native_hook_instructions_not_executed_does_not_imply_helper_start(self):
        core,payload=self.hook_setup();self.put_core_conversation()
        with patch.object(obs,'now',return_value=AT):obs.core_native_hook(self.store,'SessionStart',payload,core)
        receipt=self.report();self.assertEqual(receipt['worker_state'],'unknown');self.assertIsNone(receipt['last_worker_report'])
    def test_native_stop_idle_not_acceptance(self):
        core,payload=self.hook_setup();self.put_core_conversation();payload.update(fullyIdle=True,executionNum=1,terminationReason='model_stop')
        with patch.object(obs,'now',return_value=AT):
            self.assertEqual(obs.core_native_hook(self.store,'Stop',payload,core),{'decision':''})
        receipt=self.report();self.assertEqual(receipt['model_task_state'],'stop_observed_fully_idle');self.assertEqual(receipt['qualification'],'unknown')
    def test_native_stop_background_pending(self):
        core,payload=self.hook_setup();self.put_core_conversation();payload.update(fullyIdle=False,executionNum=1,terminationReason='model_stop')
        with patch.object(obs,'now',return_value=AT):obs.core_native_hook(self.store,'Stop',payload,core)
        self.assertEqual(self.report()['model_task_state'],'stop_observed_background_pending')
    def test_native_hook_ignores_transcript_and_secret_error_content(self):
        core,payload=self.hook_setup();payload.update(fullyIdle=True,executionNum=1,terminationReason='model_stop',error='SECRET token raw error')
        with patch.object(obs,'now',return_value=AT):obs.core_native_hook(self.store,'Stop',payload,core)
        raw=''.join(p.read_text() for p in self.store.rglob('*.json'));self.assertNotIn('SECRET',raw);self.assertNotIn('transcript',raw)
    def test_native_hook_other_workspace_no_writes(self):
        core,payload=self.hook_setup();outside=self.root/'other';outside.mkdir();payload['workspacePaths']=[str(outside)]
        self.assertEqual(obs.core_native_hook(self.store,'SessionStart',payload,core),{});self.assertFalse(self.store.exists())
    def test_native_hook_mixed_workspaces_no_writes(self):
        core,payload=self.hook_setup();outside=self.root/'other';outside.mkdir();payload['workspacePaths'].append(str(outside))
        obs.core_native_hook(self.store,'SessionStart',payload,core);self.assertFalse(self.store.exists())
    def test_native_hook_wrong_git_identity_no_writes(self):
        core,payload=self.hook_setup();nested=core/'nested';nested.mkdir();(nested/'.git').mkdir();payload['workspacePaths']=[str(nested)]
        obs.core_native_hook(self.store,'SessionStart',payload,core);self.assertFalse(self.store.exists())
    def test_native_hook_valid_worktree_identity(self):
        core,payload=self.hook_setup();wt=core/'.claude/worktrees/issue-73';wt.mkdir(parents=True);admin=core/'.git/worktrees/issue-73';admin.mkdir(parents=True)
        (wt/'.git').write_text('gitdir: '+str(admin)+'\n');(admin/'gitdir').write_text(str(wt/'.git')+'\n');(admin/'commondir').write_text('../..\n');payload['workspacePaths']=[str(wt)]
        with patch.object(obs,'now',return_value=AT):obs.core_native_hook(self.store,'SessionStart',payload,core)
        self.assertTrue(self.store.exists())
    def test_native_hook_malformed_stop_neutral(self):
        core,payload=self.hook_setup();payload.update(fullyIdle='true',executionNum=1,terminationReason='model_stop')
        self.assertEqual(obs.core_native_hook(self.store,'Stop',payload,core),{'decision':''});self.assertFalse(self.store.exists())
    def test_native_hook_permission_failure_neutral(self):
        core,payload=self.hook_setup()
        with patch.object(obs,'append',side_effect=PermissionError('SECRET')):
            self.assertEqual(obs.core_native_hook(self.store,'SessionStart',payload,core),{})
    def test_native_hook_partial_receipt_unknown(self):
        core,payload=self.hook_setup();self.put_core_conversation()
        with patch.object(obs,'now',return_value=AT):obs.core_native_hook(self.store,'SessionStart',payload,core)
        rid=str(obs.uuid.uuid5(obs.uuid.NAMESPACE_URL,'faberline/core/'+CID))
        (self.store/'runs'/rid/'events/.partial-crash').write_text('{')
        receipt=self.report();self.assertEqual(receipt['model_task_state'],'unknown');self.assertIn('partial',receipt['native_session_reasons'])
    def test_native_hook_wrong_conversation_never_joined(self):
        core,payload=self.hook_setup();self.put_core_conversation();payload['conversationId']='33333333-3333-4333-8333-333333333333'
        with patch.object(obs,'now',return_value=AT):obs.core_native_hook(self.store,'SessionStart',payload,core)
        self.assertEqual(self.report()['model_task_state'],'unknown')
    def test_native_hook_stale_not_active(self):
        core,payload=self.hook_setup();self.put_core_conversation()
        with patch.object(obs,'now',return_value=AT):obs.core_native_hook(self.store,'SessionStart',payload,core)
        receipt=obs.collect(self.store,RID,at='2026-10-27T14:00:00Z')
        self.assertEqual(receipt['model_task_state'],'unknown');self.assertIn('stale',receipt['native_session_reasons'])
    def test_native_hook_unverified_external_mapping_unknown(self):
        core,payload=self.hook_setup()
        obs.append(self.store,obs.event(RID,'faberline/core','conversation',conversation_id=CID,at=AT))
        with patch.object(obs,'now',return_value=AT):obs.core_native_hook(self.store,'SessionStart',payload,core)
        self.assertEqual(self.report()['model_task_state'],'unknown')
    def test_native_hook_conflicting_verified_mapping_unknown(self):
        core,payload=self.hook_setup();self.put_core_conversation()
        obs.append(self.store,obs.event(RID,'faberline/core','conversation',conversation_id='33333333-3333-4333-8333-333333333333',at=AT,origin='dispatch_wrapper',lane='agy_scheduler',evidence_source='scheduler_event',independently_verified=True,receipt_sha256='b'*64))
        with patch.object(obs,'now',return_value=AT):obs.core_native_hook(self.store,'SessionStart',payload,core)
        self.assertEqual(self.report()['model_task_state'],'unknown')
    def test_native_hook_malformed_mapping_directory_unknown(self):
        core,payload=self.hook_setup();self.put_core_conversation()
        (self.store/'runs'/RID/'events/.partial-incomplete').write_text('{')
        with patch.object(obs,'now',return_value=AT):obs.core_native_hook(self.store,'SessionStart',payload,core)
        self.assertEqual(self.report()['model_task_state'],'unknown')
    def test_native_hook_cli_oversized_stdin_neutral(self):
        source=io.TextIOWrapper(io.BytesIO(b'x'*65537))
        with patch.object(obs.sys,'stdin',source),patch.object(obs,'core_native_hook') as handler,contextlib.redirect_stdout(io.StringIO()) as output:
            self.assertEqual(obs.main(['core-native-hook','--store',str(self.store),'--event','SessionStart']),0)
        handler.assert_not_called();self.assertEqual(json.loads(output.getvalue()),{})
    def test_native_hook_cli_malformed_stdin_neutral_stop(self):
        source=io.TextIOWrapper(io.BytesIO(b'not-json SECRET'))
        with patch.object(obs.sys,'stdin',source),contextlib.redirect_stdout(io.StringIO()) as output:
            self.assertEqual(obs.main(['core-native-hook','--store',str(self.store),'--event','Stop']),0)
        self.assertEqual(json.loads(output.getvalue()),{'decision':''});self.assertNotIn('SECRET',output.getvalue())
    def post_tool_payload(self,name='run_command',step=1,error=''):
        core,payload=self.hook_setup()
        payload.update(toolCall={'name':name,'args':{'CommandLine':'HARMLESS_COMMAND_SENTINEL','CodeContent':'HARMLESS_CONTENT_SENTINEL','unusedNested':{'value':'HARMLESS_UNUSED_SENTINEL'}}},stepIdx=step,error=error)
        return core,payload
    def read_tool_events(self):
        return [json.loads(p.read_text()) for p in self.store.rglob('*.json') if json.loads(p.read_text()).get('stage')=='tool_activity']
    def test_offline_posttool_minimal_fields_not_contents(self):
        core,payload=self.post_tool_payload(error='HARMLESS_ERROR_SENTINEL')
        with patch.object(obs,'now',return_value=AT):self.assertEqual(obs.core_native_hook(self.store,'PostToolUse',payload,core),{})
        values=self.read_tool_events();self.assertEqual(len(values),1)
        v=values[0];self.assertEqual((v['conversation_id'],v['step_idx'],v['tool_class'],v['activity_count'],v['tool_error']),(CID,1,'command',1,True))
        raw=''.join(p.read_text() for p in self.store.rglob('*.json'))
        for text in ('SENTINEL','CommandLine','CodeContent','toolCall','transcriptPath','args'):
            self.assertNotIn(text,raw)
    def test_offline_posttool_does_not_lookup_args(self):
        core,payload=self.post_tool_payload()
        class GuardedCall(dict):
            def get(self,key,*default):
                if key=='args':raise AssertionError('args accessed')
                return super().get(key,*default)
            def __getitem__(self,key):
                if key=='args':raise AssertionError('args accessed')
                return super().__getitem__(key)
        payload['toolCall']=GuardedCall(payload['toolCall'])
        with patch.object(obs,'now',return_value=AT):obs.core_native_hook(self.store,'PostToolUse',payload,core)
        self.assertEqual(len(self.read_tool_events()),1)
    def test_offline_posttool_unknown_name_fixed_other(self):
        core,payload=self.post_tool_payload(name='HARMLESS_UNKNOWN_NAME_SENTINEL')
        with patch.object(obs,'now',return_value=AT):obs.core_native_hook(self.store,'PostToolUse',payload,core)
        self.assertEqual(self.read_tool_events()[0]['tool_class'],'other')
        self.assertNotIn('SENTINEL',''.join(p.read_text() for p in self.store.rglob('*.json')))
    def test_offline_posttool_allowlist_categories(self):
        for name,category in obs.TOOL_CLASSES.items():
            self.assertIn(category,obs.TOOL_CLASS_VALUES)
        self.assertEqual(obs.TOOL_CLASSES['manage_task'],'task_control')
        self.assertEqual(obs.TOOL_CLASSES['view_file'],'read');self.assertEqual(obs.TOOL_CLASSES['write_to_file'],'file_write')
    def test_offline_posttool_bad_step_neutral(self):
        core,payload=self.post_tool_payload()
        for step in (True,-1,1000000001,'1',None):
            payload['stepIdx']=step;self.assertEqual(obs.core_native_hook(self.store,'PostToolUse',payload,core),{})
        self.assertFalse(self.store.exists())
    def test_offline_posttool_bad_name_or_shape_neutral(self):
        core,payload=self.post_tool_payload()
        for call in (None,[],{'name':None},{'name':['run_command']},{'name':'x'*129}):
            payload['toolCall']=call;self.assertEqual(obs.core_native_hook(self.store,'PostToolUse',payload,core),{})
        self.assertFalse(self.store.exists())
    def test_offline_posttool_bad_error_type_neutral(self):
        core,payload=self.post_tool_payload();payload['error']={'unused':'HARMLESS_SENTINEL'}
        self.assertEqual(obs.core_native_hook(self.store,'PostToolUse',payload,core),{});self.assertFalse(self.store.exists())
    def test_offline_posttool_wrong_workspace_no_record(self):
        core,payload=self.post_tool_payload();other=self.root/'other';other.mkdir();payload['workspacePaths']=[str(other)]
        obs.core_native_hook(self.store,'PostToolUse',payload,core);self.assertFalse(self.store.exists())
    def test_offline_posttool_write_denied_neutral(self):
        core,payload=self.post_tool_payload()
        with patch.object(obs,'append',side_effect=PermissionError('HARMLESS_SENTINEL')):
            self.assertEqual(obs.core_native_hook(self.store,'PostToolUse',payload,core),{})
    def test_offline_posttool_count_no_helper_or_CI_inference(self):
        core,payload=self.post_tool_payload();self.put_core_conversation()
        with patch.object(obs,'now',return_value=AT):obs.core_native_hook(self.store,'PostToolUse',payload,core)
        r=self.report();self.assertEqual(r['tool_activity']['activity_count'],1);self.assertEqual(r['tool_activity']['class_counts'],{'command':1})
        self.assertEqual(r['tool_activity']['helper_invocation'],'unknown');self.assertEqual(r['worker_state'],'unknown');self.assertEqual(r['model_task_state'],'unknown');self.assertEqual(r['qualification'],'unknown')
    def test_offline_posttool_dedup_steps(self):
        core,payload=self.post_tool_payload()
        with patch.object(obs,'now',return_value=AT):obs.core_native_hook(self.store,'PostToolUse',payload,core)
        first=self.read_tool_events()[0];second=dict(first);second.pop('event_id');second['at']='2026-10-27T12:00:01Z';second['event_id']=obs.hashlib.sha256(obs.canonical(second)).hexdigest()
        result=obs.summarize_tool_activity([first,second],[])
        self.assertEqual(result['activity_count'],1);self.assertEqual(result['duplicate_callbacks'],1)
    def test_offline_posttool_conflict_is_unknown(self):
        core,payload=self.post_tool_payload()
        with patch.object(obs,'now',return_value=AT):obs.core_native_hook(self.store,'PostToolUse',payload,core)
        first=self.read_tool_events()[0];other=dict(first);other.pop('event_id');other['tool_error']=True;other['event_id']=obs.hashlib.sha256(obs.canonical(other)).hexdigest()
        result=obs.summarize_tool_activity([first,other],[]);self.assertEqual(result['state'],'unknown');self.assertIsNone(result['activity_count'])
    def test_offline_posttool_unverified_source_unknown(self):
        core,payload=self.post_tool_payload()
        with patch.object(obs,'now',return_value=AT):obs.core_native_hook(self.store,'PostToolUse',payload,core)
        first=self.read_tool_events()[0];first.pop('event_id');first['origin']='external_report';first['independently_verified']=False
        self.assertEqual(obs.summarize_tool_activity([first],[])['state'],'unknown')
    def test_offline_posttool_missing_is_unknown_not_zero(self):
        result=obs.summarize_tool_activity([],['missing']);self.assertEqual(result['state'],'unknown');self.assertIsNone(result['activity_count'])
    def test_offline_posttool_schema_rejects_extra_contents_and_inflated_count(self):
        kwargs=dict(conversation_id=CID,step_idx=1,tool_class='command',tool_error=False,activity_count=1)
        for extra in ({'command':'HARMLESS_SENTINEL'},{'args':{}},{'activity_count':2},{'tool_error':'false'},{'tool_class':'HARMLESS_SENTINEL'}):
            with self.subTest(extra=extra),self.assertRaises(ValueError):obs.event(RID,REPO,'tool_activity',**dict(kwargs,**extra))
    def test_offline_posttool_no_permission_or_execution_outputs(self):
        core,payload=self.post_tool_payload()
        result=obs.core_native_hook(self.store,'PostToolUse',payload,core)
        self.assertEqual(result,{});self.assertFalse(any(k in result for k in ('decision','overwrite','injectSteps','permissionOverrides','terminationBehavior')))
    def test_offline_posttool_stale_count_unknown(self):
        core,payload=self.post_tool_payload();self.put_core_conversation()
        with patch.object(obs,'now',return_value=AT):obs.core_native_hook(self.store,'PostToolUse',payload,core)
        result=obs.collect(self.store,RID,at='2026-10-27T14:00:00Z')['tool_activity']
        self.assertEqual(result['state'],'unknown');self.assertIsNone(result['activity_count']);self.assertIn('stale',result['reasons'])
    def test_offline_posttool_partial_count_unknown(self):
        core,payload=self.post_tool_payload();self.put_core_conversation()
        with patch.object(obs,'now',return_value=AT):obs.core_native_hook(self.store,'PostToolUse',payload,core)
        rid=str(obs.uuid.uuid5(obs.uuid.NAMESPACE_URL,'faberline/core/'+CID))
        (self.store/'runs'/rid/'events/.partial-observation').write_text('{')
        result=self.report()['tool_activity'];self.assertEqual(result['state'],'unknown');self.assertIn('partial',result['reasons'])
    def test_offline_posttool_cli_bad_stdin_neutral(self):
        source=io.TextIOWrapper(io.BytesIO(b'HARMLESS_SENTINEL_NOT_JSON'))
        with patch.object(obs.sys,'stdin',source),contextlib.redirect_stdout(io.StringIO()) as output:
            self.assertEqual(obs.main(['core-native-hook','--store',str(self.store),'--event','PostToolUse']),0)
        self.assertEqual(json.loads(output.getvalue()),{});self.assertNotIn('SENTINEL',output.getvalue());self.assertFalse(self.store.exists())
    def test_snapshot_does_not_persist_prompt(self):
        source=self.root/'runtime/issue-work-relay/events'; source.mkdir(parents=True)
        raw={'timestampMs':'1793102400000','error':'','payload':{'newConversation':{'prompt':'SECRET','conversationId':CID}}}
        (source/'a.json').write_text(json.dumps(raw)); config=self.root/'config.json'; config.write_text(json.dumps({'sidecars':{'issue-work-relay':{'enabled':True,'private':'SECRET'}}}))
        result=obs.snapshot_sidecars(config,self.root/'runtime',self.store,[REPO]); again=obs.snapshot_sidecars(config,self.root/'runtime',self.store,[REPO])
        self.assertEqual(result,again); self.assertEqual(result[0]['worker_state'],'unknown')
        self.assertNotIn('SECRET',''.join(p.read_text() for p in self.store.rglob('*.json')))
    def test_snapshot_missing_not_idle(self):
        config=self.root/'config.json'; config.write_text('{}')
        result=obs.snapshot_sidecars(config,self.root,self.store,[REPO]); self.assertEqual(result[0]['worker_state'],'unknown')
    def test_receipt_write_and_cli(self):
        self.put('idle',outcome='idle'); receipt=self.report(); path=obs.write_receipt(self.store,receipt)
        self.assertEqual(json.loads(path.read_text()),receipt)
        with contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(obs.main(['report','--store',str(self.store),'--run-id',RID,'--write-receipt']),0)
    def test_original_worker_exit_semantics(self):
        for code in (0,2,3):
            with self.subTest(code=code),patch.object(work,'main',return_value=code),patch.object(work,'observe') as emit:
                self.assertEqual(work.entrypoint(),code); self.assertEqual(emit.call_args.kwargs,{'exit_code':code})
    def test_original_refusal_exit_semantics(self):
        with patch.object(work,'main',side_effect=RuntimeError('existing refusal')),patch.object(work,'observe') as emit,contextlib.redirect_stderr(io.StringIO()):
            self.assertEqual(work.entrypoint(),2); self.assertEqual(emit.call_args.kwargs,{'exit_code':2})
    def test_worker_hook_disabled_avoids_import(self):
        with patch.dict(os.environ,{},clear=True),patch.object(work.importlib.util,'spec_from_file_location') as loader:
            self.assertFalse(work.observe('worker_start')); loader.assert_not_called()
    def test_worker_hook_import_failure_preserves_operation(self):
        with patch.dict(os.environ,ISSUE_OBSERVATION_DIR=str(self.store),ISSUE_OBSERVATION_RUN_ID=RID),patch.object(work.importlib.util,'spec_from_file_location',side_effect=PermissionError('SECRET')):
            self.assertFalse(work.observe('worker_start'))

if __name__=='__main__': unittest.main()
