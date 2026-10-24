"""Isolated proxy callbacks: no HTTP/stdio process, native host or live state."""
from __future__ import annotations

import asyncio
import copy
import json
from contextlib import asynccontextmanager
from types import SimpleNamespace
from unittest.mock import AsyncMock, Mock

import mcp_types as types
import pytest

from aw.mcp import proxy

NAMES = {
    'preflight', 'register_session', 'update_session', 'list_sessions',
    'heartbeat', 'send_message', 'read_inbox', 'read_thread',
    'acknowledge_message', 'save_handoff', 'claim_worktree', 'release_worktree',
}


def result(data=None, error=None):
    return types.CallToolResult(content=[types.TextContent(type='text', text=error or 'unit result')],
                                structuredContent=data, isError=bool(error))


class Remote:
    def __init__(self, ticket_prefix='proxy-a'):
        self.calls = []
        self.tickets = 0
        self.ticket_prefix = ticket_prefix
        self.registration_error = None
        self.heartbeat_error = None
        self.session = dict(id='unit-session', session_token='unit-only-session-credential',
                            client='codex', native_id='unit-native-id', ready=True,
                            project=['unit'], scope={'description': 'unit'}, worktree='/unit/worktree')
        self.tools = [types.Tool(name=name, inputSchema={
            'type': 'object', 'properties': {
                'session_id': {'type': 'string'}, 'session_token': {'type': 'string'},
                'value': {'type': 'string'}},
            'required': ['session_id', 'session_token', 'value'],
        }) for name in sorted(NAMES)]

    async def list_tools(self):
        return SimpleNamespace(tools=self.tools)

    async def call_tool(self, name, arguments):
        self.calls.append((name, copy.deepcopy(arguments)))
        if name == 'preflight':
            self.tickets += 1
            return result({'preflight_id': f'{self.ticket_prefix}-{self.tickets}'})
        if name == 'register_session':
            return result(self.session.copy(), self.registration_error)
        if name == 'update_session':
            return result({k: v for k, v in self.session.items() if k != 'session_token'})
        if name == 'heartbeat':
            return result({k: v for k, v in self.session.items() if k != 'session_token'}, self.heartbeat_error)
        return result([])


def run(monkeypatch, tmp_path, scenario, *, remote=None, bound=None):
    remote = remote or Remote()
    saved = Mock()
    context = SimpleNamespace(session=SimpleNamespace(send_tool_list_changed=AsyncMock()))
    instances = []

    @asynccontextmanager
    async def connect(*args):
        yield remote

    @asynccontextmanager
    async def stdio():
        yield None, None

    class Server:
        def __init__(self, *args, **kwargs):
            self.callbacks = kwargs
            instances.append(self)

        def create_initialization_options(self, **kwargs):
            self.options = kwargs
            return kwargs

        async def run(self, *args):
            await scenario(self, context, remote)

    monkeypatch.setattr(proxy, 'connect', connect)
    monkeypatch.setattr(proxy, 'Remote', lambda *args: remote, raising=False)
    monkeypatch.setattr(proxy, 'stdio_server', stdio)
    monkeypatch.setattr(proxy, 'Server', Server)
    monkeypatch.setattr(proxy, 'private_write', saved)
    monkeypatch.setattr(proxy, 'private_replace', saved)
    monkeypatch.setattr(proxy, 'HEARTBEAT_SECONDS', 3600)
    asyncio.run(proxy.run_proxy('http://unit.invalid/mcp', 'unit-only-service-credential',
                               session=bound, state_dir=tmp_path,
                               session_path=tmp_path / 'bound.json' if bound else None))
    assert instances[0].options['notification_options'].tools_changed is False
    context.session.send_tool_list_changed.assert_not_awaited()
    return remote, saved


async def invoke(server, context, name, **arguments):
    return await server.callbacks['on_call_tool'](context, SimpleNamespace(name=name, arguments=arguments))


async def register(server, context):
    checked = await invoke(server, context, 'preflight', project=['unit'])
    arguments = {'preflight_id': checked.structured_content['preflight_id']}
    registered = await invoke(server, context, 'register_session', **arguments)
    assert not registered.is_error
    return registered, arguments


def test_initial_catalog_is_complete_and_actor_free_without_changing_remote_schema(monkeypatch, tmp_path):
    async def scenario(server, context, remote):
        before = [tool.model_dump() for tool in remote.tools]
        listed = await server.callbacks['on_list_tools'](context, None)
        assert {tool.name for tool in listed.tools} == NAMES
        for tool in listed.tools:
            assert not proxy.ACTOR_FIELDS & tool.input_schema['properties'].keys()
            assert tool.input_schema['required'] == ['value']
        assert [tool.model_dump() for tool in remote.tools] == before
        assert 'session_token' not in server.callbacks['get_tool_input_schema']('read_inbox')['properties']
    run(monkeypatch, tmp_path, scenario)


@pytest.mark.parametrize('name', sorted(NAMES - proxy.BOOTSTRAP_TOOLS))
def test_every_advertised_protected_tool_is_refused_before_registration(monkeypatch, tmp_path, name):
    async def scenario(server, context, remote):
        refused = await invoke(server, context, name)
        assert refused.is_error
        assert 'registration required' in refused.content[0].text
        assert remote.calls == []
    _, saved = run(monkeypatch, tmp_path, scenario)
    saved.assert_not_called()


