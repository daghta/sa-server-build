"""Generate a simple LithTech LTA model (a gun made of boxes) with no art tools.

Emits the ASCII .lta format that Model_Packer / ModelEdit read:
  ( lt-model-0
      ( shapes ( shape "name" ( geometry ( mesh "name" ( vertex ... ) ( normals ... )
                 ( uvs ... ) ( tex-fs ... ) ( tri-fs ... ) ) ( material ( name "x.dtx" ) ) ) )
               ( create-lod-group "main" ( min-max-offset 0 0 ) ( lod-dists ( 0 ) ) ( shapes ( ... ) ) ) )
      ( hierarchy "hier" ( children ( ( transform "root" ( matrix (...) ) ( children ( ( shape "x" ) ) ) ) ) ) )
  )
"""
import sys


def box(cx, cy, cz, sx, sy, sz):
    """Axis-aligned box centred at (cx,cy,cz) with half-extents (sx,sy,sz).
    Returns (verts, normals, tris) with 4 unique verts and 2 tris per face."""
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


def shape(name, verts, normals, tris, dtx):
    v = "".join("( %.6f %.6f %.6f ) " % p for p in verts)
    n = "".join("( %.6f %.6f %.6f ) " % p for p in normals)
    uv = ""
    for i in range(len(tris)):
        uv += "( ( 0.000000 0.000000 ) ( 1.000000 0.000000 ) ( 1.000000 1.000000 ) ) "
    texfs = "".join("%d " % i for i in range(len(tris) * 3))
    trifs = "".join("%d %d %d " % t for t in tris)
    return f"""        ( shape "{name}"
            ( geometry
                ( mesh "{name}"
                    ( vertex ( {v}) )
                    ( normals ( {n}) )
                    ( uvs ( {uv}) )
                    ( tex-fs ( {texfs}) )
                    ( tri-fs ( {trifs}) )
                )
                ( material ( name "{dtx}" ) )
            )
        )
"""


def main(out):
    parts = []
    # receiver, barrel, magazine, grip, stock  (a rough SMG silhouette, 1 unit = 1 inch)
    parts.append(("smg_body", box(0, 0, 0, 1.6, 1.1, 6.0), "smg_body.dtx"))
    parts.append(("smg_barrel", box(0, 0.3, -8.0, 0.35, 0.35, 2.2), "smg_body.dtx"))
    parts.append(("smg_mag", box(0, -2.2, 1.0, 0.7, 1.4, 1.1), "smg_body.dtx"))
    parts.append(("smg_grip", box(0, -1.9, 4.2, 0.6, 1.6, 1.0), "smg_body.dtx"))
    parts.append(("smg_stock", box(0, -0.1, 7.4, 0.5, 0.9, 1.6), "smg_body.dtx"))

    shapes_xml = ""
    names = []
    for nm, (v, n, t), dtx in parts:
        shapes_xml += shape(nm, v, n, t, dtx)
        names.append(nm)

    shape_list = " ".join('"%s"' % n for n in names)

    nodes = ""
    for nm in names:
        nodes += f"""            ( transform "{nm}"
                ( matrix ( ( 1.000000 0.000000 0.000000 0.000000 )
                            ( 0.000000 1.000000 0.000000 0.000000 )
                            ( 0.000000 0.000000 1.000000 0.000000 )
                            ( 0.000000 0.000000 0.000000 1.000000 ) ) )
                ( children ( ( shape "{nm}" ) ) )
            )
"""

    doc = f"""( lt-model-0
    ( header ( versioncode 2 ) )
    ( shapes
{shapes_xml}        ( create-lod-group "main"
            ( min-max-offset 0 0 )
            ( lod-dists ( 0.000000 ) )
            ( shapes ( {shape_list} ) )
        )
    )
    ( hierarchy "hier"
        ( children (
{nodes}        ) )
    )
)
"""
    open(out, "w", newline="\r\n").write(doc)
    print("wrote %s (%d bytes)" % (out, len(doc)))


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else "smg_test.lta")
