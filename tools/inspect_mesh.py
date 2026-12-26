"""Inspect indexed triangles and material bindings of the public kit."""
import json, struct
from pathlib import Path


def read(blob, verify):
    size = struct.unpack_from('<I', blob, 12)[0]
    src = json.loads(blob[20:20+size])
    result = {}
    for node in src['nodes']:
        if 'mesh' not in node:
            continue
        name = node['name']
        tris = 0
        for p in src['meshes'][node['mesh']]['primitives']:
            tris += src['accessors'][p['indices']]['count']//3
            if verify:
                assert {'COLOR_0','NORMAL','TANGENT','TEXCOORD_0'} <= p['attributes'].keys(), name
                mat = src['materials'][p['material']]
                assert 'normalTexture' in mat and {'baseColorTexture','metallicRoughnessTexture'} <= mat['pbrMetallicRoughness'].keys(),name
        result[name] = tris
    return result



if __name__ == '__main__':
    path = Path(__file__).resolve().parents[1] / 'game/models/sy_environment.glb'
    meshes = read(path.read_bytes(), True)
    for name, triangles in meshes.items():
        print(f'{name:24s} {triangles:>9,}')
    print(f'{len(meshes)} meshes, {sum(meshes.values()):,} triangles')
