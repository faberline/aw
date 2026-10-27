"""Offline candidate: separate deterministic issue-comment publisher.

No model, merge, close, labels, arbitrary destinations or persistent store.
Practical deduplication uses authenticated comments, trusted run history and
workflow concurrency. Exactly-once delivery across crash/visibility/history-loss
windows is NOT guaranteed. Unknown writes never license an automatic retry.
"""
import os
import sys
import subprocess
from datetime import datetime
from urllib.parse import quote
from pathlib import Path
import re

# Loaded from the same immutable action tree, never a receipt/PR-selected module.
import importlib.util
_spec = importlib.util.spec_from_file_location('aw_findings_review', Path(__file__).with_name('claude_review.py'))
g = importlib.util.module_from_spec(_spec)
_spec.loader.exec_module(g)


class _QuietTransport:
    """Private publisher modules retain GH stdout contracts, suppress stderr.

    Do not replace the process-wide subprocess module or shared source files.
    Provider error bodies/headers on gh stderr are never diagnostic evidence.
    """
    CalledProcessError = subprocess.CalledProcessError

    @staticmethod
    def check_output(*args, **kwargs):
        kwargs['stderr'] = subprocess.DEVNULL
        return subprocess.check_output(*args, **kwargs)


# These modules were loaded privately through this publisher's immutable tree.
# Only their transport reference changes; GET/POST selection, pagination and
# stdout JSON/log parsing are exactly the existing implementations.
g.ci.subprocess = _QuietTransport()
g.r.subprocess = _QuietTransport()


# Controller-owned boundaries only. No event, API, model or exception text is
# eligible to become a diagnostic field. This is in-process evidence, not a
# durable write journal or permission to retry a prior attempt.
DIAGNOSTIC_MARKER = 'AW_FINDINGS_DIAGNOSTIC_V1 '
STAGES = frozenset(('entry', 'event_read', 'event_validate', 'policy_read',
    'source_verify', 'source_log_read', 'receipt_parse', 'target_validate',
    'publisher_id_validate', 'receipt_verify', 'context_collect',
    'publisher_verify', 'render', 'prewrite_reconcile', 'prewrite_reverify',
    'publisher_reverify', 'post', 'post_reconcile', 'complete', 'unknown'))
REFUSALS = frozenset(('trusted_workflow_run_required', 'findings_caller_identity',
    'findings_oauth_scope_refused', 'findings_wake', 'findings_event_shape',
    'findings_wake_identity', 'findings_target_identity', 'findings_run_identity',
    'findings_policy', 'findings_workflow_identity', 'findings_job_identity',
    'findings_history_time', 'findings_history_incomplete', 'findings_history_identity',
    'findings_history_limit', 'findings_duplicate_receipts', 'findings_comment_identity',
    'findings_comments_shape', 'findings_api_shape', 'findings_body_limit',
    'findings_context_changed', 'findings_prior_attempt_unknown_no_retry',
    'findings_review_changed', 'findings_publisher_changed',
    'findings_write_unknown_no_retry', 'review_record_ambiguous'))


class Diagnostics:
    def __init__(self):
        self.stage = 'entry'
        self.post_attempted = False
        self.confirmed = False

    def mark(self, stage):
        if stage not in STAGES:
            raise ValueError('invalid diagnostic boundary')
        self.stage = stage

    def record(self, error=None):
        reason, refusal = 'none', 'none'
        if isinstance(error, (g.Refused, g.r.Refused)):
            reason = 'refused'
            # Never expose arbitrary Refused text, including shared helper text.
            args = BaseException.args.__get__(error)
            candidate = args[0] if len(args) == 1 and type(args[0]) is str else None
            refusal = candidate if candidate in REFUSALS else 'findings_operation_refused'
        elif isinstance(error, (subprocess.SubprocessError, TimeoutError)):
            reason = 'transport'
        elif isinstance(error, (ValueError, TypeError, KeyError, AttributeError, UnicodeError)):
            reason = 'data'
        elif isinstance(error, OSError):
            reason = 'filesystem'
        elif error is not None:
            reason = 'unexpected'
        attempted = self.post_attempted is not False
        return dict(version=1, stage=self.stage if self.stage in STAGES else 'unknown',
            reason=reason, refusal=refusal, post_attempted=attempted,
            write_outcome='confirmed' if self.confirmed is True else 'unknown' if attempted else 'not_attempted')


def mapping(value):
    g.need(isinstance(value, dict), 'findings_api_shape')
    return value


def safe_json(value):
    # JSON data in a code block: no mentions, HTML, fences or active model links.
    body = g.r.canonical(value)
    for char in ('@', '<', '>', '&', '`'):
        body = body.replace(char, '\\u%04x' % ord(char))
    return body


