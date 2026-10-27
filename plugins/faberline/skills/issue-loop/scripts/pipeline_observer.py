#!/usr/bin/env python3
"""Local, opt-in observations. Never a CI gate, lease, or source of authority."""
import argparse
import datetime as dt
import hashlib
import json
import os
from pathlib import Path
import re
import subprocess
import sys
import tempfile
import uuid

SCHEMA = 'aw.pipeline.event/v1'
REPOS = {'faberline/' + x for x in ('core', 'lumen', 'keep', 'tape', 'defer', 'relay', 'mamba', 'som', 'aw')}
STAGES = {'helper_entry', 'helper_launch_error', 'tool_activity', 'session_start', 'session_stop', 'local_candidate', 'local_controls', 'source_read', 'scheduler', 'dispatch', 'conversation', 'worker_start', 'claim', 'finish', 'held', 'refused', 'idle', 'worker_exit', 'service', 'ci', 'review', 'merge'}
OUTCOMES = {'observed', 'started', 'pass', 'fail', 'pending', 'unknown', 'idle', 'busy', 'held', 'refused', 'submitted'}
REASONS = {'none', 'missing', 'stale', 'partial', 'crash', 'invalid', 'network', 'permission_denied', 'helper_missing', 'guard_busy', 'owner_busy', 'handoff_unverified', 'scope_hold', 'dependency_hold', 'no_work', 'worker_refused', 'worker_reported_block', 'ci_failed', 'ci_pending', 'not_run', 'service_unavailable', 'quota_exceeded', 'unschedulable', 'deadline', 'product_not_started', 'head_mismatch', 'read_unavailable', 'model_stop', 'max_steps_exceeded', 'unknown_termination'}
ORIGINS = {'dispatch_wrapper', 'worker_hook', 'external_report', 'scheduler_snapshot', 'github_snapshot', 'app_hook', 'fixture'}
KEYS = {'schema', 'event_id', 'run_id', 'repo', 'at', 'stage', 'outcome', 'reason', 'origin', 'conversation_id', 'task_id', 'issue', 'pr', 'head', 'evidence', 'exit_code', 'receipt_sha256', 'lane', 'evidence_source', 'independently_verified', 'controls_count', 'target_repo', 'fully_idle', 'termination_reason', 'execution_num', 'step_idx', 'tool_class', 'tool_error', 'activity_count'}
LANES = {'agy_app_worker', 'agy_scheduler', 'agy_worker_helper', 'native_codex_worker', 'github', 'external_observation'}
SOURCES = {'native_app_hook', 'scheduler_event', 'helper_receipt', 'native_task_receipt', 'parent_attestation', 'github_api', 'artifact_triage', 'fixture', 'external_report'}
# Fixed categories only. Raw or unrecognized tool names are never persisted.
TOOL_CLASSES = {
    **{name: 'read' for name in ('view_file', 'list_dir', 'find_by_name', 'grep_search', 'search_web', 'read_url_content')},
    **{name: 'file_write' for name in ('write_to_file', 'replace_file_content', 'multi_replace_file_content')},
    'run_command': 'command', 'manage_task': 'task_control', 'schedule': 'scheduling',
    **{name: 'coordination' for name in ('invoke_subagent', 'define_subagent', 'send_message', 'manage_subagents')},
    **{name: 'permission' for name in ('list_permissions', 'ask_permission')},
    **{name: 'interaction' for name in ('ask_question', 'generate_image')},
}
TOOL_CLASS_VALUES = set(TOOL_CLASSES.values()) | {'other'}

UUID = re.compile(r'[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\Z')
HEX = re.compile(r'[0-9a-f]{40}\Z')


def now():
    return dt.datetime.now(dt.timezone.utc).isoformat().replace('+00:00', 'Z')


def timestamp(value):
    if not isinstance(value, str) or len(value) > 40:
        raise ValueError('invalid timestamp')
    result = dt.datetime.fromisoformat(value.replace('Z', '+00:00'))
    if result.utcoffset() != dt.timedelta(0):
        raise ValueError('timestamp must be UTC')
    return result


def canonical(value):
    return json.dumps(value, sort_keys=True, separators=(',', ':'), ensure_ascii=True).encode()


def identifier(value):
    return isinstance(value, str) and bool(UUID.fullmatch(value))


def evidence_url(value, repo):
    if not isinstance(value, str) or len(value) > 350:
        return False
    prefix = 'https://github.com/' + repo + '/'
    if not value.startswith(prefix):
        return False
    return bool(re.fullmatch(r'(?:issues/[1-9][0-9]*(?:#issuecomment-[0-9]+)?|pull/[1-9][0-9]*(?:#issuecomment-[0-9]+)?|actions/runs/[1-9][0-9]*(?:/job/[1-9][0-9]*)?|commit/[0-9a-f]{40})', value[len(prefix):]))


