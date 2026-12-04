"""Thrissur/Punkunnam–Guruvayur: a single-line branch on its own axis (slot 4).

The mapped track decides (1 October 2026 OSM extract, .local/rest/rails.json):
the branch leaves the WEST track of the main line (the game's Up line, lateral
0 in the continuation's frame) 642 m north of Punkunnam's station node, with a
trailing crossover to the east (Down) track just south of the turnout. It does
not run beside the main line: it curves west at once (R about 430 m) and is
single, with no crossing loop, to the Guruvayur terminus 20.0 km on (Amala
Nagar is the only halt). Guruvayur has an island platform between the running
line and a second road 13 m north-east of it, and a run-round road 5.4 m
south-west; the line ends at a buffer 0.6 km beyond the station node.

In the game Punkunnam is a through halt (no crossovers). The junction becomes
Punkunnam's north throat: with `guruvayur_line` on, Punkunnam is built as a
block station (crossovers at both ends, roads unchanged; `station_changes`),
and the branch leaves its Up line just outside the crossovers, as the Kottayam
line leaves Ernakulam. That puts the junction point 221 m north of the mapped
turnout; a reconstructed link joins the mapped branch.

Outputs:
  data/routes/kerala_coast/lines/guruvayur.json   railway-defining data
  data/routes/kerala_guruvayur/{elevation,tiles}  scenery only
Steps: plan, terrain, features (heavy: hold C:\\w\\locks\\heavy), tiles.
"""
from __future__ import annotations
import argparse, json, math, sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import branch_common as bc
from branch_common import ROOT, COAST, SPACING, kr
import numpy as np
from scipy.ndimage import gaussian_filter1d
from scipy.spatial import cKDTree
from shapely.geometry import LineString, Point, box
from shapely.prepared import prep

LINE = COAST/'lines/guruvayur.json'
SCENERY = ROOT/'data/routes/kerala_guruvayur'
WORK = ROOT/'.local/guruvayur'
SLOT = 4
BASE = 400000.0*SLOT
LINE_SPEED = 90.0   # Wikipedia, Guruvayur–Thrissur spur line (C:\w\shared\research\stations.md)
STEM = 60.0
YARD_HALF = 520.0   # a two-road station: 520 + no ladder (kerala_coast.gd)
BUFFER_APPROACH = 300.0  # end approach from the last road end to the buffer, as at the coast's ends
# code: (register name, official km from Thrissur, platform faces, halt)
STATIONS = {'AMLR': ('Amala Nagar', None, 1, True), 'GUV': ('Guruvayur', 22.63, 3, False)}
HINDI = {'AMLR': 'अमला नगर', 'GUV': 'गुरुवायूर'}   # drafts (stations.md: no nameboard photo checked)
CLASS = {'AMLR': 'halt', 'GUV': 'roadside'}


