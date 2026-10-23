#!/usr/bin/env python3
import json, os, pathlib, re, subprocess, sys, tempfile
HERE=pathlib.Path(__file__).resolve().parent
MOD=HERE/'sift-pilot-contract.py'
import importlib.util
spec=importlib.util.spec_from_file_location('pilot',MOD); pilot=importlib.util.module_from_spec(spec); spec.loader.exec_module(pilot)
def fixture(t):
    root=pathlib.Path(t)/'bundle'; root.mkdir()
    files={n:(n+' body\n').encode() for n in ('render.py','run.py','server-control.py','verify.py','common.py','source.tgz')}
    for n,b in files.items(): (root/n).write_bytes(b)
    (root/'bundle-metadata.json').write_bytes(pilot.canon({'schema':'faberline.sift-pilot.bundle-metadata.v1','files':[{'relative_path':n,'sha256':pilot.sha_bytes(b)} for n,b in files.items()]}))
    image={'repository':'example.invalid/sift-pilot','digest':'sha256:'+pilot.SOURCE_INDEX,'unique_tag':'pilot-a605ae3-20261005','source_image_index_sha256':pilot.SOURCE_INDEX,'amd64_manifest_sha256':pilot.AMD64,'gnu_binary_sha256':pilot.GNU}
    d={'schema':'faberline.aw.sift-pilot-descriptor.v1','request_sha256':pilot.REQ,'source_commit':pilot.SRC,'run_id':'a605ae3-1005','target':pilot.TARGET,'trial':pilot.TRIAL,'image':image,'auxiliary_images':[{'name':'sift-acceptance-runner','reference':'asia-east1-docker.pkg.dev/axiom-502607/courier/sift-acceptance-runner@'+pilot.AUX,'digest':pilot.AUX}],'resources':{'pod':'sift-pilot-a605ae3-1005','resource_quota':'pilot-quota','network_policy':'pilot-deny-all','bundle_config_map':'pilot-bundle'},'private_inputs':[{'secret_name':'trial-credentials','secret_type':'Opaque','keys':pilot.PRIVATE}],'bundle':{'root':str(root),'metadata_sha256':pilot.sha_file(root/'bundle-metadata.json'),'render':'render.py','run':'run.py','control':'server-control.py','verify':'verify.py'}}
    return d,root
def write_descriptor(p,d): p.write_bytes(pilot.canon(d))
def test_duplicate():
    with tempfile.TemporaryDirectory() as t:
        p=pathlib.Path(t)/'x'; p.write_text('{"a":1,"a":2}')
        try: pilot.read_json(p); assert False
        except pilot.ContractError: pass
def test_canonical_hash_and_safe_dir():
    assert pilot.sha_bytes(pilot.canon({'b':1,'a':'é'}))==pilot.sha_bytes(pilot.canon({'a':'é','b':1}))
    with tempfile.TemporaryDirectory() as t:
        p=pathlib.Path(t); os.chmod(p,0o700); pilot.safe_dir(p)
def test_closed_descriptor_rejects_private_reference():
    with tempfile.TemporaryDirectory() as t:
        p=pathlib.Path(t)/'d'; p.write_text('{"schema":"x","private_reference":"secret"}')
        try: pilot.descriptor(p); assert False
        except pilot.ContractError: pass
def test_descriptor_rejects_alternate_valid_image_digest_with_approved_index_unchanged():
    with tempfile.TemporaryDirectory() as t:
        d,_=fixture(t); p=pathlib.Path(t)/'descriptor.json'
        d['image']['digest']='sha256:'+'e'*64
        write_descriptor(p,d)
        try: pilot.descriptor(p); assert False, 'descriptor accepted a main digest that differs from its approved source index'
        except pilot.ContractError as e: assert 'image' in str(e).lower() or 'digest' in str(e).lower(), str(e)
def test_run_id_accepts_lowercase_hyphen():
    with tempfile.TemporaryDirectory() as t:
        d,_=fixture(t); p=pathlib.Path(t)/'descriptor.json'; write_descriptor(p,d)
        parsed,_=pilot.descriptor(p); assert parsed['run_id']=='a605ae3-1005'
        d['run_id']='bad_underscore'; write_descriptor(p,d)
        try: pilot.descriptor(p); assert False
        except pilot.ContractError: pass
def test_descriptor_symlink_rejected_and_provenance_pins():
    with tempfile.TemporaryDirectory() as t:
        d,_=fixture(t); p=pathlib.Path(t)/'descriptor.json'; write_descriptor(p,d)
        link=pathlib.Path(t)/'descriptor-link'; link.symlink_to(p)
        try: pilot.descriptor(link); assert False
        except pilot.ContractError: pass
        for field in ('source_image_index_sha256','amd64_manifest_sha256','gnu_binary_sha256'):
            original=d['image'][field]; d['image'][field]='0'*64; write_descriptor(p,d)
            try: pilot.descriptor(p); assert False
            except pilot.ContractError: pass
            d['image'][field]=original
def test_bundle_admission_requires_exact_members_and_regular_paths():
    with tempfile.TemporaryDirectory() as t:
        d,root=fixture(t); pilot.validate_bundle(d)
        (root/'render.py').unlink(); (root/'render.py').symlink_to(root/'run.py')
        try: pilot.validate_bundle(d); assert False
        except pilot.ContractError: pass
def test_render_rejects_security_resource_and_network_mutations():
    base={'schema':'faberline.aw.sift-pilot.render-output.v1','phase':'render','descriptor_sha256':'d','resources':[{'kind':'Pod','spec':{'containers':[{'name':'server','securityContext':{'runAsUser':65532,'runAsGroup':65532,'runAsNonRoot':True,'readOnlyRootFilesystem':True,'capabilities':{'drop':['ALL']},'allowPrivilegeEscalation':False},'resources':{'limits':{'cpu':'1'},'requests':{'cpu':'1'}}},{'name':'receiver','securityContext':{'runAsUser':65532,'runAsGroup':65532,'runAsNonRoot':True,'readOnlyRootFilesystem':True,'capabilities':{'drop':['ALL']},'allowPrivilegeEscalation':False},'resources':{'limits':{'cpu':'1'},'requests':{'cpu':'1'}}},{'name':'control-helper','securityContext':{'runAsUser':65532,'runAsGroup':65532,'runAsNonRoot':True,'readOnlyRootFilesystem':True,'capabilities':{'drop':['ALL']},'allowPrivilegeEscalation':False},'resources':{'limits':{'cpu':'1'},'requests':{'cpu':'1'}}}], 'shareProcessNamespace':True,'restartPolicy':'Always','securityContext':{'runAsUser':65532,'runAsGroup':65532,'fsGroup':65532,'seccompProfile':{'type':'RuntimeDefault'}}}},{'kind':'ResourceQuota','spec':{'hard':{'pods':'1'}}},{'kind':'NetworkPolicy','spec':{'podSelector':{},'policyTypes':['Ingress','Egress'],'ingress':[],'egress':[]}}], 'runner_target':{'container':'control-helper'}}
    for mutate, message in ((lambda x:x['resources'][0]['spec'].__setitem__('hostNetwork',True),'pod security: host namespace'),(lambda x:x['resources'][0]['spec']['securityContext'].__delitem__('seccompProfile'),'pod security'),(lambda x:x['resources'][1]['spec']['hard'].__setitem__('pods','0'),'resource quota'),(lambda x:x['resources'][2]['spec'].__setitem__('egress',[{}]),'network policy')):
        candidate=json.loads(json.dumps(base)); mutate(candidate)
        try: pilot.validate_render(candidate,'sha256:x','d',{})
        except pilot.ContractError as e: assert str(e)==message
        else: assert False

def stdio_v2_render():
    import copy
    sec={'runAsUser':65532,'runAsGroup':65532,'runAsNonRoot':True,'readOnlyRootFilesystem':True,'capabilities':{'drop':['ALL']},'allowPrivilegeEscalation':False}
    launcher={'mountPath':'/launcher','name':'launcher','readOnly':True}
    regular=[]
    for n in ('server','receiver','control-helper'):
        image='example.invalid/sift-pilot@sha256:'+pilot.SOURCE_INDEX if n=='server' else 'asia-east1-docker.pkg.dev/axiom-502607/courier/sift-acceptance-runner@'+pilot.AUX
        resources={'server':{'requests':{'cpu':'250m','memory':'512Mi','ephemeral-storage':'512Mi'},'limits':{'cpu':'1000m','memory':'2Gi','ephemeral-storage':'2Gi'}},'receiver':{'requests':{'cpu':'25m','memory':'64Mi','ephemeral-storage':'16Mi'},'limits':{'cpu':'100m','memory':'128Mi','ephemeral-storage':'32Mi'}},'control-helper':{'requests':{'cpu':'100m','memory':'256Mi','ephemeral-storage':'256Mi'},'limits':{'cpu':'300m','memory':'512Mi','ephemeral-storage':'1Gi'}}}[n]
        regular.append({'name':n,'image':image,'command':['/launcher/stdio-null','python3'],'securityContext':copy.deepcopy(sec),'resources':copy.deepcopy(resources),'volumeMounts':[copy.deepcopy(launcher)]})
    install="import sys;sys.dont_write_bytecode=True;sys.path.insert(0,'/opt/sift-pilot');from render import LAUNCHER_INSTALL;exec(LAUNCHER_INSTALL)"
    init={'name':'install-stdio','image':'asia-east1-docker.pkg.dev/axiom-502607/courier/sift-acceptance-runner@'+pilot.AUX,'imagePullPolicy':'IfNotPresent','command':['/bin/sh','-c','exec python3 -c "$1" >/dev/null 2>&1','--',install],'securityContext':{'runAsUser':65532,'runAsGroup':65532,'runAsNonRoot':True,'readOnlyRootFilesystem':True,'capabilities':{'drop':['ALL']},'allowPrivilegeEscalation':False},'resources':{'requests':{'cpu':'25m','memory':'64Mi','ephemeral-storage':'8Mi'},'limits':{'cpu':'100m','memory':'128Mi','ephemeral-storage':'16Mi'}},'volumeMounts':[{'mountPath':'/launcher','name':'launcher','readOnly':False},{'mountPath':'/opt/sift-pilot','name':'bundle','readOnly':True}]}
    spec={'containers':regular,'initContainers':[init],'volumes':[{'name':'launcher','emptyDir':{'sizeLimit':'16Mi'}},{'name':'bundle','configMap':{'name':'pilot-bundle','defaultMode':292}}],'shareProcessNamespace':True,'restartPolicy':'Always','automountServiceAccountToken':False,'securityContext':{'runAsUser':65532,'runAsGroup':65532,'fsGroup':65532,'seccompProfile':{'type':'RuntimeDefault'}}}
    return {'schema':'faberline.aw.sift-pilot.render-output.v1','phase':'render','descriptor_sha256':'d','resources':[{'apiVersion':'v1','kind':'Pod','metadata':{'name':'pilot-pod'},'spec':spec},{'apiVersion':'v1','kind':'ResourceQuota','metadata':{'name':'pilot-quota'},'spec':{'hard':{'pods':'1'}}},{'apiVersion':'networking.k8s.io/v1','kind':'NetworkPolicy','metadata':{'name':'pilot-deny-all'},'spec':{'podSelector':{},'policyTypes':['Ingress','Egress'],'ingress':[],'egress':[]}}],'runner_target':{'pod':'pilot-pod','container':'control-helper'}}

def _stdio_mutation_render(name):
    import copy
    out=stdio_v2_render(); pod=out['resources'][0]['spec']; init=pod['initContainers'][0]
    if name=='init_image': init['image']='example.invalid/unapproved:latest'
    elif name=='init_secret_env': init['env']=[{'name':'SECRET','value':'synthetic'}]
    elif name=='init_security': init['securityContext']['runAsUser']=0
    elif name=='init_install_command': init['command'][4]='import os;os.system("true")'
    elif name=='writable_stdio_mount': pod['containers'][0]['volumeMounts'][0]['readOnly']=False
    elif name=='unbounded_launcher_volume': pod['volumes'][0]['emptyDir']['sizeLimit']='17Mi'
    return out

def test_stdio_v2_positive_and_six_behavioral_mutations():
    import copy
    valid=stdio_v2_render()
    assert pilot.validate_render(valid,'sha256:'+pilot.SOURCE_INDEX,'d',{},'example.invalid/sift-pilot') is valid
    failures=[]
    cases=[('init_image','image'),('init_secret_env','secret|env'),('init_security','security'),('init_install_command','command'),('writable_stdio_mount','mount|launcher|stdio'),('unbounded_launcher_volume','volume|launcher|size')]
    for name,expected in cases:
        try: pilot.validate_render(_stdio_mutation_render(name),'sha256:'+pilot.SOURCE_INDEX,'d',{},'example.invalid/sift-pilot')
        except pilot.ContractError as e:
            import re
            if not re.search(expected,str(e),re.I): failures.append(name+': wrong diagnostic '+str(e))
        else: failures.append(name+': unsafe render admitted')
    assert not failures, '; '.join(failures)

def test_stdio_v2_effective_pod_requests_include_init_max_and_launcher_volume():
    values=pilot.effective_pod_requests(stdio_v2_render())
    assert values=={'cpu':375,'memory':872415232,'ephemeral-storage':838860800}
    limits=pilot.effective_pod_limits(stdio_v2_render())
    assert limits=={'cpu':1400,'memory':2818572288,'ephemeral-storage':3271557120}

def test_private_path_guard_rejects_intermediate_symlink():
    with tempfile.TemporaryDirectory() as t:
        root=pathlib.Path(t); target=root/'actual'; target.mkdir(); alias=root/'alias'; alias.symlink_to(target,target_is_directory=True)
        try: pilot._no_symlink_components(alias/'child'); assert False
        except pilot.ContractError as e: assert 'symlink' in str(e)

