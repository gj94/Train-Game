"""Ernakulam C cabin – D cabin chord (slot 6): trains between the north and the
Kottayam line need not reverse at Ernakulam Junction.

What the map says (1 October 2026 OSM extract): the Kottayam leg leaves the
coast line's east track about 0.8 km north of Ernakulam Jn's station node; the
chord leaves the same track 1.45 km (single way 640487631) and 1.65 km (double
way 640487634) north of it, with a crossover to the west track at the second.
Both run east; the chord's two tracks and the Kottayam leg run side by side for
about 0.6 km and meet the double Kottayam line at D cabin. The chord is double,
1.2 km, tightest radius about 200 m.

What the game has: Ernakulam's north throat is longer than the real one, so the
game's Kottayam leg (lines/kottayam.json) leaves 0.45 km further north than the
real leg and loops north to coast chainage -913 before heading east: it lies
where the real chord is. Ernakulam Town's 1 km platform roads end at -1311 and
Ernakulam's east stabling fan (depot_setback 740) runs from -1101 to -2801.

The only chord that neither crosses the game's Kottayam leg nor reverses must
leave the coast line north of about -1100 and turn east north of the leg's
loop: Ernakulam Town's south throat. So, with `ernakulam_chord` on:
- C cabin is worked from Ernakulam Town: ERN becomes a block station (its two
  roads unchanged, crossovers at both ends) and the chord leaves its east
  (Down) road at the south platform end, inside the south crossovers, so a
  train from the chord to the north calls at ERN and crosses to the Up line at
  ERN's north crossovers (as the 12626 Kerala Express calls at ERN in reality).
- D cabin is a block station inserted into the Kottayam line where the chord
  joins it, the chord joining its west (L) end on the north (Down) track.
- Ernakulam's east stabling fan must move: the chord crosses its lead.

Outputs:
  data/routes/kerala_coast/lines/ernakulam_chord.json   railway-defining data
No new scenery root: the chord lies inside the existing corridors (see the doc).
Steps: plan.
"""
from __future__ import annotations
import argparse, math, sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import branch_common as bc
from branch_common import ROOT, COAST, SPACING, kr
import numpy as np
from shapely.geometry import LineString, Point

LINE = COAST/'lines/ernakulam_chord.json'
WORK = ROOT/'.local/ernakulam_chord'
SLOT = 6
BASE = 400000.0*SLOT
KOTTAYAM_BASE = 400000.0
YARD_HALF = 520.0
C_STEM = 20.0       # from ERN's south platform-road end (the fan node), inside its crossovers
D_STEM = 60.0
LEAD = 138.0        # joint to junction point, as the Kottayam junctions
MIN_RADIUS = 190.0  # the mapped chord's tightest is about 200 m