def plan():
    data = bc.load(bc.RAILS)
    graph, points, segments = bc.rail_graph(data)
    coast, route, north = bc.coast_axis()
    pnq_s = next(s['s'] for s in north['stations'] if s['code'] == 'PNQ')
    coast = coast.local(pnq_s-6000, pnq_s+6000)
    st = {s['tags'].get('ref'): s for s in data['stations'] if s['tags'].get('station') != 'subway'}
    # The turnout: a node shared by a running (no service) branch way and a main-line way, nearest Punkunnam.
    usage = {}
    for w in data['ways']:
        if w['tags'].get('railway') != 'rail' or w['tags'].get('service'): continue
        for n in w['nodes']: usage.setdefault(n, set()).add(w['tags'].get('usage', ''))
    shared = [n for n, u in usage.items() if {'branch', 'main'} <= u]
    pnq = np.array(st['PNQ']['point'])
    turnout = min(shared, key=lambda n: math.dist(points[n], pnq))
    assert math.dist(points[turnout], pnq) < 1500, 'no branch turnout near Punkunnam'
    # The buffer: a dead end of the running branch nearest Guruvayur.
    degree = {}
    for w in data['ways']:
        if w['tags'].get('railway') != 'rail': continue
        for n in (w['nodes'][0], w['nodes'][-1]): degree[n] = degree.get(n, 0) + 1
        for n in w['nodes'][1:-1]: degree[n] = degree.get(n, 0) + 2
    guv = np.array(st['GUV']['point'])
    ends = [n for n, u in usage.items() if 'branch' in u and degree.get(n, 0) == 1]
    buffer_node = min(ends, key=lambda n: math.dist(points[n], guv))
    path = bc.shortest(graph, turnout, buffer_node)
    raw = np.array([points[n] for n in path])
    real = bc.resample(raw)
    rcum = np.r_[0, np.cumsum(np.linalg.norm(np.diff(real, axis=0), axis=1))]
    mapped = LineString(real)
    t_s, t_lat = coast.frame(points[turnout])
    print(f'mapped turnout: coast {t_s:.1f} lateral {t_lat:+.1f}; mapped branch {rcum[-1]:.0f} m', flush=True)
    for d in (100, 200, 300, 500, 800):
        print(f'  mapped branch {d} m out: lateral {coast.frame(mapped.interpolate(d).coords[0])[1]:+.1f} m from the main line', flush=True)
    # Game junction: Punkunnam as a block station, its north (L) throat, Up lane.
    span = bc.ladder_span(-SPACING, 0.0)
    fan = pnq_s - YARD_HALF
    outer_u = fan - (45.0 + span)          # Up is the "other" lane at an L end
    joint = outer_u - STEM
    point_s = joint - 138.0
    lateral = 0.0 + 2*SPACING              # outside the Up line (west)
    junction = dict(end='start', station='PNQ', throat='L', lane='U', stem=STEM, other_s=round(point_s, 3),
        other_lateral=round(lateral, 3), heading=-1, tag='G', single=True)
    print(f'game junction point: coast {point_s:.1f} (mapped turnout {t_s:.1f}: moved {t_s-point_s:.0f} m north), lateral {lateral:+.1f}', flush=True)
    # Turnout straight (115 m, as the Kottayam line's), then a link to the mapped branch.
    start = [coast.point(s, lateral).tolist() for s in np.arange(point_s, point_s-115.1, -5.0)]
    heading0 = list((np.array(start[-1])-np.array(start[-2]))/np.linalg.norm(np.array(start[-1])-np.array(start[-2])))
    best = None
    for join in range(300, 2000, 25):
        a = int(join/5)
        for scale in (.5, .6, .7, .85, 1.0, 1.2):
            link = bc.hermite(start[-1], heading0,
                real[a].tolist(), list((real[a+1]-real[a])/np.linalg.norm(real[a+1]-real[a])), max(4, int(math.dist(start[-1], real[a])/4)), scale)
            # Clear of the main line: west of the Up line by at least 8 m while beside it.
            lats = [coast.frame(p) for p in link]
            if any(abs(l) < 8.0 or l < 0 for s, l in lats if s > point_s-1500): continue
            shape = start[-4:] + link + real[a:a+30].tolist()
            r = float(np.min(bc.radii(shape)))
            off = max(mapped.distance(Point(p)) for p in link)
            score = (r >= 420.0, -off, min(r, 600.0), -join)
            if best is None or score > best[0]: best = (score, link, a, join, scale, r, off)
    assert best, 'no link to the mapped branch'
    _, link, a, join, scale, r_link, off = best
    print(f'link joins the mapped branch {join} m from the turnout; tightest {r_link:.0f} m; up to {off:.0f} m from the mapped track', flush=True)
    plan_pts = np.array(start + link + real[a:].tolist())
    # Beyond the mapped buffer: 20 m straight so the end samples are well formed.
    d_end = (real[-1]-real[-2])/np.linalg.norm(real[-1]-real[-2])
    plan_pts = np.vstack([plan_pts, real[-1] + d_end*20.0])
    linear = bc.resample(plan_pts)
    n = len(linear)
    samples = np.r_[0, np.cumsum(np.linalg.norm(np.diff(linear, axis=0), axis=1))]
    target = gaussian_filter1d(linear, 8.0, axis=0, mode='nearest')
    taper = np.clip(np.minimum(samples/300, (samples[-1]-samples)/300), 0, 1); taper = taper*taper*(3-2*taper)
    # No smoothing on the turnout straight.
    taper[samples < 115] = 0
    smooth = linear + (target-linear)*taper[:, None]
    chain = np.r_[0, np.cumsum(np.linalg.norm(np.diff(smooth, axis=0), axis=1))]
    line = LineString(smooth)
    print('largest plan smoothing', round(float(np.linalg.norm(smooth-linear, axis=1).max()), 2), 'm', flush=True)
    rail, ground, covered = bc.rail_profile(smooth, chain, [(0.0, coast.height(point_s), 800.0)])
    grade = np.abs(np.diff(rail)/np.maximum(np.diff(chain), 1e-6)).max()
    print(f'alignment {chain[-1]/1000:.3f} km; rail {rail.min():.1f}..{rail.max():.1f} m; steepest {grade*100:.2f}%; terrain coverage {covered*100:.0f}%', flush=True)
    # Mapped chainage -> line chainage, for every mapped feature.
    def at(p): return float(line.project(Point(p)))
    buffer_s = at(points[buffer_node])
    tcr_s = next(s['s'] for s in north['stations'] if s['code'] == 'TCR')
    km0 = (point_s - tcr_s)  # metres from Thrissur's station centre to the junction point, northwards (negative chainage)
    stations = []; operations = []; signs = {}
    tags_platform = [w for w in data['ways'] if w['tags'].get('railway') == 'platform']
    for code, (name, km, faces, halt) in STATIONS.items():
        s = st[code]
        p = Point(s['point']); d = line.distance(p); node_s = at(s['point'])
        assert d < 60, (code, d)
        node_lat = None
        if code == 'GUV':
            # The game's roads are 1,040 m long; the real platform is 508 m. Keep the
            # buffer where it is mapped: station centre = buffer - yard half - end approach.
            centre = buffer_s - YARD_HALF - BUFFER_APPROACH
        else:
            centre = node_s
        t = smooth[min(n-1, int(np.searchsorted(chain, node_s)))+1]-smooth[max(0, int(np.searchsorted(chain, node_s))-1)]
        t = t/np.linalg.norm(t)
        node_lat = float(np.dot(np.array(s['point'])-np.array(line.interpolate(node_s).coords[0]), [-t[1], t[0]]))
        local = s['tags'].get('name:ml', '')
        official = km if km is not None else None
        stations.append(dict(code=code, name=name, local_name=local, osm_id=s['id'], lon=s['lon'], lat=s['lat'],
            s=round(centre, 3), station_node_s=round(node_s, 3), station_node_lateral=round(node_lat, 1), distance=round(d, 2), point=s['point'],
            height=round(float(np.interp(centre, chain, rail)), 2),
            km_from_tcr=round((centre + (-km0))/1000, 3), official_km=official,
            halt=halt, major=False, line='guruvayur', state='KL', **{'class': CLASS[code]}))
        signs[code] = dict(board_name=name, board_local_name=local, board_hindi=HINDI[code], display_code=code)
    # Roads from the OSM transects (station_operations.py's method on this line's axis).
    cum_chain = lambda s: float(s)
    evidence = {}
    for code in STATIONS:
        c = next(x for x in stations if x['code'] == code)
        cuts = {}
        for off_s in range(-500, 501, 100):
            cuts[off_s] = bc.transect(data, line, cum_chain, c['station_node_s'] + off_s)
        evidence[code] = cuts
    amlr_roads = [dict(offset=0.0, road=1, lane='D', service='main', platform_side=-1 if next(x for x in stations if x['code'] == 'AMLR')['station_node_lateral'] < 0 else 1,
        platform_width=3.43, evidence='OSM transects every 100 m over ±500 m: one track only (no loop, no siding). No platform way mapped; the face is on the side of the station node (lateral %.1f m)' % next(x for x in stations if x['code'] == 'AMLR')['station_node_lateral'])]
    guv_roads = [
        dict(offset=0.0, road=1, lane='D', service='main', platform_side=1, platform_width=3.43,
             evidence='OSM running line (way 1214493080); island platform way 374730610 (508 m, laterals -0.3..+12.0) on its north-east side'),
        dict(offset=13.0, road=2, lane='U', service='loop', platform_side=-1, platform_width=3.43,
             evidence='OSM siding 374730609 at +12.6..+13.8 m beside the island platform for 0.4 km; its south-east end joins the main via 640807374'),
        dict(offset=-5.4, road=3, lane='D', service='loop', platform_side=-1, platform_width=3.43,
             evidence='OSM siding 640807377 at -4.9..-6.2 m, 1,084 m, joined to the main at both ends (run-round road). Its platform face (south-west, the station-building side: the station node is at -20.4 m) is RECONSTRUCTED from Wikipedia\'s 3 platforms / 4 tracks; no platform way is mapped there'),
    ]
    operations = [
        dict(code='AMLR', through=True, capacity_loop=False, roads=amlr_roads, passenger_open=True, register_platforms=1, register_code='AMLR', register_name='Amala Nagar', register_km=None,
            source='OSM 2026-10-01 station node and transects; Wikipedia (halt); stations.md C', geometry_scope='One road, no loop (mapped). The game rule that gives every single-line halt a crossing loop should not apply: capacity_loop false.'),
        dict(code='GUV', through=False, roads=guv_roads, passenger_open=True, register_platforms=3, register_code='GUV', register_name='Guruvayur', register_km=22.63,
            terminus=True, source='OSM 2026-10-01 transects and platform way; Wikipedia 3 platforms / 4 tracks; official km 22.63 (route research)',
            geometry_scope='Mapped roads and spacings; road lengths and the L-end throat reconstructed (game roads 1,040 m, real platform 508 m). The fourth track (Wikipedia) is not mapped.'),
    ]
    codes = ['PNQ', 'AMLR', 'GUV']
    at_code = {s['code']: s['s'] for s in stations}
    sections = []
    for a_code, b_code in zip(codes, codes[1:]):
        sections.append(dict(a=a_code, b=b_code, start=round(at_code.get(a_code, 0.0)+(0.0 if a_code == 'PNQ' else 500.0), 3),
            end=round(at_code[b_code]-500, 3), tracks=1, parallel_offset=0.0, line='guruvayur',
            evidence='OSM: one running track (passenger_lines=1, usage=branch) throughout; no crossing loop mapped'))
    spans, bridges = bc.mapped_spans(path, points, segments, line, lambda p: line.project(p))
    zones = bc.curve_zones(smooth, chain, LINE_SPEED)
    result = dict(id='guruvayur', name='Punkunnam–Guruvayur', kind='branch', slot=SLOT, base=BASE, switch='guruvayur_line', requires=[''],
        length_m=round(float(chain[-1]), 3), mapped_length_m=round(float(rcum[-1]), 3), source=data['source'], source_md5=data.get('md5', ''),
        line_speed_kmh=LINE_SPEED, tracks=1,
        junctions=[junction],
        station_changes=[dict(code='PNQ', through=False, when='guruvayur_line',
            reason='The branch turnout is in Punkunnam station limits (642 m north of the station node) with a trailing crossover to the Down line just south of it. The game halt has no crossovers; as a block station (two roads, unchanged offsets, crossovers at both ends) a train from Guruvayur reaches the Down line through its north crossovers.',
            moves='Punkunnam roads end at +-520 m instead of +-500 m; its crossovers reach 765 m either side of the station centre. The south ones end 354 m short of Thrissur\'s north stabling junctions (Down %.0f, Up %.0f); nothing else is within 6 km to the north.' % (tcr_s-520-245-220, tcr_s-520-145-220))],
        terminus=dict(kind='buffer', station='GUV', end='R', buffer_s=round(buffer_s, 3), mapped_buffer_osm_node=buffer_node,
            road_end_s=round(buffer_s-BUFFER_APPROACH, 3), crossovers=False,
            stabling='Real: the platform roads and the run-round road (OSM); Wikipedia\'s fourth track is not mapped. Game: trains that end here need a depot (docs/kozhikode-line.md, Stabling): a reconstructed fan off the L-end single line on the north-east (+) side, as DEPOT_STATIONS builds, until real sidings are mapped.',
            depot=dict(end='L', side=1, reconstructed=True)),
        reconstruction=dict(junction_point_moved_m=round(t_s-point_s, 1), link_joins_mapped_m=join, link_tightest_radius_m=round(r_link), link_max_offset_m=round(off, 1),
            note='Punkunnam as a block station puts the junction 221 m north of the mapped turnout; a 115 m turnout straight and a reconstructed link join the mapped branch. 40 m Gaussian plan smoothing tapered to nothing at both ends; SRTM-derived grade-limited rail profile. Guruvayur\'s game station centre stands so that its roads end 300 m short of the mapped buffer. Not surveyed.'),
        stations=stations, sections=sections, spans=spans, bridges=bridges, curves=zones, gradients=bc.gradients(chain, rail),
        operations=dict(stations=operations), signs=signs, transects={k: {str(o): v for o, v in cuts.items()} for k, cuts in evidence.items()},
        alignment=[[round(float(p[0]), 3), round(float(y), 3), round(float(p[1]), 3)] for p, y in zip(smooth, rail)],
        chainage=[round(float(s), 3) for s in chain],
        attribution=bc.ATTRIBUTION)
    # Self-checks.
    assert [s['code'] for s in stations] == list(STATIONS)
    assert all(a['s'] < b['s'] for a, b in zip(stations, stations[1:])), 'station order'
    assert abs(chain[-1] - line.length) < 1e-6 and abs(result['chainage'][-1] - result['length_m']) < .01
    start_xy = coast.point(point_s, lateral)
    assert math.dist(start_xy, smooth[0]) < 0.05, ('junction point off the throat', math.dist(start_xy, smooth[0]))
    assert buffer_s > stations[-1]['s'] + YARD_HALF
    assert all(sec['start'] < sec['end'] for sec in sections), sections
    kr.write_json(LINE, result)
    WORK.mkdir(parents=True, exist_ok=True)
    kr.write_json(WORK/'alignment.json', dict(alignment=[[round(float(p[0]), 3), round(float(p[1]), 3)] for p in smooth]))
    for s in stations: print(s['code'], s['name'], 'game s', s['s'], 'node s', s['station_node_s'], 'km from TCR', s['km_from_tcr'], 'height', s['height'], s['class'])
    print('buffer at', round(buffer_s, 1), '; spans', len(spans), '; bridges', [(round(b['start']), round(b['end']-b['start'])) for b in bridges])
    print('curves', zones)
    for code, cuts in evidence.items():
        print(code, {k: [(r[0], r[2], r[3]) for r in v] for k, v in cuts.items() if k in (-400, -200, 0, 200, 400)})


