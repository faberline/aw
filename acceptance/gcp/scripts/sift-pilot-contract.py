#!/usr/bin/env python3
"""Closed, local validation for the Sift namespace pilot contract."""
from __future__ import annotations
import argparse, datetime, decimal, email.utils, hashlib, json, os, pathlib, re, shutil, signal, stat, subprocess, sys, tempfile, time, threading, secrets
import zlib

REQ='ca3dd1eb6804d6bd8981f748c7ff9f67ac6df71ec51dfea382511b5e4f2f351c'
SRC='a605ae3eb16d41c3259ea247fef25788bfba4e3a'
AUX='sha256:86442425d7574abb76d00005496e172857dd78b1427f8337be1d15e1ea7f6c74'
HEX=re.compile(r'^[0-9a-f]{64}$')
KEYS={'schema','request_sha256','source_commit','run_id','target','trial','image','auxiliary_images','resources','private_inputs','bundle'}
TARGET={'project_id':'axiom-502607','cluster':'axiom-operator-acceptance','zone':'asia-east1-a'}
TRIAL={'items_per_second':100,'load_seconds':1800,'expected_items':180000,'max_cloud_seconds':5400,'container_restarts':2,'restart_seconds':[0,900],'cost_cap_usd':10}
PRIVATE=['admin','collector','token','registry','public_ca','leaf','key','webhook_token']
SOURCE_INDEX='dfef76dca3496fe671b94260998c773fd18756827674550e4df34df15d577b15'
AMD64='cca8e9a89effc85c6fd7f47968ca0c2bedc4aa7218fd2c923766d554ca9084be'
GNU='18d1425eb740f65ac2eabe29e40b42f54a859aec8f204d8c6c1f4d3c6be13986'
FORECAST_MODEL_SHA256='d02c555f75b88ca2eae848de7bd89a7ee65eddb10c764cdabd8bcd7c69673e79'
FORECAST_ASSUMPTIONS={'log_bytes':134217728,'metric_bytes':4194304,'prometheus_samples':2000000,'trace_spans':1000000}
FORECAST_CONTINGENCY_CENTS=500
FORECAST_WINDOW_SECONDS=5400
OBSERVATION_READS=(
 ('logging_sinks',('gcloud','logging','sinks','list','--project=axiom-502607','--format=json'),False),
 ('logging_metrics',('gcloud','logging','metrics','list','--project=axiom-502607','--format=json'),False),
 ('logging_buckets',('gcloud','logging','buckets','list','--location=global','--project=axiom-502607','--format=json'),False),
 ('gmp_operatorconfig',('kubectl','get','operatorconfig','-n','gmp-public','config','-o','json'),False),
 ('podmonitorings',('kubectl','get','podmonitorings.monitoring.googleapis.com','--all-namespaces','-o','json'),True),
 ('clusterpodmonitorings',('kubectl','get','clusterpodmonitorings.monitoring.googleapis.com','-o','json'),True),
 ('clusternodemonitorings',('kubectl','get','clusternodemonitorings.monitoring.googleapis.com','-o','json'),True),
 ('otelcollectors',('kubectl','get','opentelemetrycollectors.opentelemetry.io','--all-namespaces','-o','json'),True),
 ('instrumentations',('kubectl','get','instrumentation.opentelemetry.io','--all-namespaces','-o','json'),True),
 ('mutatingwebhooks',('kubectl','get','mutatingwebhookconfigurations','-o','json'),True),
)

class ContractError(ValueError): pass

def _node_pool_label(labels):
    if not isinstance(labels,dict): raise ContractError('approved node record shape invalid')
    pool=labels.get('cloud.google.com/gke-nodepool')
    if not isinstance(pool,str) or not re.fullmatch(r'[A-Za-z0-9][A-Za-z0-9-]{0,62}',pool): raise ContractError('node pool selection mismatch')
    return pool

def _select_node_pool(cluster,pool_label):
    if not isinstance(cluster,dict) or not isinstance(cluster.get('autopilot',{}),dict): raise ContractError('cluster topology unsupported')
    pools=cluster.get('nodePools')
    if cluster.get('autopilot',{}).get('enabled') is True or cluster.get('name')!=TARGET['cluster'] or cluster.get('location')!=TARGET['zone'] or not isinstance(pools,list) or not pools or any(not isinstance(pool,dict) for pool in pools): raise ContractError('cluster topology unsupported')
    matches=[pool for pool in pools if pool.get('name')==pool_label]
    if len(matches)!=1: raise ContractError('node pool selection mismatch')
    urls=matches[0].get('instanceGroupUrls')
    if not isinstance(urls,list) or len(urls)!=1 or not isinstance(urls[0],str): raise ContractError('managed group identity invalid')
    match=re.fullmatch(r'https://www\.googleapis\.com/compute/v1/projects/([^/]+)/zones/([^/]+)/instanceGroupManagers/([A-Za-z0-9][A-Za-z0-9-]{0,62})',urls[0])
    if not match or match.group(1)!=TARGET['project_id'] or match.group(2)!=TARGET['zone']: raise ContractError('managed group identity invalid')
    return matches[0],match.group(3)

EVIDENCE_COMPRESSED_LIMIT=512*1024*1024
EVIDENCE_TOTAL_LIMIT=2*1024*1024*1024
EVIDENCE_MEMBER_LIMIT=256*1024*1024
EVIDENCE_MEMBER_COUNT_LIMIT=8192

class _EvidenceGzipReader:
    def __init__(self, source):
        self.source=source; self.close_source=False; self.decoder=zlib.decompressobj(16+zlib.MAX_WBITS)
        if isinstance(source,(str,os.PathLike)):
            self.source=open(source,'rb'); self.close_source=True
        self.compressed=0; self.total=0; self.buffer=bytearray(); self.done=False; self.pending=b''
    def _fill(self, need):
        while len(self.buffer)<need and not self.done:
            if self.pending:
                chunk=self.pending
            else:
                chunk=self.source.read(65536)
                self.compressed+=len(chunk)
                if self.compressed>EVIDENCE_COMPRESSED_LIMIT: raise ContractError('evidence archive exceeds compressed limit')
            if not chunk:
                try: tail=self.decoder.flush()
                except zlib.error as e: raise ContractError('evidence gzip stream is invalid') from e
                self.total+=len(tail); self.buffer.extend(tail)
                if self.total>EVIDENCE_TOTAL_LIMIT: raise ContractError('evidence archive exceeds uncompressed limit')
                if not self.decoder.eof or self.decoder.unused_data: raise ContractError('evidence gzip is truncated or has trailing data')
                self.done=True; break
            try: plain=self.decoder.decompress(chunk,min(65536,max(1,need-len(self.buffer))))
            except zlib.error as e: raise ContractError('evidence gzip stream is invalid') from e
            if self.decoder.unused_data: raise ContractError('evidence gzip has trailing data')
            self.pending=self.decoder.unconsumed_tail
            self.total+=len(plain)
            if self.total>EVIDENCE_TOTAL_LIMIT: raise ContractError('evidence archive exceeds uncompressed limit')
            self.buffer.extend(plain)
    def read(self,size):
        self._fill(size)
        if len(self.buffer)<size: raise ContractError('evidence tar is truncated')
        value=bytes(self.buffer[:size]); del self.buffer[:size]; return value
    def finish(self):
        trailing=len(self.buffer)
        if trailing>10240 or any(self.buffer): raise ContractError('evidence tar has trailing data')
        self.buffer.clear()
        while not self.done:
            self._fill(65536)
            trailing+=len(self.buffer)
            if trailing>10240 or any(self.buffer): raise ContractError('evidence tar has trailing data')
            self.buffer.clear()
        if self.close_source: self.source.close()

def _tar_octal(field,label):
    value=field.strip(b' \0')
    if not value:
        if not field or any(c not in b' \0' for c in field): raise ContractError(f'evidence tar {label} is invalid')
        return 0
    if any(c not in b'01234567' for c in value): raise ContractError(f'evidence tar {label} is invalid')
    return int(value,8)

def _validate_evidence_archive(source, *, descriptor_sha256, source_commit, main_image_digest, expected_pod_uid=None):
    """Stream-check one closed gzip/USTAR packet and its member manifest."""
    import io
    if isinstance(source,(bytes,bytearray)):
        if len(source)>EVIDENCE_COMPRESSED_LIMIT: raise ContractError('evidence archive exceeds compressed limit')
        stream=io.BytesIO(source)
    else: stream=source
    reader=_EvidenceGzipReader(stream); members={}; hashes={}; sizes={}; manifest_bytes=None; control_bytes={}; count=0; zeros=0
    while True:
        header=reader.read(512)
        if header==b'\0'*512:
            zeros+=1
            if zeros==2: break
            continue
        if zeros: raise ContractError('evidence tar has data after its end marker')
        if header[257:263]!=b'ustar\0' or header[263:265]!=b'00': raise ContractError('evidence tar is not strict USTAR')
        stored=_tar_octal(header[148:156],'checksum')
        if stored!=sum(header[:148])+sum(b' '*8)+sum(header[156:]): raise ContractError('evidence tar header checksum mismatch')
        for label,field in (('mode',header[100:108]),('uid',header[108:116]),('gid',header[116:124]),('mtime',header[136:148]),('device major',header[329:337]),('device minor',header[337:345])): _tar_octal(field,label)
        if any(header[157:257]): raise ContractError('evidence tar regular member has a link target')
        if header[156:157] not in (b'\0',b'0'): raise ContractError('evidence tar contains unsupported member type')
        raw_name=header[:100].split(b'\0',1)[0]; prefix=header[345:500].split(b'\0',1)[0]
        try: name=((prefix+b'/' if prefix else b'')+raw_name).decode('utf-8')
        except UnicodeError as e: raise ContractError('evidence tar path is not UTF-8') from e
        path=pathlib.PurePosixPath(name)
        if not name or path.is_absolute() or any(part in ('','..','.') for part in name.split('/')) or '\\' in name: raise ContractError('evidence tar path is unsafe')
        if name in members: raise ContractError('evidence tar has duplicate members')
        size=_tar_octal(header[124:136],'size')
        if size>EVIDENCE_MEMBER_LIMIT: raise ContractError('evidence tar member exceeds limit')
        count+=1
        if count>EVIDENCE_MEMBER_COUNT_LIMIT: raise ContractError('evidence tar has too many members')
        hasher=hashlib.sha256(); parts=[]; remaining=size
        while remaining:
            chunk=reader.read(min(65536,remaining)); hasher.update(chunk); remaining-=len(chunk)
            if name=='manifest.json':
                if size>4*1024*1024: raise ContractError('evidence manifest exceeds limit')
                parts.append(chunk)
            elif name.startswith('control/'):
                if size>16384: raise ContractError('restart proof member exceeds limit')
                parts.append(chunk)
        if (-size)%512 and reader.read((-size)%512)!=bytes((-size)%512): raise ContractError('evidence tar member padding is invalid')
        members[name]=True; hashes[name]=hasher.hexdigest(); sizes[name]=size
        if name=='manifest.json':
            if count!=1: raise ContractError('evidence manifest must be the first member')
            manifest_bytes=b''.join(parts)
        elif name.startswith('control/'):
            control_bytes[name]=b''.join(parts)
    reader.finish()
    if manifest_bytes is None: raise ContractError('evidence manifest missing')
    manifest=read_json_bytes(manifest_bytes)
    _strict_object(manifest,('schema','descriptor_sha256','source_commit','main_image_digest','files'),'evidence manifest')
    if manifest.get('schema')!='faberline.sift-pilot.evidence-manifest.v1' or manifest.get('descriptor_sha256')!=descriptor_sha256 or manifest.get('source_commit')!=source_commit or manifest.get('main_image_digest')!=main_image_digest: raise ContractError('evidence manifest identity mismatch')
    files=manifest.get('files')
    if not isinstance(files,list) or not files or len(files)!=count-1 or len(files)>EVIDENCE_MEMBER_COUNT_LIMIT-1: raise ContractError('evidence manifest file closure mismatch')
    expected={}
    for row in files:
        _strict_object(row,('relative_path','sha256','bytes'),'evidence manifest file')
        name=row.get('relative_path'); digest=row.get('sha256'); size=row.get('bytes')
        if not isinstance(name,str) or name=='manifest.json' or not HEX.fullmatch(digest or '') or type(size) is not int or size<0 or name in expected: raise ContractError('evidence manifest file row invalid')
        expected[name]=(size,digest)
    if set(expected)!=set(members)-{'manifest.json'}: raise ContractError('evidence manifest file closure mismatch')
    for name,(size,digest) in expected.items():
        if sizes[name]!=size or hashes[name]!=digest: raise ContractError('evidence member hash or size mismatch')
    ack_pairs=0
    if expected_pod_uid is not None:
        by_chain={}
        expected_members={f'control/{i}-{a}-{k}.json' for i in (1,2) for a in ('pause','resume_restart') for k in ('request','ack')}
        if set(control_bytes)!=expected_members: raise ContractError('evidence restart proof members differ')
        for index,pace in ((1,0),(2,900)):
            by_chain[index]={}
            for action in ('pause','resume_restart'):
                stem=f'control/{index}-{action}'
                req=read_json_bytes(control_bytes[stem+'-request.json']); ack=read_json_bytes(control_bytes[stem+'-ack.json'])
                _strict_object(req,('schema','descriptor_sha256','pod_uid','server_container','restart_index','paced_seconds','request_id','action'),'restart request evidence')
                if req.get('schema')!='faberline.sift-pilot.restart-request.v1' or req.get('descriptor_sha256')!=descriptor_sha256 or req.get('pod_uid')!=expected_pod_uid or req.get('server_container')!='server' or req.get('restart_index')!=index or req.get('paced_seconds')!=pace or req.get('action')!=action or not isinstance(req.get('request_id'),str) or not re.fullmatch('[0-9a-f]{32}',req['request_id']): raise ContractError('evidence restart request differs')
                _strict_object(ack,('schema','descriptor_sha256','pod_uid','server_container','restart_index','paced_seconds','request_id','action','old_pid','new_pid','gnu_binary_sha256','uid','ready','container_restart_count','observed_at','ok'),'restart ACK evidence')
                if ack.get('schema')!='faberline.aw.sift-pilot.restart-ack.v1' or any(ack.get(k)!=v for k,v in req.items() if k!='schema') or ack.get('ok') is not True or ack.get('uid')!=65532 or ack.get('gnu_binary_sha256')!=GNU: raise ContractError('evidence restart ACK differs')
                if action=='pause':
                    if ack.get('ready') is not False or ack.get('container_restart_count')!=index-1 or type(ack.get('old_pid')) is not int or ack.get('new_pid')!=ack.get('old_pid'): raise ContractError('evidence pause ACK differs')
                elif ack.get('ready') is not True or ack.get('container_restart_count')!=index or type(ack.get('old_pid')) is not int or type(ack.get('new_pid')) is not int or ack.get('new_pid')==ack.get('old_pid'): raise ContractError('evidence resume ACK differs')
                _utc(ack.get('observed_at'),'restart ACK observation')
                by_chain[index][action]=ack
            if by_chain[index]['pause']['old_pid']!=by_chain[index]['resume_restart']['old_pid']: raise ContractError('evidence restart PID chain differs')
            ack_pairs+=1
    return {'member_count':count-1,'uncompressed_bytes':reader.total,'manifest_sha256':sha_bytes(manifest_bytes),'restart_ack_pairs':ack_pairs}

class CommandResult:
    def __init__(self, returncode, stdout, stderr): self.returncode=returncode; self.stdout=stdout; self.stderr=stderr

class RuntimeProvider:
    def call(self, argv: tuple[str, ...], *, deadline_monotonic_ns: int, input_bytes=None, capture_output=True, stdout_limit=None) -> CommandResult:
        remaining=(deadline_monotonic_ns-time.monotonic_ns())/1_000_000_000
        if remaining<=0: raise ContractError('pilot deadline expired')
        if stdout_limit is not None and (type(stdout_limit) is not int or stdout_limit<0): raise ContractError('runtime output bound invalid')
        proc=subprocess.Popen(argv,stdin=subprocess.PIPE if input_bytes is not None else subprocess.DEVNULL,stdout=subprocess.PIPE if capture_output else subprocess.DEVNULL,stderr=subprocess.PIPE if capture_output else subprocess.DEVNULL,start_new_session=True)
        if capture_output and stdout_limit is not None:
            out_chunks=[]; err_chunks=[]; overflow=[]
            def drain(stream,chunks,limit=None,kill_on_overflow=False):
                size=0
                while True:
                    part=stream.read(65536)
                    if not part: return
                    if limit is not None and size+len(part)>limit:
                        if kill_on_overflow:
                            overflow.append(True)
                            try: os.killpg(proc.pid,signal.SIGKILL)
                            except OSError:
                                try: proc.kill()
                                except OSError: pass
                        continue
                    size+=len(part)
                    if limit is None or size<=limit: chunks.append(part)
            out_thread=threading.Thread(target=drain,args=(proc.stdout,out_chunks,stdout_limit,True),daemon=True)
            err_thread=threading.Thread(target=drain,args=(proc.stderr,err_chunks,65536,False),daemon=True)
            out_thread.start(); err_thread.start()
            writer=None
            if input_bytes is not None:
                def write_stdin():
                    try: proc.stdin.write(input_bytes); proc.stdin.flush()
                    except (BrokenPipeError,OSError): pass
                    finally: proc.stdin.close()
                writer=threading.Thread(target=write_stdin,daemon=True); writer.start()
            try: proc.wait(timeout=remaining)
            except subprocess.TimeoutExpired:
                try: os.killpg(proc.pid,signal.SIGKILL)
                except ProcessLookupError: pass
                proc.wait()
                raise ContractError('runtime provider call exceeded pilot deadline')
            out_thread.join(); err_thread.join()
            if writer: writer.join()
            if overflow: raise ContractError('runtime provider output exceeded bound')
            return CommandResult(proc.returncode,b''.join(out_chunks),b''.join(err_chunks))
        try:
            out,err=proc.communicate(input=input_bytes,timeout=remaining)
            return CommandResult(proc.returncode,out or b'',err or b'')
        except subprocess.TimeoutExpired:
            try: os.killpg(proc.pid,signal.SIGKILL)
            except ProcessLookupError: pass
            out,err=proc.communicate()
            raise ContractError('runtime provider call exceeded pilot deadline')