def validate(event):
    if not isinstance(event, dict) or set(event) - KEYS:
        raise ValueError('unknown event fields; raw messages are not accepted')
    required = {'schema', 'run_id', 'repo', 'at', 'stage', 'outcome', 'reason', 'origin', 'evidence'}
    if not required <= event.keys() or event['schema'] != SCHEMA:
        raise ValueError('event schema')
    if not identifier(event['run_id']) or event['repo'] not in REPOS:
        raise ValueError('run/repo identity')
    timestamp(event['at'])
    if event.get('lane') not in LANES or event.get('evidence_source') not in SOURCES or type(event.get('independently_verified')) is not bool:
        raise ValueError('explicit provenance required')
    if 'step_idx' in event and (type(event['step_idx']) is not int or not 0 <= event['step_idx'] <= 1000000000):
        raise ValueError('step index')
    if 'tool_class' in event and event['tool_class'] not in TOOL_CLASS_VALUES:
        raise ValueError('fixed tool category')
    if 'tool_error' in event and type(event['tool_error']) is not bool:
        raise ValueError('tool error boolean')
    if 'activity_count' in event and (type(event['activity_count']) is not int or event['activity_count'] != 1):
        raise ValueError('one observation per callback')
    if event['stage'] == 'tool_activity' and not {'conversation_id', 'step_idx', 'tool_class', 'tool_error', 'activity_count'} <= event.keys():
        raise ValueError('tool metadata fields required')
    if 'fully_idle' in event and type(event['fully_idle']) is not bool:
        raise ValueError('fully idle boolean required')
    if 'execution_num' in event and (type(event['execution_num']) is not int or event['execution_num'] < 0):
        raise ValueError('execution number')
    if 'termination_reason' in event and event['termination_reason'] not in {'model_stop', 'max_steps_exceeded', 'error', 'unknown'}:
        raise ValueError('termination enum')
    if event['stage'] == 'session_stop' and not {'fully_idle', 'termination_reason'} <= event.keys():
        raise ValueError('native stop requires idle and termination state')
    if 'controls_count' in event and (type(event['controls_count']) is not int or event['controls_count'] < 0):
        raise ValueError('control count')
    if 'target_repo' in event and event['target_repo'] not in REPOS:
        raise ValueError('target repository')
    if event['stage'] not in STAGES or event['outcome'] not in OUTCOMES or event['reason'] not in REASONS or event['origin'] not in ORIGINS:
        raise ValueError('fixed enums required')
    if event['stage'] in {'conversation','session_start','session_stop'} and 'conversation_id' not in event:
        raise ValueError('native conversation identity required')
    if 'conversation_id' in event and not identifier(event['conversation_id']):
        raise ValueError('conversation identity')
    if 'task_id' in event and (not isinstance(event['task_id'], str) or not re.fullmatch(r'[0-9a-f-]{36}|task-[0-9]{1,12}', event['task_id'])):
        raise ValueError('task identity')
    for field in ('issue', 'pr'):
        if field in event and (type(event[field]) is not int or event[field] < 1):
            raise ValueError('issue/pr identity')
    if 'head' in event and (not isinstance(event['head'], str) or not HEX.fullmatch(event['head'])):
        raise ValueError('head identity')
    if event['stage'] in {'ci', 'review', 'merge'} and not {'pr', 'head'} <= event.keys():
        raise ValueError('head-bound stage requires PR and HEAD')
    if 'exit_code' in event and (type(event['exit_code']) is not int or not -255 <= event['exit_code'] <= 255):
        raise ValueError('exit code')
    if 'receipt_sha256' in event and not re.fullmatch(r'[0-9a-f]{64}', str(event['receipt_sha256'])):
        raise ValueError('receipt hash')
    if not isinstance(event['evidence'], list) or len(event['evidence']) > 16 or not all(evidence_url(v, event['repo']) for v in event['evidence']):
        raise ValueError('unsafe evidence URL')
    if 'event_id' in event:
        payload = {k: v for k, v in event.items() if k != 'event_id'}
        if event['event_id'] != hashlib.sha256(canonical(payload)).hexdigest():
            raise ValueError('event content digest mismatch')
    return event


def event(run_id, repo, stage, outcome='observed', reason='none', origin='external_report', **subject):
    value = dict(schema=SCHEMA, run_id=run_id, repo=repo, at=subject.pop('at', now()), stage=stage, outcome=outcome, reason=reason, origin=origin, evidence=subject.pop('evidence', []))
    defaults = {'scheduler_snapshot': ('agy_scheduler', 'scheduler_event'), 'worker_hook': ('agy_worker_helper', 'helper_receipt'), 'github_snapshot': ('github', 'github_api'), 'fixture': ('external_observation', 'fixture'), 'app_hook': ('agy_app_worker', 'native_app_hook')}
    lane, source = defaults.get(origin, ('external_observation', 'external_report'))
    value.update(lane=subject.pop('lane', lane), evidence_source=subject.pop('evidence_source', source), independently_verified=subject.pop('independently_verified', False))
    value.update({k: v for k, v in subject.items() if v is not None})
    validate(value)
    value['event_id'] = hashlib.sha256(canonical(value)).hexdigest()
    return value


