"""Build the offline nfqws catalog, never extract or run upstream code."""
from pathlib import Path
import hashlib, io, re, tarfile
from functools import lru_cache

REV='2c22408bf551d648cad456c14499ca7a508e8952'
SHA='37cc894226be084796de1a7b67ecaf4c550a5c05d915eb8778cb871fd4a20096'
TAG=re.compile(r'[a-z0-9][a-z0-9_!-]{0,62}')
LABEL=re.compile(r'[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?')

def sources():
    raw=(Path(__file__).parent/'vendor/domain-list-community.tar.gz').read_bytes()
    if hashlib.sha256(raw).hexdigest()!=SHA:
        raise ValueError('Unexpected domain-list-community archive')
    prefix='domain-list-community-'+REV+'/'
    with tarfile.open(fileobj=io.BytesIO(raw)) as archive:
        files={m.name[len(prefix+'data/'):]:archive.extractfile(m).read().decode('utf-8-sig')
               for m in archive if m.isfile() and m.name.startswith(prefix+'data/')}
        return files,archive.extractfile(prefix+'LICENSE').read()

def compile_lists(files):
    visiting=set()
    @lru_cache(None)
    def expand(tag):
        if tag in visiting or tag not in files or not TAG.fullmatch(tag):
            raise ValueError('Cycle, missing or invalid geosite: '+tag)
        visiting.add(tag)
        entries=set()
        for raw in files[tag].splitlines():
            fields=raw.partition('#')[0].lower().split()
            if not fields: continue
            rule,*attrs=fields
            if any(not a.startswith('@') for a in attrs):raise ValueError(raw)
            kind,sep,value=rule.partition(':')
            if not sep:kind,value='domain',kind
            if kind=='include':
                yes={a for a in attrs if not a.startswith('@-')}
                no={'@'+a[2:] for a in attrs if a.startswith('@-')}
                entries.update(r for r in expand(value) if yes<=r[2] and not no&r[2])
            else:
                entries.add((kind,value,frozenset(attrs)))
        visiting.remove(tag)
        return entries
    result={}
    for tag in sorted(files):
        hosts=set()
        skipped=set()
        for kind,name,_ in expand(tag):
            name=name.removesuffix('.')
            if (kind not in ('domain','full') or '.' not in name or len(name)>253
                or name.replace('.','').isdigit() or not all(map(LABEL.fullmatch,name.split('.')))):
                skipped.add((kind,name))
                continue
            hosts.add(('^' if kind=='full' else '')+name)
        # When both forms exist, nfqws only needs the broader suffix rule.
        hosts={h for h in hosts if not h.startswith('^') or h[1:] not in hosts}
        result[tag]={'hosts':sorted(hosts),'skip':len(skipped)}
    return result

def catalog():
    files,license_data=sources()
    groups=compile_lists(files)
    lines=[]
    for tag,group in groups.items():
        lines.append('@%s %d %d'%(tag,len(group['hosts']),group['skip']))
        lines.extend(group['hosts'])
    lines.append('@end-of-catalog.')
    return groups,{'runtime/geosite.txt':('\n'.join(lines)+'\n').encode('ascii'),
                   'runtime/LICENSE-v2fly.txt':license_data}