def plan():
    data = bc.load(bc.RAILS)
    graph, points, segments = bc.rail_graph(data)
    coast, route, north = bc.coast_axis()
    kot, kdata = bc.kottayam_axis()
    st = {}
    for s in data['stations']:
        if s['tags'].get('station') == 'subway': continue
        st.setdefault(s['tags'].get('ref'), []).append(s)
    ers = next(s for s in st['ERS'] if 'Junction' in s['tags'].get('name', ''))
    ersd = st['ERSD'][0]
    # Mapped facts.
    mapped = {}
    for name, wid, end in (('kottayam_leg_leaves', 640487672, -1), ('chord_single_leaves', 640487631, -1), ('chord_double_leaves', 640487634, -1),
                           ('chord_meets_leg', 640487634, 0), ('leg_meets_chord', 640487672, 0)):
        w = next(x for x in data['ways'] if x['id'] == wid)
        p = w['points'][end]
        cs, cl = coast.frame(p); ks, kl_ = kot.frame(p)
        mapped[name] = dict(osm_way=wid, point=p, coast_s=round(cs, 1), coast_lateral=round(cl, 1), kottayam_s=round(ks, 1), kottayam_lateral=round(kl_, 1))
    mapped['ERS_node'] = dict(point=ers['point'], coast_s=round(coast.frame(ers['point'])[0], 1))
    mapped['ERSD_node'] = dict(point=ersd['point'], osm_id=ersd['id'], coast_s=round(coast.frame(ersd['point'])[0], 1),
        kottayam_s=round(kot.frame(ersd['point'])[0], 1), kottayam_lateral=round(kot.frame(ersd['point'])[1], 1))
    chord_way = next(x for x in data['ways'] if x['id'] == 640487634)
    chord_len = sum(math.dist(a, b) for a, b in zip(chord_way['points'], chord_way['points'][1:]))
    chord_r = float(np.min(bc.radii(bc.resample(chord_way['points'], 5.0).tolist(), 6)))
    for k, v in mapped.items(): print(k, v, flush=True)
    print(f'mapped chord (way 640487634, passenger_lines=2): {chord_len:.0f} m, tightest about {chord_r:.0f} m', flush=True)
    # Game: Ernakulam Town as a block station; the chord leaves its Down road at the south fan.
    ern = next(s for s in north['stations'] if s['code'] == 'ERN')
    ern_fan = ern['s'] + YARD_HALF
    span = bc.ladder_span(-SPACING, 0.0)
    joint_c = ern_fan + C_STEM
    point_c = joint_c + LEAD
    lat_c = -SPACING - 2*SPACING     # outside (east of) the Down line
    # The game's Kottayam leg and Ernakulam's east fan, for clearance checks.
    kxz = kot.xz
    k_line = kot.line
    j = kdata['junctions']['north']
    ers_xlu1 = j['coast_s'] + 138.0 + j['stem']
    ers_kj = ers_xlu1 - j['stem']
    lu_depot_j = ers_kj - j['depot_setback']
    fan_s = ers_kj - (j['depot_setback'] - 220.0)      # kerala_coast.gd _depot_exit / _depot_fan
    gate = fan_s - 600.0
    fan_lead = LineString([coast.point(lu_depot_j, -16.0), coast.point(gate, -96.0)])
    fan_roads = [LineString([coast.point(gate - 30*min(r, 3), -96.0), coast.point(fan_s - 1800 - 30*r, -16.0 - 80 - (5-r)*9)]) for r in range(1, 5)]
    fan_end = fan_s - 1920.0
    print(f'ERN {ern["s"]:.1f}: south fan {ern_fan:.1f}, crossovers to {ern_fan+45+2*span:.1f}; chord joint {joint_c:.1f}, point {point_c:.1f} lateral {lat_c:+.1f}', flush=True)
    print(f'ERS north throat: Kottayam joint {ers_kj:.1f}, point {j["coast_s"]}; east fan junction {lu_depot_j:.1f}, gate {gate:.1f}, roads to {fan_end:.1f}', flush=True)
    # Search the D end on the Kottayam axis and the chord shape.
    lat_d = -SPACING - 2*SPACING    # north of the Kottayam Down line (its left)
    # Arc-straight-arc paths of constant radius from C's point (heading south)
    # to D's point (heading along the Kottayam line), the largest radius that
    # fits, then the shortest. Every candidate C point further south is trapped
    # between the coast line and the game's Kottayam leg (checked: none fit
    # from ERN's ordinary outer node, -948).
    def search(pc):
        p0 = coast.point(pc, lat_c); h0 = coast.tangent(pc)
        for radius in (300.0, 275.0, 250.0, 225.0, 200.0, MIN_RADIUS):
            found = []
            for kp in np.arange(300.0, 1800.1, 25.0):
                p1 = kot.point(kp, lat_d); h1 = kot.tangent(kp)
                for length, path, kind, a0, a1 in bc.dubins(p0, h0, p1, h1, radius):
                    if a0 > math.pi*1.2 or a1 > math.pi*1.2: continue
                    body = LineString(path[:-6])
                    if body.crosses(k_line) or body.distance(k_line) < 8.0: continue
                    if min(abs(coast.frame(p)[1]) for p in path[len(path)//3:]) < 12.0: continue
                    found.append((length, float(kp), path, radius)); break
            if found: return min(found, key=lambda f: f[0])
        return None
    trapped = search(ern_fan + 45.0 + span + 60.0 + LEAD) is None   # ERN's ordinary outer node on the Down line
    best = search(point_c)
    if best is None:
        raise SystemExit('NO CHORD fits from ERN\'s south fan: see the doc')
    length, kp, shape, r = best
    print(f'from ERN\'s ordinary outer node (point {ern_fan+45.0+span+60.0+LEAD:.1f}): {"no chord fits (trapped by the Kottayam leg)" if trapped else "a chord fits"}', flush=True)
    crosses_fan = LineString(shape).intersects(fan_lead) or any(LineString(shape).intersects(f) for f in fan_roads)
    print(f'chord: C point coast {point_c:.1f}, D point Kottayam {kp:.1f}; {length:.0f} m; tightest {r:.0f} m; crosses ERS east fan: {crosses_fan}', flush=True)
    xz = bc.resample(shape)
    chain = np.r_[0, np.cumsum(np.linalg.norm(np.diff(xz, axis=0), axis=1))]
    line = LineString(xz)
    rail, ground, covered = bc.rail_profile(xz, chain, [(0.0, coast.height(point_c), 300.0), (chain[-1], kot.height(kp), 300.0)])
    # Pin the ends exactly and grade between.
    y0, y1 = coast.height(point_c), kot.height(kp)
    rail = y0 + (y1-y0)*chain/chain[-1] if covered < .5 else rail
    grade = float(np.abs(np.diff(rail)/np.maximum(np.diff(chain), 1e-6)).max())
    # D cabin on the Kottayam axis: junction at its L end on the Down lane.
    d_outer = kp + LEAD + D_STEM
    d_fan = d_outer + 45.0 + 2*span       # Down arrives at an L end: crossovers 25 and 45+2L out
    d_s = d_fan + YARD_HALF
    d_r_outer = d_s + YARD_HALF + 45.0 + 2*span
    trtr = next(s for s in kdata['stations'] if s['code'] == 'TRTR')
    ers_km = 744.044 - j['coast_s']
    junctions = [
        dict(end='start', station='ERN', throat='R', lane='D', stem=C_STEM, anchor='fan', other_line='', other_s=round(point_c, 3), other_lateral=round(lat_c, 3),
             heading=1, tag='C', single=False),
        dict(end='end', station='ERSD', throat='L', lane='D', stem=D_STEM, other_line='kottayam', other_s=round(kp, 3), other_lateral=round(lat_d, 3),
             heading=1, tag='D', single=False)]
    cabins = [dict(code='ERSD', name='Ernakulam D Cabin', line='kottayam', s=round(d_s, 3), yard_half=YARD_HALF, local_name='എറണാകുളം ഡി ക്യാബിൻ',
        osm_id=ersd['id'], mapped_s=mapped['ERSD_node']['kottayam_s'], moved_m=round(d_s - mapped['ERSD_node']['kottayam_s'], 1),
        crossovers='both ends (the L-end inner crossover takes trains from Kottayam on the Up line to the chord)',
        km_from_ers=round((d_s + ers_km)/1000, 3))]
    station_changes = [
        dict(code='ERN', through=False, when='ernakulam_chord',
             reason='Ernakulam Town works C cabin: a train from the chord to the north enters ERN\'s Down road from the south (both ways inside station limits) and crosses to the Up line at the north crossovers; a train from the north to the chord calls on the Down road and leaves straight onto the chord.',
             moves=f'ERN roads end at +-520 m instead of +-500 m; crossovers to {ern["s"]-YARD_HALF-45-2*span:.0f} (north) and {ern_fan+45+2*span:.0f} (south).'),
        dict(code='ERS', no_depot=['LU'], when='ernakulam_chord',
             reason=f'Ernakulam\'s east stabling fan (junction {lu_depot_j:.0f}, lead to {gate:.0f}, roads to {fan_end:.0f}) lies across the chord; ERN\'s south crossovers would also reach {ern_fan+45+2*span:.0f}, {lu_depot_j-(ern_fan+45+2*span):.0f} m past its junction.',
             replacement=dict(station='ERSD', end='R', lane='U', side=1, note='A four-road fan off D cabin\'s Kottayam-side (R) end on the Up side (south), where the real Ernakulam marshalling yard and coaching lines lie along the Kottayam line (OSM yard ways east of ERSD). Reached from Ernakulam\'s north throat through the Kottayam junction. Reconstructed.'))]
    result = dict(id='ernakulam_chord', name='Ernakulam C cabin–D cabin chord', kind='chord', slot=SLOT, base=BASE, switch='ernakulam_chord',
        requires=['', 'kottayam'], length_m=round(float(chain[-1]), 3), mapped_length_m=round(chord_len, 1), tracks=2, line_speed_kmh=None,
        source=data['source'], source_md5=data.get('md5', ''),
        junctions=junctions, cabins=cabins, station_changes=station_changes, terminus=None,
        mapped=mapped,
        reconstruction=dict(c_point_coast_s=round(point_c, 1), c_moved_m=round(point_c - mapped['chord_double_leaves']['coast_s'], 1),
            c_moved_from_single_m=round(point_c - mapped['chord_single_leaves']['coast_s'], 1),
            d_point_kottayam_s=round(kp, 1), d_point_vs_mapped_meet_m=round(kp - mapped['chord_meets_leg']['kottayam_s'], 1), tightest_radius_m=round(r),
            crosses_ers_east_fan=bool(crosses_fan),
            note='Reconstructed throughout: the game\'s Kottayam leg is laid where the real chord runs, so the chord leaves from Ernakulam Town\'s south throat (about 0.4-0.6 km north of the real C cabin), turns east north of the Kottayam leg\'s loop and joins the Kottayam line from the north at D cabin. Flat-blend SRTM heights pinned to both lines. Not surveyed.'),
        sections=[dict(a='ERN', b='ERSD', start=0.0, end=round(float(chain[-1]), 3), tracks=2, parallel_offset=-SPACING, down_offset=-SPACING, up_offset=0.0, line='ernakulam_chord',
            evidence='OSM: way 640487634 passenger_lines=2 plus way 640487666/640487631; IRI: both cabins "Double Electric-Line" (stations.md D)')],
        kottayam_sections_when_on=[dict(a='ERS', b='ERSD', line='kottayam'), dict(a='ERSD', b=trtr['code'], line='kottayam')],
        stations=[], spans=[], bridges=[], curves=bc.curve_zones(xz, chain, 130.0), gradients=bc.gradients(chain, rail),
        alignment=[[round(float(p[0]), 3), round(float(y), 3), round(float(p[1]), 3)] for p, y in zip(xz, rail)],
        chainage=[round(float(s), 3) for s in chain],
        attribution=bc.ATTRIBUTION)
    # Self-checks: chainage, and both ends on their lines within a few metres.
    assert abs(result['chainage'][-1] - result['length_m']) < .01
    c_xy = coast.point(point_c, lat_c); d_xy = kot.point(kp, lat_d)
    e0 = math.dist(c_xy, xz[0]); e1 = math.dist(d_xy, xz[-1])
    s0, l0 = coast.frame(xz[0]); s1, l1 = kot.frame(xz[-1])
    print(f'ends: C {e0:.3f} m from its junction point (coast {s0:.1f}, lateral {l0:+.2f}); D {e1:.3f} m (Kottayam {s1:.1f}, lateral {l1:+.2f})', flush=True)
    assert e0 < 3.0 and e1 < 3.0, (e0, e1)
    assert abs(l0 - lat_c) < 3 and abs(l1 - lat_d) < 3
    assert d_r_outer < trtr['s'] - 520 - 245, 'D cabin reaches Thrippunithura'
    assert not LineString(xz[:-12]).crosses(k_line)
    print(f'D cabin: Kottayam {d_s:.1f} (ERSD node {mapped["ERSD_node"]["kottayam_s"]}: moved {d_s-mapped["ERSD_node"]["kottayam_s"]:+.0f} m), L outer {d_outer:.1f}, R outer {d_r_outer:.1f}; {(d_s+ers_km)/1000:.2f} km from ERS', flush=True)
    print(f'rail {rail.min():.1f}..{rail.max():.1f} m, steepest {grade*100:.2f}%', flush=True)
    kr.write_json(LINE, result)
    WORK.mkdir(parents=True, exist_ok=True)
    keys = sorted({(math.floor(x/512), math.floor(z/512)) for x, z in line.buffer(60).exterior.coords} | {(math.floor(x/512), math.floor(z/512)) for x, z in xz})
    kr.write_json(WORK/'tile_keys.json', dict(keys=keys))
    print('scenery tile keys the chord crosses:', keys)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('step', choices=['plan'])
    dict(plan=plan)[parser.parse_args().step]()