def test_cached_initial_catalog_works_after_registration_without_relist_or_notification(monkeypatch, tmp_path):
    async def scenario(server, context, remote):
        # Model a client that lists exactly once and ignores list-change events.
        cached = (await server.callbacks['on_list_tools'](context, None)).tools
        public, arguments = await register(server, context)
        assert remote.session['session_token'] not in json.dumps(public.model_dump())
        assert next(tool for tool in cached if tool.name == 'read_inbox')
        read = await invoke(server, context, 'read_inbox', after=3)
        assert not read.is_error
        assert remote.calls[-1] == ('read_inbox', {'after': 3, **proxy.bound_arguments(remote.session)})
        duplicate = await invoke(server, context, 'register_session', **arguments)
        assert duplicate.structured_content == public.structured_content
        assert sum(name == 'register_session' for name, _ in remote.calls) == 1
        changed = await invoke(server, context, 'register_session', preflight_id='different')
        assert changed.is_error
    _, saved = run(monkeypatch, tmp_path, scenario)
    assert saved.call_count == 1


@pytest.mark.parametrize('field', ['session_id', 'session_token'])
def test_actor_override_is_refused_before_and_after_registration(monkeypatch, tmp_path, field):
    async def scenario(server, context, remote):
        refused = await invoke(server, context, 'preflight', **{field: 'another-actor'})
        assert refused.is_error and remote.calls == []
        await register(server, context)
        count = len(remote.calls)
        refused = await invoke(server, context, 'read_inbox', **{field: 'another-actor'})
        assert refused.is_error and len(remote.calls) == count
    run(monkeypatch, tmp_path, scenario)


def test_unissued_ticket_and_unknown_tool_never_reach_service(monkeypatch, tmp_path):
    async def scenario(server, context, remote):
        assert (await invoke(server, context, 'register_session', preflight_id='from-another-proxy')).is_error
        assert (await invoke(server, context, 'invented_tool')).is_error
        assert remote.calls == []
    _, saved = run(monkeypatch, tmp_path, scenario)
    saved.assert_not_called()


def test_service_rejected_ticket_never_opens_the_registration_gate(monkeypatch, tmp_path):
    remote = Remote(); remote.registration_error = 'expired or stale ticket'
    async def scenario(server, context, remote):
        checked = await invoke(server, context, 'preflight')
        denied = await invoke(server, context, 'register_session', preflight_id=checked.structured_content['preflight_id'])
        assert denied.is_error
        count = len(remote.calls)
        assert (await invoke(server, context, 'read_inbox')).is_error
        assert len(remote.calls) == count
    _, saved = run(monkeypatch, tmp_path, scenario, remote=remote)
    saved.assert_not_called()


def test_ticket_obtained_in_another_proxy_is_not_locally_admitted(monkeypatch, tmp_path):
    captured = []
    async def first(server, context, remote):
        checked = await invoke(server, context, 'preflight')
        captured.append(checked.structured_content['preflight_id'])
    run(monkeypatch, tmp_path / 'first', first, remote=Remote('first'))

    async def second(server, context, remote):
        denied = await invoke(server, context, 'register_session', preflight_id=captured[0])
        assert denied.is_error and remote.calls == []
        await register(server, context)
        assert all(args.get('preflight_id') != captured[0] for _, args in remote.calls)
    run(monkeypatch, tmp_path / 'second', second, remote=Remote('second'))


@pytest.mark.parametrize('override', [{'client': 'agy'}, {'native_id': 'another-native-session'}])
def test_unready_bound_proxy_cannot_change_native_identity(monkeypatch, tmp_path, override):
    remote = Remote(); remote.heartbeat_error = 'session needs project and scope'
    async def scenario(server, context, remote):
        assert (await invoke(server, context, 'read_inbox')).is_error
        checked = await invoke(server, context, 'preflight')
        count = len(remote.calls)
        denied = await invoke(server, context, 'register_session',
                              preflight_id=checked.structured_content['preflight_id'], **override)
        assert denied.is_error and len(remote.calls) == count
        assert 'cannot change its native identity' in denied.content[0].text
    _, saved = run(monkeypatch, tmp_path, scenario, remote=remote, bound=remote.session.copy())
    saved.assert_not_called()


def test_update_requires_a_fresh_proxy_ticket_and_keeps_bound_actor(monkeypatch, tmp_path):
    async def scenario(server, context, remote):
        _, used = await register(server, context)
        count = len(remote.calls)
        assert (await invoke(server, context, 'update_session', **used)).is_error
        assert len(remote.calls) == count
        checked = await invoke(server, context, 'preflight')
        updated = await invoke(server, context, 'update_session', preflight_id=checked.structured_content['preflight_id'])
        assert not updated.is_error
        assert remote.calls[-1][1] == {'preflight_id': 'proxy-a-2', **proxy.bound_arguments(remote.session)}
        assert (await invoke(server, context, 'update_session', preflight_id='proxy-a-2')).is_error
    _, saved = run(monkeypatch, tmp_path, scenario)
    assert saved.call_count == 2


def test_resumed_proxy_checks_service_and_preserves_actor_binding(monkeypatch, tmp_path):
    remote = Remote()
    async def scenario(server, context, remote):
        assert remote.calls == [('heartbeat', proxy.bound_arguments(remote.session))]
        assert len((await server.callbacks['on_list_tools'](context, None)).tools) == len(NAMES)
        await invoke(server, context, 'read_inbox')
        assert remote.calls[-1] == ('read_inbox', proxy.bound_arguments(remote.session))
    _, saved = run(monkeypatch, tmp_path, scenario, remote=remote, bound=remote.session.copy())
    saved.assert_not_called()