def test_cost_observation_normalizes_only_named_logging_arrays():
    commands={
        'logging_sinks':(('gcloud','logging','sinks','list','--project=axiom-502607','--format=json'),'sinks'),
        'logging_metrics':(('gcloud','logging','metrics','list','--project=axiom-502607','--format=json'),'metrics'),
        'logging_buckets':(('gcloud','logging','buckets','list','--location=global','--project=axiom-502607','--format=json'),'buckets'),
    }
    for name,(argv,key) in commands.items():
        for payload in ([],[{'name':'synthetic'}]):
            class Provider:
                def call(self,actual,*,deadline_monotonic_ns):
                    assert tuple(actual)==argv
                    return pilot.CommandResult(0,pilot.canon(payload)+b'\n',b'')
            value,_,state=pilot._call_cost_observation(Provider(),name,argv,10**15,False)
            assert value=={key:payload} and state=='observed'
    for payload in ('{"sinks":[]}', '["invalid-member"]', '[{"x":1,"x":2}]', '[NaN]'):
        class Provider:
            def call(self,argv,**kwargs): return pilot.CommandResult(0,payload.encode(),b'')
        try: pilot._call_cost_observation(Provider(),'logging_sinks',commands['logging_sinks'][0],10**15,False); assert False, 'invalid logging list shape admitted'
        except pilot.ContractError: pass
    class WrongCommandProvider:
        def call(self,argv,**kwargs): return pilot.CommandResult(0,b'[]\n',b'')
    try: pilot._call_cost_observation(WrongCommandProvider(),'logging_sinks',('gcloud','logging','metrics','list','--project=axiom-502607','--format=json'),10**15,False); assert False, 'array normalization accepted a different command'
    except pilot.ContractError: pass
    class KubernetesProvider:
        def call(self,argv,**kwargs): return pilot.CommandResult(0,b'{"apiVersion":"v1","kind":"List","items":[]}\n',b'')
    value,_,state=pilot._call_cost_observation(KubernetesProvider(),'podmonitorings',('kubectl','get','podmonitorings.monitoring.googleapis.com','--all-namespaces','-o','json'),10**15,True)
    assert value=={'apiVersion':'v1','kind':'List','items':[]} and state=='observed'

def test_admission_cost_parser_uses_closed_evidence_and_cent_rounding():
    import datetime
    now=datetime.datetime.now(datetime.timezone.utc).replace(microsecond=0)
    cost={'schema':'faberline.aw.sift-pilot.cost-inputs.v1','authorization_sha256':'a'*64,'boot_disk':{'gib':100,'type':'pd-standard'},'ceiling_evidence':{k:{'basis':'verified_frozen_output_bound','sha256':'b'*64} for k in ('log_bytes','metric_bytes','prometheus_samples','trace_spans')},'ceilings':{'internet_bytes':536870912,'log_bytes':0,'metric_bytes':1048576,'prometheus_samples':10000,'trace_spans':0},'descriptor_sha256':'c'*64,'destination':'internet','machine_type':'e2-standard-2','observed_at':now.strftime('%Y-%m-%dT%H:%M:%SZ'),'price_sources':['https://cloud.google.com/compute/all-pricing'],'rates_usd':{'node_hour':'0.07759188','disk_gib_hour':'0.000054795','cluster_hour':'0.10','log_gib':'0.50','metric_mib':'0.2580','prometheus_million_samples':'0.060','trace_million_spans':'0.20','internet_gib':'0.23'},'region':'asia-east1'}
    assert pilot._forecast_cost(pilot._admission_cost(cost,'c'*64,'a'*64,now))==(683,{'node':12,'disk':1,'cluster':15,'logs':7,'metrics':104,'prometheus':12,'traces':20,'internet':12})
    del cost['ceiling_evidence']['trace_spans']
    try: pilot._admission_cost(cost,'c'*64,'a'*64,now); assert False
    except pilot.ContractError as e: assert 'ceiling evidence' in str(e)

def test_registry_cli_tag_rows_bind_exact_tag_image_and_version():
    package='projects/axiom-502607/locations/asia-east1/repositories/courier/packages/sift-pilot-a605ae3-20261003'
    tag='pilot-a605ae3-20261005'; image='asia-east1-docker.pkg.dev/axiom-502607/courier/sift-pilot-a605ae3-20261003'; digest='sha256:'+pilot.SOURCE_INDEX
    base={'tag':package+'/tags/'+tag,'image':image,'version':package+'/versions/'+digest.replace(':','%3A')}
    assert pilot._validate_registry_tag_rows([base],package=package,tag=tag,image=image,digest=digest)
    unencoded=dict(base,version=package+'/versions/'+digest)
    assert pilot._validate_registry_tag_rows([unencoded],package=package,tag=tag,image=image,digest=digest)
    bad_rows=(dict(base,tag=package+'/tags/wrong-tag'),dict(base,image=image+'/wrong-image'),dict(base,version=package+'/versions/sha256%3A'+'0'*64),{'name':base['tag'],'version':base['version']},dict(base,extra='unexpected'))
    for row in bad_rows:
        try: pilot._validate_registry_tag_rows([row],package=package,tag=tag,image=image,digest=digest); assert False, 'wrong registry tag row admitted'
        except pilot.ContractError as e: assert 'registry tag mapping mismatch' in str(e)
    for rows in ([],[base,base],{'tag':base['tag'],'image':image,'version':base['version']}):
        try: pilot._validate_registry_tag_rows(rows,package=package,tag=tag,image=image,digest=digest); assert False, 'malformed registry inventory admitted'
        except pilot.ContractError as e: assert 'registry tag mapping mismatch' in str(e)