def render(receipt, issue):
    payload = receipt['payload']; context = payload['context']; result = payload['result']
    g.validate_result(result, context)
    requirements = {r['id']: r for r in context['requirement_plan']['requirements']}
    findings = []
    uncertainties = [dict(kind='contract', detail=v) for v in result['contract_uncertainties']]
    for item in result['requirement_results']:
        if item['status'] == 'missing':
            requirement = requirements[item['id']]
            findings.append(dict(kind=item['status'], requirement_id=item['id'],
                requirement=requirement['requirement'], issue_quote=requirement['issue_quote'],
                detail=item['detail'], locations=item['locations']))
        elif item['status'] in ('ambiguous', 'insufficient_evidence'):
            uncertainties.append(dict(kind=item['status'], requirement_id=item['id'],
                detail=item['detail'], locations=item['locations']))
    for item in result['extra_changes']:
        findings.append(dict(kind='extra', requirement='Outside the explicit issue scope; see requirements below.',
                             locations=[item]))
    record = dict(repo=context['repo'], issue=issue, pr=context['pr'], head=context['head'], base=context['base'],
        review_sha256=receipt['sha256'], producer=payload['producer'], review_status=result['decision'], fit=result['fit'],
        requirements=list(requirements.values()), findings=findings,
        uncertainties=uncertainties, summary=result['summary'])
    marker = '<!-- AW_ISSUE_CONFORMANCE_V1 ' + g.r.digest(record) + ' -->'
    body = marker + '\nIssue-conformance review (CI gates are verified separately).\n```json\n' + safe_json(record) + '\n```'
    g.need(len(body.encode()) <= 60000, 'findings_body_limit')
    return body


def reconcile(api, intent):
    comments = api.pages(intent['target'])
    g.need(isinstance(comments, list) and all(isinstance(c, dict) and isinstance(c.get('user', {}), dict) for c in comments), 'findings_comments_shape')
    matches = [c for c in comments if c.get('body') == intent['body']
               and c.get('user', {}).get('login') == 'github-actions[bot]'
               and c.get('user', {}).get('type') == 'Bot']
    g.need(len(matches) <= 1, 'findings_duplicate_receipts')
    if matches:
        g.need(g.integer(matches[0].get('id')), 'findings_comment_identity')
        return dict(status='confirmed', historical=True, comment_id=matches[0]['id'],
                    issue=intent['issue'], head=intent['head'], base=intent['base'],
                    review_sha256=intent['review_sha256'], producer=intent['producer'])
    return None


def publisher_policy(document):
    g.policy(document)
    p = document['config'].get('claude_findings')
    g.need(g.exact(p, 'version path definition_sha job') and type(p['version']) is int
           and p['version'] == 1 and p['path'] == '.github/workflows/claude-findings.yml'
           and g.sha(p['definition_sha']) and p['job'] == 'publish-findings', 'findings_policy')
    return p


