"""AW #88: in-memory API/CLI controls, with real transports disabled."""
import contextlib
import copy
import io
import json
import os
from pathlib import Path
import socket
import subprocess
import tempfile
import unittest
from unittest.mock import patch
from test_claude_skill_findings import PublisherHarness, f, EVALUATOR

SENTINEL = 'private-token-response-context-DO-NOT-PRINT'
DEFAULT_EVENT = object()


class PublisherDiagnosticTests(unittest.TestCase):
    def setUp(self):
        self.h = PublisherHarness(); self.h.produce()
        self.transport = [patch.object(subprocess, 'run', side_effect=AssertionError('network disabled')),
                          patch.object(subprocess, 'check_output', side_effect=AssertionError('network disabled')),
                          patch.object(socket, 'socket', side_effect=AssertionError('network disabled'))]
        for guard in self.transport: guard.start(); self.addCleanup(guard.stop)

    def invoke(self, event=DEFAULT_EVENT, document=None, log=None):
        with tempfile.TemporaryDirectory() as directory:
            path = Path(directory) / 'event.json'
            path.write_text(json.dumps({'action': 'completed', 'workflow_run': self.h.review_run} if event is DEFAULT_EVENT else event))
            env = dict(GITHUB_ACTIONS='true', GITHUB_EVENT_NAME='workflow_run', GITHUB_REPOSITORY='o/r',
                       AW_ACTION_REF=EVALUATOR, GITHUB_EVENT_PATH=str(path), GITHUB_RUN_ID='300', GITHUB_RUN_ATTEMPT='1')
            out, err = io.StringIO(), io.StringIO()
            with patch.dict(os.environ, env, clear=True), patch.object(f.g, 'ci', self.h), \
                 patch.object(f.g.action, 'trusted_policy', side_effect=document or (lambda *a, **k:self.h.document())), \
                 patch.object(f.g.r, 'job_log', side_effect=log or (lambda *a:self.h.log)), \
                 contextlib.redirect_stdout(out), contextlib.redirect_stderr(err):
                code = f.run()
            text = err.getvalue()
            self.assertNotIn(SENTINEL, text)
            records = [json.loads(line[len(f.DIAGNOSTIC_MARKER):]) for line in text.splitlines() if line.startswith(f.DIAGNOSTIC_MARKER)]
            self.assertEqual(len(records), 1)
            record = records[0]
            self.assertIn(record['stage'], f.STAGES)
            self.assertIn(record['reason'], ('none', 'refused', 'transport', 'data', 'filesystem', 'unexpected'))
            self.assertIn(record['refusal'], f.REFUSALS | {'none', 'findings_operation_refused'})
            self.assertIs(type(record['post_attempted']), bool)
            self.assertIn(record['write_outcome'], ('not_attempted', 'unknown', 'confirmed'))
            self.assertEqual(set(record), {'version', 'stage', 'reason', 'refusal', 'post_attempted', 'write_outcome'})
            return code, record, out.getvalue(), text

    def test_success_and_historical_reconciliation(self):
        code, record, out, _ = self.invoke()
        self.assertEqual(code, 0); self.assertEqual(json.loads(out)['comment_id'], 55)
        self.assertEqual(record['stage'], 'complete'); self.assertTrue(record['post_attempted'])
        self.assertEqual(record['write_outcome'], 'confirmed'); self.assertEqual(self.h.post_count, 1)
        _, record, _, _ = self.invoke()
        self.assertFalse(record['post_attempted']); self.assertEqual(record['write_outcome'], 'confirmed')
        self.assertEqual(self.h.post_count, 1)

    def test_root_and_nested_event_shapes_refuse_without_post(self):
        for event in (None, [], 'untrusted', 1, {'workflow_run': None}, {'workflow_run': []},
                      {'workflow_run': dict(self.h.review_run, head_repository=None)}):
            with self.subTest(kind=type(event).__name__):
                code, record, _, _ = self.invoke(event)
                self.assertEqual(code, 2); self.assertEqual(record['stage'], 'event_validate')
                self.assertEqual(record['refusal'], 'findings_event_shape')
                self.assertFalse(record['post_attempted']); self.assertEqual(self.h.post_count, 0)

    def test_policy_api_exception_is_fixed_and_prepost(self):
        def failure(*a, **k): raise RuntimeError(SENTINEL)
        _, record, _, _ = self.invoke(document=failure)
        self.assertEqual((record['stage'], record['reason']), ('policy_read', 'unexpected'))
        self.assertEqual(record['write_outcome'], 'not_attempted'); self.assertEqual(self.h.post_count, 0)

    def test_source_api_shape_and_transport_failures_are_distinct(self):
        original = self.h.api
        for fault, reason in ((None, 'data'), (subprocess.CalledProcessError(1, SENTINEL, output=SENTINEL, stderr=SENTINEL), 'transport')):
            def api(path, method='GET', data=None):
                if path == 'repos/o/r':
                    if isinstance(fault, Exception): raise fault
                    return fault
                return original(path, method, data)
            with patch.object(self.h, 'api', side_effect=api):
                _, record, _, _ = self.invoke()
            self.assertEqual((record['stage'], record['reason']), ('source_verify', reason))
            self.assertFalse(record['post_attempted']); self.assertEqual(self.h.post_count, 0)

    def test_log_transport_and_duplicate_json_failure_do_not_echo(self):
        def failure(*a): raise TimeoutError(SENTINEL)
        _, record, _, _ = self.invoke(log=failure)
        self.assertEqual((record['stage'], record['reason']), ('source_log_read', 'transport'))
        self.h.log = f.g.MARKER + '{"payload":{},"payload":{},"sha256":"' + SENTINEL + '"}'
        _, record, _, _ = self.invoke()
        self.assertEqual((record['stage'], record['reason']), ('receipt_parse', 'refused'))
        self.assertEqual(record['refusal'], 'findings_operation_refused')
        self.assertEqual(self.h.post_count, 0)

    def test_injected_refusal_text_is_never_a_log_code(self):
        def failure(*a, **k): raise f.g.Refused(SENTINEL)
        _, record, _, err = self.invoke(document=failure)
        self.assertEqual(record['refusal'], 'findings_operation_refused')
        self.assertNotIn(SENTINEL, err)

    def test_refusal_string_override_is_never_evaluated(self):
        class ChangingRefusal(f.g.Refused):
            def __str__(self): raise RuntimeError(SENTINEL)
        def failure(*a, **k): raise ChangingRefusal('findings_policy')
        _, record, _, _ = self.invoke(document=failure)
        self.assertEqual(record['refusal'], 'findings_policy')

    def test_private_publisher_transports_suppress_provider_stderr(self):
        quiet_log = f.g.r.job_log
        calls = []
        def transport(*args, **kwargs):
            calls.append(kwargs)
            self.assertEqual(kwargs['stderr'], subprocess.DEVNULL)
            raise subprocess.CalledProcessError(1, SENTINEL, output=SENTINEL, stderr=SENTINEL)
        with patch.object(subprocess, 'check_output', side_effect=transport):
            with self.assertRaises(subprocess.CalledProcessError): f.g.ci.api('repos/o/r')
            _, record, _, err = self.invoke(log=lambda *a:quiet_log(*a))
        self.assertEqual(len(calls), 2)
        self.assertEqual((record['stage'], record['reason']), ('source_log_read', 'transport'))
        self.assertNotIn(SENTINEL, err)

    def test_publisher_null_repo_jobs_and_workflow_shapes_refuse(self):
        original_api, original_pages = self.h.api, self.h.pages
        for path, value in (('repos/o/r/actions/runs/300', None), ('repos/o/r/actions/workflows/40', [])):
            def api(route, method='GET', data=None):
                return value if route == path else original_api(route, method, data)
            with patch.object(self.h, 'api', side_effect=api):
                _, record, _, _ = self.invoke()
            self.assertEqual(record['stage'], 'publisher_verify'); self.assertEqual(self.h.post_count, 0)
        self.h.publisher['head_repository'] = None
        _, record, _, _ = self.invoke(); self.assertEqual(record['refusal'], 'findings_api_shape')
        self.h.publisher['head_repository'] = {'full_name': 'o/r'}
        with patch.object(self.h, 'pages', side_effect=lambda path, key=None: [None] if '/runs/300/attempts/' in path else original_pages(path, key)):
            _, record, _, _ = self.invoke()
        self.assertEqual(record['refusal'], 'findings_api_shape'); self.assertEqual(self.h.post_count, 0)

    def test_prewrite_comments_shape_and_read_failure(self):
        original = self.h.pages
        for value in (None, [None], [{'user': None}]):
            with patch.object(self.h, 'pages', side_effect=lambda path, key=None: value if path.endswith('/comments') else original(path, key)):
                _, record, _, _ = self.invoke()
            self.assertEqual(record['stage'], 'prewrite_reconcile')
            self.assertEqual(record['refusal'], 'findings_comments_shape'); self.assertEqual(self.h.post_count, 0)

    def test_timeout_absent_and_delayed_comments_never_retry_post(self):
        self.h.behavior = 'timeout_before'
        _, record, _, _ = self.invoke()
        self.assertEqual((record['stage'], record['write_outcome']), ('post_reconcile', 'unknown'))
        self.assertTrue(record['post_attempted']); self.assertEqual(self.h.post_count, 1)
        self.h.publisher['run_attempt'] = 2
        _, record, _, _ = self.invoke()
        self.assertFalse(record['post_attempted']); self.assertEqual(self.h.post_count, 1)

    def test_post_transport_error_after_server_write_reconciles(self):
        self.h.behavior = 'timeout_after'
        code, record, _, _ = self.invoke()
        self.assertEqual(code, 0); self.assertEqual(record['write_outcome'], 'confirmed')
        self.assertEqual(self.h.post_count, 1)

    def test_delayed_comment_confirms_on_third_read_without_second_post(self):
        original = self.h.pages
        reads = []
        def pages(path, key=None):
            if path.endswith('/comments') and self.h.post_count:
                reads.append(1)
                if len(reads) < 3: return []
            return original(path, key)
        with patch.object(self.h, 'pages', side_effect=pages): code, record, _, _ = self.invoke()
        self.assertEqual(code, 0); self.assertEqual(record['write_outcome'], 'confirmed')
        self.assertEqual(len(reads), 3); self.assertEqual(self.h.post_count, 1)

    def test_malformed_post_response_still_reconciles_without_retry(self):
        original = self.h.api
        def api(path, method='GET', data=None):
            value = original(path, method, data)
            if method == 'POST': raise ValueError(SENTINEL)
            return value
        with patch.object(self.h, 'api', side_effect=api): code, record, _, _ = self.invoke()
        self.assertEqual(code, 0); self.assertTrue(record['post_attempted'])
        self.assertEqual(record['write_outcome'], 'confirmed'); self.assertEqual(self.h.post_count, 1)

    def test_duplicate_bot_comments_refuse_before_another_post(self):
        self.invoke(); self.h.comments *= 2
        _, record, _, _ = self.invoke()
        self.assertEqual(record['refusal'], 'findings_duplicate_receipts')
        self.assertFalse(record['post_attempted']); self.assertEqual(self.h.post_count, 1)

    def test_reconciliation_failure_after_written_or_unwritten_post_is_unknown(self):
        for written in (False, True):
            self.h = PublisherHarness(); self.h.produce()
            original_api, original_pages = self.h.api, self.h.pages
            def api(path, method='GET', data=None):
                if method == 'POST' and not written:
                    self.h.post_count += 1; raise TimeoutError(SENTINEL)
                return original_api(path, method, data)
            def pages(path, key=None):
                if path.endswith('/comments') and self.h.post_count: raise RuntimeError(SENTINEL)
                return original_pages(path, key)
            with patch.object(self.h, 'api', side_effect=api), patch.object(self.h, 'pages', side_effect=pages):
                _, record, _, _ = self.invoke()
            self.assertEqual(record['stage'], 'post_reconcile'); self.assertEqual(record['reason'], 'unexpected')
            self.assertTrue(record['post_attempted']); self.assertEqual(record['write_outcome'], 'unknown')
            self.assertEqual(self.h.post_count, 1); self.assertEqual(len(self.h.comments), int(written))

    def test_history_duplicate_and_rerun_are_reconciliation_only(self):
        prior = copy.deepcopy(self.h.publisher); prior.update(id=299, run_number=1, status='completed')
        self.h.publisher['run_number'] = 2; self.h.peers.insert(0, prior)
        _, record, _, _ = self.invoke()
        self.assertEqual(record['refusal'], 'findings_prior_attempt_unknown_no_retry')
        self.assertFalse(record['post_attempted']); self.assertEqual(self.h.post_count, 0)

    def test_diagnostic_fields_cannot_be_replaced_with_untrusted_strings(self):
        state = f.Diagnostics(); state.stage = SENTINEL; state.post_attempted = SENTINEL
        record = state.record(ValueError(SENTINEL))
        self.assertEqual(record['stage'], 'unknown'); self.assertTrue(record['post_attempted'])
        self.assertNotIn(SENTINEL, json.dumps(record))

    def test_actual_json_adapter_contract_controls_are_mocked(self):
        ci = f.g.sibling('handoff')
        with patch.object(ci.subprocess, 'check_output', return_value='null'):
            self.assertIsNone(ci.api('repos/o/r'))
        with patch.object(ci.subprocess, 'check_output', return_value='{"id":55}') as transport:
            self.assertEqual(ci.api('repos/o/r/issues/7/comments', 'POST', {'body': 'synthetic'}), {'id':55})
            self.assertEqual(transport.call_args.args[0], ['gh','api','--method','POST','repos/o/r/issues/7/comments','--input','-'])
            self.assertEqual(json.loads(transport.call_args.kwargs['input']), {'body':'synthetic'})


if __name__ == '__main__': unittest.main()