def corridor_union(line_xz, width=1800.0, share=4500.0):
    """This line's corridor plus every other corridor near it: a tile here
    replaces the north root's tile of the same key, so it must hold both."""
    north = bc.load(COAST/'lines/kozhikode.json')
    north_line = LineString(np.asarray(north['alignment'], dtype=float)[:, [0, 2]]).simplify(2)
    line = LineString(line_xz)
    shared = north_line.buffer(width, quad_segs=4).intersection(line.buffer(share, quad_segs=4))
    return line.simplify(2).buffer(width, quad_segs=4).union(shared)


def terrain():
    data = bc.load(LINE)
    pts = np.asarray(data['alignment'], dtype=float)
    line = LineString(pts[:, [0, 2]])
    dem = kr.Elevation()
    area = prep(line.buffer(11000, quad_segs=4))
    (SCENERY/'elevation').mkdir(parents=True, exist_ok=True)
    lowx, lowz, highx, highz = line.buffer(11000).bounds; tiles = []
    roots = [COAST, ROOT/'data/routes/kerala_inland', ROOT/'data/routes/kerala_north']
    for tx in range(math.floor(lowx/4096), math.floor(highx/4096)+1):
        for tz in range(math.floor(lowz/4096), math.floor(highz/4096)+1):
            if not area.intersects(box(tx*4096, tz*4096, (tx+1)*4096, (tz+1)*4096)): continue
            if any((r/'elevation'/f'{tx}_{tz}.bin').exists() for r in roots): continue
            xx, zz = np.meshgrid(np.arange(129)*32+tx*4096, np.arange(129)*32+tz*4096)
            y = np.rint(dem.sample(xx, zz)*10).clip(-32767, 32767).astype('<i2')
            (SCENERY/'elevation'/f'{tx}_{tz}.bin').write_bytes(b'KDEM'+y.tobytes())
            tiles.append([tx, tz])
    index = bc.load(SCENERY/'index.json') if (SCENERY/'index.json').exists() else {}
    index['elevation_tiles'] = tiles
    kr.write_json(SCENERY/'index.json', index)
    print('TERRAIN', len(tiles), 'new elevation tiles', flush=True)