def checked_path(path):
    if '..' in Path(path).parts:
        raise ValueError('parent traversal')
    path = Path(os.path.abspath(path))
    # macOS system aliases are stable; user-controlled symlink ancestors aren't.
    aliases = {Path('/tmp'): Path('/private/tmp'), Path('/var'): Path('/private/var')}
    for part in reversed((path,) + tuple(path.parents)):
        if part.is_symlink() and not (part in aliases and part.resolve() == aliases[part]):
            raise ValueError('symlink path component')
    return path


def safe_directory(path):
    path = checked_path(path)
    path.mkdir(parents=True, exist_ok=True, mode=0o700)
    checked_path(path)
    return path


def append(store, value):
    validate(value)
    if 'event_id' not in value:
        raise ValueError('content digest required')
    root = safe_directory(store).resolve()
    directory = safe_directory(safe_directory(root / 'runs') / value['run_id'])
    directory = safe_directory(directory / 'events')
    target = directory / (value['event_id'] + '.json')
    raw = canonical(value) + b'\n'
    if target.is_symlink():
        raise ValueError('symlink event')
    if target.exists():
        if target.read_bytes() != raw:
            raise ValueError('event collision')
        return target
    fd, temporary = tempfile.mkstemp(prefix='.partial-', dir=directory)
    try:
        with os.fdopen(fd, 'wb') as f:
            f.write(raw); f.flush(); os.fsync(f.fileno())
        os.chmod(temporary, 0o600)
        try:
            os.link(temporary, target)  # no overwrite, even with concurrent writers
        except FileExistsError:
            if target.is_symlink() or target.read_bytes() != raw:
                raise ValueError('concurrent event collision')
    finally:
        os.unlink(temporary)
    return target


def collect(store, run_id, max_age=3600, at=None):
    if not identifier(run_id) or max_age < 1:
        raise ValueError('run identity/age')
    current = timestamp(at or now())
    directory = Path(store) / 'runs' / run_id / 'events'
    reasons, values, seen, duplicates = [], [], set(), 0
    try:
        directory = checked_path(directory)
        unsafe_path = False
    except ValueError:
        unsafe_path = True
    if unsafe_path:
        reasons.append('invalid')
    elif not directory.exists():
        reasons.append('missing')
    else:
        try:
            files = list(directory.iterdir())
            if len(files) > 10000:
                raise ValueError('event bound')
            for path in files:
                if path.name.startswith('.partial-'):
                    reasons.append('partial'); continue
                if path.is_symlink() or not path.is_file() or path.stat().st_size > 65536:
                    raise ValueError('unsafe event')
                item = validate(json.loads(path.read_text()))
                if item['run_id'] != run_id or 'event_id' not in item:
                    raise ValueError('run mismatch')
                if item['event_id'] in seen:
                    duplicates += 1; continue
                seen.add(item['event_id']); values.append(item)
        except PermissionError:
            reasons.append('permission_denied')
        except (ValueError, OSError, TypeError, KeyError, OverflowError):
            reasons.append('invalid')
    values.sort(key=lambda x: (timestamp(x['at']), x['event_id']))
    repos = {v['repo'] for v in values}
    if len(repos) > 1:
        reasons.append('invalid')
    if any(timestamp(v['at']) > current + dt.timedelta(seconds=30) for v in values):
        reasons.append('invalid')
    mapping_bad = bool(reasons)
    if values and (current - timestamp(values[-1]['at'])).total_seconds() > max_age:
        reasons.append('stale')
    progress = [v for v in values if v['stage'] in {'worker_start', 'claim', 'finish', 'held', 'refused', 'idle'}]
    lifecycle_times = [timestamp(v['at']) for v in progress]
    if len(set(lifecycle_times)) != len(lifecycle_times):
        reasons.append('partial')  # arrival/digest ordering is not causal ordering
    if progress and (current - timestamp(progress[-1]['at'])).total_seconds() > max_age:
        reasons.append('stale')
    bindings = {(v.get('pr'), v.get('head')) for v in values if v['stage'] in {'ci', 'review', 'merge'}}
    if progress and progress[-1].get('pr') and progress[-1].get('head'):
        bindings.add((progress[-1]['pr'], progress[-1]['head']))
    if len(bindings) > 1:
        reasons.append('head_mismatch')
    terminal = bool(progress and progress[-1]['stage'] in {'finish', 'held', 'refused', 'idle'})
    if not terminal:
        reasons.append('partial' if progress else 'missing')
    exits = [v for v in values if v['stage'] == 'worker_exit']
    if exits and exits[-1].get('exit_code', 0) != 0 and terminal and progress[-1]['stage'] == 'finish':
        reasons.append('partial')
    state = progress[-1]['stage'] if progress else 'unknown'
    if reasons:
        state = 'unknown'
    mappings = [v for v in values if v['stage'] == 'conversation' and v['origin'] in {'dispatch_wrapper', 'scheduler_snapshot'} and v['lane'] == 'agy_scheduler' and v['evidence_source'] == 'scheduler_event' and v['independently_verified'] is True and 'receipt_sha256' in v]
    sessions, session_reasons = native_session_reports(store, next(iter(repos)) if len(repos) == 1 else None, [] if mapping_bad else [v['conversation_id'] for v in mappings], current, max_age)
    if mapping_bad:
        session_reasons = sorted(set(session_reasons + ['invalid']))
    tool_values, tool_reasons = native_session_reports(store, next(iter(repos)) if len(repos) == 1 else None, [] if mapping_bad else [v['conversation_id'] for v in mappings], current, max_age, stages={'tool_activity'})
    if mapping_bad:
        tool_reasons = sorted(set(tool_reasons + ['invalid']))
    tool_activity = summarize_tool_activity(tool_values, tool_reasons)
    model_state = 'unknown'
    if sessions and not session_reasons:
        last = sessions[-1]
        model_state = ('stop_observed_fully_idle' if last.get('fully_idle') else 'stop_observed_background_pending') if last['stage'] == 'session_stop' else 'start_observed_no_stop'
    return dict(schema='aw.pipeline.receipt/v1', run_id=run_id, repo=next(iter(repos)) if len(repos) == 1 else None,
                observed_at=at or now(), event_count=len(values), duplicates=duplicates,
                reasons=sorted(set(reasons)), worker_state=state,
                last_worker_report=progress[-1] if progress else None,
                terminal_observed=terminal and not reasons,
                conversation_created=any(v['stage'] == 'conversation' for v in values),
                qualification='unknown', gate_authority=False,
                worker_scope='issue-work-helper', model_task_state=model_state,
                native_session_reports=sessions, native_session_reasons=session_reasons, tool_activity=tool_activity, native_session_scope='app_execution_loop',
                candidate_reports=[v for v in values if v['stage'] in {'local_candidate', 'local_controls'}],
                helper_entry_reports=[v for v in values if v['stage'] in {'helper_entry', 'helper_launch_error'}],
                lanes=sorted({v['lane'] for v in values}),
                ci_review_merge_reports=[v for v in values if v['stage'] in {'ci', 'review', 'merge'}],
                events=values)


