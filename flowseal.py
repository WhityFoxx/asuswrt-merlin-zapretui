from pathlib import Path
import json,re
root=Path(__file__).parent
data=json.loads((root/'vendor/flowseal.json').read_text())
profiles=data['profiles']
def service_fragment():
    assert list(profiles)==['f%02d'%i for i in range(1,23)]
    assert all(re.fullmatch('[a-z0-9.-]+',x) for x in data['youtube'])
    cases=[]
    for key,p in profiles.items():
        fields=[]
        for k in ('web','youtube','media','voice','quic','game_tcp','game_udp'):
            v=p[k]
            assert re.fullmatch(r'[A-Za-z0-9._,=/@+! -]*',v)
            fields.append(k+"='"+v+"'")
        cases.append("    "+key+") "+'; '.join(fields)+';;')
    return (root/'src/flowseal.sh').read_text().replace('# PROFILE_CASES','\n'.join(cases)).replace('@YOUTUBE@',','.join(data['youtube']))