def features():
    """kr.features() over this corridor (holds the heavy lock: reads the extract with areas)."""
    data = bc.load(LINE)
    pts = np.asarray(data['alignment'], dtype=float)[:, [0, 2]]
    corridor = corridor_union(pts)
    original = kr.LineString
    class Corridor:
        def __init__(self, *_): pass
        def simplify(self, *_): return self
        def buffer(self, *_, **__): return corridor
    cache, bbox = kr.CACHE, kr.BBOX
    lo = kr.INVERSE.transform(corridor.bounds[0]+kr.ORIGIN[0], kr.ORIGIN[1]-corridor.bounds[3])
    hi = kr.INVERSE.transform(corridor.bounds[2]+kr.ORIGIN[0], kr.ORIGIN[1]-corridor.bounds[1])
    try:
        WORK.mkdir(parents=True, exist_ok=True)
        kr.LineString = lambda coords: Corridor() if len(coords) > 1000 else original(coords)
        (WORK/'alignment.json').write_text(json.dumps(dict(alignment=pts.tolist())), encoding='utf-8')
        kr.CACHE = WORK; kr.BBOX = (lo[0]-.01, lo[1]-.01, hi[0]+.01, hi[1]+.01)
        kr.features()
    finally:
        kr.LineString = original; kr.CACHE = cache; kr.BBOX = bbox