def write_receipt(store, receipt):
    if not identifier(receipt.get('run_id')):
        raise ValueError('receipt identity')
    root = safe_directory(store)
    directory = safe_directory(safe_directory(root / 'runs') / receipt['run_id'])
    target = directory / 'receipt.json'
    if target.is_symlink():
        raise ValueError('symlink receipt')
    fd, temporary = tempfile.mkstemp(prefix='.receipt-', dir=directory)
    try:
        with os.fdopen(fd, 'wb') as stream:
            stream.write(canonical(receipt) + b'\n'); stream.flush(); os.fsync(stream.fileno())
        os.chmod(temporary, 0o600)
        os.replace(temporary, target)
    finally:
        if os.path.exists(temporary):
            os.unlink(temporary)
    return target


def worker_event(stage, outcome='observed', reason='none', **subject):
    """Opt-in; diagnostics must never change a worker command's outcome."""
    store, run_id, repo = (os.getenv(k) for k in ('ISSUE_OBSERVATION_DIR', 'ISSUE_OBSERVATION_RUN_ID', 'GH_REPO'))
    if not store or not run_id or not repo:
        return False
    try:
        worktree = subject.pop('worktree', None)
        if worktree:
            try:
                subject['head'] = subprocess.check_output(['git', '--no-optional-locks', '-c', 'core.fsmonitor=false', '-C', str(worktree), 'rev-parse', 'HEAD'], text=True, timeout=3).strip()
            except (OSError, subprocess.SubprocessError):
                pass
        cid = os.getenv('ISSUE_OBSERVATION_CONVERSATION_ID')
        if cid:
            subject['conversation_id'] = cid
        append(store, event(run_id, repo, stage, outcome, reason, 'worker_hook', **subject))
        return True
    except Exception:
        return False  # no raw exceptions, no changed exit code, no retries


def prepare_run(repo):
    """Produce a correlation contract for a native dispatcher, never execute it."""
    if repo not in REPOS - {'faberline/aw'}:
        raise ValueError('AW is not an automated development target')
    return dict(run_id=str(uuid.uuid4()), repo=repo, schema=SCHEMA,
                external_model_cli='disabled', model_invoked=False,
                worker_result='unknown', live_wiring=False)


def begin_native_dispatch(store, repo):
    """Hook for an existing native dispatcher; does not itself dispatch anything."""
    contract = prepare_run(repo)
    try:
        append(store, event(contract['run_id'], repo, 'dispatch', 'started', origin='dispatch_wrapper'))
        contract['observation_recorded'] = True
    except (OSError, ValueError, TypeError):
        contract['observation_recorded'] = False
    return contract


def end_native_dispatch(store, contract, conversation_id=None, exit_code=None):
    """Consume the caller's observed result, never send/retry or change its exit."""
    try:
        if identifier(conversation_id) and exit_code == 0:
            value = event(contract['run_id'], contract['repo'], 'conversation', origin='dispatch_wrapper', conversation_id=conversation_id, exit_code=exit_code)
        else:
            value = event(contract['run_id'], contract['repo'], 'dispatch', 'unknown', 'read_unavailable', 'dispatch_wrapper', exit_code=exit_code)
        append(store, value)
        return True
    except (OSError, ValueError, TypeError, KeyError):
        return False


