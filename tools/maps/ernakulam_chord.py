"""Ernakulam C cabin Ã¢â‚¬â€œ D cabin chord and the Kottayam line's real north end
(docs/ernakulam-chord.md), built only with `Kerala.ernakulam_chord` on.

What the map says (1 October 2026 OSM extract): the Kottayam leg leaves
Ernakulam Junction's east platform track 797 m north of the station node
(coast -53) as a single line (way 640487672, R about 195 m, 1.1 km) and meets
the double Kottayam line 0.6 km west of D cabin (ERSD). The chord is double:
its southbound track leaves the coast line's east (Down) track at -906 (way
640487634), its northbound track joins that track at -706 (ways 640487631 and
640487666), and a crossover (640487629) takes northbound trains from the east
track at -842 to the west (Up) track at -910. The chord's tracks become the
double Kottayam line at the same place as the leg (D).

What the game builds with the switch on (kerala_coast.gd):
- the Kottayam line's north end re-laid along the mapped track
  (`kottayam_north`: the leg from a fan junction at the real turnout, single,
  to D cabin; the double line from D cabin on, joining the old alignment where
  it is the mapped track); everything beyond moves by the difference;
- D cabin (ERSD) as a block station of the Kottayam line at its mapped node,
  its west end taking the single leg and both chord tracks (`anchor: "road"`);
- the chord as two one-way lines on their own mapped alignments: this file
  (slot 6, southbound, C -> D) and lines/ernakulam_chord_up.json (slot 10,
  northbound), each leaving the coast line's Down track at a plain-line
  junction (`plain: true`) at its mapped turnout, with the mapped crossover;
- Ernakulam's east stabling fan (reconstructed, across the real chord) is not
  built (`depot_rules`).

Outputs:
  data/routes/kerala_coast/lines/ernakulam_chord.json      (with kottayam_north)
  data/routes/kerala_coast/lines/ernakulam_chord_up.json
Steps: plan.
"""
from __future__ import annotations
import argparse, math, sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import branch_common as bc
from branch_common import ROOT, COAST, SPACING, kr
import numpy as np
from scipy.ndimage import gaussian_filter1d
from shapely.geometry import LineString, Point

LINE = COAST/'lines/ernakulam_chord.json'
LINE_UP = COAST/'lines/ernakulam_chord_up.json'
WORK = ROOT/'.local/ernakulam_chord'
SLOT, SLOT_UP = 6, 10
YARD_HALF = 520.0
LEAD_C = 80.0     # the chord turnouts' leads: each chord line starts this far along its mapped track
LEAD_K = 100.0    # the Kottayam leg's lead from Ernakulam Jn
ROAD_LEAD = 60.0  # the chord tracks' leads into D cabin's fan nodes
CUT_OLD = 2400.0  # old Kottayam chainage from which the old alignment is the mapped track (within 1 m)
LEAD_KMH = 50.0   # the leads on R 190-200 m curves
CHORD_KMH = 55.0  # R 196-199 m: 4.18 sqrt(R)


def way(data, wid):
    return next(w for w in data['ways'] if w['id'] == wid)


def chain_of(*parts):
    """Points of ways in order: each (way, reversed)."""
    out = []
    for w, rev in parts:
        p = w['points'][::-1] if rev else w['points']
        out += p if not out else p[1:]
    return out


def cut_at(points, s_from, s_to=None):
    """A polyline from arc length s_from (to s_to) of `points`, resampled at 5 m."""
    line = LineString(points)
    s_to = line.length if s_to is None else s_to
    n = max(2, int(round((s_to-s_from)/5.0))+1)
    return np.array([line.interpolate(s).coords[0] for s in np.linspace(s_from, s_to, n)])