def publication_context(api, repo, document, source, publisher_id, publisher_attempt):
    """Authenticate the current publisher and fully paginate bounded peer history.

    Fixed run-name is only an index. Workflow/path/blob/repo/event identity is
    checked independently. No model field selects run identity or concurrency.
    """
    p = publisher_policy(document)
    g.need(g.integer(publisher_id) and g.integer(publisher_attempt), 'findings_run_identity')
    current = mapping(api.api(f'repos/{repo}/actions/runs/{publisher_id}'))
    meta = mapping(api.api(f'repos/{repo}'))
    mapping(current.get('head_repository'))
    name = f"claude-findings-{source['run_id']}-{source['run_attempt']}"
    g.need(current.get('id') == publisher_id and current.get('run_attempt') == publisher_attempt
           and current.get('event') == 'workflow_run' and current.get('path') == p['path']
           and current.get('head_repository', {}).get('full_name') == repo
           and current.get('head_branch') == meta['default_branch']
           and current.get('display_title') == name and current.get('status') == 'in_progress'
           and g.sha(current.get('head_sha')) and g.integer(current.get('workflow_id')),
           'findings_run_identity')
    workflow = mapping(api.api(f"repos/{repo}/actions/workflows/{current['workflow_id']}"))
    g.need(workflow.get('id') == current['workflow_id'] and workflow.get('path') == p['path'],
           'findings_workflow_identity')
    g.blob(api, repo, p['path'], current['head_sha'], p['definition_sha'])
    g.blob(api, repo, p['path'], document['source_commit'], p['definition_sha'])
    jobs = api.pages(f'repos/{repo}/actions/runs/{publisher_id}/attempts/{publisher_attempt}/jobs', 'jobs')
    g.need(isinstance(jobs, list) and all(isinstance(j, dict) for j in jobs), 'findings_api_shape')
    selected = [j for j in jobs if j.get('name') == p['job']]
    g.need(len(selected) == 1 and selected[0].get('status') == 'in_progress'
           and g.integer(selected[0].get('id')), 'findings_job_identity')
    source_run = mapping(api.api(f"repos/{repo}/actions/runs/{source['run_id']}"))
    created = source_run.get('created_at')
    try:
        g.need(isinstance(created, str), 'findings_history_time')
        datetime.strptime(created, '%Y-%m-%dT%H:%M:%SZ')
    except ValueError:
        raise g.Refused('findings_history_time') from None
    peers, all_ids, total = [], [], None
    for page in range(1, 11):
        url = (f"repos/{repo}/actions/workflows/{current['workflow_id']}/runs"
               f"?event=workflow_run&created={quote('>=' + created, safe='')}&per_page=100&page={page}")
        value = api.api(url)
        batch = value.get('workflow_runs') if isinstance(value, dict) else None
        g.need(isinstance(batch, list) and len(batch) <= 100 and all(isinstance(v, dict) for v in batch)
               and type(value.get('total_count')) is int, 'findings_history_incomplete')
        if total is None: total = value['total_count']
        g.need(value['total_count'] == total and 0 < total <= 1000, 'findings_history_incomplete')
        g.need(all(g.integer(v.get('id')) for v in batch), 'findings_history_identity')
        all_ids.extend(v['id'] for v in batch)
        for run in batch:
            # Any matching title in this workflow is conservatively a prior
            # attempt, even if its historical blob is no longer trusted.
            if run.get('display_title') == name:
                mapping(run.get('head_repository'))
                g.need(g.integer(run.get('id')) and g.integer(run.get('run_number'))
                       and run.get('workflow_id') == current['workflow_id']
                       and run.get('event') == 'workflow_run'
                       and run.get('head_repository', {}).get('full_name') == repo,
                       'findings_history_identity')
                peers.append(run)
        if len(all_ids) == total or len(batch) < 100:
            break
    else:
        raise g.Refused('findings_history_limit')
    # Confirm this run was visible. History inconsistency never grants POST.
    g.need(len(all_ids) == total and len(set(all_ids)) == len(all_ids), 'findings_history_incomplete')
    own = [v for v in peers if v['id'] == publisher_id]
    g.need(len(own) == 1 and own[0].get('run_attempt') == publisher_attempt
           and all(own[0].get(k) == current.get(k) for k in ('run_number', 'head_sha', 'path', 'workflow_id', 'event'))
           and len({v['id'] for v in peers}) == len(peers)
           and len({v['run_number'] for v in peers}) == len(peers), 'findings_history_incomplete')
    first = min(peers, key=lambda v: v['run_number'])
    return dict(run_id=publisher_id, run_attempt=publisher_attempt,
                workflow_id=current['workflow_id'], workflow_sha=p['definition_sha'],
                head=current['head_sha'], job_id=selected[0]['id'],
                may_post=publisher_attempt == 1 and first['id'] == publisher_id)


def publish(api, repo, pr, head, load_document, evaluator, run_id, publisher_id, publisher_attempt, log_reader, diagnostics=None):
    """One bounded POST in an authenticated first-run context; no blind retries.

    Caller workflow MUST serialize by source run+attempt, cancel-in-progress
    false. A duplicate publisher run/rerun only reconciles; absent comment holds.
    History deletion/delayed API visibility can still defeat practical dedupe:
    informational findings do not confer merge/acceptance authority.
    """
    diagnostics = diagnostics or Diagnostics()
    g.need(not os.environ.get('CLAUDE_CODE_OAUTH_TOKEN') and not os.environ.get('ANTHROPIC_API_KEY'),
           'findings_oauth_scope_refused')
    diagnostics.mark('policy_read')
    document = load_document()
    diagnostics.mark('receipt_verify')
    receipt = g.verify_result_receipt(api, repo, pr, head, load_document, evaluator, run_id, log_reader)
    diagnostics.mark('context_collect')
    context, packet = g.collect(api, repo, pr, head, load_document, evaluator,
                               source_plan=receipt['payload']['context']['requirement_plan'])
    g.need(context == receipt['payload']['context'], 'findings_context_changed')
    diagnostics.mark('publisher_verify')
    identity = publication_context(api, repo, document, receipt['payload']['producer'], publisher_id, publisher_attempt)
    diagnostics.mark('render')
    issue = packet['issue']['number']
    intent = dict(repo=repo, pr=pr, head=head, issue=issue, review_sha256=receipt['sha256'],
                  base=context['base'], producer=receipt['payload']['producer'],
                  target=f'repos/{repo}/issues/{issue}/comments', body=render(receipt, issue))
    diagnostics.mark('prewrite_reconcile')
    found = reconcile(api, intent)
    if found:
        diagnostics.confirmed = True
        diagnostics.mark('complete')
        return found
    g.need(identity['may_post'], 'findings_prior_attempt_unknown_no_retry')
    diagnostics.mark('prewrite_reverify')
    again = g.verify_result_receipt(api, repo, pr, head, load_document, evaluator, run_id, log_reader)
    g.need(again == receipt and load_document() == document, 'findings_review_changed')
    diagnostics.mark('publisher_reverify')
    g.need(publication_context(api, repo, document, receipt['payload']['producer'], publisher_id, publisher_attempt)
           == identity, 'findings_publisher_changed')
    diagnostics.mark('post')
    diagnostics.post_attempted = True  # Set BEFORE transport; acceptance remains unknown.
    try:
        api.api(intent['target'], 'POST', {'body': intent['body']})
    except Exception:
        pass  # No exception text, raw response or second POST.
    diagnostics.mark('post_reconcile')
    for _ in range(3):
        found = reconcile(api, intent)
        if found:
            diagnostics.confirmed = True
            diagnostics.mark('complete')
            return found
    raise g.Refused('findings_write_unknown_no_retry')