def _admission_cost_observation_checks(unsupported_runtime_only=False,runtime_facts_only=False,facts_negative=None,nodepool_case=None):
    import datetime,time
    with tempfile.TemporaryDirectory(dir='/private/tmp') as t:
        root=pathlib.Path(t); d,_=fixture(t); desc=root/'descriptor.json'; write_descriptor(desc,d)
        rec=root/'receipts'; art=root/'artifacts'; rec.mkdir(mode=0o700); art.mkdir(mode=0o700)
        private=root/'private'; data=private/'data'; data.mkdir(parents=True,mode=0o700); os.chmod(private,0o700)
        for key in pilot.PRIVATE: q=data/key; q.write_text('SYNTHETIC-'+key); q.chmod(0o600)
        mp=private/'private-input-map.json'; mp.write_bytes(pilot.canon({'trial-credentials':{'opaque_ref':'synthetic-slot','data_dir':str(data)}})); mp.chmod(0o600)
        ds=pilot.sha_file(desc); rendered=stdio_v2_render(); rendered['descriptor_sha256']=ds
        (rec/'descriptor.sha256').write_text(ds+'\n'); (rec/'render-output.json').write_bytes(pilot.canon(rendered)+b'\n'); (rec/'render.sha256').write_text(pilot.sha_bytes(pilot.canon(rendered))+'\n')
        now=datetime.datetime.now(datetime.timezone.utc).replace(microsecond=0); acq='0123456789abcdef0123456789abcdef'
        alloc={'cpu':'8','memory':'16Gi','ephemeral-storage':'100Gi','pods':'110'}
        auth={'schema':'faberline.aw.sift-pilot.controller-runtime-authorization.v1','descriptor_sha256':ds,'render_sha256':pilot.sha_bytes(pilot.canon(rendered)),'request_sha256':pilot.REQ,'source_commit':pilot.SRC,'run_id':d['run_id'],'target':pilot.TARGET,'image':d['image'],'auxiliary_image':d['auxiliary_images'][0],'namespace':{'name':'sift-pilot-'+d['run_id'],'acquisition_id':acq},'permitted_actions':['run','verify','cleanup'],'issued_at_utc':now.strftime('%Y-%m-%dT%H:%M:%SZ'),'expires_at_utc':(now+datetime.timedelta(days=1)).strftime('%Y-%m-%dT%H:%M:%SZ'),'limits':{'cost_cap_usd':10,'max_cloud_seconds':5400},'node':{'name':'qa-node','uid':'qa-node-uid','ready':True,'allocatable':{'cpu_milli':8000,'memory_bytes':16*1024**3,'ephemeral_storage_bytes':100*1024**3,'pods':110}},'tls':{'not_after_utc':'2030-06-01T00:00:00Z'}}
        auth_path=rec/'controller-runtime-authorization.json'; auth_path.write_bytes(pilot.canon(auth)+b'\n'); auth_path.chmod(0o600); auth_sha=pilot.sha_bytes(auth_path.read_bytes())
        cost={'schema':'faberline.aw.sift-pilot.cost-inputs.v1','authorization_sha256':auth_sha,'boot_disk':{'gib':100,'type':'pd-standard'},'ceiling_evidence':{k:{'basis':'verified_frozen_output_bound','sha256':'b'*64} for k in ('log_bytes','metric_bytes','prometheus_samples','trace_spans')},'ceilings':{'internet_bytes':536870912,'log_bytes':0,'metric_bytes':1048576,'prometheus_samples':10000,'trace_spans':0},'descriptor_sha256':ds,'destination':'internet','machine_type':'e2-standard-2','observed_at':now.strftime('%Y-%m-%dT%H:%M:%SZ'),'price_sources':['https://cloud.google.com/compute/all-pricing'],'rates_usd':{'node_hour':'0.07759188','disk_gib_hour':'0.000054795','cluster_hour':'0.10','log_gib':'0.50','metric_mib':'0.2580','prometheus_million_samples':'0.060','trace_million_spans':'0.20','internet_gib':'0.23'},'region':'asia-east1'}
        cp=rec/'controller-cost-inputs.json'; cp.write_bytes(pilot.canon(cost)+b'\n'); cp.chmod(0o600)
        accepted_group='https://www.googleapis.com/compute/v1/projects/axiom-502607/zones/asia-east1-a/instanceGroupManagers/qa-group'
        other_group='https://www.googleapis.com/compute/v1/projects/axiom-502607/zones/asia-east1-a/instanceGroupManagers/data-group'
        default_pools=[{'name':'acceptance-pool','instanceGroupUrls':[accepted_group]}]
        if nodepool_case in ('two_pools','reordered','wrong_label','wrong_mig'):
            default_pools.append({'name':'data-plane-pool','instanceGroupUrls':[other_group]})
        if nodepool_case=='reordered': default_pools.reverse()
        if nodepool_case=='wrong_mig': default_pools[0]['instanceGroupUrls']=['https://www.googleapis.com/compute/v1/projects/foreign-project/zones/us-central1-a/instanceGroupManagers/qa-group']
        if nodepool_case=='missing_mig': default_pools[0]['instanceGroupUrls']=[]
        default_cluster={'name':'axiom-operator-acceptance','location':'asia-east1-a','autopilot':{'enabled':False},'nodePools':default_pools,'loggingConfig':{'componentConfig':{'enableComponents':['SYSTEM_COMPONENTS','WORKLOADS']}},'monitoringConfig':{'managedPrometheusConfig':{'enabled':True}}}
        package='projects/axiom-502607/locations/asia-east1/repositories/'+d['image']['repository'].split('/')[-2]+'/packages/'+d['image']['repository'].split('/')[-1]
        image_url=d['image']['repository']+'@'+d['image']['digest']
        node_labels={'kubernetes.io/arch':'amd64','cloud.google.com/gke-nodepool':'wrong-pool' if nodepool_case=='wrong_label' else 'acceptance-pool'}
        existing={('kubectl','get','nodes','-o','json'):{'items':[{'metadata':{'name':'qa-node','uid':'qa-node-uid','labels':node_labels},'spec':{'providerID':'gce://axiom-502607/asia-east1-a/qa-node'},'status':{'conditions':[{'type':'Ready','status':'True'},{'type':'MemoryPressure','status':'False'},{'type':'DiskPressure','status':'False'},{'type':'PIDPressure','status':'False'}],'allocatable':{'cpu':'8','memory':'16Gi','ephemeral-storage':'100Gi','pods':'110'}}}]},('kubectl','get','pods','--all-namespaces','-o','json'):{'items':[]},('gcloud','container','clusters','describe','axiom-operator-acceptance','--zone=asia-east1-a','--project=axiom-502607','--format=json'):default_cluster,('gcloud','compute','instances','describe','qa-node','--zone=asia-east1-a','--project=axiom-502607','--format=json'):{'name':'qa-node','machineType':'https://compute/e2-standard-2','disks':[{'boot':True,'source':'https://compute/qa-boot'}]},('gcloud','compute','disks','describe','qa-boot','--zone=asia-east1-a','--project=axiom-502607','--format=json'):{'type':'https://compute/pd-standard','sizeGb':'100'},('gcloud','compute','instance-groups','managed','describe','qa-group','--zone=asia-east1-a','--project=axiom-502607','--format=json'):{'targetSize':1,'status':{'isStable':True},'currentActions':{'none':0}},('gcloud','artifacts','docker','images','describe',d['image']['repository']+':'+d['image']['unique_tag'],'--project=axiom-502607','--format=json'):{'image_summary':{'digest':d['image']['digest'],'fully_qualified_digest':image_url}},('gcloud','artifacts','docker','tags','list',d['image']['repository'],'--project=axiom-502607','--format=json'):[{'tag':package+'/tags/'+d['image']['unique_tag'],'image':d['image']['repository'],'version':package+'/versions/'+d['image']['digest'].replace(':','%3A')} ]}
        obs_argvs=[('gcloud','logging','sinks','list','--project=axiom-502607','--format=json'),('gcloud','logging','metrics','list','--project=axiom-502607','--format=json'),('gcloud','logging','buckets','list','--location=global','--project=axiom-502607','--format=json'),('kubectl','get','operatorconfig','-n','gmp-public','config','-o','json'),('kubectl','get','podmonitorings.monitoring.googleapis.com','--all-namespaces','-o','json'),('kubectl','get','clusterpodmonitorings.monitoring.googleapis.com','-o','json'),('kubectl','get','clusternodemonitorings.monitoring.googleapis.com','-o','json'),('kubectl','get','opentelemetrycollectors.opentelemetry.io','--all-namespaces','-o','json'),('kubectl','get','instrumentation.opentelemetry.io','--all-namespaces','-o','json'),('kubectl','get','mutatingwebhookconfigurations','-o','json')]
        obs_values=[[],[],[{'name':'projects/axiom-502607/locations/global/buckets/_Default','retentionDays':30}],{'apiVersion':'monitoring.googleapis.com/v1','kind':'OperatorConfig','metadata':{'name':'config','namespace':'gmp-public'},'spec':{'collection':{'filter':{'matchOneOf':[]}}}},{'items':[]},{'items':[]},{'items':[]},{'items':[]},{'items':[]},{'items':[]}]
        class Provider:
            def __init__(self): self.calls=[]; self.responses=dict(existing); self.responses.update({a:v for a,v in zip(obs_argvs,obs_values)}); self.volatile=False; self.changed=False; self.require_deadline_before_reads=False; self.deadline_raws=[]
            def call(self,argv,*,deadline_monotonic_ns,**kwargs):
                a=tuple(argv); self.calls.append(a)
                if self.require_deadline_before_reads:
                    deadline_path=rec/'pilot-deadline.json'; facts_path=rec/'runtime-facts.json'
                    assert deadline_path.is_file() and not facts_path.exists()
                    raw=deadline_path.read_bytes(); state=json.loads(raw)
                    assert state['deadline_monotonic_ns']-state['started_monotonic_ns']==5_400_000_000_000
                    self.deadline_raws.append(raw)
                if facts_negative=='failed_read' and a==('kubectl','get','nodes','-o','json'): return pilot.CommandResult(1,b'',b'synthetic read failure')
                if facts_negative=='invalid_read' and a==('kubectl','get','nodes','-o','json'): return pilot.CommandResult(0,b'{invalid-json',b'')
                if a[0]=='openssl': return pilot.CommandResult(0,b'notAfter=Jun  1 00:00:00 2030 GMT\n',b'')
                if a not in self.responses: raise AssertionError('unlisted synthetic observation argv: '+repr(a))
                value=json.loads(pilot.canon(self.responses[a]))
                if facts_negative=='node_mismatch' and a==('kubectl','get','nodes','-o','json'): value['items'][0]['metadata']['uid']='wrong-node-uid'
                if self.volatile and a in obs_argvs:
                    def bump(node):
                        if isinstance(node,dict):
                            if isinstance(node.get('metadata'),dict): node['metadata']['resourceVersion']='volatile-2'
                            for child in node.values(): bump(child)
                        elif isinstance(node,list):
                            for child in node: bump(child)
                    bump(value)
                if self.changed and a==obs_argvs[1]: value=[{'name':'new-trial-metric'}]
                return pilot.CommandResult(0,pilot.canon(value)+b'\n',b'')
        provider=Provider(); ticks=[5_400_000_000_001 if facts_negative=='expired_deadline' else 10_000_000_000]
        def clock_ns(): ticks[0]+=1000; return ticks[0]
        class Args: pass
        args=Args(); args.descriptor=str(desc); args.receipt_dir=str(rec); args.artifact_dir=str(art); args.private_root=str(private)
        if runtime_facts_only or facts_negative:
            if facts_negative not in ('malformed_cost','bad_mode_cost','symlink_cost'): cp.unlink()
            if facts_negative=='malformed_cost': cp.write_bytes(b'{invalid-json'); cp.chmod(0o600)
            elif facts_negative=='bad_mode_cost': cp.chmod(0o644)
            elif facts_negative=='symlink_cost':
                target=root/'linked-cost.json'; target.write_bytes(cp.read_bytes()); target.chmod(0o600); cp.unlink(); cp.symlink_to(target)
            elif facts_negative=='unsafe_facts_output': (rec/'runtime-facts.json').symlink_to(desc)
            elif facts_negative=='expired_deadline':
                start=1; old={'schema':'faberline.aw.sift-pilot.deadline.v1','descriptor_sha256':ds,'authorization_sha256':auth_sha,'started_monotonic_ns':start,'deadline_monotonic_ns':start+5_400_000_000_000}; (rec/'pilot-deadline.json').write_bytes(pilot.canon(old)+b'\n'); (rec/'pilot-deadline.json').chmod(0o600)
            provider.require_deadline_before_reads=runtime_facts_only or facts_negative in ('failed_read','invalid_read','node_mismatch')
            expected_reads=[('kubectl','get','nodes','-o','json'),('kubectl','get','pods','--all-namespaces','-o','json'),('gcloud','container','clusters','describe','axiom-operator-acceptance','--zone=asia-east1-a','--project=axiom-502607','--format=json'),('gcloud','compute','instances','describe','qa-node','--zone=asia-east1-a','--project=axiom-502607','--format=json'),('gcloud','compute','disks','describe','qa-boot','--zone=asia-east1-a','--project=axiom-502607','--format=json')]
            original=rec/'pilot-deadline.json'; facts=rec/'runtime-facts.json'
            try: pilot.admit_run(args,provider=provider,clock_ns=clock_ns); assert False, 'cost/runtime facts guard did not stop'
            except pilot.ContractError as e:
                expected={'malformed_cost':'invalid JSON','bad_mode_cost':'authority or cost file ownership, mode, or size','symlink_cost':'authority or cost file must be regular','unsafe_facts_output':'runtime facts output path is unsafe','failed_read':'runtime facts read failed: nodes','invalid_read':'runtime facts JSON invalid: nodes','node_mismatch':'approved node readiness or capacity mismatch','expired_deadline':'pilot deadline expired'}.get(facts_negative,'cost-input-required')
                if nodepool_case=='wrong_label': expected='node pool selection mismatch'
                if nodepool_case in ('wrong_mig','missing_mig'): expected='managed group identity invalid'
                assert expected in str(e), (expected,str(e))
            if nodepool_case=='wrong_label': assert provider.calls==expected_reads[:3] and not facts.exists(); return
            if nodepool_case in ('wrong_mig','missing_mig'): assert provider.calls==[('kubectl','get','nodes','-o','json'),('kubectl','get','pods','--all-namespaces','-o','json'),('gcloud','container','clusters','describe','axiom-operator-acceptance','--zone=asia-east1-a','--project=axiom-502607','--format=json')] and not facts.exists(); return
            if facts_negative in ('malformed_cost','bad_mode_cost','symlink_cost'):
                assert not provider.calls and not original.exists() and not facts.exists()
                return
            if facts_negative=='expired_deadline': assert not provider.calls and original.is_file() and not facts.exists(); return
            if facts_negative=='unsafe_facts_output': assert not provider.calls and original.is_file() and facts.is_symlink(); return
            if facts_negative in ('failed_read','invalid_read','node_mismatch'):
                assert provider.calls==[expected_reads[0]] and original.is_file() and not facts.exists()
                assert len(provider.deadline_raws)==1
                return
            assert original.is_file() and facts.is_file() and facts.stat().st_mode & 0o777==0o600
            deadline=json.loads(original.read_text()); assert deadline['deadline_monotonic_ns']-deadline['started_monotonic_ns']==5_400_000_000_000
            record=json.loads(facts.read_text()); assert set(record)=={'schema','descriptor_sha256','authorization_sha256','target_sha256','observed_at','node','machine_type','boot_disk','deadline','response_sha256'}
            assert record['schema']=='faberline.aw.sift-pilot.runtime-facts.v1' and set(record['node'])=={'name','uid','allocatable'} and set(record['boot_disk'])=={'type','gib'} and set(record['deadline'])=={'started_monotonic_ns','deadline_monotonic_ns'}
            assert set(record['response_sha256'])=={'nodes','pods','cluster','instance','disk'} and all(re.fullmatch('[0-9a-f]{64}',v) for v in record['response_sha256'].values())
            assert [x for x in provider.calls if x in existing]==expected_reads
            assert len(provider.calls)==len(expected_reads) and not any(x[0]=='create' or (x[0]=='kubectl' and x[1]=='exec') for x in provider.calls)
            assert len(provider.deadline_raws)==5 and all(x==original.read_bytes() for x in provider.deadline_raws)
            return
        if unsupported_runtime_only:
            cli_rec=root/'unsupported-runtime-receipts'; cli_art=root/'unsupported-runtime-artifacts'; cli_rec.mkdir(mode=0o700); cli_art.mkdir(mode=0o700)
            for name in ('descriptor.sha256','render-output.json','render.sha256','controller-runtime-authorization.json','controller-cost-inputs.json'):
                (cli_rec/name).write_bytes((rec/name).read_bytes()); (cli_rec/name).chmod(0o600)
            response_map={json.dumps(list(k)):v for k,v in existing.items()}
            response_map.update({json.dumps(list(a)):v for a,v in zip(obs_argvs,obs_values)})
            response_file=root/'synthetic-responses.json'; response_file.write_text(json.dumps(response_map,sort_keys=True))
            child_log=root/'unsupported-runtime-child.json'; driver=root/'unsupported-runtime-driver.py'
            driver.write_text('''import importlib.util,json,sys
spec=importlib.util.spec_from_file_location("pilot",sys.argv[1]); m=importlib.util.module_from_spec(spec); spec.loader.exec_module(m)
responses=json.load(open(sys.argv[2]));
class Provider:
 def __init__(self): self.calls=[]
 def call(self,argv,**kwargs):
  key=json.dumps(list(argv)); self.calls.append(list(argv))
  if argv[:1]==("openssl",): return m.CommandResult(0,b"notAfter=Jun  1 00:00:00 2030 GMT\\n",b"")
  if key not in responses: return m.CommandResult(97,b"",b"unlisted synthetic command")
  return m.CommandResult(0,m.canon(responses[key])+b"\\n",b"")
p=Provider(); m.RuntimeProvider=lambda:p
args=["--descriptor",sys.argv[3],"--receipt-dir",sys.argv[4],"--artifact-dir",sys.argv[5]]
results=[]
for phase in ("run","verify","cleanup"):
 import contextlib,io
 err=io.StringIO()
 with contextlib.redirect_stderr(err): code=m.main([phase]+args)
 results.append({"phase":phase,"exit":code,"stderr":err.getvalue()})
open(sys.argv[6],"w").write(json.dumps({"python":sys.version.split()[0],"executable":sys.executable,"results":results,"calls":p.calls}))
raise SystemExit(0)
''')
            child_env=os.environ.copy(); child_env['PATH']='/usr/bin:/bin'; child_env['SIFT_PILOT_PRIVATE_ROOT']=str(private); child_env['PYTHONDONTWRITEBYTECODE']='1'
            try: child=subprocess.run(['/usr/bin/python3',str(driver),str(MOD),str(response_file),str(desc),str(cli_rec),str(cli_art),str(child_log)],env=child_env,capture_output=True,text=True,timeout=20)
            except subprocess.TimeoutExpired: assert False, 'unsupported-runtime child exceeded 20 seconds'
            assert child.returncode==0, 'unsupported-runtime child failed: '+child.stderr
            state=json.loads(child_log.read_text())
            assert state['python']=='3.9.6'
            deadline_path=cli_rec/'pilot-deadline.json'; observation_path=cli_rec/'cost-observation.json'
            for result in state['results']:
                assert result['exit']==1 and 'Python 3.10 or newer' in result['stderr']
            if state['calls'] or deadline_path.exists() or observation_path.exists():
                raise AssertionError('unsupported Python 3.9.6 reached runtime side effects: provider_calls='+str(len(state['calls']))+' deadline_written='+str(deadline_path.exists())+' observation_receipt_written='+str(observation_path.exists()))
            return
        try: pilot.admit_run(args,provider=provider,clock_ns=clock_ns)
        except pilot.ContractError as e:
            if nodepool_case=='wrong_label':
                assert 'node pool selection mismatch' in str(e) and provider.calls==[('kubectl','get','nodes','-o','json'),('kubectl','get','pods','--all-namespaces','-o','json'),('gcloud','container','clusters','describe','axiom-operator-acceptance','--zone=asia-east1-a','--project=axiom-502607','--format=json')], (str(e),provider.calls)
                return
            if nodepool_case in ('wrong_mig','missing_mig'):
                assert 'managed group identity invalid' in str(e) and provider.calls==[('kubectl','get','nodes','-o','json'),('kubectl','get','pods','--all-namespaces','-o','json'),('gcloud','container','clusters','describe','axiom-operator-acceptance','--zone=asia-east1-a','--project=axiom-502607','--format=json')]
                return
            assert 'cost observation ready' in str(e)
        else: assert False, 'unbound cost input must stop after writing its observation receipt'
        tag_argv=('gcloud','artifacts','docker','tags','list',d['image']['repository'],'--project=axiom-502607','--format=json')
        good_tag_row=provider.responses[tag_argv][0]
        wrong_rows=[dict(good_tag_row,tag=package+'/tags/wrong-tag'),dict(good_tag_row,image=d['image']['repository']+'/wrong-image'),dict(good_tag_row,version=package+'/versions/sha256%3A'+'0'*64),{'name':good_tag_row['tag'],'version':good_tag_row['version']}]
        for wrong_row in wrong_rows:
            provider.responses[tag_argv]=[wrong_row]; call_start=len(provider.calls)
            try: pilot.admit_run(args,provider=provider,clock_ns=clock_ns); assert False, 'wrong registry row passed admission'
            except pilot.ContractError as e: assert 'registry tag mapping mismatch' in str(e)
            attempted=provider.calls[call_start:]
            assert attempted and tag_argv in attempted
            assert not any(x in obs_argvs or x[0]=='create' or (x[0]=='kubectl' and x[1]=='exec') for x in attempted)
        provider.responses[tag_argv]=[good_tag_row]
        receipt_path=rec/'cost-observation.json'
        assert receipt_path.is_file() and not receipt_path.is_symlink() and receipt_path.stat().st_mode & 0o777==0o600
        receipt=json.loads(receipt_path.read_text()); assert receipt['forecast']['basis']=='forecast_assumption' and receipt['forecast']['contingency_cents']==500 and receipt['forecast']['total_cents']<=1000
        assert len([x for x in provider.calls if x in obs_argvs])==10 and not any(x[0]=='create' or (x[0]=='kubectl' and x[1]=='exec') for x in provider.calls)
        deadline=json.loads((rec/'pilot-deadline.json').read_text()); before=(deadline['started_monotonic_ns'],deadline['deadline_monotonic_ns'])
        first_raw=receipt['raw_provider_response_sha256']['target_gmp_operatorconfig']
        cost['observation_binding']=receipt['controller_binding']; cp.write_bytes(pilot.canon(cost)+b'\n'); cp.chmod(0o600)
        provider.volatile=True
        calls_before_retry=len(provider.calls)
        context=pilot.admit_run(args,provider=provider,clock_ns=clock_ns)
        deadline2=json.loads((rec/'pilot-deadline.json').read_text()); assert (deadline2['started_monotonic_ns'],deadline2['deadline_monotonic_ns'])==before
        assert context.cost_cents==receipt['forecast']['total_cents'] and len(provider.calls)==calls_before_retry+19
        reread=json.loads(receipt_path.read_text()); assert reread['controller_binding']==receipt['controller_binding'] and reread['raw_provider_response_sha256']['target_gmp_operatorconfig']!=first_raw
        provider.changed=True
        try: pilot.admit_run(args,provider=provider,clock_ns=clock_ns); assert False, 'changed cost route accepted against prior observation'
        except pilot.ContractError as e: assert 'configuration or proof changed' in str(e)
        assert not any(x[0]=='create' or (x[0]=='kubectl' and x[1]=='exec') for x in provider.calls)

def test_admit_run_requires_bound_conservative_cost_observation_before_create():
    _admission_cost_observation_checks()