def dispatch_core_sidecar(store, prompt_file, event_dir, execute=False, runner=None):
    """Single existing Core native-app dispatch; never a standalone model CLI."""
    repo = 'faberline/core'
    prompt_file = checked_path(prompt_file)
    event_dir = checked_path(event_dir)
    if prompt_file.stat().st_size > 262144:
        raise ValueError('prompt bound')
    prompt = prompt_file.read_text()
    app_agentapi = Path.home() / '.gemini/antigravity/bin/agentapi'
    expected_events = Path.home() / '.gemini/antigravity/sidecar_data/issue-work-core/events'
    if event_dir != expected_events:
        raise ValueError('Core event path required')
    if not execute:
        return dict(repo=repo, dry_run=True, model_invoked=False,
                    native_interface='antigravity-app-sidecar-agentapi', external_model_cli='disabled'), 0
    # This documented sidecar variable identifies ordinary managed execution.
    # Never inspect authentication/environment internals or create a context.
    data_dir = os.getenv('ANTIGRAVITY_EXECUTABLE_DATA_DIR', '')
    if not data_dir or checked_path(data_dir) != event_dir.parent / 'data':
        raise ValueError('managed Core sidecar context required')
    if not app_agentapi.is_file():
        raise ValueError('app sidecar agentapi unavailable; no fallback')
    contract = begin_native_dispatch(store, repo)
    rid = contract['run_id']
    marker = '<!-- aw-observation-run:' + rid + ' -->'
    handoff = ('\n\n' + marker + '\nObservation handoff only; no new work permission. '
               'Preserve all existing preflight, owner, lease and test rules. '
               'For existing issue-work helper commands export these exact correlation values: '
               + json.dumps(dict(ISSUE_OBSERVATION_DIR=str(store), ISSUE_OBSERVATION_RUN_ID=rid, GH_REPO=repo))
               + '. Do not create extra work or tests to obtain a receipt. Missing boundaries remain unknown.')
    runner = runner or subprocess.run
    try:
        result = runner([str(app_agentapi), 'new-conversation', prompt + handoff],
                        stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, check=False)
    except (OSError, subprocess.SubprocessError):
        end_native_dispatch(store, contract)
        return dict(run_id=rid, repo=repo, outcome='unknown', reason='read_unavailable', model_result='unknown'), 2
    matches = {}
    try:
        files = list(event_dir.iterdir())
        if len(files) > 10000:
            raise ValueError('event bound')
        for path in files:
            if path.is_symlink() or not path.is_file() or path.stat().st_size > 1048576:
                continue
            raw = path.read_bytes(); value = json.loads(raw)
            if not isinstance(value, dict) or value.get('error'):
                continue
            payload = value.get('payload', {})
            item = payload.get('newConversation', {}) if isinstance(payload, dict) else {}
            if not isinstance(item, dict) or marker not in item.get('prompt', ''):
                continue
            cid = item.get('conversationId')
            if not identifier(cid):
                continue
            at = dt.datetime.fromtimestamp(int(value['timestampMs']) / 1000, dt.timezone.utc).isoformat()
            matches[cid] = (at, hashlib.sha256(raw).hexdigest())
        if len(matches) != 1:
            raise ValueError('missing/ambiguous actual native event')
        cid, (at, digest) = next(iter(matches.items()))
        append(store, event(rid, repo, 'conversation', origin='dispatch_wrapper', at=at,
                            lane='agy_scheduler', evidence_source='scheduler_event',
                            independently_verified=True, conversation_id=cid,
                            receipt_sha256=digest, exit_code=result.returncode))
    except (OSError, ValueError, TypeError, KeyError, OverflowError):
        cid = None
        end_native_dispatch(store, contract, exit_code=result.returncode)
    # Preserve original app command exit; no send retry, no raw output.
    return dict(run_id=rid, repo=repo, conversation_id=cid, worker_result='unknown',
                model_invoked=True, native_interface='antigravity-app-sidecar-agentapi'), result.returncode


def core_workspace_bound(paths, core_root=None):
    """Validate only normal Git identity metadata, never processes or transcripts."""
    core_root = checked_path(core_root or Path.home() / 'faberlines/core')
    common = core_root / '.git'
    if not common.is_dir() or common.is_symlink() or not isinstance(paths, list) or not 1 <= len(paths) <= 16:
        return False
    for raw in paths:
        if not isinstance(raw, str) or not Path(raw).is_absolute():
            return False
        workspace = checked_path(raw)
        if not workspace.is_dir() or not workspace.is_relative_to(core_root):
            return False
        marker = None
        for directory in (workspace,) + tuple(workspace.parents):
            if not directory.is_relative_to(core_root):
                break
            if (directory / '.git').exists():
                marker = directory / '.git'; break
        if marker == common:
            continue
        if marker is None or marker.is_symlink() or not marker.is_file() or marker.stat().st_size > 2048:
            return False
        text = marker.read_text().strip()
        if not text.startswith('gitdir: '):
            return False
        admin = checked_path((marker.parent / text[8:]).absolute())
        if admin.parent != common / 'worktrees' or not admin.is_dir():
            return False
        backlink, commondir = admin / 'gitdir', admin / 'commondir'
        if any(p.is_symlink() or not p.is_file() or p.stat().st_size > 2048 for p in (backlink, commondir)):
            return False
        if Path(backlink.read_text().strip()) != marker:
            return False
        if (admin / commondir.read_text().strip()).resolve() != common.resolve():
            return False
    return True