def main(diagnostics=None):
    diagnostics = diagnostics or Diagnostics()
    g.need(os.environ.get('GITHUB_ACTIONS') == 'true'
           and os.environ.get('GITHUB_EVENT_NAME') == 'workflow_run', 'trusted_workflow_run_required')
    repo, evaluator = os.environ.get('GITHUB_REPOSITORY'), os.environ.get('AW_ACTION_REF')
    g.need(isinstance(repo, str) and re.fullmatch(r'[A-Za-z0-9_.-]+/[A-Za-z0-9_.-]+', repo)
           and g.sha(evaluator), 'findings_caller_identity')
    g.need(not os.environ.get('CLAUDE_CODE_OAUTH_TOKEN') and not os.environ.get('ANTHROPIC_API_KEY'),
           'findings_oauth_scope_refused')
    diagnostics.mark('event_read')
    event = g.ci.strict_json_loads(Path(os.environ['GITHUB_EVENT_PATH']).read_bytes())
    diagnostics.mark('event_validate')
    g.need(isinstance(event, dict) and isinstance(event.get('workflow_run'), dict), 'findings_event_shape')
    wake = event['workflow_run']
    g.need(isinstance(wake.get('head_repository'), dict), 'findings_event_shape')
    g.need(event.get('action') == 'completed' and wake.get('status') == 'completed'
           and wake.get('conclusion') == 'success' and g.integer(wake.get('id')), 'findings_wake')
    load_document = lambda: g.action.trusted_policy(g.ci, repo, '.github/issue-ci-required-gates.json', metadata=True)
    diagnostics.mark('policy_read')
    document = load_document()
    diagnostics.mark('source_verify')
    identity = g.producer(g.ci, repo, document, wake['id'], True)
    g.need(wake.get('workflow_id') == identity['workflow_id'] and wake.get('path') == g.policy(document)['producer']['path']
           and wake.get('run_attempt') == identity['run_attempt'] and wake.get('head_sha') == identity['head']
           and wake.get('head_repository', {}).get('full_name') == repo, 'findings_wake_identity')
    diagnostics.mark('source_log_read')
    log = g.r.job_log(repo, identity['job_id'])
    diagnostics.mark('receipt_parse')
    records = g.r.records(log, g.MARKER)
    g.need(len(records) == 1 and g.exact(records[0], 'payload sha256'), 'review_record_ambiguous')
    diagnostics.mark('target_validate')
    context = mapping(mapping(records[0].get('payload')).get('context'))
    g.need(context.get('repo') == repo and g.integer(context.get('pr')) and g.sha(context.get('head')),
           'findings_target_identity')
    diagnostics.mark('publisher_id_validate')
    publisher_id, attempt = os.environ.get('GITHUB_RUN_ID', ''), os.environ.get('GITHUB_RUN_ATTEMPT', '')
    g.need(re.fullmatch(r'[1-9][0-9]*', publisher_id) and re.fullmatch(r'[1-9][0-9]*', attempt), 'findings_run_identity')
    verified = publish(g.ci, repo, context['pr'], context['head'], load_document, evaluator,
                       wake['id'], int(publisher_id), int(attempt), g.r.job_log, diagnostics=diagnostics)
    print(g.r.canonical(verified))  # fixed keys/int/hex only, no model prose.
    return 0


def run():
    diagnostics = Diagnostics()
    try:
        code = main(diagnostics)
    except Exception as error:
        record = diagnostics.record(error)
        print(DIAGNOSTIC_MARKER + g.r.canonical(record), file=sys.stderr)
        refusal = record['refusal'] if record['reason'] == 'refused' else 'findings_operation_unknown_no_retry'
        print('refused: ' + refusal, file=sys.stderr)
        return 2
    print(DIAGNOSTIC_MARKER + g.r.canonical(diagnostics.record()), file=sys.stderr)
    return code


if __name__ == '__main__':
    sys.exit(run())