def tiles():
    data = bc.load(LINE)
    dem = kr.Elevation()
    cache, out, elevation = kr.CACHE, kr.OUT, kr.Elevation
    try:
        kr.CACHE = WORK; kr.OUT = SCENERY; kr.Elevation = lambda: dem
        index = bc.load(SCENERY/'index.json') if (SCENERY/'index.json').exists() else {}
        kr.write_json(SCENERY/'route.json', dict(alignment=data['alignment']))
        kr.tiles()
        made = bc.load(SCENERY/'route.json')
        index['scenery_tiles'] = made['scenery_tiles']; index['feature_counts'] = made['feature_counts']
        north = set(map(tuple, bc.load(ROOT/'data/routes/kerala_north/index.json').get('scenery_tiles', [])))
        index['replaces_north_tiles'] = sorted([k for k in made['scenery_tiles'] if tuple(k) in north])
        index['attribution'] = data['attribution']
        kr.write_json(SCENERY/'index.json', index)
        (SCENERY/'route.json').unlink()
        print('replaces', len(index['replaces_north_tiles']), 'kerala_north tiles:', index['replaces_north_tiles'], flush=True)
    finally:
        kr.CACHE, kr.OUT, kr.Elevation = cache, out, elevation


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('step', choices=['plan', 'terrain', 'features', 'tiles'])
    dict(plan=plan, terrain=terrain, features=features, tiles=tiles)[parser.parse_args().step]()