def core_native_hook(store, kind, payload, core_root=None):
    """Native app callback; neutral even if observation is malformed/denied."""
    neutral = {'decision': ''} if kind == 'Stop' else {}
    try:
        if kind not in {'SessionStart', 'Stop', 'PostToolUse'} or not isinstance(payload, dict):
            return neutral
        cid = payload.get('conversationId')
        if not identifier(cid) or not core_workspace_bound(payload.get('workspacePaths'), core_root):
            return neutral
        # JSON stdin has already been received/parsed. Never inspect args,
        # transcript/artifacts/modelName, command text or error contents here.
        repo = 'faberline/core'
        rid = str(uuid.uuid5(uuid.NAMESPACE_URL, repo + '/' + cid))
        fields = dict(conversation_id=cid, independently_verified=True)
        reason = 'none'
        if kind == 'PostToolUse':
            call = payload.get('toolCall')
            step = payload.get('stepIdx')
            if not isinstance(call, dict) or type(step) is not int or not 0 <= step <= 1000000000:
                return neutral
            name = call.get('name')
            if not isinstance(name, str) or len(name) > 128 or ('error' in payload and not isinstance(payload['error'], str)):
                return neutral
            fields.update(step_idx=step, tool_class=TOOL_CLASSES.get(name, 'other'), tool_error=bool(payload.get('error', '')), activity_count=1)
        if kind == 'Stop':
            if type(payload.get('fullyIdle')) is not bool or type(payload.get('executionNum')) is not int or payload['executionNum'] < 0:
                return neutral
            termination = payload.get('terminationReason')
            termination = termination if termination in {'model_stop', 'max_steps_exceeded', 'error'} else 'unknown'
            reason = {'model_stop':'model_stop', 'max_steps_exceeded':'max_steps_exceeded', 'error':'crash', 'unknown':'unknown_termination'}[termination]
            if payload.get('error'):
                termination, reason = 'error', 'crash'
            fields.update(fully_idle=payload['fullyIdle'], termination_reason=termination, execution_num=payload['executionNum'])
        append(store, event(rid, repo, {'SessionStart':'session_start', 'Stop':'session_stop', 'PostToolUse':'tool_activity'}[kind], 'observed', reason, 'app_hook', **fields))
    except Exception:
        pass
    return neutral  # no injectSteps, permission override, continue, or changed exit


def native_session_reports(store, repo, cids, current, max_age, stages=None):
    """Join only by actual observed conversation identity, never latest/age guesses."""
    values, reasons = [], []
    stages = stages or {'session_start', 'session_stop'}
    if not stages <= {'session_start', 'session_stop', 'tool_activity'}:
        raise ValueError('native stage selection')
    cids = set(cids)
    if len(cids) != 1 or repo != 'faberline/core':
        return [], ['missing']
    cid = next(iter(cids))
    rid = str(uuid.uuid5(uuid.NAMESPACE_URL, repo + '/' + cid))
    try:
        directory = checked_path(Path(store) / 'runs' / rid / 'events')
        files = list(directory.iterdir())
        if len(files) > 1000:
            raise ValueError('native event bound')
        seen = set()
        for path in files:
            if path.name.startswith('.partial-'):
                reasons.append('partial'); continue
            if path.is_symlink() or not path.is_file() or path.stat().st_size > 65536:
                raise ValueError('unsafe native event')
            item = validate(json.loads(path.read_text()))
            if item['stage'] not in stages:
                continue
            if (item['run_id'] != rid or item['repo'] != repo or item.get('conversation_id') != cid
                    or item['origin'] != 'app_hook' or item['lane'] != 'agy_app_worker'
                    or item['evidence_source'] != 'native_app_hook' or item['independently_verified'] is not True or 'event_id' not in item):
                raise ValueError('native identity mismatch')
            if item['event_id'] not in seen:
                values.append(item); seen.add(item['event_id'])
    except FileNotFoundError:
        reasons.append('missing')
    except (ValueError, TypeError, OSError, KeyError):
        reasons.append('invalid')
    values.sort(key=lambda v: (timestamp(v['at']), v['event_id']))
    times = [timestamp(v['at']) for v in values]
    if len(times) != len(set(times)):
        reasons.append('partial')
    if times and any(t > current + dt.timedelta(seconds=30) for t in times):
        reasons.append('invalid')
    if times and (current - times[-1]).total_seconds() > max_age:
        reasons.append('stale')
    if not values:
        reasons.append('missing')
    return values, sorted(set(reasons))


