"""Compile the pinned Flowseal data into a closed set of managed nfqws2 profiles."""
from pathlib import Path
import json,re

root=Path(__file__).resolve().parent
data=json.loads((root/'vendor/flowseal.json').read_text())
profiles=data['profiles']

def service_fragment():
    if list(profiles)!=[f'f{i:02}' for i in range(1,21)]:
        raise ValueError('Flowseal IDs are stable configuration keys')
    if not all(re.fullmatch(r'[a-z0-9.-]+',x) for x in data['youtube']):
        raise ValueError('Invalid YouTube domain')
    cases=[]
    for key,p in profiles.items():
        lines=['    '+key+')']
        for field in ('base','web','quic','youtube','video','media','voice'):
            value=p[field]
            if not re.fullmatch(r'[A-Za-z0-9_.,=:+/@ -]*',value):
                raise ValueError(f'Unexpected character in {key}/{field}')
            for word in value.split():
                if field=='base':
                    if word not in ('--ipcache-hostname=1','--ipcache-lifetime=86400',
                                    '--blob=zero4:0x00000000','--blob=zero4:0x0F',
                                    '--lua-init=@/opt/share/zapretui/lua/quic-upgrade.lua'):
                        raise ValueError(word)
                elif not word.startswith(('--lua-desync=','--payload=')):
                    raise ValueError(word)
            lines.append(f"      fs_{field}='{value}'")
        cases.append('\n'.join(lines+['      ;;']))
    template=(root/'src/flowseal.sh').read_text()
    license=(root/'vendor/LICENSE-Flowseal.txt').read_text()
    return ('\n'.join('# '+line if line else '#' for line in license.splitlines())+'\n'+
            template.replace('# PROFILE_CASES','\n'.join(cases)).replace('@YOUTUBE@',','.join(data['youtube'])))