def test_macos_unsupported_runtime_fails_before_provider_or_receipt_side_effects():
    _admission_cost_observation_checks(unsupported_runtime_only=True)

def test_absent_cost_bootstrap_writes_safe_runtime_facts_before_reads():
    _admission_cost_observation_checks(runtime_facts_only=True)

def test_runtime_facts_rejects_malformed_cost_file_before_provider_io():
    _admission_cost_observation_checks(facts_negative='malformed_cost')

def test_runtime_facts_rejects_symlinked_cost_file_before_provider_io():
    _admission_cost_observation_checks(facts_negative='symlink_cost')

def test_runtime_facts_rejects_bad_mode_cost_file_before_provider_io():
    _admission_cost_observation_checks(facts_negative='bad_mode_cost')

def test_runtime_facts_rejects_unsafe_output_before_provider_io():
    _admission_cost_observation_checks(facts_negative='unsafe_facts_output')

def test_runtime_facts_failure_or_bad_json_never_writes_ready_record():
    _admission_cost_observation_checks(facts_negative='failed_read')
    _admission_cost_observation_checks(facts_negative='invalid_read')

def test_runtime_facts_rejects_current_node_mismatch_after_deadline_before_read():
    _admission_cost_observation_checks(facts_negative='node_mismatch')

def test_runtime_facts_rejects_expired_original_deadline_before_provider_io():
    _admission_cost_observation_checks(facts_negative='expired_deadline')

def test_runtime_facts_bootstrap_accepts_two_configured_pools_one_live_node():
    _admission_cost_observation_checks(runtime_facts_only=True,nodepool_case='two_pools')

def test_runtime_facts_bootstrap_accepts_selected_pool_after_reordering():
    _admission_cost_observation_checks(runtime_facts_only=True,nodepool_case='reordered')

def test_runtime_facts_rejects_node_pool_label_without_matching_pool():
    _admission_cost_observation_checks(runtime_facts_only=True,nodepool_case='wrong_label')

def test_runtime_facts_rejects_foreign_project_or_zone_managed_group():
    _admission_cost_observation_checks(runtime_facts_only=True,nodepool_case='wrong_mig')

def test_runtime_facts_rejects_selected_pool_without_managed_group():
    _admission_cost_observation_checks(runtime_facts_only=True,nodepool_case='missing_mig')

def test_bound_cost_runtime_accepts_two_configured_pools_and_selects_labeled_pool():
    _admission_cost_observation_checks(nodepool_case='two_pools')

def test_bound_cost_runtime_rejects_wrong_node_pool_label_before_other_reads():
    _admission_cost_observation_checks(nodepool_case='wrong_label')

def test_bound_cost_runtime_rejects_foreign_managed_group_before_instance_read():
    _admission_cost_observation_checks(nodepool_case='wrong_mig')

def test_bound_cost_runtime_rejects_selected_pool_without_managed_group():
    _admission_cost_observation_checks(nodepool_case='missing_mig')

def test_macos_nested_local_python_and_supervisor_share_supported_clock():
    import shutil, time
    assert sys.platform=='darwin' and sys.version_info>=(3,10), 'run bounded suite with installed Python 3.10 or newer'
    runtime=pathlib.Path(sys.executable).resolve(); runtime_dir=runtime.parent
    with tempfile.TemporaryDirectory() as t:
        root=pathlib.Path(t); fake_bin=root/'old-bin'; fake_bin.mkdir(); (fake_bin/'python3').symlink_to('/usr/bin/python3')
        original=os.environ.get('PATH','')
        old_path=os.pathsep.join((str(fake_bin),original))
        os.environ['PATH']=old_path
        try:
            pilot._bind_local_python_path()
            bound_python=pathlib.Path(shutil.which('python3')).resolve()
            assert bound_python==runtime
            assert os.environ['PATH'].split(os.pathsep)[0]==str(pathlib.Path(shutil.which('python3')).parent)
            before=time.monotonic_ns(); deadline=before+5_400_000_000_000
            probe="import json,sys,time;print(json.dumps({'executable':sys.executable,'version':list(sys.version_info[:3]),'monotonic_ns':time.monotonic_ns()}))"
            nested=pilot.RuntimeProvider().call(('python3','-c',probe),deadline_monotonic_ns=deadline)
            assert nested.returncode==0
            python_probe=json.loads(nested.stdout); assert tuple(python_probe['version'])>=(3,10) and pathlib.Path(python_probe['executable']).resolve()==runtime
            assert before<=python_probe['monotonic_ns']<=time.monotonic_ns()
            supervisor=HERE/'run-supervisor.py'; ready_dir=root/'supervisor'; ready_dir.mkdir(mode=0o700); ready=ready_dir/'ready.txt'; token='clock-basis-token'; child_result=root/'child-clock.json'
            child_code="from pathlib import Path;import json,sys,time;Path(sys.argv[1]).write_text('complete\\t'+sys.argv[2]+'\\n');Path(sys.argv[3]).write_text(json.dumps({'executable':sys.executable,'version':list(sys.version_info[:3]),'monotonic_ns':time.monotonic_ns()}))"
            argv=(sys.executable,str(supervisor),'--preflight-deadline-seconds','3','--deadline-seconds','2','--shutdown-grace-seconds','1','--ready-path',str(ready),'--ready-token',token,'--cleanup-ready-directory',str(ready_dir),'--',sys.executable,'-c',child_code,str(ready),token,str(child_result))
            outer= time.monotonic_ns()+10_000_000_000
            supervised=pilot.RuntimeProvider().call(argv,deadline_monotonic_ns=outer)
            assert supervised.returncode==0, supervised.stderr.decode(errors='replace')
            child=json.loads(child_result.read_text()); assert tuple(child['version'])>=(3,10) and pathlib.Path(child['executable']).resolve()==runtime
            assert before<=child['monotonic_ns']<=time.monotonic_ns()
            assert not ready_dir.exists()
        finally: os.environ['PATH']=original

def test_authority_utc_parser_rejects_calendar_invalid_time():
    from datetime import datetime, timezone
    assert pilot._utc('2026-10-05T00:00:00Z','test').tzinfo==timezone.utc
    try: pilot._utc('2026-02-30T00:00:00Z','test'); assert False
    except pilot.ContractError as e: assert 'UTC time invalid' in str(e)

def _restart_fixture():
    descriptor='d'*64; pod_uid='synthetic-pod-uid-001'; gnu=pilot.GNU; pid=4100; rows=[]
    specs=[('pause',1,0,False,0,'1'*32),('resume_restart',1,0,True,1,'2'*32),('pause',2,900,False,1,'3'*32),('resume_restart',2,900,True,2,'4'*32)]
    for action,index,pace,ready,count,rid in specs:
        request={'schema':'faberline.sift-pilot.restart-request.v1','descriptor_sha256':descriptor,'pod_uid':pod_uid,'server_container':'server','restart_index':index,'paced_seconds':pace,'request_id':rid,'action':action}
        control={'schema':'faberline.sift-pilot.control-input.v1',**{k:v for k,v in request.items() if k!='schema'}}
        old=pid; new=old if action=='pause' else old+1
        result={'schema':'faberline.sift-pilot.control-result.v1','descriptor_sha256':descriptor,'pod_uid':pod_uid,'server_container':'server','restart_index':index,'paced_seconds':pace,'request_id':rid,'action':action,'old_pid':old,'new_pid':new,'gnu_binary_sha256':gnu,'uid':65532,'ready':ready,'ok':True}
        ack={'schema':'faberline.aw.sift-pilot.restart-ack.v1',**{k:v for k,v in result.items() if k!='schema'},'container_restart_count':count,'observed_at':'2026-10-05T00:00:00Z'}
        rows.append({'order':('pause-' if action=='pause' else 'resume-')+str(index),'request':request,'control_input':control,'control_result':result,'ack':ack,'helper_actions':1,'unchanged_poll_observations':2 if action=='pause' else 0,'request_file_persists_for_duplicate_poll':True})
        pid=new
    return rows,descriptor,pod_uid

def test_restart_chain_accepts_two_bound_restarts_and_rejects_replay():
    transitions,descriptor,pod_uid=_restart_fixture()
    assert pilot.validate_restart_sequence(transitions,descriptor_sha256=descriptor,pod_uid=pod_uid)==2
    replay=json.loads(json.dumps(transitions))
    replay[3]['request']['request_id']=replay[1]['request']['request_id']
    replay[3]['control_result']['request_id']=replay[1]['request']['request_id']
    try: pilot.validate_restart_sequence(replay,descriptor_sha256=descriptor,pod_uid=pod_uid)
    except pilot.ContractError as e: assert 'request' in str(e).lower() or 'replay' in str(e).lower()
    else: assert False, 'replayed request id advanced the second restart chain'

def test_real_ownership_library_and_supervisor_use_synthetic_processes():
    import copy,time
    with tempfile.TemporaryDirectory() as t:
        root=pathlib.Path(t); os.chmod(root,0o700); d,bundle=fixture(str(root)); desc=root/'descriptor.json'; write_descriptor(desc,d)
        receipt=root/'receipts'; artifacts=root/'artifacts'; receipt.mkdir(mode=0o700); artifacts.mkdir(mode=0o700)
        fakebin=root/'bin'; fakebin.mkdir(mode=0o700); state=root/'namespace.json'; calls=root/'calls.jsonl'
        fake=r'''#!/usr/bin/env python3
import json,os,pathlib,sys
a=sys.argv[1:]; state=pathlib.Path(os.environ['SIFT_SYNTH_NAMESPACE']); log=pathlib.Path(os.environ['SIFT_SYNTH_CALLS'])
with log.open('a') as f:f.write(json.dumps(a,separators=(',',':'))+'\n')
def emit(x): sys.stdout.write(json.dumps(x,separators=(',',':'))+'\n')
if a[:2]==['get','namespace']:
 if state.exists(): emit(json.loads(state.read_text())); raise SystemExit(0)
 print('Error from server (NotFound): synthetic namespace absent',file=sys.stderr); raise SystemExit(1)
if a and a[0]=='label':
 obj=json.loads(pathlib.Path(a[a.index('-f')+1]).read_text()); labels=obj.setdefault('metadata',{}).setdefault('labels',{})
 for v in a:
  if v.startswith('axiom.axiom.dev/'): k,value=v.split('=',1); labels[k]=value
 emit(obj); raise SystemExit(0)
if a and a[0]=='create':
 obj=json.loads(pathlib.Path(a[a.index('-f')+1]).read_text()); obj['metadata'].update({'uid':'synthetic-namespace-uid-001','resourceVersion':'101'}); state.write_text(json.dumps(obj)); emit(obj); raise SystemExit(0)
print('unlisted synthetic namespace argv',file=sys.stderr); raise SystemExit(97)
'''
        exe=fakebin/'kubectl'; exe.write_text(fake); exe.chmod(0o700)
        old_path=os.environ.get('PATH',''); os.environ['PATH']=str(fakebin)+os.pathsep+old_path; os.environ['SIFT_SYNTH_NAMESPACE']=str(state); os.environ['SIFT_SYNTH_CALLS']=str(calls)
        try:
            ctx=pilot.AdmissionContext('d'*64,'e'*64,'f'*64,'sift-pilot-'+d['run_id'],'0123456789abcdef0123456789abcdef','qa-node','qa-node-uid',d['image']['digest'],time.monotonic_ns()+20_000_000_000,67,str(receipt/'pilot-deadline.json'),d['image']['repository'])
            uid=pilot._run_owned_namespace(type('Args',(),{'descriptor':str(desc),'receipt_dir':str(receipt)})(),ctx,pilot.RuntimeProvider(),time.monotonic_ns)
            assert uid=='synthetic-namespace-uid-001'
            ownership=receipt/'kubernetes-ownership'; rec=ownership/('namespace-'+ctx.namespace_name+'.json')
            proof=json.loads(rec.read_text()); assert proof['uid']==uid and proof['acceptance_acquisition_id']==ctx.acquisition_id
            called=[json.loads(x) for x in calls.read_text().splitlines()]
            assert any(x and x[0]=='label' for x in called) and any(x and x[0]=='create' for x in called)
            ready_dir=root/'ready'; ready_dir.mkdir(mode=0o700); ready=ready_dir/'ready.txt'; child_proof=root/'supervisor-child-ran'
            token='a'*64; child='import pathlib,sys; p=pathlib.Path(sys.argv[1]); p.write_bytes(("complete\\t"+sys.argv[2]+"\\n").encode()); pathlib.Path(sys.argv[3]).write_text("ran")'
            sup=HERE/'run-supervisor.py'; deadline=time.monotonic_ns()+20_000_000_000
            res=pilot.RuntimeProvider().call((sys.executable,str(sup),'--preflight-deadline-seconds','2','--deadline-seconds','2','--shutdown-grace-seconds','1','--ready-path',str(ready),'--ready-token',token,'--cleanup-ready-directory',str(ready_dir),'--',sys.executable,'-c',child,str(ready),token,str(child_proof)),deadline_monotonic_ns=deadline)
            assert res.returncode==0 and child_proof.read_text()=='ran' and not ready_dir.exists()
        finally:
            os.environ['PATH']=old_path
            os.environ.pop('SIFT_SYNTH_NAMESPACE',None); os.environ.pop('SIFT_SYNTH_CALLS',None)