def onto_game_lane(pts, axis, game_lat, taper=300.0):
    """The mapped track moved sideways (along the host axis' normal) at its start
    so that it leaves the game's lane where the mapped one leaves the mapped
    track; the move tapers out over `taper` metres. Returns (points, metres)."""
    xz = bc.resample(pts, 5.0)
    s0, lat0 = axis.frame(xz[0])
    delta = game_lat - lat0
    n = axis.tangent(s0); normal = np.array([-n[1], n[0]])
    cum = np.r_[0, np.cumsum(np.linalg.norm(np.diff(xz, axis=0), axis=1))]
    w = 1 - np.clip(cum/taper, 0, 1); w = w*w*(3-2*w)
    return xz + normal[None, :]*delta*w[:, None], delta


def smooth_between(xz, sigma=6.0, keep_start=0.0, keep_end=0.0):
    """Gentle Gaussian plan smoothing, none within keep_start/keep_end of the ends."""
    cum = np.r_[0, np.cumsum(np.linalg.norm(np.diff(xz, axis=0), axis=1))]
    target = gaussian_filter1d(xz, sigma, axis=0, mode='nearest')
    taper = np.clip(np.minimum((cum-keep_start)/100.0, (cum[-1]-keep_end-cum)/100.0), 0, 1); taper = taper*taper*(3-2*taper)
    return xz + (target-xz)*taper[:, None]


def profile(xz, ends):
    chain = np.r_[0, np.cumsum(np.linalg.norm(np.diff(xz, axis=0), axis=1))]
    rail, ground, covered = bc.rail_profile(xz, chain, ends)
    if covered < .5:
        rail = ends[0][1] + (ends[-1][1]-ends[0][1])*chain/chain[-1]
    return chain, rail