def summarize_tool_activity(values, reasons):
    """Deduplicate metadata only; no command or helper/test inference."""
    by_step, duplicates = {}, 0
    try:
        for value in values:
            validate(value)
            if (value['stage'] != 'tool_activity' or value['origin'] != 'app_hook'
                    or value['lane'] != 'agy_app_worker' or value['evidence_source'] != 'native_app_hook'
                    or value['independently_verified'] is not True):
                raise ValueError('unverified activity source')
            key = (value['conversation_id'], value['step_idx'])
            item = (value['tool_class'], value['tool_error'])
            if key in by_step:
                if by_step[key] != item:
                    raise ValueError('conflicting activity metadata')
                duplicates += 1
            by_step[key] = item
    except (ValueError, TypeError, KeyError):
        reasons = list(reasons) + ['invalid']
    if not values:
        reasons = list(reasons) + ['missing']
    unknown = bool(reasons)
    return dict(state='unknown' if unknown else 'observed',
                activity_count=None if unknown else len(by_step),
                error_count=None if unknown else sum(error for _, error in by_step.values()),
                class_counts={} if unknown else {name:sum(kind == name for kind, _ in by_step.values()) for name in sorted(TOOL_CLASS_VALUES) if any(kind == name for kind, _ in by_step.values())},
                duplicate_callbacks=duplicates, reasons=sorted(set(reasons)),
                helper_invocation='unknown', qualification='unknown', coverage='observed_callbacks_only')


def snapshot_sidecars(config, runtime, store, repos):
    """Read only documented configuration and scheduler events, never chat state."""
    config = json.loads(checked_path(config).read_text())
    results = []
    for repo in repos:
        if repo not in REPOS - {'faberline/aw'}:
            raise ValueError('snapshot repository')
        name = 'issue-work-' + repo.split('/')[1]
        try:
            entry = config['sidecars'][name]
            if not isinstance(entry, dict):
                raise ValueError('sidecar shape')
            if entry.get('enabled') is not True:
                raise ValueError('not active')
            directory = checked_path(Path(runtime) / name / 'events')
            if directory.is_symlink():
                raise ValueError('symlink source')
            files = list(directory.iterdir())
            if len(files) > 10000 or any(p.is_symlink() for p in files):
                raise ValueError('source bound or symlink')
            files = [p for p in files if p.is_file()]
            latest = max(files, key=lambda p: p.stat().st_mtime)
            if latest.stat().st_size > 1048576:
                raise ValueError('source bound')
            raw = latest.read_bytes(); source = json.loads(raw)
            if not isinstance(source, dict):
                raise ValueError('scheduler event shape')
            if source.get('error'):
                raise ValueError('scheduler error')
            cid = source['payload']['newConversation']['conversationId']
            if not identifier(cid):
                raise ValueError('conversation identity')
            rid = str(uuid.uuid5(uuid.NAMESPACE_URL, repo + '/' + cid))
            at = dt.datetime.fromtimestamp(int(source['timestampMs']) / 1000, dt.timezone.utc).isoformat()
            append(store, event(rid, repo, 'scheduler', origin='scheduler_snapshot', at=at, receipt_sha256=hashlib.sha256(raw).hexdigest()))
            append(store, event(rid, repo, 'conversation', origin='scheduler_snapshot', at=at, conversation_id=cid))
            results.append(dict(repo=repo, run_id=rid, conversation_id=cid, worker_state='unknown'))
        except (ValueError, OSError, TypeError, KeyError, OverflowError):
            results.append(dict(repo=repo, worker_state='unknown', reason='read_unavailable'))
    return results