def test_execute_run_uses_fixed_callbacks_deduplicates_pause_and_copies_one_artifact():
    import datetime,hashlib,time
    with tempfile.TemporaryDirectory(dir='/private/tmp') as t:
        root=pathlib.Path(t); os.chmod(root,0o700); d,bundle=fixture(str(root)); desc=root/'descriptor.json'; write_descriptor(desc,d)
        rec=root/'receipts'; art=root/'artifacts'; rec.mkdir(mode=0o700); art.mkdir(mode=0o700); (rec/'kubernetes-ownership').mkdir(mode=0o700)
        ownership_receipt=rec/'kubernetes-ownership'/('namespace-sift-pilot-'+d['run_id']+'.json'); ownership_receipt.write_text(json.dumps({'schema':'axiom.gcp.kubernetes-ownership.v1','uid':'synthetic-namespace-uid-001','resource_type':'namespace','api_version':'v1','kind':'Namespace','name':'sift-pilot-'+d['run_id'],'project_id':pilot.TARGET['project_id'],'run_id':d['run_id'],'acceptance_acquisition_id':'0123456789abcdef0123456789abcdef','created_resource_version':'101'})); ownership_receipt.chmod(0o600)
        state=root/'remote'; state.mkdir(mode=0o700); fakebin=root/'bin'; fakebin.mkdir(mode=0o700); log=root/'kubectl.jsonl'
        tool=r'''#!/usr/bin/env python3
import hashlib,json,os,pathlib,sys
a=sys.argv[1:]; base=pathlib.Path(os.environ['SIFT_RUN_SYNTH_STATE']); files=base/'files'; files.mkdir(exist_ok=True); log=pathlib.Path(os.environ['SIFT_RUN_SYNTH_LOG'])
source_ids=['a'*32,'b'*32,'c'*32,'d'*32]
with log.open('a') as f:f.write(json.dumps(a,separators=(',',':'))+'\n')
def out(x): sys.stdout.buffer.write(x if isinstance(x,bytes) else (json.dumps(x,separators=(',',':'))+'\n').encode())
def read(path): return (files/pathlib.Path(path).name).read_bytes()
def write(path,data): (files/pathlib.Path(path).name).write_bytes(data)
def source_request(i):
 inp=json.loads(read('/work/control/run-input.json')); action='pause' if i%2==0 else 'resume_restart'; index=i//2+1
 return {'schema':'faberline.sift-pilot.restart-request.v1','descriptor_sha256':inp['descriptor_sha256'],'pod_uid':inp['pod_uid'],'server_container':'server','restart_index':index,'paced_seconds':0 if index==1 else 900,'request_id':source_ids[i],'action':action}
if a[:2]==['get','node']:
 out({'metadata':{'name':'qa-node','uid':'qa-node-uid'},'status':{'conditions':[{'type':'Ready','status':'True'},{'type':'MemoryPressure','status':'False'},{'type':'DiskPressure','status':'False'},{'type':'PIDPressure','status':'False'}]}}); raise SystemExit(0)
if a[:2]==['get','pod']:
 count=int((base/'restarts').read_text()) if (base/'restarts').exists() else 0
 paused=(base/'paused').exists(); ready=not paused
 image='example.invalid/sift-pilot@sha256:dfef76dca3496fe671b94260998c773fd18756827674550e4df34df15d577b15'; image_id='containerd://sha256:dfef76dca3496fe671b94260998c773fd18756827674550e4df34df15d577b15'
 out({'metadata':{'name':a[2],'namespace':a[a.index('-n')+1],'uid':'synthetic-pod-uid-001','ownerReferences':[]},'spec':{'nodeName':'qa-node','containers':[{'name':'server','image':image}]},'status':{'phase':'Running','conditions':[{'type':'Ready','status':'True' if ready else 'False'}],'containerStatuses':[{'name':'server','imageID':image_id,'ready':ready,'restartCount':count},{'name':'receiver','ready':True,'restartCount':0},{'name':'control-helper','ready':True,'restartCount':0}]}}); raise SystemExit(0)
if a and a[0]=='exec':
 i=a.index('--'); cmd=a[i+1:]
 if a[1]=='-i':
  payload=sys.stdin.buffer.read(); path=cmd[-1]; write(path,payload)
  if path=='/work/control/ack.json':
   ack=json.loads(payload); j=int((base/'source-index').read_text()) if (base/'source-index').exists() else 0
   if j<4 and ack.get('request_id')==source_ids[j]:
    j+=1; (base/'source-index').write_text(str(j))
    if j<4: (base/'pending-request').write_text(str(j)); (base/'pending-polls').unlink(missing_ok=True)
  raise SystemExit(0)
 if cmd[:2]==['python3','/opt/sift-pilot/run.py']:
  inp=json.loads(read('/work/control/run-input.json')); write('/work/control/request.json',(json.dumps(source_request(0),separators=(',',':'))+'\n').encode())
  import time
  for j,rid in enumerate(source_ids):
   until=time.monotonic()+4.5
   while True:
    try: ack=json.loads(read('/work/control/ack.json'))
    except Exception: ack={}
    if ack.get('request_id')==rid: break
    if time.monotonic()>=until: (base/'runner-stopped').write_text('bounded synthetic wait ended'); raise SystemExit(1)
    time.sleep(.01)
  evidence=b'X'*1222045
  write('/work/control/run-result.json',(json.dumps({'schema':'faberline.aw.sift-pilot.run-output.v1','phase':'load','descriptor_sha256':inp['descriptor_sha256'],'source_commit':inp['source_commit'],'main_image_digest':inp['main_image_digest'],'sent_items':180000,'production_accepted':False,'artifacts':[{'relative_path':'evidence.tar.gz','bytes':len(evidence),'sha256':hashlib.sha256(evidence).hexdigest()}]},separators=(',',':'))+'\n').encode()); write('/work/artifacts/evidence.tar.gz',evidence); raise SystemExit(0)
 if cmd[:2]==['python3','/opt/sift-pilot/server-control.py']:
  control=json.loads(read('/work/control/control-input.json')); req=json.loads(read('/work/control/request.json')); assert {k:v for k,v in req.items() if k!='schema'}=={k:v for k,v in control.items() if k!='schema'}
  seen=base/'control-ids'; seen.write_text((seen.read_text() if seen.exists() else '')+control['request_id']+'\n')
  count=int((base/'restarts').read_text()) if (base/'restarts').exists() else 0; old=4100+count; action=req['action']; new=old if action=='pause' else old+1
  if action=='resume_restart': count+=1; (base/'restarts').write_text(str(count)); (base/'paused').unlink(missing_ok=True)
  else: (base/'paused').write_text('paused')
  result={'schema':'faberline.sift-pilot.control-result.v1','descriptor_sha256':req['descriptor_sha256'],'pod_uid':req['pod_uid'],'server_container':'server','restart_index':req['restart_index'],'paced_seconds':req['paced_seconds'],'request_id':req['request_id'],'action':action,'old_pid':old,'new_pid':new,'gnu_binary_sha256':'18d1425eb740f65ac2eabe29e40b42f54a859aec8f204d8c6c1f4d3c6be13986','uid':65532,'ready':action=='resume_restart','ok':True}
  if os.environ.get('SIFT_RUN_SYNTH_WRONG_UID')=='1': result['pod_uid']='synthetic-wrong-pod-uid'
  write('/work/control/control-result.json',(json.dumps(result,separators=(',',':'))+'\n').encode()); raise SystemExit(0)
 if cmd and cmd[0]=='/bin/cat':
  if cmd[1]=='/work/control/request.json' and (base/'pending-request').exists():
   j=int((base/'pending-request').read_text())
   if not (base/'pending-polls').exists(): (base/'pending-polls').write_text('1')
   else: write('/work/control/request.json',(json.dumps(source_request(j),separators=(',',':'))+'\n').encode()); (base/'pending-request').unlink(); (base/'pending-polls').unlink()
  out(read(cmd[1])); raise SystemExit(0)
print('unlisted synthetic exec command',file=sys.stderr); raise SystemExit(97)
'''
        exe=fakebin/'kubectl'; exe.write_text(tool); exe.chmod(0o700)
        old_path=os.environ.get('PATH',''); os.environ['PATH']=str(fakebin)+os.pathsep+old_path; os.environ['SIFT_RUN_SYNTH_STATE']=str(state); os.environ['SIFT_RUN_SYNTH_LOG']=str(log)
        try:
            ctx=pilot.AdmissionContext('d'*64,'e'*64,'f'*64,'sift-pilot-'+d['run_id'],'0123456789abcdef0123456789abcdef','qa-node','qa-node-uid',d['image']['digest'],time.monotonic_ns()+30_000_000_000,67,str(rec/'pilot-deadline.json'),d['image']['repository'])
            args=type('Args',(),{'artifact_dir':str(art),'receipt_dir':str(rec)})()
            pilot._execute_run(pilot.RuntimeProvider(),ctx,d,d['resources']['pod'],'synthetic-pod-uid-001',ctx.outer_deadline_monotonic_ns,time.monotonic_ns,args)
            receipt=json.loads((rec/'pilot-run-receipt.json').read_text()); assert receipt['restart_chains']==2 and receipt['container_restarts']==2 and receipt['artifact_count']==1
            packet=(art/'evidence.tar.gz').read_bytes(); assert len(packet)==1222045
            host_index=json.loads((art/'artifact-index.json').read_bytes()); assert set(host_index)=={'schema','descriptor_sha256','source_commit','main_image_digest','files'} and host_index['files']==[{'relative_path':'evidence.tar.gz','bytes':len(packet),'sha256':hashlib.sha256(packet).hexdigest()}]
            fields=[json.loads(x) for x in log.read_text().splitlines()]
            calls=[x[x.index('--')+1:] for x in fields if x and x[0]=='exec']
            assert sum(c[:2]==['python3','/opt/sift-pilot/run.py'] for c in calls)==1
            assert sum(c[:2]==['python3','/opt/sift-pilot/server-control.py'] for c in calls)==4
            assert sum(c and c[0]=='/bin/cat' and c[1]=='/work/control/request.json' for c in calls)>=4
            assert (state/'control-ids').read_text().splitlines()==['a'*32,'b'*32,'c'*32,'d'*32]
            assert not any(x and x[0]=='exec' and x[1]=='-i' and x[-1]=='/work/control/request.json' for x in fields)
            safe=' '.join(str(v) for v in receipt.values()); assert 'evidence.tar.gz' not in safe and 'private' not in safe
        finally:
            os.environ['PATH']=old_path; os.environ.pop('SIFT_RUN_SYNTH_STATE',None); os.environ.pop('SIFT_RUN_SYNTH_LOG',None); os.environ.pop('SIFT_RUN_SYNTH_WRONG_UID',None)

