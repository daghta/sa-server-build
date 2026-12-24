"""Generate LithTech .lta model files (ASCII) from pure code, no art tools.

The layout mirrors exactly what shared/model/ltaSave.cpp writes, so the
Model_Packer reader in shared/model/ltaScene.cpp accepts it:

  ( lt-model-0
      ( on-load-cmds
          ( lod-groups
              ( ( create-lod-group "piece"
                    ( lod-dists ( 0.0 ) )
                    ( shapes ( "piece" ) ) ) ... ) )
          ( set-node-flags ( ( "node" flags ) ... ) )
          ( set-global-radius R ) )
      ( hierarchy "hier" ( children ( ( transform ... ) ... ) ) )
      ( shape "piece"
          ( geometry
              ( mesh "piece"
                  ( vertex ( (x y z) ... ) )
                  ( normals ( (x y z) ... ) )
                  ( uvs ( (u v) ... ) )
                  ( tex-fs ( i ... ) )
                  ( tri-fs ( a b c ... ) ) ) )
          ( texture-indices ( 0 ) )
          ( renderstyle-index 0 )
          ( render-priority 0 ) ) ... )
"""
import sys

IDENT = """( matrix ( ( 1.000000 0.000000 0.000000 0.000000 )
                            ( 0.000000 1.000000 0.000000 0.000000 )
                            ( 0.000000 0.000000 1.000000 0.000000 )
                            ( 0.000000 0.000000 0.000000 1.000000 ) ) )"""


def box(cx, cy, cz, sx, sy, sz):
    """Axis-aligned box centred at (cx,cy,cz) with half-extents (sx,sy,sz)."""
    hx, hy, hz = sx, sy, sz
    faces = [
        ((0, 0, 1), [(-hx, -hy, hz), (hx, -hy, hz), (hx, hy, hz), (-hx, hy, hz)]),
        ((0, 0, -1), [(hx, -hy, -hz), (-hx, -hy, -hz), (-hx, hy, -hz), (hx, hy, -hz)]),
        ((0, 1, 0), [(-hx, hy, hz), (hx, hy, hz), (hx, hy, -hz), (-hx, hy, -hz)]),
        ((0, -1, 0), [(-hx, -hy, -hz), (hx, -hy, -hz), (hx, -hy, hz), (-hx, -hy, hz)]),
        ((1, 0, 0), [(hx, -hy, hz), (hx, -hy, -hz), (hx, hy, -hz), (hx, hy, hz)]),
        ((-1, 0, 0), [(-hx, -hy, -hz), (-hx, -hy, hz), (-hx, hy, hz), (-hx, hy, -hz)]),
    ]
    verts, normals, tris = [], [], []
    for n, quad in faces:
        base = len(verts)
        for v in quad:
            verts.append((cx + v[0], cy + v[1], cz + v[2]))
            normals.append(n)
        tris.append((base, base + 1, base + 2))
        tris.append((base, base + 2, base + 3))
    return verts, normals, tris


def _shape_node(name, verts, normals, tris, indent="    "):
    v = " ".join("( %.6f %.6f %.6f )" % p for p in verts)
    n = " ".join("( %.6f %.6f %.6f )" % p for p in normals)
    uv = " ".join(
        "( ( 0.000000 0.000000 ) ( 1.000000 0.000000 ) ( 1.000000 1.000000 ) )"
        for _ in tris
    )
    texfs = " ".join(str(i) for i in range(len(tris) * 3))
    trifs = " ".join("%d %d %d" % t for t in tris)
    return (
        f'{indent}( shape "{name}"\n'
        f'{indent}    ( geometry\n'
        f'{indent}        ( mesh "{name}"\n'
        f'{indent}            ( vertex ( {v} ) )\n'
        f'{indent}            ( normals ( {n} ) )\n'
        f'{indent}            ( uvs ( {uv} ) )\n'
        f'{indent}            ( tex-fs ( {texfs} ) )\n'
        f'{indent}            ( tri-fs ( {trifs} ) )\n'
        f'{indent}        )\n'
        f'{indent}    )\n'
        f'{indent}    ( texture-indices ( 0 ) )\n'
        f'{indent}    ( renderstyle-index 0 )\n'
        f'{indent}    ( render-priority 0 )\n'
        f'{indent})\n'
    )