def plan():
    data = bc.load(bc.RAILS)
    coast, route, north = bc.coast_axis()
    coast = coast.local(-6000, 3000)
    kot, kdata = bc.kottayam_axis()
    st = {}
    for s in data['stations']:
        if s['tags'].get('station') == 'subway': continue
        st.setdefault(s['tags'].get('ref'), []).append(s)
    ers = next(s for s in st['ERS'] if 'Junction' in s['tags'].get('name', ''))
    ersd = st['ERSD'][0]
    ers_s = next(s['s'] for s in route['stations'] if s['code'] == 'ERS')
    # --- the mapped tracks -------------------------------------------------------
    leg = way(data, 640487672); down = way(data, 640487634); up1 = way(data, 640487631); up2 = way(data, 640487666)
    xover = way(data, 640487629); upline = way(data, 285881581)
    leg_pts = leg['points'][::-1]                      # from Ernakulam Jn (-53) to D
    down_pts = down['points'][::-1]                    # from C (-906) to D
    up_pts = chain_of((up1, True), (up2, True))        # from C (-706) to D
    upline_pts = upline['points'][::-1]                # the double line's south (Up) track from D eastwards
    for name, pts in (('leg', leg_pts), ('chord down', down_pts), ('chord up', up_pts)):
        r = float(np.min(bc.radii(bc.resample(pts, 5.0).tolist(), 6)))
        print(f'{name}: {LineString(pts).length:.0f} m, tightest about {r:.0f} m; from coast {coast.frame(pts[0])[0]:.1f} (lateral {coast.frame(pts[0])[1]:+.1f})', flush=True)
    c1_s, c1_lat = coast.frame(down_pts[0]); c2_s, c2_lat = coast.frame(up_pts[0])
    xa, xb = coast.frame(xover['points'][0]), coast.frame(xover['points'][-1])
    x_east, x_west = (xa, xb) if xa[1] < xb[1] else (xb, xa)
    leg_s, leg_lat = coast.frame(leg_pts[0])
    print(f'C: Down-track turnouts {c1_s:.1f} (southbound chord) and {c2_s:.1f} (northbound chord); crossover east end {x_east[0]:.1f}, west end {x_west[0]:.1f}', flush=True)
    # --- Ernakulam Jn's north fan (kerala_coast.gd: 520 m + the U lane's ladder) --
    ops = bc.load(COAST/'operations.json')
    ers_op = next(o for o in ops['stations'] if o['code'] == 'ERS')
    u_roads = [r['offset'] for r in ers_op['roads'] if r['lane'] == 'U']
    d_roads = [r['offset'] for r in ers_op['roads'] if r['lane'] == 'D']
    ladder = max(sum(bc.ladder_span(a, b) for a, b in zip(r[:-2], r[1:-1])) if len(r) > 2 else 0.0 for r in (u_roads, d_roads))
    ers_fan = ers_s - (YARD_HALF + ladder)
    k_stem = max(5.0, ers_fan - leg_s)
    print(f'ERS: L fan {ers_fan:.1f}; the leg\'s turnout {leg_s:.1f}: stem {k_stem:.1f} m from the Up-side fan node', flush=True)
    # The game's tracks here lie east of the mapped ones (its coast axis: about 5 m
    # at C; Ernakulam Jn's widened east roads): each mapped track is moved
    # sideways at its start so that it leaves the game's track as the real one
    # leaves the real track, the move tapering out over 300 m.
    leg_pts, leg_move = onto_game_lane(leg_pts, coast, float(ers_op['roads'][1]['offset']))
    down_pts, down_move = onto_game_lane(down_pts, coast, -SPACING)
    up_pts, up_move = onto_game_lane(up_pts, coast, -SPACING)
    print(f'moved sideways at the start (tapering over 300 m): leg {leg_move:+.1f} m, southbound chord {down_move:+.1f} m, northbound chord {up_move:+.1f} m', flush=True)
    leg_pts = leg_pts.tolist(); down_pts = down_pts.tolist(); up_pts = up_pts.tolist()
    # --- the Kottayam line's new north end ----------------------------------------
    p_k = LineString(leg_pts).interpolate(LEAD_K).coords[0]
    pk_s, pk_lat = coast.frame(p_k)
    leg_line = LineString(leg_pts); up_line = LineString(upline_pts)
    old_cut = kot.xy(CUT_OLD); old_dir = kot.tangent(CUT_OLD)
    up_cut = up_line.project(Point(old_cut))
    print(f'old Kottayam {CUT_OLD:.0f}: {up_line.distance(Point(old_cut)):.2f} m from the mapped Up track ({up_cut:.0f} m along it)', flush=True)
    # The leg to 120 m before its end, a blend onto the Up track 120 m beyond D's
    # meeting point, the Up track to the old alignment's point at CUT_OLD.
    a_leg = cut_at(leg_pts, LEAD_K, leg_line.length-120.0)
    b_up = cut_at(upline_pts, 120.0, up_cut)
    blend = bc.hermite(a_leg[-1].tolist(), list((a_leg[-1]-a_leg[-2])/np.linalg.norm(a_leg[-1]-a_leg[-2])),
                       b_up[0].tolist(), list((b_up[1]-b_up[0])/np.linalg.norm(b_up[1]-b_up[0])), 48, 1.0)
    k_xz = np.vstack([a_leg, np.array(blend), b_up[:-1], np.asarray(old_cut)])
    k_xz = bc.resample(k_xz, 5.0)
    k_xz = smooth_between(k_xz, 4.0, keep_start=60.0, keep_end=60.0)
    k_xz[0] = p_k; k_xz[-1] = old_cut
    k_chain, k_rail = profile(k_xz, [(0.0, coast.height(pk_s), 300.0)])
    y_cut = kot.height(CUT_OLD)
    blend_w = np.clip((k_chain-(k_chain[-1]-400.0))/400.0, 0, 1); k_rail = k_rail*(1-blend_w) + y_cut*blend_w
    cut_new = float(k_chain[-1]); shift = cut_new - CUT_OLD
    k_new = bc.Axis([[p[0], y, p[1]] for p, y in zip(k_xz, k_rail)], k_chain)
    m_s = k_new.frame(leg_pts[-1])[0]
    print(f'new Kottayam north end: {cut_new:.1f} m to the old {CUT_OLD:.0f} (everything beyond moves {shift:+.1f} m); the leg meets the double line at {m_s:.1f}', flush=True)
    # D cabin at its mapped node.
    d_s, d_lat = k_new.frame(ersd['point'])
    d_fan = d_s - YARD_HALF; d_lm = d_fan - 200.0
    print(f'ERSD node: new Kottayam {d_s:.1f} (lateral {d_lat:+.1f}); L fan {d_fan:.1f} ({d_fan-m_s:+.1f} m from where the leg meets the double line), single-line split {d_lm:.1f}', flush=True)
    trtr = next(s for s in kdata['stations'] if s['code'] == 'TRTR')
    km_offset_old = trtr['km_from_ers']*1000 - trtr['s']
    d_km = (km_offset_old - shift + d_s)/1000.0
    # --- the chord's two tracks ----------------------------------------------------
    def chord_track(pts, lane_lat, tag, turnout_s):
        p0 = LineString(pts).interpolate(LEAD_C).coords[0]
        p0_s, p0_lat = coast.frame(p0)
        end_s = d_fan - ROAD_LEAD
        end_xy = k_new.point(end_s, lane_lat)
        line = LineString(pts)
        along = line.project(Point(end_xy))
        off = line.distance(Point(end_xy))
        xz = cut_at(pts, LEAD_C, along)
        xz[-1] = end_xy
        xz = bc.resample(xz, 5.0)
        xz = smooth_between(xz, 3.0, keep_start=30.0, keep_end=30.0)
        xz[0] = p0; xz[-1] = end_xy
        chain, rail = profile(xz, [(0.0, coast.height(p0_s), 200.0)])
        y1 = k_new.height(end_s)
        w_ = np.clip((chain-(chain[-1]-300.0))/300.0, 0, 1); rail = rail*(1-w_) + y1*w_
        r = float(np.min(bc.radii(xz.tolist(), 6)))
        print(f'chord {tag}: turnout coast {turnout_s:.1f}, line start coast {p0_s:.1f} lateral {p0_lat:+.2f}; ends at ERSD lead {end_s:.1f} '
              f'(snapped {off:.2f} m onto the game lane); {chain[-1]:.0f} m, tightest {r:.0f} m', flush=True)
        return dict(p0_s=p0_s, p0_lat=p0_lat, end_s=end_s, xz=xz, chain=chain, rail=rail, snap=off, radius=r)
    down_t = chord_track(down_pts, -SPACING, 'southbound (C1, ERSD Down)', c1_s)
    up_t = chord_track(up_pts, 0.0, 'northbound (C2, ERSD Up)', c2_s)
    # --- self-checks ----------------------------------------------------------------
    assert x_east[0] > c1_s and x_east[0] < c2_s, 'the crossover lies between the two turnouts'
    assert d_lm > 150.0, 'D cabin\'s single-line split stays on the leg'
    assert d_s + YARD_HALF + 45 + 2*bc.ladder_span(-SPACING, 0) < trtr['s'] + shift - 520 - 245, 'D cabin reaches Thrippunithura'
    assert math.dist(k_xz[0], coast.point(pk_s, pk_lat)) < .05 and math.dist(k_xz[-1], old_cut) < .01
    # --- the files ------------------------------------------------------------------
    ers_km = (ers_s - leg_s)/1000.0
    mapped = dict(
        kottayam_leg_turnout=dict(osm_way=640487672, coast_s=round(leg_s, 1), coast_lateral=round(leg_lat, 1), from_ers_node_m=round(ers_s-leg_s, 1)),
        chord_southbound_turnout=dict(osm_way=640487634, coast_s=round(c1_s, 1), coast_lateral=round(c1_lat, 1)),
        chord_northbound_turnout=dict(osm_way=640487631, coast_s=round(c2_s, 1), coast_lateral=round(c2_lat, 1)),
        crossover=dict(osm_way=640487629, east_s=round(x_east[0], 1), west_s=round(x_west[0], 1)),
        d_meeting=dict(kottayam_s=round(m_s, 1)),
        ERSD_node=dict(osm_id=ersd['id'], kottayam_s=round(d_s, 1), kottayam_lateral=round(d_lat, 1)),
        ERS_node=dict(coast_s=round(ers_s, 1)))
    k_stations = [dict(code='ERSD', name='Ernakulam D Cabin', local_name='Ã Â´Å½Ã Â´Â±Ã Â´Â£Ã Â´Â¾Ã Â´â€¢Ã ÂµÂÃ Â´Â³Ã Â´â€š Ã Â´Â¡Ã Â´Â¿ Ã Â´â€¢Ã ÂµÂÃ Â´Â¯Ã Â´Â¾Ã Â´Â¬Ã Â´Â¿Ã ÂµÂ»', osm_id=ersd['id'], s=round(d_s, 3),
        km_from_ers=round(d_km, 3), line='kottayam', cabin=True, halt=False, major=False, point=ersd['point'], station_node_lateral=round(d_lat, 1))]
    k_ops = [dict(code='ERSD', through=False, roads=[
            dict(offset=-SPACING, road=1, lane='D', service='main', platform_side=-1, platform_width=0.0),
            dict(offset=0.0, road=2, lane='U', service='main', platform_side=1, platform_width=0.0)],
        passenger_open=False, cabin=True, minimum_yard_half=YARD_HALF, cabin_yard_half=YARD_HALF, crossovers=['R'], single_lanes=['U'], register_name='Ernakulam D Cabin',
        source='OSM 2026-10-01 node 9924628170 (ref ERSD); IRI: double electric line (stations.md D)',
        geometry_scope='Block cabin at its mapped node: its west end takes the single leg from Ernakulam Jn and the chord\'s two tracks (mapped: they meet the double line %.0f m west of the node); the single leg joins its Up line only (mapped: crossover 640487664 from the leg to the chord\'s Up track), so an eastbound train from the leg crosses to the Down line at the east-end crossovers (the real one, 640487670, is just east of the meeting point).' % (d_s-m_s))]
    trtr_new = trtr['s'] + shift
    k_sections = [dict(a='ERS', b='ERSD', start=0.0, end=round(d_lm, 3), tracks=1, parallel_offset=0.0, line='kottayam',
            evidence='OSM: way 640487672, one track, Ernakulam Jn to D'),
        dict(a='ERSD', b='TRTR', start=round(d_s+YARD_HALF, 3), end=round(trtr_new-500.0, 3), tracks=2, parallel_offset=-SPACING, down_offset=-SPACING, up_offset=0, line='kottayam')]
    junction = dict(station='ERS', end='L', lane='U', stem=round(k_stem, 3), coast_s=round(pk_s, 3), coast_lateral=round(pk_lat, 3), heading=-1,
        anchor='fan', single=True, lead_kmh=LEAD_KMH,
        note='The leg\'s mapped turnout (OSM node on way 640487672) %.1f m from Ernakulam Jn\'s Up-side (east) fan node; the line starts %.0f m along the mapped leg.' % (k_stem, LEAD_K))
    kottayam_north = dict(cut_old=CUT_OLD, cut_new=round(cut_new, 3), shift_m=round(shift, 3), junction=junction,
        stations=k_stations, operations=k_ops, sections=k_sections, spans=[], bridges=[],
        alignment=[[round(float(p[0]), 3), round(float(y), 3), round(float(p[1]), 3)] for p, y in zip(k_xz, k_rail)],
        chainage=[round(float(s), 3) for s in k_chain],
        note='Only with ernakulam_chord on (kerala_coast.gd _kottayam_north): the mapped leg from Ernakulam Jn, D cabin, the double line to the old alignment at %.0f, which is the mapped track from there (within 1 m).' % CUT_OLD)

    def line_file(track, slot, lid, name, tag, turnout_s, lane, one_way, extra):
        xz = track['xz']; chain = track['chain']; rail = track['rail']
        j0 = dict(end='start', plain=True, station='ERS', tag=tag, throat='R', single=True, lane='D', turnout_s=round(turnout_s, 3),
                  other_s=round(track['p0_s'], 3), other_lateral=round(track['p0_lat'], 3), heading=1, lead_kmh=LEAD_KMH)
        j0.update(extra)
        j1 = dict(end='end', anchor='road', station='ERSD', tag='C' + lane, throat='L', lane=lane, single=True,
                  other_s=round(track['end_s'], 3), other_lateral=-SPACING if lane == 'D' else 0.0, heading=1, lead_kmh=60.0)
        return dict(id=lid, name=name, kind='chord', slot=slot, base=400000.0*slot, switch='ernakulam_chord', requires=['', 'kottayam'],
            length_m=round(float(chain[-1]), 3), tracks=1, capacity_loops=False, line_speed_kmh=CHORD_KMH, line_speed=CHORD_KMH,
            source=data['source'], source_md5=data.get('md5', ''),
            junctions=[j0, j1], cabins=[], stations=[], terminus={},
            sections=[dict(a='ERS', b='ERSD', start=0.0, end=round(float(chain[-1]), 3), tracks=1, one_way=one_way, edge_prefix='ERSC_ERSD_' + lane,
                parallel_offset=0.0, line=lid, line_speed=CHORD_KMH,
                evidence='One track of the double chord (IRI: both cabins "Double Electric-Line"), worked %s only' % ('towards D' if one_way > 0 else 'towards C'))],
            spans=[], bridges=[], curves=bc.curve_zones(xz, chain, 130.0), gradients=bc.gradients(chain, rail),
            alignment=[[round(float(p[0]), 3), round(float(y), 3), round(float(p[1]), 3)] for p, y in zip(xz, rail)],
            chainage=[round(float(s), 3) for s in chain],
            attribution=bc.ATTRIBUTION)
    down_file = line_file(down_t, SLOT, 'ernakulam_chord', 'Ernakulam chord (CÃ¢â‚¬â€œD, southbound track)', 'C1', c1_s, 'D', 1, {})
    up_file = line_file(up_t, SLOT_UP, 'ernakulam_chord_up', 'Ernakulam chord (DÃ¢â‚¬â€œC, northbound track)', 'C2', c2_s, 'U', -1,
        dict(crossover=dict(lane='D', s=round(x_east[0], 3), to_lane='U', to_s=round(x_west[0], 3)),
             both_ways=[{'lane': 'D', 'from': round(x_east[0], 3), 'to': round(c2_s, 3)}]))
    down_file.update(companions=['ernakulam_chord_up'], mapped=mapped, kottayam_north=kottayam_north,
        depot_rules=dict(ERS=dict(no_depot=['LU'], reason='Ernakulam\'s reconstructed east stabling fan (north of the throat, east side) lies across the real chord.')),
        reconstruction=dict(
            c_turnouts_moved_m=0.0, crossover_moved_m=0.0, start_moved_sideways_m=dict(leg=round(leg_move, 1), chord_southbound=round(down_move, 1), chord_northbound=round(up_move, 1)), kottayam_turnout_moved_m=round(leg_s-(ers_fan-k_stem), 1),
            ersd_moved_m=0.0, d_meeting_vs_fan_m=round(d_fan-m_s, 1), chord_end_snaps_m=[round(down_t['snap'], 2), round(up_t['snap'], 2)],
            note='The turnouts, the crossover and D cabin are at their mapped places. Each line\'s alignment is its mapped track beyond a lead (chord 80 m, leg 100 m) laid on the host axis; the chord tracks\' last 60 m run into D cabin\'s fan on the Kottayam axis. Game tracks lie on the game\'s coast axis, about 5 m east of the mapped tracks at C. Heights: SRTM-derived, pinned to both lines. Not surveyed.'))
    kr.write_json(LINE, down_file)
    kr.write_json(LINE_UP, up_file)
    WORK.mkdir(parents=True, exist_ok=True)
    print('written', LINE.name, LINE_UP.name, flush=True)


if __name__ == '__main__':
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('step', choices=['plan'])
    dict(plan=plan)[parser.parse_args().step]()