SubprocessProvider=RuntimeProvider

class AdmissionContext:
    def __init__(self, descriptor_sha256, render_sha256, authorization_sha256, namespace_name, acquisition_id, node_name, node_uid, main_image_digest, outer_deadline_monotonic_ns, cost_cents, deadline_path, main_image_repository=None):
        self.descriptor_sha256=descriptor_sha256; self.render_sha256=render_sha256; self.authorization_sha256=authorization_sha256; self.namespace_name=namespace_name; self.acquisition_id=acquisition_id; self.node_name=node_name; self.node_uid=node_uid; self.main_image_digest=main_image_digest; self.outer_deadline_monotonic_ns=outer_deadline_monotonic_ns; self.cost_cents=cost_cents; self.deadline_path=deadline_path; self.main_image_repository=main_image_repository

def validate_restart_prefix(transitions, *, descriptor_sha256, pod_uid):
    """Validate a chain prefix before allowing its next control action."""
    if not isinstance(transitions,list) or not 1<=len(transitions)<=4: raise ContractError('restart sequence prefix length invalid')
    seen=set(); pid=None; restart_count=0
    expected=(('pause',1,0,False,0),('resume_restart',1,0,True,1),('pause',2,900,False,1),('resume_restart',2,900,True,2))
    for row,(action,index,pace,ready,count) in zip(transitions,expected):
        if not isinstance(row,dict): raise ContractError('restart transition invalid')
        request=row.get('request'); result=row.get('control_result'); ack=row.get('ack')
        if not isinstance(request,dict) or not isinstance(result,dict) or not isinstance(ack,dict): raise ContractError('restart transition evidence missing')
        rid=request.get('request_id')
        if not isinstance(rid,str) or not re.fullmatch(r'[0-9a-f]{32}',rid) or rid in seen: raise ContractError('restart request replay or invalid request id')
        seen.add(rid)
        bound={'descriptor_sha256':descriptor_sha256,'pod_uid':pod_uid,'server_container':'server','restart_index':index,'paced_seconds':pace,'request_id':rid,'action':action}
        _strict_object(request,('schema','descriptor_sha256','pod_uid','server_container','restart_index','paced_seconds','request_id','action'),'restart request')
        if request.get('schema')!='faberline.sift-pilot.restart-request.v1' or any(request.get(k)!=v for k,v in bound.items()): raise ContractError('restart request binding or order mismatch')
        if row.get('order')!=('pause-'+str(index) if action=='pause' else 'resume-'+str(index)): raise ContractError('restart transition order mismatch')
        if row.get('helper_actions')!=1 or type(row.get('unchanged_poll_observations')) is not int or row['unchanged_poll_observations']<0 or row.get('request_file_persists_for_duplicate_poll') is not True: raise ContractError('restart polling evidence mismatch')
        control_input=row.get('control_input')
        expected_control={'schema':'faberline.sift-pilot.control-input.v1',**bound}
        if isinstance(control_input,dict): _strict_object(control_input,('schema','descriptor_sha256','pod_uid','server_container','restart_index','paced_seconds','request_id','action'),'restart control input')
        if not isinstance(control_input,dict) or control_input!=expected_control: raise ContractError('restart control input binding mismatch')
        result_bound={'descriptor_sha256':descriptor_sha256,'pod_uid':pod_uid,'server_container':'server','restart_index':index,'paced_seconds':pace,'request_id':rid,'action':action,'gnu_binary_sha256':GNU,'uid':65532,'ready':ready,'ok':True}
        _strict_object(result,('schema','descriptor_sha256','pod_uid','server_container','restart_index','paced_seconds','request_id','action','old_pid','new_pid','gnu_binary_sha256','uid','ready','ok'),'restart control result')
        if result.get('schema')!='faberline.sift-pilot.control-result.v1' or any(result.get(k)!=v for k,v in result_bound.items()): raise ContractError('restart helper result binding mismatch')
        if type(result.get('old_pid')) is not int or result['old_pid']<=0 or type(result.get('new_pid')) is not int or result['new_pid']<=0: raise ContractError('restart helper PID invalid')
        if pid is None: pid=result['old_pid']
        if result['old_pid']!=pid or (action=='pause' and result['new_pid']!=pid) or (action=='resume_restart' and result['new_pid']==pid): raise ContractError('restart helper PID progression mismatch')
        if action=='resume_restart': pid=result['new_pid']
        restart_count=count
        ack_bound=dict(result_bound); ack_bound.pop('gnu_binary_sha256'); ack_bound.pop('uid'); ack_bound.pop('ready'); ack_bound.pop('ok')
        ack_bound.update({'gnu_binary_sha256':GNU,'uid':65532,'ready':ready,'ok':True,'container_restart_count':count})
        _strict_object(ack,('schema','descriptor_sha256','pod_uid','server_container','restart_index','paced_seconds','request_id','action','old_pid','new_pid','gnu_binary_sha256','uid','ready','ok','container_restart_count','observed_at'),'restart acknowledgement')
        if ack.get('schema')!='faberline.aw.sift-pilot.restart-ack.v1' or any(ack.get(k)!=v for k,v in ack_bound.items()): raise ContractError('restart acknowledgement binding mismatch')
        _utc(ack.get('observed_at'),'restart acknowledgement')
    return restart_count

def validate_restart_sequence(transitions, *, descriptor_sha256, pod_uid):
    """Validate the complete, ordered Sift pause/resume evidence chain."""
    if not isinstance(transitions,list) or len(transitions)!=4: raise ContractError('restart sequence must contain four transitions')
    return validate_restart_prefix(transitions,descriptor_sha256=descriptor_sha256,pod_uid=pod_uid)

def _owned_file(path, mode, limit=16384):
    p=pathlib.Path(path)
    if not p.is_absolute() or not p.exists() or p.is_symlink() or not p.is_file(): raise ContractError('authority or cost file must be regular')
    st=p.stat()
    if st.st_uid!=os.getuid() or stat.S_IMODE(st.st_mode)!=mode or st.st_size>limit: raise ContractError('authority or cost file ownership, mode, or size')
    return p

def _strict_object(value, keys, label):
    if not isinstance(value,dict) or set(value)!=set(keys): raise ContractError(label+' schema is not closed')

def _utc(value,label):
    try:
        if not isinstance(value,str) or not re.fullmatch(r'\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ',value): raise ValueError()
        return datetime.datetime.strptime(value,'%Y-%m-%dT%H:%M:%SZ').replace(tzinfo=datetime.timezone.utc)
    except ValueError: raise ContractError(label+' UTC time invalid')

def _call_json(provider, argv, deadline):
    r=provider.call(tuple(argv),deadline_monotonic_ns=deadline)
    if r.returncode!=0: raise ContractError('runtime read failed: '+argv[0])
    try: return json.loads(r.stdout.decode('utf-8'),object_pairs_hook=_pairs,parse_constant=lambda x: (_ for _ in ()).throw(ContractError('non-finite provider JSON')))
    except (UnicodeError,json.JSONDecodeError) as e: raise ContractError('runtime provider JSON invalid') from e

def _call_json_provenance(provider,argv,deadline):
    r=provider.call(tuple(argv),deadline_monotonic_ns=deadline)
    if r.returncode!=0: raise ContractError('runtime read failed: '+argv[0])
    try: value=json.loads(r.stdout.decode('utf-8'),object_pairs_hook=_pairs,parse_constant=lambda x: (_ for _ in ()).throw(ContractError('non-finite provider JSON')))
    except (UnicodeError,json.JSONDecodeError) as e: raise ContractError('runtime provider JSON invalid') from e
    return value,hashlib.sha256(r.stdout).hexdigest()

def _validate_registry_tag_rows(rows, *, package, tag, image, digest):
    if not isinstance(rows,list) or len(rows)!=1: raise ContractError('registry tag mapping mismatch')
    row=rows[0]
    if not isinstance(row,dict) or set(row)!= {'tag','image','version'}: raise ContractError('registry tag mapping mismatch')
    expected_tag=package+'/tags/'+tag
    versions=(package+'/versions/'+digest.replace(':','%3A'),package+'/versions/'+digest)
    if row.get('tag')!=expected_tag or row.get('image')!=image or row.get('version') not in versions: raise ContractError('registry tag mapping mismatch')
    return True

def _cleanup_deadline(original_deadline_ns, now_ns):
    if type(original_deadline_ns) is not int or type(now_ns) is not int or original_deadline_ns<=0 or now_ns<0: raise ContractError('cleanup deadline invalid')
    grace=300_000_000_000
    if now_ns>original_deadline_ns+grace: raise ContractError('cleanup-only grace expired')
    return original_deadline_ns+grace

def _validate_cleanup_namespace(d,auth,live,ownership,intent,manifest_bytes):
    name='sift-pilot-'+d['run_id']; acq=auth.get('namespace',{}).get('acquisition_id')
    if auth.get('namespace',{}).get('name')!=name or not isinstance(acq,str) or not re.fullmatch('[0-9a-f]{32}',acq): raise ContractError('cleanup namespace authority differs')
    expected={'axiom.axiom.dev/acceptance-owner':'gcp-operator-acceptance','axiom.axiom.dev/acceptance-project':TARGET['project_id'],'axiom.axiom.dev/acceptance-run-id':d['run_id'],'axiom.axiom.dev/acceptance-acquisition-id':acq}
    if not isinstance(live,dict) or live.get('apiVersion')!='v1' or live.get('kind')!='Namespace': raise ContractError('cleanup namespace identity differs')
    meta=live.get('metadata',{}); labels=meta.get('labels',{})
    native_name='kubernetes.io/metadata.name'
    if (meta.get('name')!=name or not isinstance(meta.get('uid'),str) or not meta['uid'] or
        not isinstance(meta.get('resourceVersion'),str) or not meta['resourceVersion'] or
        not isinstance(labels,dict) or any(labels.get(k)!=v for k,v in expected.items()) or
        any(k not in expected and k!=native_name for k in labels) or
        (native_name in labels and labels[native_name]!=name)):
        raise ContractError('cleanup namespace live ownership differs')
    expected_own={'schema':'axiom.gcp.kubernetes-ownership.v1','resource_type':'namespace','api_version':'v1','kind':'Namespace','name':name,'project_id':TARGET['project_id'],'run_id':d['run_id'],'acceptance_acquisition_id':acq,'uid':meta['uid']}
    if not isinstance(ownership,dict) or set(ownership)!=set(expected_own)|{'created_resource_version'} or any(ownership.get(k)!=v for k,v in expected_own.items()) or not isinstance(ownership.get('created_resource_version'),str) or not ownership['created_resource_version']: raise ContractError('cleanup namespace ownership receipt differs')
    v1={'schema','resource_type','api_version','kind','name','project_id','run_id','acceptance_acquisition_id'}
    v2=v1|{'manifest_sha256','request_deadline_unix'}
    if not isinstance(intent,dict) or set(intent) not in (v1,v2) or intent.get('resource_type')!='namespace' or intent.get('api_version')!='v1' or intent.get('kind')!='Namespace' or intent.get('name')!=name or intent.get('project_id')!=TARGET['project_id'] or intent.get('run_id')!=d['run_id'] or intent.get('acceptance_acquisition_id')!=acq or intent.get('schema') not in ('axiom.gcp.kubernetes-ownership-intent.v1','axiom.gcp.kubernetes-ownership-intent.v2'): raise ContractError('cleanup namespace intent differs')
    if intent['schema'].endswith('.v2'):
        if set(intent)!=v2 or not HEX.fullmatch(intent.get('manifest_sha256','')) or type(intent.get('request_deadline_unix')) is not int or intent['request_deadline_unix']<=0 or sha_bytes(manifest_bytes)!=intent['manifest_sha256']: raise ContractError('cleanup namespace intent manifest differs')
        manifest=read_json_bytes(manifest_bytes)
        if manifest!={'apiVersion':'v1','kind':'Namespace','metadata':{'name':name,'labels':expected}}: raise ContractError('cleanup namespace manifest differs')
    elif set(intent)!=v1: raise ContractError('cleanup namespace intent differs')
    return {'uid':meta['uid'],'resource_version':meta['resourceVersion'],'acquisition_id':acq,'name':name}

def _validate_cleanup_registry_inventories(tags,versions,*,package,tag,image,digest,require_present=True,require_version_present=None):
    if require_version_present is None: require_version_present=require_present
    version_names=(package+'/versions/'+digest,package+'/versions/'+digest.replace(':','%3A'))
    if not isinstance(tags,list) or len(tags)>100000 or not isinstance(versions,list) or len(versions)>100000: raise ContractError('cleanup registry inventory is invalid or incomplete')
    seen_tags=set(); found_tag=0; found_digest_tags=0
    for row in tags:
        if not isinstance(row,dict) or set(row)!={'tag','image','version'} or not all(isinstance(row.get(k),str) for k in ('tag','image','version')): raise ContractError('cleanup tag inventory row is invalid')
        row_tag=row['tag']; row_image=row['image']; row_version=row['version']
        if not row_tag.startswith(package+'/tags/') or not row_version.startswith(package+'/versions/') or row_image not in (image,image+'@'+digest): raise ContractError('cleanup tag inventory identity differs')
        if row_tag in seen_tags: raise ContractError('cleanup tag inventory has duplicates')
        seen_tags.add(row_tag)
        if row_version in version_names: found_digest_tags+=1
        if row_tag==package+'/tags/'+tag:
            found_tag+=1
            if row_version not in version_names or row_image not in (image,image+'@'+digest): raise ContractError('approved tag/index association differs')
    if found_tag>1 or found_digest_tags>1 or (require_present and (found_tag!=1 or found_digest_tags!=1)) or (not require_present and (found_tag or found_digest_tags)): raise ContractError('cleanup tag/index inventory presence differs')
    seen_versions=set(); found_version=0
    for row in versions:
        if not isinstance(row,dict) or not isinstance(row.get('name'),str): raise ContractError('cleanup version inventory row is invalid')
        name=row['name']
        if not name.startswith(package+'/versions/'): raise ContractError('cleanup version inventory parent differs')
        suffix=name[len(package+'/versions/'):]
        if not re.fullmatch(r'sha256(?::|%3[Aa])[0-9a-f]{64}',suffix) or name in seen_versions: raise ContractError('cleanup version inventory row is ambiguous')
        seen_versions.add(name)
        if name in version_names: found_version+=1
    if found_version>1 or (require_version_present and found_version!=1) or (not require_version_present and found_version): raise ContractError('cleanup version inventory presence differs')
    return {'tag_present':bool(found_tag),'digest_tag_count':found_digest_tags,'version_present':bool(found_version),'tag_count':len(tags),'version_count':len(versions)}

def _stable_config(value):
    volatile={'resourceVersion','uid','generation','creationTimestamp','deletionTimestamp','managedFields','selfLink','status','createTime','updateTime','lastTransitionTime','observedGeneration'}
    if isinstance(value,dict): return {k:_stable_config(v) for k,v in sorted(value.items()) if k not in volatile}
    if isinstance(value,list): return [_stable_config(v) for v in value]
    return value

def _call_cost_observation(provider,name,argv,deadline,optional):
    result=provider.call(tuple(argv),deadline_monotonic_ns=deadline)
    raw=result.stdout if result.returncode==0 else (result.stdout+b'\n'+result.stderr)
    raw_hash=hashlib.sha256(raw).hexdigest()
    if result.returncode!=0:
        message=(result.stdout+b'\n'+result.stderr).lower()
        missing=any(x in message for x in (b'no matches for kind',b'the server doesn\'t have a resource type',b'could not find the requested resource',b'not found'))
        if optional and missing: return {'availability':'not_observed'},raw_hash,'not_observed'
        raise ContractError('cost target observation failed: '+name)
    try: value=json.loads(result.stdout.decode('utf-8'),object_pairs_hook=_pairs,parse_constant=lambda x: (_ for _ in ()).throw(ContractError('non-finite provider JSON')))
    except (UnicodeError,json.JSONDecodeError) as e: raise ContractError('cost target observation JSON invalid: '+name) from e
    logging_list_keys={'logging_sinks':'sinks','logging_metrics':'metrics','logging_buckets':'buckets'}
    if name in logging_list_keys:
        expected_argv=next((fixed for fixed_name,fixed,_ in OBSERVATION_READS if fixed_name==name),None)
        if tuple(argv)!=expected_argv: raise ContractError('cost target observation command invalid: '+name)
        if not isinstance(value,list) or any(not isinstance(item,dict) for item in value): raise ContractError('cost target observation array invalid: '+name)
        value={logging_list_keys[name]:value}
    elif not isinstance(value,dict): raise ContractError('cost target observation shape invalid: '+name)
    return value,raw_hash,'observed'

def _quantity(v, unit):
    if not isinstance(v,str): raise ContractError('node allocatable quantity invalid')
    m=re.fullmatch(r'([0-9]+)(m|Ki|Mi|Gi)?',v)
    if not m: raise ContractError('node allocatable quantity invalid')
    n=int(m.group(1)); suffix=m.group(2)
    if unit=='cpu_milli': return n if suffix=='m' else n*1000
    return n*({'Ki':1024,'Mi':1024**2,'Gi':1024**3,None:1}[suffix])