def test_full_post_admission_worker_runs_all_resources_and_terminal_receipt():
    import hashlib,time
    with tempfile.TemporaryDirectory(dir='/private/tmp') as t:
        root=pathlib.Path(t); os.chmod(root,0o700); d,bundle=fixture(str(root)); desc=root/'descriptor.json'; write_descriptor(desc,d)
        rec=root/'receipts'; art=root/'artifacts'; rec.mkdir(mode=0o700); art.mkdir(mode=0o700); private=root/'private'; data=private/'data'; data.mkdir(parents=True,mode=0o700); os.chmod(private,0o700); os.chmod(data,0o700)
        for key in pilot.PRIVATE:
            f=data/key; f.write_text('SYNTHETIC-'+key); f.chmod(0o600)
        (private/'private-input-map.json').write_text(json.dumps({'trial-credentials':{'opaque_ref':'synthetic-slot','data_dir':str(data)}})); (private/'private-input-map.json').chmod(0o600)
        ds=pilot.sha_file(desc); rendered=stdio_v2_render(); rendered['descriptor_sha256']=ds; (rec/'descriptor.sha256').write_text(ds+'\n'); (rec/'render-output.json').write_bytes(pilot.canon(rendered)+b'\n'); (rec/'render.sha256').write_text(pilot.sha_bytes(pilot.canon(rendered))+'\n')
        now=time.monotonic_ns(); deadline=now+5_400_000_000_000; acq='0123456789abcdef0123456789abcdef'
        auth={'schema':'faberline.aw.sift-pilot.controller-runtime-authorization.v1','namespace':{'name':'sift-pilot-'+d['run_id'],'acquisition_id':acq},'node':{'name':'qa-node','uid':'qa-node-uid'}}
        auth_bytes=pilot.canon(auth)+b'\n'; (rec/'controller-runtime-authorization.json').write_bytes(auth_bytes); (rec/'pilot-deadline.json').write_bytes(pilot.canon({'schema':'faberline.aw.sift-pilot.deadline.v1','descriptor_sha256':ds,'authorization_sha256':pilot.sha_bytes(auth_bytes),'started_monotonic_ns':now,'deadline_monotonic_ns':deadline})+b'\n')
        state=root/'state'; state.mkdir(mode=0o700); fakebin=root/'bin'; fakebin.mkdir(mode=0o700); log=root/'calls.jsonl'
        fake=r'''#!/usr/bin/env python3
import hashlib,json,os,pathlib,sys
a=sys.argv[1:]; base=pathlib.Path(os.environ['SIFT_RUN_SYNTH_STATE']); files=base/'files'; files.mkdir(exist_ok=True); log=pathlib.Path(os.environ['SIFT_RUN_SYNTH_LOG'])
source_ids=['e'*32,'f'*32,'9'*32,'8'*32]
with log.open('a') as f:f.write(json.dumps(a,separators=(',',':'))+'\n')
def out(x): sys.stdout.buffer.write(x if isinstance(x,bytes) else (json.dumps(x,separators=(',',':'))+'\n').encode())
def rfile(p): return (files/pathlib.Path(p).name).read_bytes()
def wfile(p,b): (files/pathlib.Path(p).name).write_bytes(b)
def source_request(i):
 inp=json.loads(rfile('/work/control/run-input.json')); index=i//2+1; action='pause' if i%2==0 else 'resume_restart'
 return {'schema':'faberline.sift-pilot.restart-request.v1','descriptor_sha256':inp['descriptor_sha256'],'pod_uid':inp['pod_uid'],'server_container':'server','restart_index':index,'paced_seconds':0 if index==1 else 900,'request_id':source_ids[i],'action':action}
if a[:2]==['get','namespace']:
 p=base/'namespace.json'
 if p.exists(): out(json.loads(p.read_text())); raise SystemExit(0)
 print('Error from server (NotFound): namespace absent',file=sys.stderr); raise SystemExit(1)
if a and a[0]=='label':
 obj=json.loads(pathlib.Path(a[a.index('-f')+1]).read_text()); labels=obj.setdefault('metadata',{}).setdefault('labels',{})
 for v in a:
  if v.startswith('axiom.axiom.dev/'): k,value=v.split('=',1); labels[k]=value
 out(obj); raise SystemExit(0)
if a and a[0]=='create':
 raw=sys.stdin.buffer.read() if a[a.index('-f')+1]=='-' else pathlib.Path(a[a.index('-f')+1]).read_bytes(); obj=json.loads(raw); meta=obj.setdefault('metadata',{})
 if obj.get('kind')=='Namespace': meta.update({'uid':'synthetic-namespace-uid-001','resourceVersion':'101'}); (base/'namespace.json').write_text(json.dumps(obj))
 else: meta.update({'uid':'synthetic-'+obj.get('kind','resource').lower()+'-uid','resourceVersion':'201'})
 out(obj); raise SystemExit(0)
if a[:2]==['get','node']:
 out({'metadata':{'name':'qa-node','uid':'qa-node-uid'},'status':{'conditions':[{'type':'Ready','status':'True'},{'type':'MemoryPressure','status':'False'},{'type':'DiskPressure','status':'False'},{'type':'PIDPressure','status':'False'}]}}); raise SystemExit(0)
if a[:2]==['get','pod']:
 count=int((base/'restarts').read_text()) if (base/'restarts').exists() else 0
 paused=(base/'paused').exists(); ready=not paused; image='example.invalid/sift-pilot@sha256:dfef76dca3496fe671b94260998c773fd18756827674550e4df34df15d577b15'; image_id='example.invalid/sift-pilot@sha256:cca8e9a89effc85c6fd7f47968ca0c2bedc4aa7218fd2c923766d554ca9084be'
 out({'metadata':{'name':a[2],'namespace':a[a.index('-n')+1],'uid':'synthetic-pod-uid-001','ownerReferences':[]},'spec':{'nodeName':'qa-node','containers':[{'name':'server','image':image}]},'status':{'phase':'Running','conditions':[{'type':'Ready','status':'True' if ready else 'False'}],'containerStatuses':[{'name':'server','imageID':image_id,'ready':ready,'restartCount':count},{'name':'receiver','ready':True,'restartCount':0},{'name':'control-helper','ready':True,'restartCount':0}]}}); raise SystemExit(0)
if a and a[0]=='exec':
 i=a.index('--'); cmd=a[i+1:]
 if a[1]=='-i':
  payload=sys.stdin.buffer.read(); wfile(cmd[-1],payload)
  if cmd[-1]=='/work/control/ack.json':
   ack=json.loads(payload); j=int((base/'source-index').read_text()) if (base/'source-index').exists() else 0
   if j<4 and ack.get('request_id')==source_ids[j]:
    j+=1; (base/'source-index').write_text(str(j))
    if j<4: (base/'pending-request').write_text(str(j)); (base/'pending-polls').unlink(missing_ok=True)
  raise SystemExit(0)
 if cmd[:2]==['python3','/opt/sift-pilot/run.py']:
  inp=json.loads(rfile('/work/control/run-input.json')); wfile('/work/control/request.json',(json.dumps(source_request(0),separators=(',',':'))+'\n').encode())
  import time
  for rid in source_ids:
   until=time.monotonic()+4.5
   while True:
    try: ack=json.loads(rfile('/work/control/ack.json'))
    except Exception: ack={}
    if ack.get('request_id')==rid: break
    if time.monotonic()>=until: (base/'runner-stopped').write_text('bounded'); raise SystemExit(1)
    time.sleep(.01)
  ev=b'X'*1222045
  wfile('/work/control/run-result.json',(json.dumps({'schema':'faberline.aw.sift-pilot.run-output.v1','phase':'load','descriptor_sha256':inp['descriptor_sha256'],'source_commit':inp['source_commit'],'main_image_digest':inp['main_image_digest'],'sent_items':180000,'production_accepted':False,'artifacts':[{'relative_path':'evidence.tar.gz','bytes':len(ev),'sha256':hashlib.sha256(ev).hexdigest()}]},separators=(',',':'))+'\n').encode()); wfile('/work/artifacts/evidence.tar.gz',ev); raise SystemExit(0)
 if cmd[:2]==['python3','/opt/sift-pilot/server-control.py']:
  c=json.loads(rfile('/work/control/control-input.json')); req=json.loads(rfile('/work/control/request.json')); n=int((base/'restarts').read_text()) if (base/'restarts').exists() else 0; old=4100+n; new=old if req['action']=='pause' else old+1
  if req['action']=='resume_restart': n+=1; (base/'restarts').write_text(str(n)); (base/'paused').unlink(missing_ok=True)
  else: (base/'paused').write_text('paused')
  v={'schema':'faberline.sift-pilot.control-result.v1','descriptor_sha256':req['descriptor_sha256'],'pod_uid':req['pod_uid'],'server_container':'server','restart_index':req['restart_index'],'paced_seconds':req['paced_seconds'],'request_id':req['request_id'],'action':req['action'],'old_pid':old,'new_pid':new,'gnu_binary_sha256':'18d1425eb740f65ac2eabe29e40b42f54a859aec8f204d8c6c1f4d3c6be13986','uid':65532,'ready':req['action']=='resume_restart','ok':True}
  wfile('/work/control/control-result.json',(json.dumps(v,separators=(',',':'))+'\n').encode()); raise SystemExit(0)
 if cmd and cmd[0]=='/bin/cat':
  if cmd[1]=='/work/control/request.json' and (base/'pending-request').exists():
   j=int((base/'pending-request').read_text())
   if not (base/'pending-polls').exists(): (base/'pending-polls').write_text('1')
   else: wfile('/work/control/request.json',(json.dumps(source_request(j),separators=(',',':'))+'\n').encode()); (base/'pending-request').unlink(); (base/'pending-polls').unlink()
  out(rfile(cmd[1])); raise SystemExit(0)
print('unlisted full-worker synthetic argv',file=sys.stderr); raise SystemExit(97)
'''
        exe=fakebin/'kubectl'; exe.write_text(fake); exe.chmod(0o700); old_path=os.environ.get('PATH',''); os.environ['PATH']=str(fakebin)+os.pathsep+old_path; os.environ['SIFT_RUN_SYNTH_STATE']=str(state); os.environ['SIFT_RUN_SYNTH_LOG']=str(log); os.environ['SIFT_PILOT_PRIVATE_ROOT']=str(private)
        ready=root/'ready.txt'; token='b'*64
        try:
            code=pilot._run_worker([str(desc),str(rec),str(art),str(ready),token])
            assert code==0 and ready.read_bytes()==('complete\t'+token+'\n').encode()
            receipt=json.loads((rec/'pilot-run-receipt.json').read_text()); assert receipt['artifact_count']==1 and receipt['restart_chains']==2 and receipt['container_restarts']==2
            calls=[json.loads(x) for x in log.read_text().splitlines()]; creates=[]
            for call in calls:
                if call and call[0]=='create' and '-f' in call and call[call.index('-f')+1]=='-': creates.append(json.loads((state/'created-object.json').read_text()) if (state/'created-object.json').exists() else None)
            assert sum(c and c[0]=='create' and '-f' in c and c[c.index('-f')+1]=='-' for c in calls)==5
            execs=[c[c.index('--')+1:] for c in calls if c and c[0]=='exec']
            assert sum(c[:2]==['python3','/opt/sift-pilot/run.py'] for c in execs)==1
            assert sum(c[:2]==['python3','/opt/sift-pilot/server-control.py'] for c in execs)==4
            assert (state/'namespace.json').exists() and (rec/'kubernetes-ownership'/('namespace-'+('sift-pilot-'+d['run_id'])+'.json')).exists()
        finally:
            os.environ['PATH']=old_path; os.environ.pop('SIFT_RUN_SYNTH_STATE',None); os.environ.pop('SIFT_RUN_SYNTH_LOG',None); os.environ.pop('SIFT_PILOT_PRIVATE_ROOT',None)

def test_pod_phase_allows_only_proven_pause_and_delayed_recovery():
    import time
    with tempfile.TemporaryDirectory() as t:
        d,_=fixture(t); ctx=pilot.AdmissionContext('d'*64,'e'*64,'f'*64,'sift-pilot-'+d['run_id'],'0123456789abcdef0123456789abcdef','qa-node','qa-node-uid',d['image']['digest'],time.monotonic_ns()+1_000_000_000,67,'/tmp/deadline',d['image']['repository'])
        def snap(ready,count):
            img=d['image']['repository']+'@'+d['image']['digest']
            return {'metadata':{'name':'pod','namespace':ctx.namespace_name,'uid':'synthetic-pod-uid-001','ownerReferences':[]},'spec':{'nodeName':'qa-node','containers':[{'name':'server','image':img}]},'status':{'phase':'Running','conditions':[{'type':'Ready','status':'True' if ready else 'False'}],'containerStatuses':[{'name':'server','imageID':'containerd://sha256:'+pilot.SOURCE_INDEX,'ready':ready,'restartCount':count},{'name':'receiver','ready':True,'restartCount':0},{'name':'control-helper','ready':True,'restartCount':0}]}}
        assert pilot._validate_pod(snap(False,0),ctx,'pod',None,0,'paused')==('synthetic-pod-uid-001',0)
        assert pilot._validate_pod(snap(True,0),ctx,'pod',None,0,'paused')==('synthetic-pod-uid-001',0)
        assert pilot._validate_pod(snap(False,1),ctx,'pod',None,None,'recovering')==('synthetic-pod-uid-001',1)
        assert pilot._validate_pod(snap(True,1),ctx,'pod',None,1,'ready')==('synthetic-pod-uid-001',1)
        try: pilot._validate_pod(snap(False,0),ctx,'pod',None,0,'ready'); assert False
        except pilot.ContractError: pass

def test_resume_waits_for_delayed_restart_count_and_ready():
    import time
    with tempfile.TemporaryDirectory() as t:
        d,_=fixture(t); ctx=pilot.AdmissionContext('d'*64,'e'*64,'f'*64,'sift-pilot-'+d['run_id'],'0123456789abcdef0123456789abcdef','qa-node','qa-node-uid',d['image']['digest'],time.monotonic_ns()+3_000_000_000,67,'/tmp/deadline',d['image']['repository']); img=d['image']['repository']+'@'+d['image']['digest']
        def pod(ready,count): return {'metadata':{'name':'pod','namespace':ctx.namespace_name,'uid':'synthetic-pod-uid-001','ownerReferences':[]},'spec':{'nodeName':'qa-node','containers':[{'name':'server','image':img}]},'status':{'phase':'Running','conditions':[{'type':'Ready','status':'True' if ready else 'False'}],'containerStatuses':[{'name':'server','imageID':'containerd://sha256:'+pilot.SOURCE_INDEX,'ready':ready,'restartCount':count},{'name':'receiver','ready':True,'restartCount':0},{'name':'control-helper','ready':True,'restartCount':0}]}}
        snapshots=iter((pod(False,0),pod(False,1),pod(True,1)))
        class Provider:
            def __init__(self): self.pod_reads=0
            def call(self,argv,**kwargs):
                if argv[:3]==('kubectl','get','node'): value={'metadata':{'name':'qa-node','uid':'qa-node-uid'},'status':{'conditions':[{'type':'Ready','status':'True'},{'type':'MemoryPressure','status':'False'},{'type':'DiskPressure','status':'False'},{'type':'PIDPressure','status':'False'}]}}
                else: self.pod_reads+=1; value=next(snapshots)
                return pilot.CommandResult(0,pilot.canon(value)+b'\n',b'')
        provider=Provider(); pilot._wait_pod_recovery(provider,ctx,'pod',None,'synthetic-pod-uid-001',0,1,ctx.outer_deadline_monotonic_ns,time.monotonic_ns)
        assert provider.pod_reads==3

def test_runtime_image_identity_accepts_only_approved_index_or_amd64_child():
    assert pilot._runtime_image_digest('containerd://sha256:'+pilot.SOURCE_INDEX,'example.invalid/sift-pilot')=='sha256:'+pilot.SOURCE_INDEX
    assert pilot._runtime_image_digest('docker-pullable://example.invalid/sift-pilot@sha256:'+pilot.AMD64,'example.invalid/sift-pilot')=='sha256:'+pilot.AMD64
    for value in ('containerd://sha256:'+'0'*64,'containerd://other.invalid/sift-pilot@sha256:'+pilot.SOURCE_INDEX):
        try: pilot._runtime_image_digest(value,'example.invalid/sift-pilot'); assert False, 'unapproved runtime image identity admitted'
        except pilot.ContractError: pass
    for value in ('unknown://example.invalid/sift-pilot@sha256:'+pilot.SOURCE_INDEX,'sha256:'+pilot.SOURCE_INDEX):
        try: pilot._runtime_image_digest(value,'example.invalid/sift-pilot'); assert False, 'unapproved runtime image representation admitted'
        except pilot.ContractError: pass

def test_runtime_image_identity_accepts_bare_approved_index_repository():
    value='example.invalid/sift-pilot@sha256:'+pilot.SOURCE_INDEX
    assert pilot._runtime_image_digest(value,'example.invalid/sift-pilot')=='sha256:'+pilot.SOURCE_INDEX

def test_runtime_image_identity_accepts_bare_approved_amd64_child_repository():
    value='example.invalid/sift-pilot@sha256:'+pilot.AMD64
    assert pilot._runtime_image_digest(value,'example.invalid/sift-pilot')=='sha256:'+pilot.AMD64

def test_changed_payload_under_completed_source_request_id_is_rejected():
    import time
    request={'schema':'faberline.sift-pilot.restart-request.v1','descriptor_sha256':'d'*64,'pod_uid':'synthetic-pod-uid-001','server_container':'server','restart_index':1,'paced_seconds':0,'request_id':'a'*32,'action':'pause'}
    changed=dict(request,paced_seconds=900)
    class Provider:
        def call(self,argv,**kwargs): return pilot.CommandResult(0,pilot.canon(changed)+b'\n',b'')
    class Context: namespace_name='sift-pilot-test'; descriptor_sha256='d'*64
    rows=[{'unchanged_poll_observations':0}]
    try: pilot._poll_source_request(Provider(),Context(),'pod','synthetic-pod-uid-001',time.monotonic_ns()+1_000_000_000,time.monotonic_ns,{'a'*32:pilot.canon(request)},{'a'*32:rows[0]},rows,('resume_restart',1,0)); assert False
    except pilot.ContractError as e: assert 'changed under a seen ID' in str(e)

def test_runtime_stdout_bound_kills_oversize_child():
    import time
    try: pilot.RuntimeProvider().call((sys.executable,'-c',"import sys;sys.stdout.buffer.write(b'x'*200000)"),deadline_monotonic_ns=time.monotonic_ns()+3_000_000_000,stdout_limit=1024); assert False
    except pilot.ContractError as e: assert 'output exceeded bound' in str(e)