def build(parts, radius=50.0):
    """parts: list of (name, (verts,normals,tris)) -> lta document string."""
    names = [p[0] for p in parts]
    shapes = "".join(_shape_node(nm, v, n, t) for nm, (v, n, t) in parts)

    defs = ""
    for nm, (v, n, tr) in parts:
        ws = " ".join("( 0 1.000000 )" for _ in v)
        defs += (
            f'        ( add-deformer\n'
            f'            ( skel-deformer\n'
            f'                ( target "{nm}" )\n'
            f'                ( influences ( "{nm}" ) )\n'
            f'                ( weightsets ( {ws} ) )\n'
            f'            )\n'
            f'        )\n'
        )

    lod = "".join(
        f'            ( create-lod-group "{nm}"\n'
        f"                ( lod-dists ( 0.000000 ) )\n"
        f'                ( shapes ( "{nm}" ) )\n'
        f"            )\n"
        for nm in names
    )
    flags = "".join(f'            ( "{nm}" 0 )\n' for nm in names)
    nodes = "".join(
        f'            ( transform "{nm}"\n'
        f"                {IDENT}\n"
        f"            )\n"
        for nm in names
    )

    return (
        "( lt-model-0\n"
        "    ( on-load-cmds\n"
        f"{defs}"
        "        ( lod-groups\n"
        "            (\n"
        f"{lod}"
        "            )\n"
        "        )\n"
        "        ( set-node-flags\n"
        "            (\n"
        f"{flags}"
        "            )\n"
        "        )\n"
        f"        ( set-global-radius {radius:.6f} )\n"
        "    )\n"
        "    ( tools-info\n"
        "        (\n"
        "            ( texture-bindings ( ( 0 \"smg_body.dtx\" ) ) )\n"
        "            ( compile-options ( ( compression-type 2 ) ( exclude-geom 0 ) ) )\n"
        "        )\n"
        "    )\n"
        '    ( hierarchy "hier"\n'
        "        ( children (\n"
        f"{nodes}"
        "        ) )\n"
        "    )\n"
        f"{shapes}"
        ")\n"
    )


def gun_parts():
    """A rough SMG silhouette from five boxes (1 unit = 1 inch)."""
    return [
        ("smg_body", box(0, 0, 0, 1.6, 1.1, 6.0)),
        ("smg_barrel", box(0, 0.3, -8.0, 0.35, 0.35, 2.2)),
        ("smg_mag", box(0, -2.2, 1.0, 0.7, 1.4, 1.1)),
        ("smg_grip", box(0, -1.9, 4.2, 0.6, 1.6, 1.0)),
        ("smg_stock", box(0, -0.1, 7.4, 0.5, 0.9, 1.6)),
    ]


def tri_parts():
    """The smallest possible model: one triangle, one node."""
    verts = [(0.0, 0.0, 0.0), (10.0, 0.0, 0.0), (0.0, 10.0, 0.0)]
    normals = [(0.0, 0.0, 1.0)] * 3
    tris = [(0, 1, 2)]
    return [("tri", (verts, normals, tris))]


def write(doc, out):
    with open(out, "w", newline="\r\n") as f:
        f.write(doc)
    return len(doc)


def main(out, minimal=False):
    doc = build(tri_parts() if minimal else gun_parts())
    n = write(doc, out)
    print("wrote %s (%d bytes)" % (out, n))
    return n


if __name__ == "__main__":
    args = sys.argv[1:]
    main(args[0] if args else "smg_test.lta", minimal="--minimal" in args)