def _admission_cost(c, ds, auth_sha, now):
    required=('schema','authorization_sha256','boot_disk','ceiling_evidence','ceilings','descriptor_sha256','destination','machine_type','observed_at','price_sources','rates_usd','region')
    if not isinstance(c,dict) or set(c) not in (set(required),set(required)|{'observation_binding'}): raise ContractError('cost input schema is not closed')
    if c['schema']!='faberline.aw.sift-pilot.cost-inputs.v1' or c['descriptor_sha256']!=ds or c['authorization_sha256']!=auth_sha: raise ContractError('cost binding mismatch')
    observed=_utc(c['observed_at'],'cost observation')
    if observed>now or now-observed>datetime.timedelta(hours=24): raise ContractError('cost evidence stale or future')
    if c['region']!='asia-east1' or c['destination']!='internet' or not isinstance(c['price_sources'],list) or not c['price_sources'] or any(not isinstance(x,str) or not x.startswith('https://') for x in c['price_sources']): raise ContractError('cost price evidence invalid')
    _strict_object(c['boot_disk'],('gib','type'),'boot disk'); _strict_object(c['ceilings'],('internet_bytes','log_bytes','metric_bytes','prometheus_samples','trace_spans'),'cost ceilings')
    _strict_object(c['rates_usd'],('node_hour','disk_gib_hour','cluster_hour','log_gib','metric_mib','prometheus_million_samples','trace_million_spans','internet_gib'),'cost rates')
    _strict_object(c['ceiling_evidence'],('log_bytes','metric_bytes','prometheus_samples','trace_spans'),'ceiling evidence')
    for k,v in c['ceilings'].items():
        if type(v) is not int or v<0: raise ContractError('cost ceiling invalid')
    if c['ceilings']['internet_bytes']!=536870912 or type(c['boot_disk']['gib']) is not int or c['boot_disk']['gib']<1: raise ContractError('cost forecast inputs invalid')
    for e in c['ceiling_evidence'].values():
        _strict_object(e,('basis','sha256'),'cost ceiling evidence')
        if e['basis'] not in ('absent_live_path','verified_frozen_output_bound','forecast_assumption') or not HEX.fullmatch(e['sha256']): raise ContractError('cost ceiling evidence invalid')
    if 'observation_binding' in c:
        binding=c['observation_binding']
        _strict_object(binding,('schema','receipt_sha256','observation_sha256','forecast_model_sha256','forecast_total_cents'),'cost observation binding')
        if binding.get('schema')!='faberline.aw.sift-pilot.cost-observation-binding.v1' or any(not HEX.fullmatch(binding.get(k,'')) for k in ('receipt_sha256','observation_sha256','forecast_model_sha256')) or type(binding.get('forecast_total_cents')) is not int: raise ContractError('cost observation binding invalid')
    return c

def _forecast_cost(c, *, log_copies=1, metric_copies=1, prometheus_copies=1, trace_copies=1):
    try:
        rates={k:decimal.Decimal(v) for k,v in c['rates_usd'].items()}
        if any(not x.is_finite() or x<0 for x in rates.values()): raise ValueError()
        if any(type(x) is not int or x<1 for x in (log_copies,metric_copies,prometheus_copies,trace_copies)): raise ValueError()
        hours=decimal.Decimal(FORECAST_WINDOW_SECONDS)/decimal.Decimal(3600)
        terms={
            'node':hours*rates['node_hour'],
            'disk':hours*decimal.Decimal(c['boot_disk']['gib'])*rates['disk_gib_hour'],
            'cluster':hours*rates['cluster_hour'],
            'logs':decimal.Decimal(FORECAST_ASSUMPTIONS['log_bytes']*log_copies)/2**30*rates['log_gib'],
            'metrics':decimal.Decimal(FORECAST_ASSUMPTIONS['metric_bytes']*metric_copies)/2**20*rates['metric_mib'],
            'prometheus':decimal.Decimal(FORECAST_ASSUMPTIONS['prometheus_samples']*prometheus_copies)/1_000_000*rates['prometheus_million_samples'],
            'traces':decimal.Decimal(FORECAST_ASSUMPTIONS['trace_spans']*trace_copies)/1_000_000*rates['trace_million_spans'],
            'internet':decimal.Decimal(536870912)/2**30*rates['internet_gib'],
        }
        term_cents={k:int((v*100).to_integral_value(rounding=decimal.ROUND_CEILING)) for k,v in terms.items()}
        cents=sum(term_cents.values())+FORECAST_CONTINGENCY_CENTS
    except (decimal.InvalidOperation,ValueError,TypeError): raise ContractError('cost forecast invalid')
    return cents,term_cents

def _cost_response_profile(value):
    if value.get('availability')=='not_observed': return {'availability':'not_observed'}
    return _stable_config(value)