def test_verify_archive_parser_accepts_closed_synthetic_ustar():
    import gzip, hashlib, io, tarfile
    content=b'synthetic evidence\n'
    manifest={'schema':'faberline.sift-pilot.evidence-manifest.v1','descriptor_sha256':'d'*64,'source_commit':pilot.SRC,'main_image_digest':'sha256:'+'a'*64,'files':[{'relative_path':'result.json','sha256':hashlib.sha256(content).hexdigest(),'bytes':len(content)}]}
    rows={'manifest.json':pilot.canon(manifest),'result.json':content}
    packed=io.BytesIO()
    with gzip.GzipFile(fileobj=packed,mode='wb',filename='',mtime=0) as gz:
        with tarfile.open(fileobj=gz,mode='w',format=tarfile.USTAR_FORMAT) as tar:
            for name,data in rows.items():
                info=tarfile.TarInfo(name); info.size=len(data); info.mode=0o600; info.uid=0; info.gid=0; info.mtime=0
                tar.addfile(info,io.BytesIO(data))
    result=pilot._validate_evidence_archive(packed.getvalue(),descriptor_sha256='d'*64,source_commit=pilot.SRC,main_image_digest='sha256:'+'a'*64)
    assert result['member_count']==1 and result['uncompressed_bytes']>0
    import gzip
    packet=packed.getvalue()
    for broken in (packet[:-1],packet+b'junk',packet[:-8]+bytes([packet[-8]^1])+packet[-7:]):
        try: pilot._validate_evidence_archive(broken,descriptor_sha256='d'*64,source_commit=pilot.SRC,main_image_digest='sha256:'+'a'*64); assert False, 'broken gzip packet admitted'
        except pilot.ContractError: pass
    raw=bytearray(gzip.decompress(packet)); raw[0]^=1
    try: pilot._validate_evidence_archive(gzip.compress(bytes(raw),mtime=0),descriptor_sha256='d'*64,source_commit=pilot.SRC,main_image_digest='sha256:'+'a'*64); assert False, 'bad tar checksum admitted'
    except pilot.ContractError: pass
    raw=bytearray(gzip.decompress(packet)); manifest_len=int(raw[124:136].strip(b' \0'),8); second=512+((manifest_len+511)//512)*512
    def repack(mutator):
        candidate=bytearray(raw); mutator(candidate); header=candidate[second:second+512]; header[148:156]=b' '*8; checksum=sum(header); header[148:156]=format(checksum,'06o').encode()+b'\0 '; return gzip.compress(bytes(candidate),mtime=0)
    for mutate in (lambda b:b.__setitem__(slice(second+156,second+157),b'x'),lambda b:b.__setitem__(slice(second,second+100),b'../escape'+bytes(91)),lambda b:b.__setitem__(slice(second+100,second+108),b'0000008\0')):
        try: pilot._validate_evidence_archive(repack(mutate),descriptor_sha256='d'*64,source_commit=pilot.SRC,main_image_digest='sha256:'+'a'*64); assert False, 'unsupported tar header admitted'
        except pilot.ContractError: pass
    raw=bytearray(gzip.decompress(packet)); body_start=second+512; raw[body_start]^=1
    try: pilot._validate_evidence_archive(gzip.compress(bytes(raw),mtime=0),descriptor_sha256='d'*64,source_commit=pilot.SRC,main_image_digest='sha256:'+'a'*64); assert False, 'manifest hash closure mismatch admitted'
    except pilot.ContractError: pass
    try: pilot._validate_evidence_archive(packet,descriptor_sha256='e'*64,source_commit=pilot.SRC,main_image_digest='sha256:'+'a'*64); assert False, 'wrong archive identity admitted'
    except pilot.ContractError: pass
    old_limit=pilot.EVIDENCE_MEMBER_COUNT_LIMIT; pilot.EVIDENCE_MEMBER_COUNT_LIMIT=1
    try:
        pilot._validate_evidence_archive(packet,descriptor_sha256='d'*64,source_commit=pilot.SRC,main_image_digest='sha256:'+'a'*64); assert False, 'member count limit ignored'
    except pilot.ContractError: pass
    finally: pilot.EVIDENCE_MEMBER_COUNT_LIMIT=old_limit

def test_verify_entry_binds_finite_verifier_result_and_writes_safe_receipt():
    import gzip, hashlib, io, tarfile, time
    with tempfile.TemporaryDirectory(dir='/private/tmp') as t:
        root=pathlib.Path(t); os.chmod(root,0o700); d,_=fixture(str(root)); desc=root/'descriptor.json'; write_descriptor(desc,d)
        receipt=root/'receipts'; artifacts=root/'artifacts'; receipt.mkdir(mode=0o700); artifacts.mkdir(mode=0o700)
        ds=pilot.sha_file(desc); auth={'schema':'faberline.aw.sift-pilot.controller-runtime-authorization.v1','namespace':{'name':'sift-pilot-'+d['run_id'],'acquisition_id':'a'*32},'node':{'name':'qa-node','uid':'synthetic-node-uid'}}
        auth_raw=pilot.canon(auth)+b'\n'; (receipt/'controller-runtime-authorization.json').write_bytes(auth_raw); (receipt/'controller-runtime-authorization.json').chmod(0o600)
        now=time.monotonic_ns(); deadline=now+5_400_000_000_000
        (receipt/'pilot-deadline.json').write_bytes(pilot.canon({'schema':'faberline.aw.sift-pilot.deadline.v1','descriptor_sha256':ds,'authorization_sha256':pilot.sha_bytes(auth_raw),'started_monotonic_ns':now,'deadline_monotonic_ns':deadline})+b'\n'); (receipt/'pilot-deadline.json').chmod(0o600)
        body=b'{"synthetic":true}\n'; rows={'result.json':body}; old_pid=4100
        for index,pace in ((1,0),(2,900)):
            for action in ('pause','resume_restart'):
                request={'schema':'faberline.sift-pilot.restart-request.v1','descriptor_sha256':ds,'pod_uid':'synthetic-pod-uid','server_container':'server','restart_index':index,'paced_seconds':pace,'request_id':format(index*2+(action=='resume_restart'),'032x'),'action':action}
                pid=old_pid if action=='pause' else old_pid+1
                ack={'schema':'faberline.aw.sift-pilot.restart-ack.v1',**{k:v for k,v in request.items() if k!='schema'},'old_pid':old_pid,'new_pid':pid,'gnu_binary_sha256':pilot.GNU,'uid':65532,'ready':action=='resume_restart','container_restart_count':index-1 if action=='pause' else index,'observed_at':'2026-10-05T00:00:00Z','ok':True}
                rows[f'control/{index}-{action}-request.json']=pilot.canon(request)+b'\n'; rows[f'control/{index}-{action}-ack.json']=pilot.canon(ack)+b'\n'
            old_pid+=1
        manifest={'schema':'faberline.sift-pilot.evidence-manifest.v1','descriptor_sha256':ds,'source_commit':d['source_commit'],'main_image_digest':d['image']['digest'],'files':[{'relative_path':name,'sha256':hashlib.sha256(data).hexdigest(),'bytes':len(data)} for name,data in rows.items()]}
        packed=io.BytesIO()
        with gzip.GzipFile(fileobj=packed,mode='wb',filename='',mtime=0) as gz:
            with tarfile.open(fileobj=gz,mode='w',format=tarfile.USTAR_FORMAT) as tar:
                for name,data in [('manifest.json',pilot.canon(manifest)),*rows.items()]:
                    info=tarfile.TarInfo(name); info.size=len(data); info.mode=0o600; info.uid=0; info.gid=0; info.mtime=0; tar.addfile(info,io.BytesIO(data))
        packet=packed.getvalue(); (artifacts/'evidence.tar.gz').write_bytes(packet); (artifacts/'evidence.tar.gz').chmod(0o600)
        idx={'schema':'faberline.aw.sift-pilot.artifact-index.v1','descriptor_sha256':ds,'source_commit':d['source_commit'],'main_image_digest':d['image']['digest'],'files':[{'relative_path':'evidence.tar.gz','bytes':len(packet),'sha256':hashlib.sha256(packet).hexdigest()}]}
        idxraw=pilot.canon(idx)+b'\n'; (artifacts/'artifact-index.json').write_bytes(idxraw); (artifacts/'artifact-index.json').chmod(0o600)
        run={'schema':'faberline.aw.sift-pilot.run-receipt.v1','descriptor_sha256':ds,'source_commit':d['source_commit'],'run_id':d['run_id'],'namespace_uid':'synthetic-ns-uid','pod_uid':'synthetic-pod-uid','node_uid':'synthetic-node-uid','artifact_index_sha256':hashlib.sha256(idxraw).hexdigest(),'artifact_count':1,'restart_chains':2,'container_restarts':2,'sent_items':180000,'production_accepted':False}
        (receipt/'pilot-run-receipt.json').write_bytes(pilot.canon(run)+b'\n'); (receipt/'pilot-run-receipt.json').chmod(0o600)
        result={'schema':'faberline.sift-pilot.verify-output.v1','phase':'verify','descriptor_sha256':ds,'source_commit':d['source_commit'],'main_image_digest':d['image']['digest'],'observed_items':180000,'checks':{name:'passed' for name in pilot.VERIFY_CHECKS}}
        seen={}
        def invoke(verifier,input_path,output_path,limit):
            seen.update(json.loads(input_path.read_text())); output_path.write_bytes(pilot.canon(result)+b'\n'); output_path.chmod(0o600); return 0
        args=type('Args',(),{'descriptor':str(desc),'receipt_dir':str(receipt),'artifact_dir':str(artifacts)})()
        pilot._verify_completed_run(args,invoke=invoke)
        safe=json.loads((receipt/'pilot-verify-receipt.json').read_text())
        assert seen['expected_items']==180000 and seen['artifact_index_sha256']==hashlib.sha256(idxraw).hexdigest()
        assert safe['checks_passed']==12 and safe['restart_chains']==2 and safe['production_accepted'] is False
        assert not (receipt/'.verify-input.json').exists() and not (receipt/'.verify-output.json').exists()
        assert not any(word in json.dumps(safe).lower() for word in ('private','secret','evidence.tar.gz','result.json'))
        (receipt/'pilot-verify-receipt.json').unlink()
        for broken in (dict(result,observed_items=179999),dict(result,checks={**result['checks'],'container_restarts':'failed'}),dict(result,checks={**result['checks'],'unexpected':'passed'})):
            def bad_invoke(verifier,input_path,output_path,limit,bad=broken):
                output_path.write_bytes(pilot.canon(bad)+b'\n'); output_path.chmod(0o600); return 0
            try: pilot._verify_completed_run(args,invoke=bad_invoke); assert False, 'invalid verifier result wrote a success receipt'
            except pilot.ContractError: pass
            assert not (receipt/'pilot-verify-receipt.json').exists()

def test_cleanup_rejects_unknown_namespace_and_requires_four_labels_and_known_uid():
    import hashlib
    with tempfile.TemporaryDirectory(dir='/private/tmp') as t:
        root=pathlib.Path(t); os.chmod(root,0o700); d,_=fixture(str(root)); receipt=root/'receipts'; receipt.mkdir(mode=0o700); ownership=receipt/'kubernetes-ownership'; ownership.mkdir(mode=0o700)
        name='sift-pilot-'+d['run_id']; acq='a'*32; labels={'axiom.axiom.dev/acceptance-owner':'gcp-operator-acceptance','axiom.axiom.dev/acceptance-project':pilot.TARGET['project_id'],'axiom.axiom.dev/acceptance-run-id':d['run_id'],'axiom.axiom.dev/acceptance-acquisition-id':acq}
        live={'apiVersion':'v1','kind':'Namespace','metadata':{'name':name,'uid':'synthetic-namespace-uid','resourceVersion':'101','labels':dict(labels)}}
        own={'schema':'axiom.gcp.kubernetes-ownership.v1','resource_type':'namespace','api_version':'v1','kind':'Namespace','name':name,'project_id':pilot.TARGET['project_id'],'run_id':d['run_id'],'acceptance_acquisition_id':acq,'uid':'synthetic-namespace-uid','created_resource_version':'101'}
        manifest={'apiVersion':'v1','kind':'Namespace','metadata':{'name':name,'labels':labels}}; manifest_raw=pilot.canon(manifest)+b'\n'
        intent={'schema':'axiom.gcp.kubernetes-ownership-intent.v2','resource_type':'namespace','api_version':'v1','kind':'Namespace','name':name,'project_id':pilot.TARGET['project_id'],'run_id':d['run_id'],'acceptance_acquisition_id':acq,'manifest_sha256':hashlib.sha256(manifest_raw).hexdigest(),'request_deadline_unix':1791227389}
        auth={'namespace':{'name':name,'acquisition_id':acq}}
        assert pilot._validate_cleanup_namespace(d,auth,live,own,intent,manifest_raw)['uid']=='synthetic-namespace-uid'
        for change in ('uid','owner','project','run','acquisition','resource_version'):
            candidate=json.loads(json.dumps(live))
            if change=='uid': candidate['metadata']['uid']='replacement'
            elif change=='resource_version': candidate['metadata'].pop('resourceVersion')
            else:
                key={'owner':'axiom.axiom.dev/acceptance-owner','project':'axiom.axiom.dev/acceptance-project','run':'axiom.axiom.dev/acceptance-run-id','acquisition':'axiom.axiom.dev/acceptance-acquisition-id'}[change]
                candidate['metadata']['labels'][key]='wrong'
            try: pilot._validate_cleanup_namespace(d,auth,candidate,own,intent,manifest_raw); assert False, 'changed namespace ownership admitted: '+change
            except pilot.ContractError: pass
        try: pilot._validate_cleanup_namespace(d,auth,live,dict(own,uid='replacement'),intent,manifest_raw); assert False, 'replacement UID admitted'
        except pilot.ContractError: pass
        try: pilot._validate_cleanup_namespace(d,auth,live,None,intent,manifest_raw); assert False, 'missing ownership receipt admitted'
        except pilot.ContractError: pass
        try: pilot._validate_cleanup_namespace(d,auth,live,own,dict(intent,manifest_sha256='f'*64),manifest_raw); assert False, 'uncertain-create manifest mismatch admitted'
        except pilot.ContractError: pass

def test_cleanup_accepts_kubernetes_native_namespace_name_label():
    with tempfile.TemporaryDirectory(dir='/private/tmp') as t:
        d,_=fixture(t); name='sift-pilot-'+d['run_id']; acq='a'*32
        labels={'axiom.axiom.dev/acceptance-owner':'gcp-operator-acceptance','axiom.axiom.dev/acceptance-project':pilot.TARGET['project_id'],'axiom.axiom.dev/acceptance-run-id':d['run_id'],'axiom.axiom.dev/acceptance-acquisition-id':acq,'kubernetes.io/metadata.name':name}
        live={'apiVersion':'v1','kind':'Namespace','metadata':{'name':name,'uid':'synthetic-uid','resourceVersion':'101','labels':labels}}
        own={'schema':'axiom.gcp.kubernetes-ownership.v1','resource_type':'namespace','api_version':'v1','kind':'Namespace','name':name,'project_id':pilot.TARGET['project_id'],'run_id':d['run_id'],'acceptance_acquisition_id':acq,'uid':'synthetic-uid','created_resource_version':'101'}
        intent={'schema':'axiom.gcp.kubernetes-ownership-intent.v1','resource_type':'namespace','api_version':'v1','kind':'Namespace','name':name,'project_id':pilot.TARGET['project_id'],'run_id':d['run_id'],'acceptance_acquisition_id':acq}
        proof=pilot._validate_cleanup_namespace(d,{'namespace':{'name':name,'acquisition_id':acq}},live,own,intent,b'')
        assert proof['uid']=='synthetic-uid'

def test_cleanup_registry_rows_require_exact_tag_and_full_version_inventory():
    package='projects/axiom-502607/locations/asia-east1/repositories/courier/packages/sift-pilot-a605ae3-20261003'; image='asia-east1-docker.pkg.dev/axiom-502607/courier/sift-pilot-a605ae3-20261003'; tag='pilot-a605ae3-20261005'; digest='sha256:'+'d'*64
    tags=[{'tag':package+'/tags/'+tag,'image':image+'@'+digest,'version':package+'/versions/'+digest}]
    versions=[{'name':package+'/versions/'+digest,'createTime':'synthetic'}]
    assert pilot._validate_cleanup_registry_inventories(tags,versions,package=package,tag=tag,image=image,digest=digest)['version_present'] is True
    assert pilot._validate_cleanup_registry_inventories([],[],package=package,tag=tag,image=image,digest=digest,require_present=False)['version_present'] is False
    for bad_tags,bad_versions in ((tags+tags,versions),(tags,versions+versions),([dict(tags[0],version=package+'/versions/sha256:'+'e'*64)],versions),([dict(tags[0],tag=package+'/tags/wrong')],versions),([dict(tags[0],image='other.invalid/image')],versions),([],versions)):
        try: pilot._validate_cleanup_registry_inventories(bad_tags,bad_versions,package=package,tag=tag,image=image,digest=digest); assert False, 'ambiguous cleanup inventory accepted'
        except pilot.ContractError: pass

def test_cleanup_grace_keeps_original_deadline_and_stops_at_300_seconds():
    original=100_000_000_000
    assert pilot._cleanup_deadline(original,original-1)==original+300_000_000_000
    assert pilot._cleanup_deadline(original,original+299_000_000_000)==original+300_000_000_000
    try: pilot._cleanup_deadline(original,original+300_000_000_001); assert False, 'expired cleanup grace extended'
    except pilot.ContractError: pass

def _run_cleanup_main_synthetic(race_at=None):
    import hashlib, subprocess, time
    with tempfile.TemporaryDirectory(dir='/private/tmp') as t:
        root=pathlib.Path(t); os.chmod(root,0o700); d,_=fixture(str(root)); d['image']['repository']='asia-east1-docker.pkg.dev/axiom-502607/courier/sift-pilot-a605ae3-20261003'; desc=root/'descriptor.json'; write_descriptor(desc,d)
        rec=root/'receipts'; art=root/'artifacts'; rec.mkdir(mode=0o700); art.mkdir(mode=0o700); ownroot=rec/'kubernetes-ownership'; ownroot.mkdir(mode=0o700)
        ds=pilot.sha_file(desc); name='sift-pilot-'+d['run_id']; acq='a'*32; labels={'axiom.axiom.dev/acceptance-owner':'gcp-operator-acceptance','axiom.axiom.dev/acceptance-project':pilot.TARGET['project_id'],'axiom.axiom.dev/acceptance-run-id':d['run_id'],'axiom.axiom.dev/acceptance-acquisition-id':acq}
        labels['kubernetes.io/metadata.name']=name
        render=stdio_v2_render(); render['descriptor_sha256']=ds; pod=render['resources'][0]['spec']; pod.pop('initContainers'); pod.pop('volumes'); [container.pop('volumeMounts',None) for container in pod['containers']]
        render_raw=pilot.canon(render)+b'\n'; (rec/'render-output.json').write_bytes(render_raw); (rec/'render-output.json').chmod(0o600); (rec/'descriptor.sha256').write_text(ds+'\n'); (rec/'render.sha256').write_text(pilot.sha_bytes(pilot.canon(render))+'\n')
        auth={'schema':'faberline.aw.sift-pilot.controller-runtime-authorization.v1','descriptor_sha256':ds,'render_sha256':pilot.sha_bytes(pilot.canon(render)),'request_sha256':pilot.REQ,'source_commit':pilot.SRC,'run_id':d['run_id'],'target':pilot.TARGET,'image':{k:d['image'][k] for k in ('repository','digest','unique_tag','source_image_index_sha256','amd64_manifest_sha256','gnu_binary_sha256')},'auxiliary_image':d['auxiliary_images'][0],'namespace':{'name':name,'acquisition_id':acq},'permitted_actions':['run','verify','cleanup'],'limits':{'cost_cap_usd':10,'max_cloud_seconds':5400},'node':{'name':'qa-node','uid':'synthetic-node-uid'}}
        auth_raw=pilot.canon(auth)+b'\n'; (rec/'controller-runtime-authorization.json').write_bytes(auth_raw); (rec/'controller-runtime-authorization.json').chmod(0o600)
        started=time.monotonic_ns(); deadline=started+5_400_000_000_000; deadline_raw=pilot.canon({'schema':'faberline.aw.sift-pilot.deadline.v1','descriptor_sha256':ds,'authorization_sha256':hashlib.sha256(auth_raw).hexdigest(),'started_monotonic_ns':started,'deadline_monotonic_ns':deadline})+b'\n'; (rec/'pilot-deadline.json').write_bytes(deadline_raw); (rec/'pilot-deadline.json').chmod(0o600)
        digest=d['image']['digest']; repo=d['image']['repository']; package=pilot._cleanup_package(d)
        # No successful run/verify receipt or artifact proof is needed for
        # cleanup after failure. Authority and the exact owned UID remain.
        live={'apiVersion':'v1','kind':'Namespace','metadata':{'name':name,'uid':'synthetic-namespace-uid','resourceVersion':'101','labels':labels}}; (root/'namespace.json').write_text(json.dumps(live))
        own={'schema':'axiom.gcp.kubernetes-ownership.v1','resource_type':'namespace','api_version':'v1','kind':'Namespace','name':name,'project_id':pilot.TARGET['project_id'],'run_id':d['run_id'],'acceptance_acquisition_id':acq,'uid':'synthetic-namespace-uid','created_resource_version':'101'}
        intent={'schema':'axiom.gcp.kubernetes-ownership-intent.v1','resource_type':'namespace','api_version':'v1','kind':'Namespace','name':name,'project_id':pilot.TARGET['project_id'],'run_id':d['run_id'],'acceptance_acquisition_id':acq}
        for filename,obj in ((f'namespace-{name}.json',own),(f'namespace-{name}.intent.json',intent)):
            p=ownroot/filename; p.write_bytes(pilot.canon(obj)+b'\n'); p.chmod(0o600)
        state=root/'state.json'; state.write_text(json.dumps({'namespace':live,'namespace_name':name,'tag_present':True,'version_present':True})); fakebin=root/'bin'; fakebin.mkdir(mode=0o700); log=root/'fake-calls.jsonl'
        fake=r'''#!/usr/bin/env python3
import json,os,pathlib,sys
a=sys.argv[1:]; p=pathlib.Path(os.environ['SIFT_CLEANUP_STATE']); s=json.loads(p.read_text()); log=pathlib.Path(os.environ['SIFT_CLEANUP_LOG'])
def emit(x): sys.stdout.write(json.dumps(x,separators=(',',':'))+'\n')
with log.open('a') as f:f.write(json.dumps(a,separators=(',',':'))+'\n')
if a[:2]==['get','namespace']:
 if s.get('namespace'): emit(s['namespace']); raise SystemExit(0)
 print('Error from server (NotFound): namespaces '+str(s.get('namespace_name','sift-pilot absent'))+' not found',file=sys.stderr); raise SystemExit(1)
if a and a[0]=='delete' and a[1].startswith('--raw='):
 request=json.load(sys.stdin); actual=s['namespace']['metadata']; pre=request['preconditions']
 if pre!={'uid':actual['uid'],'resourceVersion':actual['resourceVersion']}: raise SystemExit(4)
 s['namespace']=None; p.write_text(json.dumps(s)); raise SystemExit(0)
if a and a[0]=='wait' and a[1]=='--for=delete': raise SystemExit(0)
print('unlisted kubectl cleanup test argv',file=sys.stderr); raise SystemExit(97)
'''
        exe=fakebin/'kubectl'; exe.write_text(fake); exe.chmod(0o700); previous={k:os.environ.get(k) for k in ('PATH','SIFT_CLEANUP_STATE','SIFT_CLEANUP_LOG')}; os.environ['PATH']=str(fakebin)+os.pathsep+os.environ.get('PATH',''); os.environ['SIFT_CLEANUP_STATE']=str(state); os.environ['SIFT_CLEANUP_LOG']=str(log)
        class Provider:
            def __init__(self): self.calls=[]; self.namespace_absent_seen=False
            def call(self,argv,*,deadline_monotonic_ns,input_bytes=None,capture_output=True,stdout_limit=None):
                argv=tuple(argv); self.calls.append(argv)
                if argv[0]=='/bin/bash':
                    env=os.environ.copy(); proc=subprocess.Popen(argv,stdin=subprocess.PIPE if input_bytes is not None else subprocess.DEVNULL,stdout=subprocess.PIPE,stderr=subprocess.PIPE,env=env,start_new_session=True)
                    out,err=proc.communicate(input=input_bytes,timeout=max(.1,(deadline_monotonic_ns-time.monotonic_ns())/1e9)); return pilot.CommandResult(proc.returncode,out,err)
                if argv[0]=='kubectl':
                    current=json.loads(state.read_text())
                    if current.get('namespace'): return pilot.CommandResult(0,pilot.canon(current['namespace'])+b'\n',b'')
                    self.namespace_absent_seen=True
                    return pilot.CommandResult(1,b'',('Error from server (NotFound): namespaces '+name+' not found').encode())
                if argv[0]=='gcloud' and argv[1:4]==('artifacts','docker','images') and argv[4]=='describe': return pilot.CommandResult(0,pilot.canon({'image_summary':{'digest':digest,'fully_qualified_digest':repo+'@'+digest}}),b'')
                if argv[0]=='gcloud' and argv[1:4]==('artifacts','docker','tags') and argv[4]=='list':
                    s=json.loads(state.read_text()); rows=[{'tag':package+'/tags/'+d['image']['unique_tag'],'image':repo,'version':package+'/versions/'+digest}] if s['tag_present'] else []
                    if race_at=='before_tag' and self.namespace_absent_seen and s['tag_present']:
                        rows=[{'tag':package+'/tags/'+d['image']['unique_tag'],'image':repo,'version':package+'/versions/sha256:'+'e'*64}]
                    if race_at=='before_index' and not s['tag_present']:
                        rows=[{'tag':package+'/tags/concurrent-shared-tag','image':repo,'version':package+'/versions/'+digest}]
                    return pilot.CommandResult(0,pilot.canon(rows),b'')
                if argv[0]=='gcloud' and argv[1:3]==('artifacts','versions') and argv[3]=='list':
                    s=json.loads(state.read_text()); rows=[{'name':package+'/versions/'+digest}] if s['version_present'] else []; return pilot.CommandResult(0,pilot.canon(rows),b'')
                if argv[0]=='gcloud' and argv[1:4]==('artifacts','docker','tags') and argv[4]=='delete':
                    s=json.loads(state.read_text()); s['tag_present']=False; state.write_text(json.dumps(s)); return pilot.CommandResult(0,b'',b'')
                if argv[0]=='gcloud' and argv[1:4]==('artifacts','docker','images') and argv[4]=='delete':
                    s=json.loads(state.read_text()); s['version_present']=False; state.write_text(json.dumps(s)); return pilot.CommandResult(0,b'',b'')
                raise AssertionError('unlisted provider argv: '+repr(argv))
        provider=Provider(); args=type('Args',(),{'descriptor':str(desc),'receipt_dir':str(rec),'artifact_dir':str(art)})()
        try:
            original_stat=(rec/'pilot-deadline.json').stat(); before=(rec/'pilot-deadline.json').read_bytes()
            if race_at:
                try: pilot._cleanup_completed_run(args,provider=provider,clock_ns=time.monotonic_ns)
                except pilot.ContractError: pass
                else: raise AssertionError('cleanup accepted registry race at '+race_at)
                tag_deletes=[x for x in provider.calls if x[:5]==('gcloud','artifacts','docker','tags','delete')]
                index_deletes=[x for x in provider.calls if x[:5]==('gcloud','artifacts','docker','images','delete')]
                if race_at=='before_tag': assert not tag_deletes and not index_deletes
                else: assert len(tag_deletes)==1 and not index_deletes
                return
            result=pilot._cleanup_completed_run(args,provider=provider,clock_ns=time.monotonic_ns)
            assert result['namespace_absent'] and result['main_tag_absent'] and result['main_index_absent']
            assert (rec/'pilot-deadline.json').read_bytes()==before and (rec/'pilot-deadline.json').stat().st_ino==original_stat.st_ino
            assert ('gcloud','artifacts','docker','tags','delete',repo+':'+d['image']['unique_tag'],'--project=axiom-502607','--quiet') in provider.calls
            assert ('gcloud','artifacts','docker','images','delete',repo+'@'+digest,'--project=axiom-502607','--quiet') in provider.calls
            receipt=json.loads((rec/'pilot-cleanup-receipt.json').read_text()); assert receipt['namespace_uid']=='synthetic-namespace-uid' and receipt['other_tag_rows_retained']==0
            assert not (rec/'pilot-cleanup-status.json').exists()
            assert all('secret' not in k.lower() and 'private' not in k.lower() for k in receipt)
        finally:
            for k,v in previous.items():
                if v is None: os.environ.pop(k,None)
                else: os.environ[k]=v

def test_cleanup_main_deletes_only_owned_namespace_and_approved_registry_tag_index():
    _run_cleanup_main_synthetic()

def test_cleanup_rechecks_registry_after_namespace_wait_before_tag_delete():
    _run_cleanup_main_synthetic('before_tag')

def test_cleanup_rechecks_shared_digest_between_tag_and_index_delete():
    _run_cleanup_main_synthetic('before_index')

if __name__=='__main__':
    for n,v in list(globals().items()):
        if n.startswith('test_'): v()
    print('sift pilot contract: ok')
