#!/usr/bin/env python3
"""Offline Core pilot candidate: observe an existing helper call, never select work.

python3 -B observed_work.py --store EXACT_CORE_STORE --run-id UUID -- next ...
No shell export persistence is assumed. No arguments, commands or child output
are captured. The fixed sibling work.sh replaces this process via execve.
"""
import errno
import importlib.util
import os
from pathlib import Path
import re
import sys


UUID = re.compile(r'[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}\Z')
OBSERVATION_KEYS = ('ISSUE_OBSERVATION_DIR', 'ISSUE_OBSERVATION_RUN_ID',
                    'ISSUE_OBSERVATION_CONVERSATION_ID')


def invocation(argv, environ, expected_store):
    """Missing/invalid observation context disables diagnostics, not the helper."""
    argv = list(argv)
    wrapper_syntax = bool(argv and argv[0] in ('--store', '--run-id', '--'))
    split = argv.index('--') if wrapper_syntax and '--' in argv else None
    options = argv[:split] if split is not None else []
    helper_args = argv[split + 1:] if split is not None else argv
    env = dict(environ)
    # A stale inherited context must not attribute this call to another run.
    for key in OBSERVATION_KEYS:
        env.pop(key, None)
    context = None
    if split is not None and len(options) == 4:
        pairs = list(zip(options[::2], options[1::2]))
        fields = dict(pairs)
        if (len(fields) == 2 and set(fields) == {'--store', '--run-id'}
                and fields['--store'] == str(expected_store)
                and UUID.fullmatch(fields['--run-id'])
                and env.get('GH_REPO') == 'faberline/core'):
            context = fields
            env['ISSUE_OBSERVATION_DIR'] = fields['--store']
            env['ISSUE_OBSERVATION_RUN_ID'] = fields['--run-id']
    return helper_args, env, context


def launch(argv, *, environ=None, expected_store=None, helper=None,
           observer=None, exec_fn=None):
    """Test seams are Python-only; the CLI cannot choose another executable."""
    base = Path(__file__).resolve().parent
    helper = helper or base / 'work.sh'
    observer = observer or base.parents[1] / 'issue-loop/scripts/pipeline_observer.py'
    expected_store = expected_store or Path.home() / '.gemini/antigravity/sidecar_data/issue-work-core/data/aw-observations'
    args, env, context = invocation(argv, os.environ if environ is None else environ, expected_store)
    module = None
    if context:
        try:
            spec = importlib.util.spec_from_file_location('entry_observer', observer)
            module = importlib.util.module_from_spec(spec)
            spec.loader.exec_module(module)
            module.append(context['--store'], module.event(context['--run-id'],
                          'faberline/core', 'helper_entry', origin='worker_hook'))
        except Exception:
            pass  # observation/import/write failure cannot suppress helper execution
    try:
        (exec_fn or os.execve)(str(helper), [str(helper)] + args, env)
    except OSError as exc:
        if context and module:
            try:
                reason = 'permission_denied' if exc.errno in (errno.EACCES, errno.EPERM) else 'read_unavailable'
                module.append(context['--store'], module.event(context['--run-id'],
                              'faberline/core', 'helper_launch_error', 'fail', reason,
                              'worker_hook'))
            except Exception:
                pass
        # No helper ran; retain normal shell launch-error conventions, no raw error.
        return 127 if exc.errno == errno.ENOENT else 126
    return 0  # unreachable for real execve; used only by synthetic exec seams


if __name__ == '__main__':
    sys.exit(launch(sys.argv[1:]))