def _forecast_observation(cluster,observations):
    log_components=cluster.get('loggingConfig',{}).get('componentConfig',{}).get('enableComponents',[])
    gmp_enabled=cluster.get('monitoringConfig',{}).get('managedPrometheusConfig',{}).get('enabled') is True
    if not isinstance(log_components,list) or not {'SYSTEM_COMPONENTS','WORKLOADS'}<=set(log_components): return 'logging_components_unsupported',(1,1,1,1),{'logging_components':log_components if isinstance(log_components,list) else []}
    if not gmp_enabled: return 'managed_prometheus_disabled',(1,1,1,1),{'logging_components':sorted(log_components),'managed_prometheus_enabled':False}
    vals={name:observations[name]['value'] for name in observations}
    def rows(name,key):
        v=vals[name]
        if v.get('availability')=='not_observed': return None
        r=v.get(key)
        if not isinstance(r,list): raise ContractError('cost target observation list invalid: '+name)
        return r
    sinks=rows('logging_sinks','sinks'); metrics=rows('logging_metrics','metrics'); buckets=rows('logging_buckets','buckets')
    if sinks is None or metrics is None or buckets is None: return 'logging_config_unobserved',(1,1,1,1),{'logging_components':sorted(log_components),'managed_prometheus_enabled':True}
    log_copies=1
    for sink in sinks:
        if not isinstance(sink,dict): raise ContractError('logging sink observation invalid')
        if sink.get('disabled') is True: continue
        destination=sink.get('destination')
        if not isinstance(destination,str) or not destination.startswith('logging.googleapis.com/projects/'+TARGET['project_id']+'/locations/global/buckets/'):
            return 'unsupported_logging_destination',(1,1,1,1),{'logging_components':sorted(log_components),'managed_prometheus_enabled':True}
        log_copies+=1
    metric_copies=1+len(metrics)
    cadence=30
    operator=vals['gmp_operatorconfig']
    if operator.get('availability')!='not_observed':
        collection=operator.get('spec',{}).get('collection',{})
        if not isinstance(collection,dict): return 'unsupported_gmp_config',(1,1,1,1),{'logging_components':sorted(log_components),'managed_prometheus_enabled':True}
        filters=collection.get('filter',{}).get('matchOneOf',[])
        if not isinstance(filters,list): return 'unsupported_gmp_config',(1,1,1,1),{'logging_components':sorted(log_components),'managed_prometheus_enabled':True}
        interval=collection.get('interval','30s')
        match=re.fullmatch(r'([1-9][0-9]*)(s|m)',interval) if isinstance(interval,str) else None
        if not match: return 'unsupported_gmp_interval',(1,1,1,1),{'logging_components':sorted(log_components),'managed_prometheus_enabled':True}
        cadence=int(match.group(1))*(60 if match.group(2)=='m' else 1)
        if cadence<1: return 'unsupported_gmp_interval',(1,1,1,1),{'logging_components':sorted(log_components),'managed_prometheus_enabled':True}
    monitor_names=('podmonitorings','clusterpodmonitorings','clusternodemonitorings')
    monitor_count=0
    for name in monitor_names:
        items=rows(name,'items')
        if items is not None: monitor_count+=len(items)
    otel_count=0
    for name in ('otelcollectors','instrumentations'):
        items=rows(name,'items')
        if items is not None: otel_count+=len(items)
    webhooks=rows('mutatingwebhooks','items')
    if webhooks:
        for webhook in webhooks:
            for item in webhook.get('webhooks',[]):
                for rule in item.get('rules',[]):
                    resources=rule.get('resources',[]); operations=rule.get('operations',[])
                    if ('pods' in resources or '*' in resources) and ('CREATE' in operations or '*' in operations):
                        return 'pod_mutation_webhook_unsupported',(1,1,1,1),{'logging_components':sorted(log_components),'managed_prometheus_enabled':True}
    prom_factor=max(1,(30+cadence-1)//cadence)+monitor_count
    trace_factor=1+otel_count
    factors=(log_copies,metric_copies,prom_factor,trace_factor)
    summary={'logging_components':sorted(log_components),'managed_prometheus_enabled':True,'logging_sink_count':len(sinks),'logging_metric_count':len(metrics),'logging_bucket_count':len(buckets),'curated_cadence_seconds':cadence,'cadence_basis':'documented_curated_gmp_default' if 'interval' not in operator.get('spec',{}).get('collection',{}) else 'observed_gmp_interval','monitor_count':monitor_count,'otel_resource_count':otel_count,'optional_crd_unobserved_count':sum(observations[n]['state']=='not_observed' for n in ('podmonitorings','clusterpodmonitorings','clusternodemonitorings','otelcollectors','instrumentations','mutatingwebhooks')),'workload_stdio_basis':'fixed_launcher_zero_output'}
    return None,factors,summary

def _write_deadline(receipt,descriptor_sha,authorization_sha,clock_ns):
    path=pathlib.Path(receipt)/'pilot-deadline.json'; now=clock_ns()
    if path.exists() or path.is_symlink():
        state=read_json(_owned_file(path,0o600))
        _strict_object(state,('schema','descriptor_sha256','authorization_sha256','started_monotonic_ns','deadline_monotonic_ns'),'pilot deadline')
        if state['schema']!='faberline.aw.sift-pilot.deadline.v1' or state['descriptor_sha256']!=descriptor_sha or state['authorization_sha256']!=authorization_sha or type(state['started_monotonic_ns']) is not int or type(state['deadline_monotonic_ns']) is not int or state['deadline_monotonic_ns']-state['started_monotonic_ns']!=5_400_000_000_000: raise ContractError('run deadline receipt invalid')
        if now<state['started_monotonic_ns']: raise ContractError('monotonic clock moved backward')
        if now>=state['deadline_monotonic_ns']: raise ContractError('pilot deadline expired')
        return state
    state={'schema':'faberline.aw.sift-pilot.deadline.v1','descriptor_sha256':descriptor_sha,'authorization_sha256':authorization_sha,'started_monotonic_ns':now,'deadline_monotonic_ns':now+5_400_000_000_000}
    _atomic_private_write(path,canon(state)+b'\n')
    if clock_ns()<now: raise ContractError('monotonic clock moved backward')
    return state

def _runtime_facts_bootstrap(args,d,ds,auth,auth_sha,rendered,deadline_state,provider,clock_ns):
    receipt=pathlib.Path(args.receipt_dir); path=receipt/'runtime-facts.json'; target_hash=sha_bytes(canon(auth['target']))
    if path.is_symlink(): raise ContractError('runtime facts output path is unsafe')
    if path.exists():
        old=read_json(_owned_file(path,0o600,limit=65536))
        keys=('schema','descriptor_sha256','authorization_sha256','target_sha256','observed_at','node','machine_type','boot_disk','deadline','response_sha256')
        _strict_object(old,keys,'runtime facts')
        if old.get('schema')!='faberline.aw.sift-pilot.runtime-facts.v1' or old.get('descriptor_sha256')!=ds or old.get('authorization_sha256')!=auth_sha or old.get('target_sha256')!=target_hash:
            raise ContractError('existing runtime facts identity differs')
        try: path.unlink()
        except OSError as e: raise ContractError('runtime facts output cannot be refreshed') from e
    deadline=deadline_state['deadline_monotonic_ns']; last_clock=clock_ns()
    deadline_path=receipt/'pilot-deadline.json'; initial_deadline_raw=_owned_file(deadline_path,0o600,limit=65536).read_bytes()
    if read_json_bytes(initial_deadline_raw)!=deadline_state: raise ContractError('run deadline receipt changed before runtime facts reads')
    if last_clock<deadline_state['started_monotonic_ns'] or last_clock>=deadline: raise ContractError('pilot deadline expired')
    expected_node=auth.get('node',{})
    if not isinstance(expected_node,dict): raise ContractError('approved node authority shape invalid')
    _strict_object(expected_node,('name','uid','ready','allocatable'),'authority node')
    expected_capacity=expected_node.get('allocatable')
    if expected_node.get('ready') is not True or not isinstance(expected_capacity,dict): raise ContractError('approved node authority capacity invalid')
    _strict_object(expected_capacity,('cpu_milli','memory_bytes','ephemeral_storage_bytes','pods'),'authority node capacity')
    if any(type(v) is not int or v<=0 for v in expected_capacity.values()): raise ContractError('approved node authority capacity invalid')
    def observe(argv,name):
        nonlocal last_clock
        now=clock_ns()
        if now<last_clock: raise ContractError('monotonic clock moved backward')
        if now>=deadline: raise ContractError('pilot deadline expired')
        last_clock=now
        result=provider.call(tuple(argv),deadline_monotonic_ns=deadline,capture_output=True,stdout_limit=8*1024*1024)
        now=clock_ns()
        if now<last_clock: raise ContractError('monotonic clock moved backward')
        if now>=deadline: raise ContractError('pilot deadline expired')
        last_clock=now
        if result.returncode!=0: raise ContractError('runtime facts read failed: '+name)
        raw=result.stdout
        try: value=json.loads(raw.decode('utf-8'),object_pairs_hook=_pairs,parse_constant=lambda x: (_ for _ in ()).throw(ContractError('non-finite provider JSON')))
        except (UnicodeError,json.JSONDecodeError) as e: raise ContractError('runtime facts JSON invalid: '+name) from e
        return value,hashlib.sha256(raw).hexdigest()
    node_argv=('kubectl','get','nodes','-o','json'); pods_argv=('kubectl','get','pods','--all-namespaces','-o','json')
    cluster_argv=('gcloud','container','clusters','describe','axiom-operator-acceptance','--zone=asia-east1-a','--project=axiom-502607','--format=json')
    nodes,node_sha=observe(node_argv,'nodes')
    node_items=nodes.get('items') if isinstance(nodes,dict) else None
    if not isinstance(node_items,list) or len(node_items)!=1 or not isinstance(node_items[0],dict): raise ContractError('node set is not sole approved node')
    node=node_items[0]; meta=node.get('metadata'); status=node.get('status'); spec=node.get('spec')
    if not isinstance(meta,dict) or not isinstance(status,dict) or not isinstance(spec,dict): raise ContractError('approved node record shape invalid')
    raw_conditions=status.get('conditions'); alloc=status.get('allocatable')
    if not isinstance(raw_conditions,list) or not isinstance(alloc,dict) or any(not isinstance(x,dict) for x in raw_conditions): raise ContractError('approved node status shape invalid')
    conditions={x.get('type'):x.get('status') for x in raw_conditions}
    observed={'cpu_milli':_quantity(alloc.get('cpu'),'cpu_milli'),'memory_bytes':_quantity(alloc.get('memory'),'bytes'),'ephemeral_storage_bytes':_quantity(alloc.get('ephemeral-storage'),'bytes'),'pods':_quantity(alloc.get('pods'),'bytes')}
    labels=meta.get('labels')
    if not isinstance(labels,dict) or meta.get('name')!=expected_node.get('name') or meta.get('uid')!=expected_node.get('uid') or labels.get('kubernetes.io/arch')!='amd64' or spec.get('providerID')!='gce://axiom-502607/asia-east1-a/'+str(expected_node.get('name')) or conditions.get('Ready')!='True' or any(conditions.get(x)!='False' for x in ('MemoryPressure','DiskPressure','PIDPressure')) or observed!=expected_capacity:
        raise ContractError('approved node readiness or capacity mismatch')
    node_pool_label=_node_pool_label(labels)
    pods,pods_sha=observe(pods_argv,'pods')
    if not isinstance(pods,dict) or not isinstance(pods.get('items'),list) or any(not isinstance(x,dict) or not isinstance(x.get('spec',{}),dict) or not isinstance(x.get('status',{}),dict) for x in pods['items']): raise ContractError('pod inventory shape invalid')
    if any(x['status'].get('phase')=='Pending' for x in pods['items']): raise ContractError('pending unschedulable pods block headroom')
    demand=effective_pod_requests(rendered); used={k:0 for k in demand}; assigned_pods=0
    for existing in pods['items']:
        spec=existing.get('spec',{})
        if spec.get('nodeName')!=expected_node['name']: continue
        assigned_pods+=1; request=_existing_pod_requests(spec)
        for key in used: used[key]+=request[key]
    capacity={'cpu':observed['cpu_milli'],'memory':observed['memory_bytes'],'ephemeral-storage':observed['ephemeral_storage_bytes']}
    if assigned_pods+1>observed['pods'] or any(used[k]+demand[k]>capacity[k] for k in demand): raise ContractError('node headroom insufficient for rendered init and regular phases')
    cluster,cluster_sha=observe(cluster_argv,'cluster')
    _,group_name=_select_node_pool(cluster,node_pool_label)
    instance_argv=('gcloud','compute','instances','describe',expected_node['name'],'--zone=asia-east1-a','--project=axiom-502607','--format=json')
    inst,instance_sha=observe(instance_argv,'instance')
    disks=inst.get('disks',[]) if isinstance(inst,dict) else []
    machine_ref=inst.get('machineType') if isinstance(inst,dict) else None
    if inst.get('name')!=expected_node['name'] or not isinstance(machine_ref,str) or not machine_ref or not isinstance(disks,list) or len(disks)!=1 or not isinstance(disks[0],dict) or disks[0].get('boot') is not True or not isinstance(disks[0].get('source'),str): raise ContractError('instance shape invalid')
    disk_source=disks[0]['source']; disk_name=disk_source.rsplit('/',1)[-1]
    if not re.fullmatch(r'[A-Za-z0-9][A-Za-z0-9-]{0,62}',disk_name): raise ContractError('boot disk identity invalid')
    disk_argv=('gcloud','compute','disks','describe',disk_name,'--zone=asia-east1-a','--project=axiom-502607','--format=json')
    disk,disk_sha=observe(disk_argv,'disk')
    disk_type=disk.get('type','').rsplit('/',1)[-1] if isinstance(disk,dict) and isinstance(disk.get('type'),str) else ''
    size=disk.get('sizeGb') if isinstance(disk,dict) else None
    if not re.fullmatch(r'[A-Za-z0-9][A-Za-z0-9-]{0,62}',disk_type) or not (type(size) is int and size>0 or isinstance(size,str) and re.fullmatch(r'[1-9][0-9]*',size)):
        raise ContractError('boot disk facts invalid')
    if disk_source.rsplit('/',1)[0].split('/')[-2:]!=['asia-east1-a','disks'] and not disk_source.startswith('https://compute/'):
        raise ContractError('boot disk source is outside approved target')
    facts={'schema':'faberline.aw.sift-pilot.runtime-facts.v1','descriptor_sha256':ds,'authorization_sha256':auth_sha,'target_sha256':target_hash,'observed_at':datetime.datetime.now(datetime.timezone.utc).replace(microsecond=0).strftime('%Y-%m-%dT%H:%M:%SZ'),'node':{'name':meta['name'],'uid':meta['uid'],'allocatable':observed},'machine_type':machine_ref.rsplit('/',1)[-1],'boot_disk':{'type':disk_type,'gib':int(size)},'deadline':{'started_monotonic_ns':deadline_state['started_monotonic_ns'],'deadline_monotonic_ns':deadline},'response_sha256':{'nodes':node_sha,'pods':pods_sha,'cluster':cluster_sha,'instance':instance_sha,'disk':disk_sha}}
    if not re.fullmatch(r'[A-Za-z0-9][A-Za-z0-9-]{0,62}',facts['machine_type']): raise ContractError('machine type facts invalid')
    final_clock=clock_ns()
    if final_clock<last_clock: raise ContractError('monotonic clock moved backward')
    if final_clock>=deadline: raise ContractError('pilot deadline expired')
    latest_auth=_owned_file(receipt/'controller-runtime-authorization.json',0o600)
    if sha_file(latest_auth)!=auth_sha or descriptor(args.descriptor)[1]!=ds: raise ContractError('runtime facts source identity changed')
    latest_deadline=_owned_file(deadline_path,0o600,limit=65536).read_bytes()
    if latest_deadline!=initial_deadline_raw: raise ContractError('run deadline receipt changed during runtime facts reads')
    _atomic_private_write(path,canon(facts)+b'\n')
    return facts

def _commit_cost_observation(receipt_dir,core,raw_hashes,cost_inputs,observed_at):
    path=pathlib.Path(receipt_dir)/'cost-observation.json'
    stable_sha=sha_bytes(canon(core)); observation_sha=core['relevant_configuration_sha256']
    binding={'schema':'faberline.aw.sift-pilot.cost-observation-binding.v1','receipt_sha256':stable_sha,'observation_sha256':observation_sha,'forecast_model_sha256':FORECAST_MODEL_SHA256,'forecast_total_cents':core['forecast']['total_cents']}
    full={**core,'observed_at_utc':observed_at,'raw_provider_response_sha256':raw_hashes,'controller_binding':binding}
    if path.exists() or path.is_symlink():
        old=read_json(_owned_file(path,0o600,limit=65536))
        if old.get('controller_binding')!=binding or old.get('deadline')!=core.get('deadline') or old.get('status')!=core.get('status'): raise ContractError('cost observation configuration or proof changed')
        # Raw hashes are provenance. Stable relevant fields decide whether the forecast changed.
        _atomic_private_write(path,canon(full)+b'\n')
    else:
        _atomic_private_write(path,canon(full)+b'\n')
    if core['status']!='ready': raise ContractError('cost observation unsupported: '+core['unsupported_code'])
    supplied=cost_inputs.get('observation_binding')
    if supplied is None: raise ContractError('cost observation ready for controller review')
    if supplied!=binding: raise ContractError('controller cost observation binding mismatch')
    return binding

def _admit_run_impl(args, *, provider, clock_ns):
    d,ds=descriptor(args.descriptor); validate_bundle(d)
    receipt=pathlib.Path(args.receipt_dir); safe_dir(receipt)
    artifact=pathlib.Path(args.artifact_dir); safe_dir(artifact)
    if not hasattr(args,'private_root') or not pathlib.Path(args.private_root).is_absolute(): raise ContractError('private root is required')
    private=pathlib.Path(args.private_root); safe_dir(private); _no_symlink_components(private)
    dp=receipt/'descriptor.sha256'; rp=receipt/'render.sha256'
    if not regular(dp) or not regular(rp) or dp.read_text().strip()!=ds: raise ContractError('prepared descriptor hash mismatch')
    render_hash=rp.read_text().strip()
    if not HEX.fullmatch(render_hash): raise ContractError('prepared render hash invalid')
    render_file=receipt/'render-output.json'
    if not regular(render_file): raise ContractError('prepared render output missing')
    rendered=read_json(render_file)
    if sha_bytes(canon(rendered))!=render_hash: raise ContractError('prepared render output hash mismatch')
    validate_render(rendered,d['image']['digest'],ds,d['resources'],d['image']['repository'])
    authp=_owned_file(receipt/'controller-runtime-authorization.json',0o600)
    raw=authp.read_bytes(); auth=read_json(authp); auth_sha=sha_bytes(raw)
    _strict_object(auth,('schema','descriptor_sha256','render_sha256','request_sha256','source_commit','run_id','target','image','auxiliary_image','namespace','permitted_actions','issued_at_utc','expires_at_utc','limits','node','tls'),'authority')
    now=datetime.datetime.now(datetime.timezone.utc)
    issued=_utc(auth['issued_at_utc'],'authority issue'); expires=_utc(auth['expires_at_utc'],'authority expiry'); tls=_utc(auth['tls']['not_after_utc'],'TLS')
    if not issued<=now<expires: raise ContractError('authority expired or not yet valid')
    if tls<now+datetime.timedelta(seconds=5400): raise ContractError('TLS expiry does not cover pilot deadline')
    expected_image={k:d['image'][k] for k in ('repository','digest','unique_tag','source_image_index_sha256','amd64_manifest_sha256','gnu_binary_sha256')}
    if auth['descriptor_sha256']!=ds or auth['render_sha256']!=render_hash or auth['request_sha256']!=REQ or auth['source_commit']!=SRC or auth['run_id']!=d['run_id'] or auth['target']!=TARGET or auth['image']!=expected_image or auth['auxiliary_image']!=d['auxiliary_images'][0] or auth['namespace'].get('name')!='sift-pilot-'+d['run_id'] or auth['permitted_actions']!=['run','verify','cleanup'] or auth['limits']!={'cost_cap_usd':10,'max_cloud_seconds':5400}: raise ContractError('authority binding mismatch')
    if not re.fullmatch(r'[0-9a-f]{32}',auth['namespace'].get('acquisition_id','')): raise ContractError('authority acquisition id invalid')
    mp=_owned_file(private/'private-input-map.json',0o600); mapping=read_json(mp)
    _strict_object(mapping,('trial-credentials',),'private map')
    row=mapping['trial-credentials']; _strict_object(row,('opaque_ref','data_dir'),'private map row')
    data=pathlib.Path(row['data_dir'])
    if not data.is_absolute() or private.resolve() not in data.resolve().parents: raise ContractError('private map data path escapes private root')
    safe_dir(data); _no_symlink_components(data)
    if not isinstance(row['opaque_ref'],str) or not row['opaque_ref'] or sorted(x.name for x in data.iterdir())!=sorted(PRIVATE): raise ContractError('private map files are not closed')
    for name in PRIVATE:
        q=data/name
        if q.is_symlink() or not q.is_file() or q.stat().st_uid!=os.getuid() or stat.S_IMODE(q.stat().st_mode)!=0o600: raise ContractError('private data file unsafe')
    cost_path=receipt/'controller-cost-inputs.json'
    if cost_path.is_symlink(): raise ContractError('authority or cost file must be regular')
    if cost_path.exists():
        costp=_owned_file(cost_path,0o600); cost_inputs=_admission_cost(read_json(costp),ds,auth_sha,now)
    else: cost_inputs=None
    state=_write_deadline(receipt,ds,auth_sha,clock_ns); started=state['started_monotonic_ns']; deadline=state['deadline_monotonic_ns']; target=receipt/'pilot-deadline.json'
    if cost_inputs is None:
        _runtime_facts_bootstrap(args,d,ds,auth,auth_sha,rendered,state,provider,clock_ns)
        raise ContractError('cost-input-required')
    # All live observations are read-only. Keep the absolute deadline fixed.
    raw_hashes={}
    n,raw_hashes['nodes']=_call_json_provenance(provider,('kubectl','get','nodes','-o','json'),deadline)
    if len(n.get('items',[]))!=1: raise ContractError('node set is not sole approved node')
    node=n['items'][0]; meta=node.get('metadata',{}); status=node.get('status',{}); conditions={x.get('type'):x.get('status') for x in status.get('conditions',[])}
    alloc=status.get('allocatable',{}); observed={'cpu_milli':_quantity(alloc.get('cpu'),'cpu_milli'),'memory_bytes':_quantity(alloc.get('memory'),'bytes'),'ephemeral_storage_bytes':_quantity(alloc.get('ephemeral-storage'),'bytes'),'pods':_quantity(alloc.get('pods'),'bytes')}
    if meta.get('name')!=auth['node']['name'] or meta.get('uid')!=auth['node']['uid'] or meta.get('labels',{}).get('kubernetes.io/arch')!='amd64' or node.get('spec',{}).get('providerID')!='gce://axiom-502607/asia-east1-a/'+auth['node']['name'] or conditions.get('Ready')!='True' or any(conditions.get(x)!='False' for x in ('MemoryPressure','DiskPressure','PIDPressure')) or observed!=auth['node']['allocatable']: raise ContractError('approved node readiness or capacity mismatch')
    node_pool_label=_node_pool_label(meta.get('labels'))
    pods,raw_hashes['pods']=_call_json_provenance(provider,('kubectl','get','pods','--all-namespaces','-o','json'),deadline)
    if not isinstance(pods.get('items'),list) or any(x.get('status',{}).get('phase')=='Pending' for x in pods['items']): raise ContractError('pending unschedulable pods block headroom')
    demand=effective_pod_requests(rendered); used={k:0 for k in demand}; assigned_pods=0
    for existing in pods['items']:
        spec=existing.get('spec',{})
        if spec.get('nodeName')!=auth['node']['name']: continue
        assigned_pods+=1; request=_existing_pod_requests(spec)
        for k in used: used[k]+=request[k]
    capacity={'cpu':observed['cpu_milli'],'memory':observed['memory_bytes'],'ephemeral-storage':observed['ephemeral_storage_bytes']}
    if assigned_pods+1>observed['pods'] or any(used[k]+demand[k]>capacity[k] for k in demand): raise ContractError('node headroom insufficient for rendered init and regular phases')
    cluster,raw_hashes['cluster']=_call_json_provenance(provider,('gcloud','container','clusters','describe','axiom-operator-acceptance','--zone=asia-east1-a','--project=axiom-502607','--format=json'),deadline)
    _,group_name=_select_node_pool(cluster,node_pool_label)
    inst,raw_hashes['instance']=_call_json_provenance(provider,('gcloud','compute','instances','describe',auth['node']['name'],'--zone=asia-east1-a','--project=axiom-502607','--format=json'),deadline)
    disk_name=inst['disks'][0]['source'].rsplit('/',1)[-1]
    disk,raw_hashes['disk']=_call_json_provenance(provider,('gcloud','compute','disks','describe',disk_name,'--zone=asia-east1-a','--project=axiom-502607','--format=json'),deadline)
    group,raw_hashes['managed_group']=_call_json_provenance(provider,('gcloud','compute','instance-groups','managed','describe',group_name,'--zone=asia-east1-a','--project=axiom-502607','--format=json'),deadline)
    if inst.get('name')!=auth['node']['name'] or inst.get('machineType','').rsplit('/',1)[-1]!=cost_inputs['machine_type'] or len(inst.get('disks',[]))!=1 or not inst['disks'][0].get('boot') or disk.get('type','').rsplit('/',1)[-1]!=cost_inputs['boot_disk']['type'] or int(disk.get('sizeGb',0))!=cost_inputs['boot_disk']['gib']: raise ContractError('instance or boot disk cost binding mismatch')
    if group.get('targetSize')!=1 or group.get('status',{}).get('isStable') is not True or any(v for k,v in group.get('currentActions',{}).items() if k!='none'): raise ContractError('managed instance group is changing')
    main=('gcloud','artifacts','docker','images','describe',d['image']['repository']+':'+d['image']['unique_tag'],'--project=axiom-502607','--format=json')
    tags=('gcloud','artifacts','docker','tags','list',d['image']['repository'],'--project=axiom-502607','--format=json')
    desc,raw_hashes['registry_image']=_call_json_provenance(provider,main,deadline); tag_rows,raw_hashes['registry_tags']=_call_json_provenance(provider,tags,deadline)
    if desc.get('image_summary',{}).get('digest')!=d['image']['digest'] or desc.get('image_summary',{}).get('fully_qualified_digest')!=d['image']['repository']+'@'+d['image']['digest'] or not isinstance(tag_rows,list): raise ContractError('registry image identity mismatch')
    package='projects/axiom-502607/locations/asia-east1/repositories/'+d['image']['repository'].split('/')[-2]+'/packages/'+d['image']['repository'].split('/')[-1]
    _validate_registry_tag_rows(tag_rows,package=package,tag=d['image']['unique_tag'],image=d['image']['repository'],digest=d['image']['digest'])
    leaf=str(data/'leaf'); cert=provider.call(('openssl','x509','-enddate','-noout','-in',leaf),deadline_monotonic_ns=deadline)
    if cert.returncode!=0: raise ContractError('TLS certificate read failed')
    raw_hashes['tls_certificate_output']=hashlib.sha256(cert.stdout).hexdigest()
    try:
        match=re.fullmatch(r'notAfter=(.+)\s*',cert.stdout.decode('ascii'))
        actual_tls=email.utils.parsedate_to_datetime(match.group(1)).astimezone(datetime.timezone.utc) if match else None
    except (UnicodeError,ValueError,TypeError): actual_tls=None
    if actual_tls is None or actual_tls.replace(microsecond=0)!=tls: raise ContractError('TLS expiry does not match authority')
    observation_values={}; observation_raw_hashes={}; observations={}
    for obs_name,obs_argv,optional in OBSERVATION_READS:
        value,raw_hash,obs_state=_call_cost_observation(provider,obs_name,obs_argv,deadline,optional)
        observation_values[obs_name]=value; observation_raw_hashes[obs_name]=raw_hash
        observations[obs_name]={'value':value,'state':obs_state}
    raw_hashes.update({'target_'+k:v for k,v in observation_raw_hashes.items()})
    relevant={
        'node':{'name':meta.get('name'),'uid':meta.get('uid'),'arch':meta.get('labels',{}).get('kubernetes.io/arch'),'provider_id':node.get('spec',{}).get('providerID'),'conditions':conditions,'allocatable':observed},
        'pods':_stable_config({'items':[{'phase':x.get('status',{}).get('phase'),'spec':x.get('spec',{})} for x in pods.get('items',[])]}),
        'cluster':_stable_config({'name':cluster.get('name'),'location':cluster.get('location'),'autopilot':cluster.get('autopilot'),'nodePools':cluster.get('nodePools'),'loggingConfig':cluster.get('loggingConfig'),'monitoringConfig':cluster.get('monitoringConfig')}),
        'instance':_stable_config({'name':inst.get('name'),'machineType':inst.get('machineType'),'disks':inst.get('disks')}),
        'disk':_stable_config({'type':disk.get('type'),'sizeGb':disk.get('sizeGb')}),
        'managed_group':_stable_config({'targetSize':group.get('targetSize'),'status':group.get('status'),'currentActions':group.get('currentActions')}),
        'registry_image':_stable_config(desc.get('image_summary',{})),
        'registry_tags':_stable_config(tag_rows),
        'tls_expiry':actual_tls.replace(microsecond=0).strftime('%Y-%m-%dT%H:%M:%SZ'),
    }
    config_hashes={k:sha_bytes(canon(v)) for k,v in relevant.items()}
    for obs_name,value in observation_values.items(): config_hashes[obs_name]=sha_bytes(canon(_cost_response_profile(value)))
    target_hash=sha_bytes(canon(TARGET)); topology_hash=sha_bytes(canon(_stable_config(rendered['resources'][0])))
    relevant_hash=sha_bytes(canon({'target_sha256':target_hash,'pod_topology_sha256':topology_hash,'configuration_sha256':config_hashes,'forecast_model_sha256':FORECAST_MODEL_SHA256}))
    unsupported,factors,summary=_forecast_observation(cluster,observations)
    total_cents,term_cents=_forecast_cost(cost_inputs,log_copies=factors[0],metric_copies=factors[1],prometheus_copies=factors[2],trace_copies=factors[3])
    if total_cents>1000 and unsupported is None: unsupported='forecast_exceeds_cost_cap'
    price_hash=sha_bytes(canon({'rates_usd':cost_inputs['rates_usd'],'price_sources':cost_inputs['price_sources'],'machine_type':cost_inputs['machine_type'],'boot_disk':cost_inputs['boot_disk'],'region':cost_inputs['region'],'destination':cost_inputs['destination']}))
    forecast={'basis':'forecast_assumption','assumptions':FORECAST_ASSUMPTIONS,'assumption_provenance':summary,'multipliers':{'log_copies':factors[0],'metric_copies':factors[1],'prometheus_copies':factors[2],'trace_copies':factors[3]},'terms_cents':term_cents,'contingency_cents':FORECAST_CONTINGENCY_CENTS,'total_cents':total_cents,'price_input_sha256':price_hash,'model_sha256':FORECAST_MODEL_SHA256,'cost_cap_cents':1000}
    core={'schema':'faberline.aw.sift-pilot.cost-observation.v1','status':'unsupported' if unsupported else 'ready','unsupported_code':unsupported,'descriptor_sha256':ds,'render_sha256':render_hash,'authorization_sha256':auth_sha,'target_sha256':target_hash,'pod_topology_sha256':topology_hash,'forecast_model_sha256':FORECAST_MODEL_SHA256,'relevant_configuration_sha256':relevant_hash,'configuration_sha256':config_hashes,'deadline':{'started_monotonic_ns':started,'deadline_monotonic_ns':deadline},'forecast':forecast,'known_zero_workload_stdio':'fixed_launcher_zero_output','curated_cadvisor_kubelet_cadence_seconds':summary.get('curated_cadence_seconds',30)}
    _commit_cost_observation(receipt,core,raw_hashes,cost_inputs,now.strftime('%Y-%m-%dT%H:%M:%SZ'))
    cost_cents=total_cents
    return AdmissionContext(ds,render_hash,auth_sha,auth['namespace']['name'],auth['namespace']['acquisition_id'],auth['node']['name'],auth['node']['uid'],d['image']['digest'],deadline,cost_cents,str(target),d['image']['repository'])

def admit_run(args, *, provider, clock_ns):
    try: return _admit_run_impl(args,provider=provider,clock_ns=clock_ns)
    except TypeError as e: raise ContractError('admission input shape invalid: '+traceback.format_exc()) from e

def _run_owned_namespace(args, context, provider, clock_ns):
    d,_=descriptor(args.descriptor); deadline=context.outer_deadline_monotonic_ns
    name=context.namespace_name
    absent=_bounded_call(provider,('kubectl','get','namespace',name,'-o','json'),deadline,clock_ns)
    if absent.returncode==0: raise ContractError('pilot namespace already exists; refusing to reuse it')
    if absent.returncode!=1 or (b'NotFound' not in absent.stderr and b'not found' not in absent.stderr.lower()): raise ContractError('pilot namespace absence is unproven')
    ownership=pathlib.Path(__file__).with_name('kubernetes-ownership.sh')
    receipt_root=pathlib.Path(args.receipt_dir)/'kubernetes-ownership'
    receipt_root.mkdir(mode=0o700,exist_ok=True); safe_dir(receipt_root)
    script='source "$1" && create_owned_namespace "$2" "$3" "$4" "$5" "$6"'
    remaining=int((deadline-clock_ns())/1_000_000_000)
    if remaining<1: raise ContractError('pilot deadline expired before namespace create')
    previous_timeout=os.environ.get('KUBERNETES_OWNERSHIP_CREATE_TIMEOUT_SECONDS'); previous_grace=os.environ.get('KUBERNETES_OWNERSHIP_CREATE_GRACE_SECONDS')
    os.environ['KUBERNETES_OWNERSHIP_CREATE_TIMEOUT_SECONDS']=str(min(30,remaining))
    os.environ['KUBERNETES_OWNERSHIP_CREATE_GRACE_SECONDS']=str(min(5,max(0,remaining-min(30,remaining))))
    try: created=_bounded_call(provider,('/bin/bash','-c',script,'aw-sift-pilot',str(ownership),name,str(receipt_root),TARGET['project_id'],d['run_id'],context.acquisition_id),deadline,clock_ns)
    finally:
        if previous_timeout is None: os.environ.pop('KUBERNETES_OWNERSHIP_CREATE_TIMEOUT_SECONDS',None)
        else: os.environ['KUBERNETES_OWNERSHIP_CREATE_TIMEOUT_SECONDS']=previous_timeout
        if previous_grace is None: os.environ.pop('KUBERNETES_OWNERSHIP_CREATE_GRACE_SECONDS',None)
        else: os.environ['KUBERNETES_OWNERSHIP_CREATE_GRACE_SECONDS']=previous_grace
    if created.returncode!=0: raise ContractError('owned namespace creation failed')
    readback=_call_json(provider,('kubectl','get','namespace',name,'-o','json'),deadline)
    meta=readback.get('metadata',{})
    labels=meta.get('labels',{})
    expected={'axiom.axiom.dev/acceptance-owner':'gcp-operator-acceptance','axiom.axiom.dev/acceptance-project':TARGET['project_id'],'axiom.axiom.dev/acceptance-run-id':d['run_id'],'axiom.axiom.dev/acceptance-acquisition-id':context.acquisition_id}
    if readback.get('kind')!='Namespace' or meta.get('name')!=name or not isinstance(meta.get('uid'),str) or not meta['uid'] or any(labels.get(k)!=v for k,v in expected.items()): raise ContractError('owned namespace readback mismatch')
    return meta['uid']

def _bounded_call(provider, argv, deadline, clock_ns, input_bytes=None, capture_output=True, stdout_limit=None):
    if clock_ns()>=deadline: raise ContractError('pilot deadline expired')
    options={'deadline_monotonic_ns':deadline,'input_bytes':input_bytes,'capture_output':capture_output}
    if stdout_limit is not None: options['stdout_limit']=stdout_limit
    result=provider.call(tuple(argv),**options)
    if clock_ns()>=deadline: raise ContractError('pilot deadline expired')
    return result

def _atomic_private_write(path, data, mode=0o600):
    path=pathlib.Path(path); tmp=path.with_name('.'+path.name+'.'+secrets.token_hex(8)+'.tmp')
    fd=os.open(tmp,os.O_WRONLY|os.O_CREAT|os.O_EXCL,mode)
    try:
        with os.fdopen(fd,'wb') as f: f.write(data); f.flush(); os.fsync(f.fileno())
        os.replace(tmp,path)
    finally:
        try: tmp.unlink()
        except FileNotFoundError: pass

def _exec_argv(namespace,pod,container,command,interactive=False):
    argv=['kubectl','exec']
    if interactive: argv.append('-i')
    return tuple(argv+['-n',namespace,pod,'-c',container,'--']+list(command))

def _exec_write(provider,deadline,clock_ns,namespace,pod,container,path,payload):
    result=_bounded_call(provider,_exec_argv(namespace,pod,container,('/bin/sh','-c','cat > "$1"','sift-pilot',path),True),deadline,clock_ns,payload)
    if result.returncode!=0: raise ContractError('pod control input write failed')

def _exec_read(provider,deadline,clock_ns,namespace,pod,container,path,limit=1_048_576):
    result=_bounded_call(provider,_exec_argv(namespace,pod,container,('/bin/cat',path)),deadline,clock_ns,stdout_limit=limit)
    if result.returncode!=0 or len(result.stdout)>limit: raise ContractError('pod control output read failed or exceeded bound')
    return result.stdout

def _json_bytes(value): return canon(value)+b'\n'

def _owned_resource_manifest(value,namespace,run_id,acquisition_id):
    obj=json.loads(json.dumps(value)); metadata=obj.setdefault('metadata',{})
    metadata['namespace']=namespace
    metadata['labels']={**metadata.get('labels',{}),'axiom.axiom.dev/acceptance-owner':'gcp-operator-acceptance','axiom.axiom.dev/acceptance-project':TARGET['project_id'],'axiom.axiom.dev/acceptance-run-id':run_id,'axiom.axiom.dev/acceptance-acquisition-id':acquisition_id}
    return obj

def _create_object(provider,clock_ns,deadline,obj,expected_kind,expected_name):
    payload=_json_bytes(obj)
    if len(payload)>1_048_576: raise ContractError('runtime object exceeds one MiB')
    remaining=max(0,int((deadline-clock_ns())/1_000_000_000))
    if remaining<1: raise ContractError('pilot deadline expired')
    timeout=min(30,remaining)
    res=_bounded_call(provider,('kubectl','create',f'--request-timeout={timeout}s','-f','-','-o','json'),deadline,clock_ns,payload)
    if res.returncode!=0: raise ContractError('owned runtime resource creation failed')
    try: created=json.loads(res.stdout.decode('utf-8'),object_pairs_hook=_pairs)
    except Exception as e: raise ContractError('created runtime resource response invalid') from e
    meta=created.get('metadata',{})
    if created.get('kind')!=expected_kind or meta.get('name')!=expected_name or meta.get('namespace')!=obj.get('metadata',{}).get('namespace'): raise ContractError('created runtime resource identity mismatch')
    return created

def _bundle_config_map(d,namespace,run_id,acquisition_id):
    root=pathlib.Path(d['bundle']['root']); data={}; binary={}
    for name in ('render.py','run.py','server-control.py','verify.py','common.py','source.tgz'):
        raw=(root/name).read_bytes()
        try: data[name]=raw.decode('utf-8')
        except UnicodeError: binary[name]=__import__('base64').b64encode(raw).decode('ascii')
    metadata=(root/'bundle-metadata.json').read_bytes()
    try: data['bundle-metadata.json']=metadata.decode('utf-8')
    except UnicodeError: binary['bundle-metadata.json']=__import__('base64').b64encode(metadata).decode('ascii')
    value={'apiVersion':'v1','kind':'ConfigMap','metadata':{'name':d['resources']['bundle_config_map']},'data':data}
    if binary: value['binaryData']=binary
    value=_owned_resource_manifest(value,namespace,run_id,acquisition_id)
    if len(_json_bytes(value))>1_048_576: raise ContractError('bundle ConfigMap payload exceeds one MiB')
    return value

def _secret_manifest(d,private_root,namespace,run_id,acquisition_id):
    row=d['private_inputs'][0]; private=pathlib.Path(private_root); safe_dir(private); _no_symlink_components(private)
    map_file=_owned_file(private/'private-input-map.json',0o600); mapping=read_json(map_file); _strict_object(mapping,(row['secret_name'],),'private map')
    map_row=mapping[row['secret_name']]; _strict_object(map_row,('opaque_ref','data_dir'),'private map row')
    data_dir=pathlib.Path(map_row['data_dir'])
    if not data_dir.is_absolute() or private.resolve() not in data_dir.resolve().parents: raise ContractError('private data path escapes private root')
    safe_dir(data_dir); _no_symlink_components(data_dir)
    if sorted(x.name for x in data_dir.iterdir())!=sorted(row['keys']): raise ContractError('private input set changed after admission')
    values={}
    for key in row['keys']:
        source=data_dir/key
        if source.is_symlink() or not source.is_file() or source.stat().st_uid!=os.getuid() or stat.S_IMODE(source.stat().st_mode)!=0o600: raise ContractError('private input changed after admission')
        raw=source.read_bytes(); values[key]=__import__('base64').b64encode(raw).decode('ascii')
    value={'apiVersion':'v1','kind':'Secret','type':row['secret_type'],'metadata':{'name':row['secret_name']},'data':values}
    return _owned_resource_manifest(value,namespace,run_id,acquisition_id)

def _node_ready(provider,context,deadline,clock_ns):
    raw=_call_json(provider,('kubectl','get','node',context.node_name,'-o','json'),deadline)
    m=raw.get('metadata',{}); statuses={c.get('type'):c.get('status') for c in raw.get('status',{}).get('conditions',[])}
    if m.get('uid')!=context.node_uid or statuses.get('Ready')!='True' or any(statuses.get(x)!='False' for x in ('MemoryPressure','DiskPressure','PIDPressure')): raise ContractError('approved node readiness or UID changed during run')

def _pod_snapshot(provider,context,pod_name,deadline,clock_ns):
    return _call_json(provider,('kubectl','get','pod',pod_name,'-n',context.namespace_name,'-o','json'),deadline)

def _runtime_image_digest(value,repository):
    if not isinstance(value,str): raise ContractError('pilot server runtime image ID missing')
    raw=value
    prefixed=False
    for prefix in ('containerd://','docker-pullable://','docker://'):
        if raw.startswith(prefix): raw=raw[len(prefix):]; prefixed=True; break
    if not prefixed and '@' not in raw: raise ContractError('pilot server runtime image prefix invalid')
    image_repo=None
    if '@' in raw: image_repo,digest=raw.rsplit('@',1)
    else: digest=raw
    if image_repo is not None and image_repo!=repository: raise ContractError('pilot server runtime image repository mismatch')
    if digest not in {'sha256:'+SOURCE_INDEX,'sha256:'+AMD64}: raise ContractError('pilot server runtime image digest mismatch')
    return digest

def _validate_pod(snapshot,context,pod_name,namespace_uid,expected_restarts=None,readiness_state='ready'):
    meta=snapshot.get('metadata',{}); spec=snapshot.get('spec',{}); status=snapshot.get('status',{})
    if meta.get('name')!=pod_name or meta.get('namespace')!=context.namespace_name or not isinstance(meta.get('uid'),str) or not meta['uid'] or spec.get('nodeName')!=context.node_name or meta.get('ownerReferences') not in ([],None): raise ContractError('pilot Pod identity or approved node binding mismatch')
    cond={x.get('type'):x.get('status') for x in status.get('conditions',[])}
    if status.get('phase')!='Running' or readiness_state not in ('ready','paused','recovering'): raise ContractError('pilot Pod readiness state invalid')
    rows={x.get('name'):x for x in status.get('containerStatuses',[])}
    if set(rows)!= {'server','receiver','control-helper'}: raise ContractError('pilot Pod containers are not ready')
    if context.main_image_repository:
        expected=context.main_image_repository+'@'+context.main_image_digest
        images={x.get('name'):x.get('image') for x in spec.get('containers',[]) if isinstance(x,dict)}
        if images.get('server')!=expected: raise ContractError('pilot server spec image identity mismatch')
        _runtime_image_digest(rows['server'].get('imageID'),context.main_image_repository)
    if any(rows[n].get('ready') is not True for n in ('receiver','control-helper')): raise ContractError('pilot auxiliary containers are not ready')
    server_ready=rows['server'].get('ready') is True; pod_ready=cond.get('Ready')=='True'
    if readiness_state=='ready' and (not server_ready or not pod_ready): raise ContractError('pilot Pod is not ready')
    if readiness_state=='paused' and server_ready!=pod_ready: raise ContractError('pilot Pod pause readiness is inconsistent')
    if readiness_state=='recovering' and server_ready!=pod_ready: raise ContractError('pilot Pod recovery readiness is inconsistent')
    restarts=rows['server'].get('restartCount')
    if type(restarts) is not int or any(rows[n].get('restartCount')!=0 for n in ('receiver','control-helper')): raise ContractError('pilot Pod restart count invalid')
    if expected_restarts is not None and restarts!=expected_restarts: raise ContractError('pilot Pod restart count mismatch')
    return meta['uid'],restarts

def _wait_pod(provider,context,pod_name,namespace_uid,deadline,clock_ns):
    while clock_ns()<deadline:
        _node_ready(provider,context,deadline,clock_ns)
        snap=_pod_snapshot(provider,context,pod_name,deadline,clock_ns)
        if snap.get('status',{}).get('phase')=='Running' and any(x.get('type')=='Ready' and x.get('status')=='True' for x in snap.get('status',{}).get('conditions',[])):
            pod_uid,_=_validate_pod(snap,context,pod_name,namespace_uid,0,'ready'); return pod_uid
        time.sleep(min(1,max(0,(deadline-clock_ns())/1_000_000_000)))
    raise ContractError('pilot Pod readiness deadline expired')

def _wait_pod_recovery(provider,context,pod_name,namespace_uid,pod_uid,prior_count,expected_count,deadline,clock_ns):
    while clock_ns()<deadline:
        _node_ready(provider,context,deadline,clock_ns)
        snap=_pod_snapshot(provider,context,pod_name,deadline,clock_ns)
        seen_uid,count=_validate_pod(snap,context,pod_name,namespace_uid,None,'recovering')
        if seen_uid!=pod_uid or count<prior_count or count>expected_count: raise ContractError('Pod identity or restart count changed during recovery')
        if count==expected_count and any(x.get('type')=='Ready' and x.get('status')=='True' for x in snap.get('status',{}).get('conditions',[])):
            _validate_pod(snap,context,pod_name,namespace_uid,expected_count,'ready'); return
        time.sleep(min(.2,max(0,(deadline-clock_ns())/1_000_000_000)))
    raise ContractError('pilot Pod recovery deadline expired')

VERIFY_CHECKS=('complete_data','histograms','full_identities','native_collector_replay','error_recurrence','saved_queries','mute','https_retry_recovery','oracle_actual_writes','collector_manage_put_403','cross_project_get_403','container_restarts')

def _verify_completed_run(args, *, invoke=None, clock_ns=time.monotonic_ns):
    d,ds=descriptor(args.descriptor); receipt=pathlib.Path(args.receipt_dir); art=pathlib.Path(args.artifact_dir)
    safe_dir(receipt); safe_dir(art); _no_symlink_components(receipt); _no_symlink_components(art)
    success_path=receipt/'pilot-verify-receipt.json'
    if success_path.exists() or success_path.is_symlink(): raise ContractError('verify receipt already exists')
    deadline_path=receipt/'pilot-deadline.json'; auth_path=receipt/'controller-runtime-authorization.json'
    if not regular(deadline_path) or not regular(auth_path): raise ContractError('run authority receipts are missing')
    deadline_state=read_json(deadline_path); auth=read_json(auth_path); auth_sha=sha_file(auth_path)
    started=deadline_state.get('started_monotonic_ns'); deadline=deadline_state.get('deadline_monotonic_ns')
    if deadline_state.get('schema')!='faberline.aw.sift-pilot.deadline.v1' or deadline_state.get('descriptor_sha256')!=ds or deadline_state.get('authorization_sha256')!=auth_sha or type(started) is not int or type(deadline) is not int or deadline-started!=5_400_000_000_000 or deadline<=clock_ns(): raise ContractError('run deadline receipt invalid')
    run_path=receipt/'pilot-run-receipt.json'
    if not regular(run_path): raise ContractError('completed run receipt is missing')
    run=read_json(run_path)
    required=('schema','descriptor_sha256','source_commit','run_id','namespace_uid','pod_uid','node_uid','artifact_index_sha256','artifact_count','restart_chains','container_restarts','sent_items','production_accepted')
    _strict_object(run,required,'run receipt')
    if run.get('schema')!='faberline.aw.sift-pilot.run-receipt.v1' or run.get('descriptor_sha256')!=ds or run.get('source_commit')!=d['source_commit'] or run.get('run_id')!=d['run_id'] or run.get('node_uid')!=auth.get('node',{}).get('uid') or run.get('artifact_count')!=1 or run.get('restart_chains')!=2 or run.get('container_restarts')!=2 or run.get('sent_items')!=180000 or run.get('production_accepted') is not False: raise ContractError('completed run receipt identity differs')
    index_path=art/'artifact-index.json'; archive_path=art/'evidence.tar.gz'
    if not regular(index_path) or not regular(archive_path): raise ContractError('run artifact is missing')
    index=read_json(index_path)
    _strict_object(index,('schema','descriptor_sha256','source_commit','main_image_digest','files'),'artifact index')
    rows=index.get('files')
    if index.get('schema')!='faberline.aw.sift-pilot.artifact-index.v1' or index.get('descriptor_sha256')!=ds or index.get('source_commit')!=d['source_commit'] or index.get('main_image_digest')!=d['image']['digest'] or not isinstance(rows,list) or len(rows)!=1: raise ContractError('artifact index identity differs')
    row=rows[0]; _strict_object(row,('relative_path','bytes','sha256'),'artifact row')
    if row.get('relative_path')!='evidence.tar.gz' or type(row.get('bytes')) is not int or row['bytes']!=archive_path.stat().st_size or row.get('sha256')!=sha_file(archive_path) or run.get('artifact_index_sha256')!=sha_file(index_path): raise ContractError('artifact index closure differs')
    packet=_validate_evidence_archive(archive_path,descriptor_sha256=ds,source_commit=d['source_commit'],main_image_digest=d['image']['digest'],expected_pod_uid=run['pod_uid'])
    if clock_ns()>=deadline: raise ContractError('pilot deadline expired')
    validate_bundle(d); verifier=pathlib.Path(d['bundle']['root'])/d['bundle']['verify']
    if not regular(verifier): raise ContractError('frozen verifier is unavailable')
    inp={'schema':'faberline.aw.sift-pilot.verify-input.v1','phase':'verify','descriptor_sha256':ds,'artifact_dir':str(art),'artifact_index_sha256':sha_file(index_path),'expected_items':180000,'source_commit':d['source_commit'],'main_image_digest':d['image']['digest']}
    input_path=receipt/'.verify-input.json'; output_path=receipt/'.verify-output.json'
    if input_path.exists() or input_path.is_symlink() or output_path.exists() or output_path.is_symlink(): raise ContractError('verifier temporary output already exists')
    _atomic_private_write(input_path,canon(inp)+b'\n')
    try:
        if invoke is not None: code=invoke(verifier,input_path,output_path,deadline)
        else:
            remaining=(deadline-clock_ns())/1_000_000_000
            if remaining<=0: raise ContractError('pilot deadline expired')
            env={'PATH':os.environ.get('PATH','/usr/bin:/bin'),'LANG':'C','LC_ALL':'C','PYTHONDONTWRITEBYTECODE':'1'}
            proc=subprocess.Popen((sys.executable,str(verifier),'--input',str(input_path),'--output',str(output_path)),cwd=str(verifier.parent),env=env,stdin=subprocess.DEVNULL,stdout=subprocess.DEVNULL,stderr=subprocess.DEVNULL,start_new_session=True)
            try: code=proc.wait(timeout=remaining)
            except subprocess.TimeoutExpired:
                try: os.killpg(proc.pid,signal.SIGKILL)
                except ProcessLookupError: pass
                proc.wait(); raise ContractError('local verifier exceeded pilot deadline')
        if code!=0 or clock_ns()>=deadline or not regular(output_path): raise ContractError('local verifier did not produce a bounded result')
        if output_path.stat().st_size>65536: raise ContractError('local verifier result exceeds bound')
        output=read_json_bytes(output_path.read_bytes())
        _strict_object(output,('schema','phase','descriptor_sha256','source_commit','main_image_digest','observed_items','checks'),'verifier output')
        checks=output.get('checks')
        if output.get('schema')!='faberline.sift-pilot.verify-output.v1' or output.get('phase')!='verify' or output.get('descriptor_sha256')!=ds or output.get('source_commit')!=d['source_commit'] or output.get('main_image_digest')!=d['image']['digest'] or output.get('observed_items')!=180000 or not isinstance(checks,dict) or set(checks)!=set(VERIFY_CHECKS) or any(v!='passed' for v in checks.values()): raise ContractError('local verifier result failed its closed checks')
        safe={'schema':'faberline.aw.sift-pilot.verify-receipt.v1','descriptor_sha256':ds,'source_commit':d['source_commit'],'run_id':d['run_id'],'artifact_index_sha256':sha_file(index_path),'artifact_count':1,'archive_member_count':packet['member_count'],'observed_items':180000,'checks_passed':12,'restart_chains':2,'production_accepted':False}
        _atomic_private_write(success_path,canon(safe)+b'\n')
    except BaseException:
        try: success_path.unlink()
        except FileNotFoundError: pass
        raise
    finally:
        for p in (input_path,output_path):
            try: p.unlink()
            except FileNotFoundError: pass

def _cleanup_package(d):
    repository=d['image']['repository']; prefix='asia-east1-docker.pkg.dev/axiom-502607/courier/'
    if not repository.startswith(prefix): raise ContractError('cleanup image repository is outside the approved package')
    image_name=repository[len(prefix):]
    if not image_name or '/' in image_name: raise ContractError('cleanup image package is ambiguous')
    return 'projects/axiom-502607/locations/asia-east1/repositories/courier/packages/'+image_name

def _cleanup_json(provider,argv,deadline,clock_ns):
    result=_bounded_call(provider,argv,deadline,clock_ns,stdout_limit=8*1024*1024)
    if result.returncode!=0: raise ContractError('cleanup inventory read failed: '+argv[0])
    try: return read_json_bytes(result.stdout)
    except ContractError as e: raise ContractError('cleanup inventory JSON is invalid') from e

def _cleanup_not_found(result,label):
    error=result.stderr.lower()
    return result.returncode==1 and b'notfound' in error.replace(b' ',b'') and b'namespace' in error and label.lower().encode() in error

def _cleanup_completed_run(args, *, provider, clock_ns=time.monotonic_ns):
    d,ds=descriptor(args.descriptor); receipt=pathlib.Path(args.receipt_dir); art=pathlib.Path(args.artifact_dir)
    safe_dir(receipt); safe_dir(art); _no_symlink_components(receipt); _no_symlink_components(art)
    success_path=receipt/'pilot-cleanup-receipt.json'; status_path=receipt/'pilot-cleanup-status.json'
    if success_path.exists() or success_path.is_symlink(): raise ContractError('cleanup receipt already exists')
    if status_path.is_symlink() or (status_path.exists() and not regular(status_path)): raise ContractError('cleanup status path is unsafe')
    progress={'namespace_absent':False,'main_tag_absent':False,'main_index_absent':False}
    try:
        auth_path=receipt/'controller-runtime-authorization.json'; deadline_path=receipt/'pilot-deadline.json'
        auth_raw=_owned_file(auth_path,0o600,limit=262144).read_bytes(); auth=read_json_bytes(auth_raw); auth_sha=sha_bytes(auth_raw)
        deadline_state=read_json(_owned_file(deadline_path,0o600,limit=65536))
        _strict_object(deadline_state,('schema','descriptor_sha256','authorization_sha256','started_monotonic_ns','deadline_monotonic_ns'),'pilot deadline')
        started=deadline_state.get('started_monotonic_ns'); original=deadline_state.get('deadline_monotonic_ns'); now=clock_ns()
        if deadline_state.get('schema')!='faberline.aw.sift-pilot.deadline.v1' or deadline_state.get('descriptor_sha256')!=ds or deadline_state.get('authorization_sha256')!=auth_sha or type(started) is not int or type(original) is not int or original-started!=5_400_000_000_000 or now<started: raise ContractError('cleanup original deadline receipt invalid')
        deadline=_cleanup_deadline(original,now)
        render=read_json(_owned_file(receipt/'render-output.json',0o600,limit=8*1024*1024)); render_hash=sha_bytes(canon(render)); validate_render(render,d['image']['digest'],ds,d['resources'],d['image']['repository'])
        if (receipt/'descriptor.sha256').read_text().strip()!=ds or (receipt/'render.sha256').read_text().strip()!=render_hash: raise ContractError('cleanup prepared identity changed')
        expected_image={k:d['image'][k] for k in ('repository','digest','unique_tag','source_image_index_sha256','amd64_manifest_sha256','gnu_binary_sha256')}
        if auth.get('schema')!='faberline.aw.sift-pilot.controller-runtime-authorization.v1' or auth.get('descriptor_sha256')!=ds or auth.get('render_sha256')!=render_hash or auth.get('request_sha256')!=REQ or auth.get('source_commit')!=SRC or auth.get('run_id')!=d['run_id'] or auth.get('target')!=TARGET or auth.get('image')!=expected_image or auth.get('auxiliary_image')!=d['auxiliary_images'][0] or auth.get('permitted_actions')!=['run','verify','cleanup'] or auth.get('limits')!={'cost_cap_usd':10,'max_cloud_seconds':5400}: raise ContractError('cleanup controller authority differs')
        acq=auth.get('namespace',{}).get('acquisition_id'); ns_name='sift-pilot-'+d['run_id']
        if auth.get('namespace',{}).get('name')!=ns_name or not isinstance(acq,str) or not re.fullmatch('[0-9a-f]{32}',acq): raise ContractError('cleanup namespace authority differs')
        package=_cleanup_package(d); repository=d['image']['repository']; digest=d['image']['digest']; tag=d['image']['unique_tag']
        desc_argv=('gcloud','artifacts','docker','images','describe',repository+':'+tag,'--project=axiom-502607','--format=json')
        tags_argv=('gcloud','artifacts','docker','tags','list',repository,'--project=axiom-502607','--format=json')
        versions_argv=('gcloud','artifacts','versions','list','--package='+package.rsplit('/',1)[1],'--repository=courier','--location=asia-east1','--project=axiom-502607','--format=json')
        desc=_cleanup_json(provider,desc_argv,deadline,clock_ns)
        if desc.get('image_summary',{}).get('digest')!=digest or desc.get('image_summary',{}).get('fully_qualified_digest')!=repository+'@'+digest: raise ContractError('cleanup approved registry index differs')
        tags=_cleanup_json(provider,tags_argv,deadline,clock_ns); versions=_cleanup_json(provider,versions_argv,deadline,clock_ns)
        pre=_validate_cleanup_registry_inventories(tags,versions,package=package,tag=tag,image=repository,digest=digest,require_present=True)
        ownroot=receipt/'kubernetes-ownership'; safe_dir(ownroot); _no_symlink_components(ownroot)
        own_path=ownroot/('namespace-'+ns_name+'.json'); intent_path=ownroot/('namespace-'+ns_name+'.intent.json'); manifest_path=ownroot/('namespace-'+ns_name+'.manifest.json')
        own=read_json(_owned_file(own_path,0o600,limit=65536)); intent=read_json(_owned_file(intent_path,0o600,limit=65536)); manifest_bytes=_owned_file(manifest_path,0o600,limit=65536).read_bytes() if intent.get('schema','').endswith('.v2') else b''
        live_result=_bounded_call(provider,('kubectl','get','namespace',ns_name,'-o','json'),deadline,clock_ns,stdout_limit=262144)
        if live_result.returncode!=0: raise ContractError('cleanup namespace live ownership is unavailable')
        live=read_json_bytes(live_result.stdout); nsproof=_validate_cleanup_namespace(d,auth,live,own,intent,manifest_bytes)
        helper=pathlib.Path(__file__).with_name('kubernetes-ownership.sh')
        deletion_timeout=max(1,min(300,int((deadline-clock_ns())/1_000_000_000)))
        helper_argv=('/bin/bash','-c','source "$1" && delete_owned_kubernetes_resource "$2" "$3" "$4" "$5" "$6" "$7" "$8"','aw-sift-pilot',str(helper),'namespace',ns_name,str(receipt/'kubernetes-ownership'),TARGET['project_id'],d['run_id'],acq,str(deletion_timeout))
        helper_result=_bounded_call(provider,helper_argv,deadline,clock_ns,stdout_limit=65536)
        if helper_result.returncode!=0: raise ContractError('owned namespace deletion helper failed')
        deletion_path=ownroot/('deleted-namespace-'+ns_name+'.json'); deletion=read_json(_owned_file(deletion_path,0o600,limit=65536))
        _strict_object(deletion,('schema','resource_type','name','project_id','run_id','acceptance_acquisition_id','uid','status','deleted_at'),'namespace deletion receipt')
        if deletion.get('schema')!='axiom.gcp.kubernetes-deletion.v1' or deletion.get('resource_type')!='namespace' or deletion.get('name')!=ns_name or deletion.get('project_id')!=TARGET['project_id'] or deletion.get('run_id')!=d['run_id'] or deletion.get('acceptance_acquisition_id')!=acq or deletion.get('uid')!=nsproof['uid'] or deletion.get('status')!='absent': raise ContractError('namespace deletion receipt differs')
        _utc(deletion.get('deleted_at'),'namespace deletion receipt')
        absent=_bounded_call(provider,('kubectl','get','namespace',ns_name,'-o','json'),deadline,clock_ns,stdout_limit=262144)
        if not _cleanup_not_found(absent,ns_name): raise ContractError('namespace final absence is unproven')
        progress['namespace_absent']=True
        # Namespace teardown may take time. Rebind the exact main index and
        # full inventories immediately before removing its approved tag.
        desc=_cleanup_json(provider,desc_argv,deadline,clock_ns)
        if desc.get('image_summary',{}).get('digest')!=digest or desc.get('image_summary',{}).get('fully_qualified_digest')!=repository+'@'+digest: raise ContractError('cleanup approved registry index changed before tag deletion')
        tags=_cleanup_json(provider,tags_argv,deadline,clock_ns); versions=_cleanup_json(provider,versions_argv,deadline,clock_ns)
        _validate_cleanup_registry_inventories(tags,versions,package=package,tag=tag,image=repository,digest=digest,require_present=True)
        tag_argv=('gcloud','artifacts','docker','tags','delete',repository+':'+tag,'--project=axiom-502607','--quiet')
        deleted=_bounded_call(provider,tag_argv,deadline,clock_ns,stdout_limit=65536)
        if deleted.returncode!=0: raise ContractError('approved main image tag deletion failed')
        # A concurrent tag can start sharing the digest after the tag delete.
        # Refresh complete inventories and keep the version present check
        # separate from the now-absent approved tag check.
        tags=_cleanup_json(provider,tags_argv,deadline,clock_ns); versions=_cleanup_json(provider,versions_argv,deadline,clock_ns)
        _validate_cleanup_registry_inventories(tags,versions,package=package,tag=tag,image=repository,digest=digest,require_present=False,require_version_present=True)
        image_argv=('gcloud','artifacts','docker','images','delete',repository+'@'+digest,'--project=axiom-502607','--quiet')
        deleted=_bounded_call(provider,image_argv,deadline,clock_ns,stdout_limit=65536)
        if deleted.returncode!=0: raise ContractError('approved main image index deletion failed')
        final_tags=_cleanup_json(provider,tags_argv,deadline,clock_ns); final_versions=_cleanup_json(provider,versions_argv,deadline,clock_ns)
        final=_validate_cleanup_registry_inventories(final_tags,final_versions,package=package,tag=tag,image=repository,digest=digest,require_present=False)
        progress['main_tag_absent']=not final['tag_present'] and final['digest_tag_count']==0
        progress['main_index_absent']=not final['version_present']
        if not progress['main_tag_absent'] or not progress['main_index_absent']: raise ContractError('approved main image absence is unproven')
        terminal={'schema':'faberline.aw.sift-pilot.cleanup-receipt.v1','descriptor_sha256':ds,'source_commit':SRC,'run_id':d['run_id'],'namespace_uid':nsproof['uid'],'main_image_digest':digest,'namespace_absent':True,'main_tag_absent':True,'main_index_absent':True,'other_tag_rows_retained':final['tag_count'],'other_version_rows_retained':final['version_count'],'production_accepted':False}
        _atomic_private_write(success_path,canon(terminal)+b'\n')
        try: status_path.unlink()
        except FileNotFoundError: pass
        return terminal
    except ContractError:
        incomplete={'schema':'faberline.aw.sift-pilot.cleanup-status.v1','descriptor_sha256':ds,'run_id':d['run_id'],'status':'incomplete',**progress,'production_accepted':False}
        try: _atomic_private_write(status_path,canon(incomplete)+b'\n')
        except OSError: pass
        raise

def _run_worker(argv):
    descriptor_path,receipt_dir,artifact_dir,ready_path,ready_token=argv
    class Args: pass
    args=Args(); args.descriptor=descriptor_path; args.receipt_dir=receipt_dir; args.artifact_dir=artifact_dir; args.private_root=os.environ.get('SIFT_PILOT_PRIVATE_ROOT','')
    d,ds=descriptor(args.descriptor); deadline_state=read_json(pathlib.Path(args.receipt_dir)/'pilot-deadline.json')
    deadline=deadline_state.get('deadline_monotonic_ns'); now=time.monotonic_ns()
    auth_path=pathlib.Path(args.receipt_dir)/'controller-runtime-authorization.json'; auth=read_json(auth_path); auth_sha=sha_file(auth_path)
    started=deadline_state.get('started_monotonic_ns')
    if deadline_state.get('schema')!='faberline.aw.sift-pilot.deadline.v1' or deadline_state.get('descriptor_sha256')!=ds or deadline_state.get('authorization_sha256')!=auth_sha or type(started) is not int or type(deadline) is not int or deadline-started!=5_400_000_000_000 or deadline<=now: raise ContractError('run deadline receipt invalid')
    render_path=pathlib.Path(args.receipt_dir)/'render-output.json'; render=read_json(render_path); render_sha=pathlib.Path(args.receipt_dir,'render.sha256').read_text().strip()
    if sha_bytes(canon(render))!=render_sha: raise ContractError('prepared render changed after admission')
    validate_render(render,d['image']['digest'],ds,d['resources'],d['image']['repository'])
    context=AdmissionContext(ds,render_sha,auth_sha,auth['namespace']['name'],auth['namespace']['acquisition_id'],auth['node']['name'],auth['node']['uid'],d['image']['digest'],deadline,0,str(pathlib.Path(args.receipt_dir)/'pilot-deadline.json'),d['image']['repository'])
    provider=RuntimeProvider(); clock_ns=time.monotonic_ns
    ns_uid=_run_owned_namespace(args,context,provider,clock_ns)
    validate_bundle(d)
    pod_obj=render['resources'][0]
    pod_name=d['resources']['pod']; pod_obj=_owned_resource_manifest(pod_obj,context.namespace_name,d['run_id'],context.acquisition_id)
    pod_obj['metadata']['name']=pod_name; pod_obj['spec']['nodeName']=context.node_name; pod_obj['metadata']['ownerReferences']=[]
    cfg=_bundle_config_map(d,context.namespace_name,d['run_id'],context.acquisition_id)
    _create_object(provider,clock_ns,deadline,cfg,'ConfigMap',d['resources']['bundle_config_map'])
    secret=_secret_manifest(d,args.private_root,context.namespace_name,d['run_id'],context.acquisition_id)
    _create_object(provider,clock_ns,deadline,secret,'Secret',d['private_inputs'][0]['secret_name'])
    quota=next(x for x in render['resources'] if x.get('kind')=='ResourceQuota'); quota=_owned_resource_manifest(quota,context.namespace_name,d['run_id'],context.acquisition_id); quota['metadata']['name']=d['resources']['resource_quota']
    policy=next(x for x in render['resources'] if x.get('kind')=='NetworkPolicy'); policy=_owned_resource_manifest(policy,context.namespace_name,d['run_id'],context.acquisition_id); policy['metadata']['name']=d['resources']['network_policy']
    _create_object(provider,clock_ns,deadline,quota,'ResourceQuota',d['resources']['resource_quota'])
    _create_object(provider,clock_ns,deadline,policy,'NetworkPolicy',d['resources']['network_policy'])
    _create_object(provider,clock_ns,deadline,pod_obj,'Pod',pod_name)
    pod_uid=_wait_pod(provider,context,pod_name,ns_uid,deadline,clock_ns)
    ready=pathlib.Path(ready_path)
    if not ready.is_absolute() or ready.exists() or ready.is_symlink(): raise ContractError('supervisor readiness path is unsafe')
    _atomic_private_write(ready,('complete\t'+ready_token+'\n').encode('ascii'))
    _execute_run(provider,context,d,pod_name,pod_uid,deadline,clock_ns,args)
    return 0

def _poll_source_request(provider,context,pod_name,pod_uid,deadline,clock_ns,seen,completed,rows,expected):
    action,index,pace=expected
    while clock_ns()<deadline:
        result=_bounded_call(provider,_exec_argv(context.namespace_name,pod_name,'control-helper',('/bin/cat','/work/control/request.json')),deadline,clock_ns,stdout_limit=16384)
        if result.returncode!=0:
            time.sleep(min(.2,max(0,(deadline-clock_ns())/1_000_000_000))); continue
        request=read_json_bytes(result.stdout)
        _strict_object(request,('schema','descriptor_sha256','pod_uid','server_container','restart_index','paced_seconds','request_id','action'),'restart request')
        rid=request.get('request_id')
        if not isinstance(rid,str) or not re.fullmatch(r'[0-9a-f]{32}',rid): raise ContractError('source restart request ID invalid')
        payload=canon(request)
        if rid in seen:
            if seen[rid]!=payload: raise ContractError('source restart request changed under a seen ID')
            if rid not in completed: raise ContractError('source restart request ID replayed before ACK')
            prior=completed[rid]
            prior['unchanged_poll_observations']+=1
            time.sleep(min(.2,max(0,(deadline-clock_ns())/1_000_000_000)))
            continue
        wanted={'schema':'faberline.sift-pilot.restart-request.v1','descriptor_sha256':context.descriptor_sha256,'pod_uid':pod_uid,'server_container':'server','restart_index':index,'paced_seconds':pace,'action':action}
        if any(request.get(k)!=v for k,v in wanted.items()): raise ContractError('source restart request binding or order mismatch')
        return request,payload
    raise ContractError('source restart request deadline expired')

def _execute_run(provider,context,d,pod_name,pod_uid,deadline,clock_ns,args):
    namespace=context.namespace_name; paths={'ack':'/work/control/ack.json','artifact_root':'/work/artifacts/','control_input':'/work/control/control-input.json','control_result':'/work/control/control-result.json','request':'/work/control/request.json','run_input':'/work/control/run-input.json','run_result':'/work/control/run-result.json'}
    run_input={'schema':'faberline.aw.sift-pilot.run-input.v1','phase':'load','descriptor_sha256':context.descriptor_sha256,'source_commit':d['source_commit'],'main_image_digest':d['image']['digest'],'pod_uid':pod_uid,'paced_seconds':0,'items_per_second':100,'load_seconds':1800,'expected_items':180000,'restart_seconds':[0,900],'paths':paths}
    _exec_write(provider,deadline,clock_ns,namespace,pod_name,'control-helper',paths['run_input'],_json_bytes(run_input))
    run_argv=_exec_argv(namespace,pod_name,'control-helper',('python3','/opt/sift-pilot/run.py','--input',paths['run_input'],'--output',paths['run_result']))
    outcome={}
    def run_callback():
        try: outcome['result']=_bounded_call(provider,run_argv,deadline,clock_ns,capture_output=False)
        except Exception as e: outcome['error']=e
    thread=threading.Thread(target=run_callback,name='sift-pilot-run-callback',daemon=True); thread.start()
    completed_rows=[]; seen={}; completed_acks={}; last_pid=None
    expected_sequence=(('pause',1,0),('resume_restart',1,0),('pause',2,900),('resume_restart',2,900))
    for action,index,pace in expected_sequence:
        request,payload=_poll_source_request(provider,context,pod_name,pod_uid,deadline,clock_ns,seen,completed_acks,completed_rows,(action,index,pace))
        rid=request['request_id']; control={'schema':'faberline.sift-pilot.control-input.v1',**{k:v for k,v in request.items() if k!='schema'}}
        _node_ready(provider,context,deadline,clock_ns)
        before=_pod_snapshot(provider,context,pod_name,deadline,clock_ns)
        expected_before=index-1; before_state='ready' if action=='pause' else 'paused'
        actual_uid,count=_validate_pod(before,context,pod_name,None,expected_before,before_state)
        if actual_uid!=pod_uid: raise ContractError('restart action precondition Pod UID mismatch')
        _exec_write(provider,deadline,clock_ns,namespace,pod_name,'control-helper',paths['control_input'],_json_bytes(control))
        helper_argv=_exec_argv(namespace,pod_name,'control-helper',('python3','/opt/sift-pilot/server-control.py','--input',paths['control_input'],'--output',paths['control_result']))
        helper=_bounded_call(provider,helper_argv,deadline,clock_ns,capture_output=False)
        if helper.returncode!=0: raise ContractError('restart helper callback failed')
        raw=_exec_read(provider,deadline,clock_ns,namespace,pod_name,'control-helper',paths['control_result'],16384)
        result=read_json_bytes(raw)
        expected_pid=last_pid if last_pid is not None else result.get('old_pid')
        wanted={'schema':'faberline.sift-pilot.control-result.v1','descriptor_sha256':context.descriptor_sha256,'pod_uid':pod_uid,'server_container':'server','restart_index':index,'paced_seconds':pace,'request_id':rid,'action':action,'gnu_binary_sha256':GNU,'uid':65532,'ready':action=='resume_restart','ok':True}
        if any(result.get(k)!=v for k,v in wanted.items()) or type(result.get('old_pid')) is not int or type(result.get('new_pid')) is not int or result.get('old_pid')!=expected_pid or (action=='pause' and result['new_pid']!=result['old_pid']) or (action=='resume_restart' and result['new_pid']==result['old_pid']): raise ContractError('restart helper result binding mismatch')
        expected_after=index if action=='resume_restart' else index-1
        if action=='pause':
            snap=_pod_snapshot(provider,context,pod_name,deadline,clock_ns)
            uid_after,count_after=_validate_pod(snap,context,pod_name,None,expected_after,'paused')
        else:
            _wait_pod_recovery(provider,context,pod_name,None,pod_uid,expected_before,expected_after,deadline,clock_ns)
            snap=_pod_snapshot(provider,context,pod_name,deadline,clock_ns)
            uid_after,count_after=_validate_pod(snap,context,pod_name,None,expected_after,'ready')
        if uid_after!=pod_uid: raise ContractError('Pod UID changed during restart action')
        if last_pid is None: last_pid=result['old_pid']
        if action=='resume_restart': last_pid=result['new_pid']
        ack={'schema':'faberline.aw.sift-pilot.restart-ack.v1',**{k:v for k,v in result.items() if k not in ('schema','gnu_binary_sha256','uid','ready','ok')},'gnu_binary_sha256':GNU,'uid':65532,'ready':action=='resume_restart','ok':True,'container_restart_count':count_after,'observed_at':datetime.datetime.now(datetime.timezone.utc).replace(microsecond=0).strftime('%Y-%m-%dT%H:%M:%SZ')}
        row={'order':('pause-' if action=='pause' else 'resume-')+str(index),'request':request,'control_input':control,'control_result':result,'ack':ack,'helper_actions':1,'unchanged_poll_observations':0,'request_file_persists_for_duplicate_poll':True}
        candidate=completed_rows+[row]; validate_restart_prefix(candidate,descriptor_sha256=context.descriptor_sha256,pod_uid=pod_uid)
        _exec_write(provider,deadline,clock_ns,namespace,pod_name,'control-helper',paths['ack'],_json_bytes(ack))
        seen[rid]=payload; completed_acks[rid]=row; completed_rows.append(row)
    if validate_restart_sequence(completed_rows,descriptor_sha256=context.descriptor_sha256,pod_uid=pod_uid)!=2: raise ContractError('restart chain count mismatch')
    remaining=max(0,(deadline-clock_ns())/1_000_000_000); thread.join(timeout=remaining)
    if thread.is_alive(): raise ContractError('runner callback did not finish before pilot deadline')
    if 'error' in outcome: raise ContractError('runner callback execution failed') from outcome['error']
    callback=outcome.get('result')
    if callback is None or callback.returncode!=0: raise ContractError('runner callback returned failure')
    result_raw=_exec_read(provider,deadline,clock_ns,namespace,pod_name,'control-helper',paths['run_result'],65536)
    result=read_json_bytes(result_raw)
    _strict_object(result,('artifacts','descriptor_sha256','main_image_digest','phase','production_accepted','schema','sent_items','source_commit'),'run output')
    if result['schema']!='faberline.aw.sift-pilot.run-output.v1' or result['descriptor_sha256']!=context.descriptor_sha256 or result['main_image_digest']!=d['image']['digest'] or result['source_commit']!=d['source_commit'] or result['phase']!='load' or result['production_accepted'] is not False or result['sent_items']!=180000: raise ContractError('runner output binding mismatch')
    arts=result['artifacts']
    if not isinstance(arts,list) or len(arts)!=1: raise ContractError('runner artifact set invalid')
    artifact=arts[0]; _strict_object(artifact,('bytes','relative_path','sha256'),'runner artifact')
    if artifact['relative_path']!='evidence.tar.gz' or type(artifact['bytes']) is not int or not 1<=artifact['bytes']<=536870912 or not HEX.fullmatch(artifact['sha256']): raise ContractError('runner artifact declaration invalid')
    artifact_bytes=_exec_read(provider,deadline,clock_ns,namespace,pod_name,'control-helper','/work/artifacts/evidence.tar.gz',536870912)
    if len(artifact_bytes)!=artifact['bytes'] or sha_bytes(artifact_bytes)!=artifact['sha256']: raise ContractError('bounded artifact handoff digest mismatch')
    artdir=pathlib.Path(args.artifact_dir); safe_dir(artdir)
    evidence_path=artdir/'evidence.tar.gz'; index_path=artdir/'artifact-index.json'
    if evidence_path.exists() or evidence_path.is_symlink() or index_path.exists() or index_path.is_symlink(): raise ContractError('host artifact outputs already exist')
    _atomic_private_write(evidence_path,artifact_bytes)
    index={'schema':'faberline.aw.sift-pilot.artifact-index.v1','descriptor_sha256':context.descriptor_sha256,'source_commit':d['source_commit'],'main_image_digest':d['image']['digest'],'files':[{'relative_path':'evidence.tar.gz','bytes':len(artifact_bytes),'sha256':sha_bytes(artifact_bytes)}]}
    index_raw=_json_bytes(index); _atomic_private_write(index_path,index_raw)
    index_hash=sha_bytes(index_raw)
    safe={'schema':'faberline.aw.sift-pilot.run-receipt.v1','descriptor_sha256':context.descriptor_sha256,'source_commit':d['source_commit'],'run_id':d['run_id'],'namespace_uid':_namespace_uid_from_receipt(args.receipt_dir,context),'pod_uid':pod_uid,'node_uid':context.node_uid,'artifact_index_sha256':index_hash,'artifact_count':1,'restart_chains':2,'container_restarts':2,'sent_items':result['sent_items'],'production_accepted':False}
    _atomic_private_write(pathlib.Path(args.receipt_dir)/'pilot-run-receipt.json',_json_bytes(safe))

def read_json_bytes(raw):
    try: return json.loads(raw.decode('utf-8'),object_pairs_hook=_pairs,parse_constant=lambda x: (_ for _ in ()).throw(ContractError('non-finite JSON')))
    except (UnicodeError,json.JSONDecodeError) as e: raise ContractError('invalid JSON bytes') from e

def _namespace_uid_from_receipt(receipt_dir,context):
    name=context.namespace_name; p=pathlib.Path(receipt_dir)/'kubernetes-ownership'/('namespace-'+name+'.json')
    obj=read_json(_owned_file(p,0o600))
    expected={'schema':'axiom.gcp.kubernetes-ownership.v1','resource_type':'namespace','api_version':'v1','kind':'Namespace','name':name,'project_id':TARGET['project_id'],'run_id':name.removeprefix('sift-pilot-'),'acceptance_acquisition_id':context.acquisition_id}
    if set(obj)!=set(expected)|{'uid','created_resource_version'} or any(obj.get(k)!=v for k,v in expected.items()) or not isinstance(obj.get('uid'),str) or not obj['uid'] or not isinstance(obj.get('created_resource_version'),str) or not obj['created_resource_version']: raise ContractError('namespace ownership receipt invalid')
    return obj['uid']

def run_after_admission(args, *, provider, clock_ns):
    context=admit_run(args,provider=provider,clock_ns=clock_ns)
    remaining=(context.outer_deadline_monotonic_ns-clock_ns())/1_000_000_000
    grace=20; reserve=20; preflight=min(300,int(remaining/8))
    run=int(remaining)-preflight-grace-reserve
    if preflight<1 or run<1: raise ContractError('insufficient deadline for supervised run allocation')
    ready_dir=pathlib.Path(args.receipt_dir)/'supervisor'; ready_dir.mkdir(mode=0o700,exist_ok=True); safe_dir(ready_dir)
    ready=ready_dir/'cloud-ready.txt'; token=__import__('secrets').token_hex(32)
    supervisor=pathlib.Path(__file__).with_name('run-supervisor.py')
    loader='import importlib.util,sys; p=sys.argv[1]; s=importlib.util.spec_from_file_location("sift_pilot_worker",p); m=importlib.util.module_from_spec(s); s.loader.exec_module(m); raise SystemExit(m._run_worker(sys.argv[2:]))'
    child=(sys.executable,'-c',loader,str(pathlib.Path(__file__).resolve()),str(pathlib.Path(args.descriptor).resolve()),str(pathlib.Path(args.receipt_dir).resolve()),str(pathlib.Path(args.artifact_dir).resolve()),str(ready),token)
    argv=(sys.executable,str(supervisor),'--preflight-deadline-seconds',str(preflight),'--deadline-seconds',str(run),'--shutdown-grace-seconds',str(grace),'--ready-path',str(ready),'--ready-token',token,'--cleanup-ready-directory',str(ready_dir),'--',*child)
    result=provider.call(argv,deadline_monotonic_ns=context.outer_deadline_monotonic_ns)
    if result.returncode!=0: raise ContractError('supervised pilot run failed')
    receipt=pathlib.Path(args.receipt_dir)/'pilot-run-receipt.json'
    if not regular(receipt): raise ContractError('supervised run did not write a terminal receipt')
def _pairs(pairs):
    d={}
    for k,v in pairs:
        if k in d: raise ContractError('duplicate JSON key')
        d[k]=v
    return d
def read_json(p):
    try: return json.loads(pathlib.Path(p).read_text(encoding='utf-8'), object_pairs_hook=_pairs, parse_constant=lambda x: (_ for _ in ()).throw(ContractError('non-finite JSON')))
    except (OSError, UnicodeError, json.JSONDecodeError) as e: raise ContractError(f'invalid JSON: {e}')
def canon(v): return json.dumps(v,sort_keys=True,separators=(',',':'),ensure_ascii=False,allow_nan=False).encode()
def sha_bytes(b): return hashlib.sha256(b).hexdigest()
def sha_file(p):
    h=hashlib.sha256()
    with open(p,'rb') as f:
        for b in iter(lambda:f.read(1024*1024),b''): h.update(b)
    return h.hexdigest()
def regular(p):
    q=pathlib.Path(p); return q.is_file() and not q.is_symlink()
def safe_dir(p, mode=0o700):
    q=pathlib.Path(p)
    if not q.is_absolute() or not q.is_dir() or q.is_symlink() or stat.S_IMODE(q.stat().st_mode)!=mode: raise ContractError('unsafe directory')
    if q.stat().st_uid != os.getuid(): raise ContractError('directory owner mismatch')

def _no_symlink_components(p):
    q=pathlib.Path(p)
    cur=pathlib.Path(q.anchor)
    for part in q.parts[1:]:
        cur=cur/part
        if cur.is_symlink(): raise ContractError('directory path contains symlink')
def descriptor(p):
    if not regular(p): raise ContractError('descriptor must be regular non-symlink')
    d=read_json(p)
    if not isinstance(d,dict) or set(d)!=KEYS: raise ContractError('descriptor keys are not closed')
    if d['schema']!='faberline.aw.sift-pilot-descriptor.v1' or d['request_sha256']!=REQ or d['source_commit']!=SRC: raise ContractError('descriptor identity mismatch')
    if not isinstance(d['run_id'],str) or not re.fullmatch(r'[a-z0-9](?:[a-z0-9-]{0,16}[a-z0-9])?',d['run_id']): raise ContractError('invalid run_id')
    if d['target']!=TARGET or d['trial']!=TRIAL: raise ContractError('target or trial mismatch')
    im=d['image']; required={'repository','digest','unique_tag','source_image_index_sha256','amd64_manifest_sha256','gnu_binary_sha256'}
    if set(im)!=required or not re.fullmatch(r'sha256:[0-9a-f]{64}',im['digest']) or any(not HEX.fullmatch(im[k]) for k in required-{'repository','digest','unique_tag'}): raise ContractError('invalid image')
    if im['digest']!='sha256:'+SOURCE_INDEX: raise ContractError('image digest differs from approved source index')
    if im['source_image_index_sha256']!=SOURCE_INDEX or im['amd64_manifest_sha256']!=AMD64 or im['gnu_binary_sha256']!=GNU: raise ContractError('image provenance mismatch')
    if not isinstance(im['repository'],str) or not im['repository'] or not isinstance(im['unique_tag'],str) or not im['unique_tag']: raise ContractError('invalid image authority')
    if d['auxiliary_images']!=[{'name':'sift-acceptance-runner','reference':'asia-east1-docker.pkg.dev/axiom-502607/courier/sift-acceptance-runner@'+AUX,'digest':AUX}]: raise ContractError('auxiliary image mismatch')
    r=d['resources'];
    if set(r)!={'pod','resource_quota','network_policy','bundle_config_map'} or any(not re.fullmatch(r'[a-z0-9-]+',str(v)) for v in r.values()): raise ContractError('unsafe resource name')
    if d['private_inputs']!=[{'secret_name':'trial-credentials','secret_type':'Opaque','keys':PRIVATE}]: raise ContractError('private input mismatch')
    b=d['bundle'];
    if set(b)!={'root','metadata_sha256','render','run','control','verify'} or not HEX.fullmatch(b['metadata_sha256']): raise ContractError('bundle mismatch')
    if not pathlib.Path(b['root']).is_absolute() or any(x not in b for x in ('render','run','control','verify')): raise ContractError('bundle root')
    return d,sha_bytes(canon(d))
def validate_bundle(d):
    b=d['bundle']; root=pathlib.Path(b['root']); meta=root/'bundle-metadata.json'
    if not regular(meta): raise ContractError('bundle metadata missing')
    if sha_file(meta)!=d['bundle']['metadata_sha256']: raise ContractError('bundle metadata hash')
    m=read_json(meta)
    if set(m)!={'schema','files'} or m['schema']!='faberline.sift-pilot.bundle-metadata.v1' or not isinstance(m['files'],list): raise ContractError('bundle metadata schema')
    seen=set()
    required_members={'render.py','run.py','server-control.py','verify.py','common.py','source.tgz'}
    for e in m['files']:
        if set(e)!={'relative_path','sha256'} or not isinstance(e['relative_path'],str) or e['relative_path'] in seen or pathlib.PurePosixPath(e['relative_path']).is_absolute() or '..' in pathlib.PurePosixPath(e['relative_path']).parts or not HEX.fullmatch(e['sha256']): raise ContractError('unsafe bundle file')
        seen.add(e['relative_path']); original=root/e['relative_path']
        if original.is_symlink(): raise ContractError('bundle file symlink')
        p=original.resolve()
        if root.resolve() not in p.parents or not regular(p) or sha_file(p)!=e['sha256']: raise ContractError('bundle file hash')
    if seen != required_members: raise ContractError('bundle metadata files are not closed')
    for name in ('render','run','control','verify'):
        if pathlib.PurePosixPath(b[name]).is_absolute() or b[name] not in seen or not regular(root/b[name]): raise ContractError('callback membership')
    return m

STDIO_ADAPTER_SHA256='d6e3d910a6e9d038e35ff059d96232c4ed18d239d0cfa48bb8d2980be6209a43'
STDIO_INIT_COMMAND=['/bin/sh','-c','exec python3 -c "$1" >/dev/null 2>&1','--',"import sys;sys.dont_write_bytecode=True;sys.path.insert(0,'/opt/sift-pilot');from render import LAUNCHER_INSTALL;exec(LAUNCHER_INSTALL)"]
STDIO_INIT_SECURITY={'runAsUser':65532,'runAsGroup':65532,'runAsNonRoot':True,'readOnlyRootFilesystem':True,'capabilities':{'drop':['ALL']},'allowPrivilegeEscalation':False}
STDIO_INIT_RESOURCES={'requests':{'cpu':'25m','memory':'64Mi','ephemeral-storage':'8Mi'},'limits':{'cpu':'100m','memory':'128Mi','ephemeral-storage':'16Mi'}}
STDIO_LAUNCHER_MOUNT={'mountPath':'/launcher','name':'launcher','readOnly':True}

def _validate_stdio_v2(spec,digest,main_repository):
    init=spec.get('initContainers')
    if not isinstance(init,list) or len(init)!=1: raise ContractError('init count must be exactly one stdio installer')
    c=init[0]
    if set(c)!={'name','image','imagePullPolicy','command','securityContext','resources','volumeMounts'}: raise ContractError('init schema or env/secret fields invalid')
    fixed_image='asia-east1-docker.pkg.dev/axiom-502607/courier/sift-acceptance-runner@'+AUX
    if c['name']!='install-stdio' or c['image']!=fixed_image or c['imagePullPolicy']!='IfNotPresent': raise ContractError('init image or identity invalid')
    if c['command']!=STDIO_INIT_COMMAND: raise ContractError('init installer command invalid')
    if c['securityContext']!=STDIO_INIT_SECURITY: raise ContractError('init security invalid')
    if c['resources']!=STDIO_INIT_RESOURCES: raise ContractError('init resources invalid')
    if c['volumeMounts']!=[{'mountPath':'/launcher','name':'launcher','readOnly':False},{'mountPath':'/opt/sift-pilot','name':'bundle','readOnly':True}]: raise ContractError('init mount invalid')
    vols=[v for v in spec.get('volumes',[]) if v.get('name')=='launcher']
    if len(vols)!=1 or set(vols[0])!={'name','emptyDir'} or vols[0]['emptyDir']!={'sizeLimit':'16Mi'}: raise ContractError('launcher volume size or shape invalid')
    containers=spec['containers']
    expected_images={'server':main_repository+'@'+digest,'receiver':fixed_image,'control-helper':fixed_image}
    for c in containers:
        if c.get('image')!=expected_images.get(c.get('name')): raise ContractError('stdio regular image identity invalid')
        mounts=[m for m in c.get('volumeMounts',[]) if m.get('name')=='launcher' or m.get('mountPath')=='/launcher']
        if mounts!=[STDIO_LAUNCHER_MOUNT]: raise ContractError('stdio launcher mount must be read-only in every regular container')
        if not isinstance(c.get('command'),list) or not c['command'] or c['command'][0]!='/launcher/stdio-null': raise ContractError('stdio launch command invalid')

def _resource_value(value, resource):
    if not isinstance(value,str): raise ContractError('render resource quantity invalid')
    if resource=='cpu':
        m=re.fullmatch(r'(\d+)(m)?',value)
        if not m: raise ContractError('render CPU quantity invalid')
        return int(m.group(1)) if m.group(2) else int(m.group(1))*1000
    m=re.fullmatch(r'(\d+)(Ki|Mi|Gi)?',value)
    if not m: raise ContractError('render storage quantity invalid')
    return int(m.group(1))*{'Ki':1024,'Mi':1024**2,'Gi':1024**3,None:1}[m.group(2)]

def _effective_pod_resources(out,field):
    spec=out['resources'][0]['spec']; regular={k:0 for k in ('cpu','memory','ephemeral-storage')}; initmax={k:0 for k in regular}
    for c in spec['containers']:
        for k in regular: regular[k]+=_resource_value(c['resources'][field][k],k)
    for c in spec.get('initContainers',[]):
        for k in regular: initmax[k]=max(initmax[k],_resource_value(c['resources'][field][k],k))
    result={k:max(regular[k],initmax[k]) for k in regular}
    for v in spec.get('volumes',[]):
        empty=v.get('emptyDir')
        if empty and 'sizeLimit' in empty: result['ephemeral-storage']+=_resource_value(empty['sizeLimit'],'ephemeral-storage')
    return result

def effective_pod_requests(out): return _effective_pod_resources(out,'requests')
def effective_pod_limits(out): return _effective_pod_resources(out,'limits')

def _existing_pod_requests(pod_spec):
    regular={k:0 for k in ('cpu','memory','ephemeral-storage')}; initmax={k:0 for k in regular}
    for c in pod_spec.get('containers',[]):
        req=c.get('resources',{}).get('requests',{})
        for k in regular:
            if k not in req: raise ContractError('existing pod resource headroom is unknown')
            regular[k]+=_resource_value(req[k],k)
    for c in pod_spec.get('initContainers',[]):
        req=c.get('resources',{}).get('requests',{})
        for k in regular:
            if k not in req: raise ContractError('existing init resource headroom is unknown')
            initmax[k]=max(initmax[k],_resource_value(req[k],k))
    result={k:max(regular[k],initmax[k]) for k in regular}
    for v in pod_spec.get('volumes',[]):
        empty=v.get('emptyDir')
        if empty and 'sizeLimit' in empty: result['ephemeral-storage']+=_resource_value(empty['sizeLimit'],'ephemeral-storage')
    return result

def validate_render(out,digest,ds,r,main_repository=None):
    if out.get('schema')!='faberline.aw.sift-pilot.render-output.v1' or out.get('phase')!='render' or out.get('descriptor_sha256')!=ds: raise ContractError('render identity')
    resources=out.get('resources');
    if not isinstance(resources,list) or len(resources)!=3 or [x.get('kind') for x in resources]!=['Pod','ResourceQuota','NetworkPolicy']: raise ContractError('render resources')
    pod=resources[0]; spec=pod.get('spec',{}); names=[x.get('name') for x in spec.get('containers',[])]
    if names!=['server','receiver','control-helper'] or spec.get('shareProcessNamespace') is not True or spec.get('restartPolicy')!='Always': raise ContractError('pod containers')
    if spec.get('hostNetwork') is True or spec.get('hostPID') is True or spec.get('hostIPC') is True: raise ContractError('pod security: host namespace')
    pod_security=spec.get('securityContext')
    if not isinstance(pod_security,dict) or pod_security.get('runAsUser')!=65532 or pod_security.get('runAsGroup')!=65532 or pod_security.get('fsGroup')!=65532 or pod_security.get('seccompProfile')!={'type':'RuntimeDefault'}: raise ContractError('pod security')
    for c in spec['containers']:
        cs=c.get('securityContext')
        if not isinstance(cs,dict) or cs.get('runAsUser')!=65532 or cs.get('runAsGroup')!=65532 or cs.get('runAsNonRoot') is not True or cs.get('readOnlyRootFilesystem') is not True or cs.get('capabilities')!={'drop':['ALL']} or cs.get('allowPrivilegeEscalation') is not False: raise ContractError('container security')
        if not isinstance(c.get('resources'),dict) or not c['resources'].get('limits') or not c['resources'].get('requests'): raise ContractError('container resources')
    if 'initContainers' in spec:
        if not main_repository: raise ContractError('stdio render requires descriptor main image binding')
        _validate_stdio_v2(spec,digest,main_repository)
    quota=resources[1].get('spec',{}).get('hard')
    if not isinstance(quota,dict) or not quota or any(not isinstance(v,str) or not re.fullmatch(r'[1-9][0-9]*(?:m|Mi|Gi)?',v) for v in quota.values()): raise ContractError('resource quota')
    network=resources[2].get('spec')
    if network != {'podSelector':{},'policyTypes':['Ingress','Egress'],'ingress':[],'egress':[]}: raise ContractError('network policy')
    if out.get('runner_target',{}).get('container')!='control-helper': raise ContractError('runner target')
    return out
def prepare(args):
    d,ds=descriptor(args.descriptor); safe_dir(args.artifact_dir); pathlib.Path(args.receipt_dir).mkdir(parents=True,exist_ok=True); validate_bundle(d)
    root=pathlib.Path(d['bundle']['root']); inp=pathlib.Path(args.receipt_dir)/'render-input.json'; outp=pathlib.Path(args.receipt_dir)/'render-output.json'
    payload={'schema':'faberline.aw.sift-pilot.render-input.v1','phase':'render','descriptor_sha256':ds,'source_commit':SRC,'main_image':d['image']['repository']+'@'+d['image']['digest'],'auxiliary_image':d['auxiliary_images'][0]['reference'],'resources':d['resources'],'private_inputs':d['private_inputs']}
    inp.write_bytes(canon(payload)); subprocess.run([sys.executable,str(root/d['bundle']['render']),'--input',str(inp),'--output',str(outp)],check=True,env={k:v for k,v in os.environ.items() if not (k.startswith('GOOGLE_') or k.startswith('CLOUDSDK_'))})
    rendered=read_json(outp); validate_render(rendered,d['image']['digest'],ds,d['resources'],d['image']['repository']); (pathlib.Path(args.receipt_dir)/'descriptor.sha256').write_text(ds+'\n'); (pathlib.Path(args.receipt_dir)/'render.sha256').write_text(sha_bytes(canon(rendered))+'\n')
def _require_shared_macos_clock(phase):
    if phase in ('run','verify','cleanup') and sys.platform=='darwin' and sys.version_info<(3,10):
        raise ContractError('macOS runtime requires Python 3.10 or newer for shared monotonic deadlines')

_LOCAL_PYTHON_ALIAS_DIR=None
_LOCAL_PYTHON_ALIAS_TEMP=None

def _bind_local_python_path():
    if sys.platform!='darwin': return
    runtime=pathlib.Path(sys.executable).resolve()
    alias=runtime.parent/'python3'
    try:
        resolved=alias.resolve(strict=True)
        if resolved!=runtime or not os.access(alias,os.X_OK): raise ContractError('compatible local runtime PATH alias mismatch')
        directory=str(runtime.parent)
    except FileNotFoundError:
        global _LOCAL_PYTHON_ALIAS_DIR,_LOCAL_PYTHON_ALIAS_TEMP
        if _LOCAL_PYTHON_ALIAS_TEMP is None:
            _LOCAL_PYTHON_ALIAS_TEMP=tempfile.TemporaryDirectory(prefix='sift-pilot-python-')
            local_alias=pathlib.Path(_LOCAL_PYTHON_ALIAS_TEMP.name)/'python3'
            try: local_alias.symlink_to(runtime)
            except OSError as e: raise ContractError('compatible local runtime PATH alias unavailable') from e
            _LOCAL_PYTHON_ALIAS_DIR=_LOCAL_PYTHON_ALIAS_TEMP.name
        local_alias=pathlib.Path(_LOCAL_PYTHON_ALIAS_DIR)/'python3'
        try: resolved=local_alias.resolve(strict=True)
        except OSError as e: raise ContractError('compatible local runtime PATH alias unavailable') from e
        if resolved!=runtime or not os.access(local_alias,os.X_OK): raise ContractError('compatible local runtime PATH alias mismatch')
        directory=_LOCAL_PYTHON_ALIAS_DIR
    except OSError as e: raise ContractError('compatible local runtime PATH alias unavailable') from e
    entries=os.environ.get('PATH','').split(os.pathsep)
    os.environ['PATH']=os.pathsep.join([directory]+[entry for entry in entries if entry and entry!=directory])

def main(argv=None):
    ap=argparse.ArgumentParser(); ap.add_argument('phase',choices=['prepare','run','verify','cleanup']); ap.add_argument('--descriptor',required=True); ap.add_argument('--receipt-dir',required=True); ap.add_argument('--artifact-dir',required=True); a=ap.parse_args(argv)
    try:
        _require_shared_macos_clock(a.phase)
        if a.phase in ('run','verify','cleanup'): _bind_local_python_path()
        if a.phase=='prepare': prepare(a)
        elif a.phase=='run':
            a.private_root=os.environ.get('SIFT_PILOT_PRIVATE_ROOT','')
            run_after_admission(a,provider=RuntimeProvider(),clock_ns=time.monotonic_ns)
        elif a.phase=='verify': _verify_completed_run(a)
        else: _cleanup_completed_run(a,provider=RuntimeProvider(),clock_ns=time.monotonic_ns)
    except (ContractError,subprocess.CalledProcessError) as e: print(str(e),file=sys.stderr); return 1
    return 0
if __name__=='__main__': raise SystemExit(main())