def snapshot_pr(store, repo, pr, run_id, reader=None):
    """Read public GitHub object shapes; never derive required-gate qualification."""
    if repo not in REPOS or type(pr) is not int or pr < 1 or not identifier(run_id):
        raise ValueError('GitHub snapshot identity')
    def gh_read(endpoint):
        raw = subprocess.check_output(['gh', 'api', '--method', 'GET', endpoint], stderr=subprocess.DEVNULL, timeout=20)
        if len(raw) > 4194304:
            raise ValueError('GitHub response bound')
        return json.loads(raw)
    reader = reader or gh_read
    evidence = ['https://github.com/' + repo + '/pull/' + str(pr)]
    try:
        pull = reader(f'repos/{repo}/pulls/{pr}')
        if pull['number'] != pr or pull['base']['repo']['full_name'] != repo:
            raise ValueError('GitHub repository binding')
        head = pull['head']['sha']
        if not isinstance(head, str) or not HEX.fullmatch(head):
            raise ValueError('GitHub head binding')
        # Fetch every checks page without an unbounded walk. No checks is UNKNOWN.
        checks, page, total = [], 1, None
        while page <= 50:
            value = reader(f'repos/{repo}/commits/{head}/check-runs?per_page=100&page={page}')
            if not isinstance(value, dict):
                raise ValueError('check response shape')
            if type(value.get('total_count')) is not int or not isinstance(value.get('check_runs'), list):
                raise ValueError('check response shape')
            if total is not None and total != value['total_count']:
                raise ValueError('check inventory changed')
            total = value['total_count']; items = value['check_runs']; checks.extend(items)
            if len(checks) >= total:
                break
            if not items:
                raise ValueError('partial check inventory')
            page += 1
        if len(checks) != total:
            raise ValueError('partial check inventory')
        if any(not isinstance(c, dict) or c.get('head_sha') != head for c in checks):
            raise ValueError('check head mismatch')
        fresh = reader(f'repos/{repo}/pulls/{pr}')
        if fresh['head']['sha'] != head or fresh['base']['repo']['full_name'] != repo:
            raise ValueError('PR changed during snapshot')
        # Presence and failures are useful observations, never required-check PASS.
        reason = 'missing' if not checks else ('ci_failed' if any(c.get('conclusion') in {'failure', 'timed_out', 'cancelled', 'action_required'} for c in checks) else 'ci_pending' if any(c.get('status') != 'completed' for c in checks) else 'none')
        append(store, event(run_id, repo, 'ci', 'unknown' if reason == 'missing' else 'observed', reason, 'github_snapshot', pr=pr, head=head, evidence=evidence))
        append(store, event(run_id, repo, 'merge', 'observed' if fresh.get('merged') is True else 'pending', origin='github_snapshot', pr=pr, head=head, evidence=evidence))
        return dict(repo=repo, pr=pr, head=head, check_count=len(checks), merged=fresh.get('merged') is True, qualification='unknown', required_checks_verified=False)
    except (KeyError, TypeError, ValueError, OSError, subprocess.SubprocessError):
        # No source exception, response body, or credentials reach the result.
        try:
            append(store, event(run_id, repo, 'source_read', 'unknown', 'read_unavailable', 'github_snapshot'))
        except (OSError, ValueError, TypeError):
            pass
        return dict(repo=repo, pr=pr, run_id=run_id, outcome='unknown', reason='read_unavailable', qualification='unknown')


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    sub = parser.add_subparsers(dest='command', required=True)
    p = sub.add_parser('record'); p.add_argument('--store', required=True); p.add_argument('--event-file', required=True)
    p = sub.add_parser('report'); p.add_argument('--store', required=True); p.add_argument('--run-id', required=True); p.add_argument('--max-age', type=int, default=3600); p.add_argument('--write-receipt', action='store_true')
    p = sub.add_parser('prepare'); p.add_argument('--repo', required=True)
    p = sub.add_parser('snapshot-sidecars'); p.add_argument('--config', required=True); p.add_argument('--runtime', required=True); p.add_argument('--store', required=True); p.add_argument('--repo', action='append', required=True)
    p = sub.add_parser('snapshot-pr'); p.add_argument('--store', required=True); p.add_argument('--repo', required=True); p.add_argument('--pr', type=int, required=True); p.add_argument('--run-id', required=True)
    p = sub.add_parser('dispatch-core-sidecar'); p.add_argument('--store', required=True); p.add_argument('--prompt-file', required=True); p.add_argument('--events', required=True); p.add_argument('--managed-execute', action='store_true')
    p = sub.add_parser('core-native-hook'); p.add_argument('--store', required=True); p.add_argument('--event', choices=['SessionStart','Stop','PostToolUse'], required=True)
    args = parser.parse_args(argv)
    if args.command == 'core-native-hook':
        neutral = {'decision': ''} if args.event == 'Stop' else {}
        try:
            raw = sys.stdin.buffer.read(65537)
            if len(raw) <= 65536:
                neutral = core_native_hook(args.store, args.event, json.loads(raw))
        except Exception:
            pass
        print(json.dumps(neutral)); return 0
    try:
        if args.command == 'dispatch-core-sidecar':
            output, code = dispatch_core_sidecar(args.store, args.prompt_file, args.events, args.managed_execute)
            print(json.dumps(output, sort_keys=True)); return code
        if args.command == 'record':
            value = json.loads(Path(args.event_file).read_text()); validate(value)
            if 'event_id' not in value:
                value['event_id'] = hashlib.sha256(canonical(value)).hexdigest()
            output = dict(event_id=value['event_id'], recorded=str(append(args.store, value)))
        elif args.command == 'report':
            output = collect(args.store, args.run_id, args.max_age)
            if args.write_receipt:
                write_receipt(args.store, output)
        elif args.command == 'prepare':
            output = prepare_run(args.repo)
        elif args.command == 'snapshot-pr':
            output = snapshot_pr(args.store, args.repo, args.pr, args.run_id)
        else:
            output = snapshot_sidecars(args.config, args.runtime, args.store, args.repo)
        print(json.dumps(output, sort_keys=True)); return 0
    except (ValueError, OSError, TypeError, KeyError, OverflowError):
        print(json.dumps(dict(status='unknown', reason='invalid_or_unavailable_input'))); return 2


if __name__ == '__main__':
    sys.exit(main())
