#include "rail_track.h"

#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/core/object.hpp>
#include <godot_cpp/variant/string_name.hpp>
#include <godot_cpp/variant/variant.hpp>

#include <cmath>
#include <cstring>
#include <limits>
#include <queue>

// The script's results must be reproduced bit for bit: no fused multiply-add,
// no reordering.
#pragma fp_contract(off)

using namespace godot;

namespace {

const double INF = std::numeric_limits<double>::infinity();

// sim/automatic_control.gd
const double COMFORT_FRACTION = .45;
const double ANTICIPATION_SECONDS = 4.0;
const double LIMIT_MARGIN = .4;

// Godot's minf / maxf / absf.
inline double minf(double a, double b) { return a < b ? a : b; }
inline double maxf(double a, double b) { return a > b ? a : b; }
inline double absf(double a) { return std::fabs(a); }

thread_local double tl_distance = 0.0;
thread_local int32_t tl_signal = -1;
thread_local std::vector<uint32_t> tl_visited;
thread_local uint32_t tl_visit = 0;

struct Keys {
	Variant edge = String("edge");
	Variant dir = String("dir");
	Variant point = String("switch");
	Variant reversed = String("reversed");
	Variant id = String("id");
	Variant cleared = String("cleared");
	Variant owner = String("owner");
	Variant destination = String("destination");
	Variant route = String("route");
	Variant cancel = String("cancel_pending");
	Variant empty = String("");
	StringName path = StringName("path");
	StringName train_id = StringName("id");
	StringName head_s = StringName("head_s");
	StringName length = StringName("length");
};

const Keys &keys() {
	static const Keys instance;
	return instance;
}

} // namespace

void RailTrack::_bind_methods() {
	ClassDB::bind_method(D_METHOD("set_edges", "ids", "a", "b", "lengths", "speeds", "allowed", "hashes"), &RailTrack::set_edges);
	ClassDB::bind_method(D_METHOD("set_nodes", "offsets", "edges"), &RailTrack::set_nodes);
	ClassDB::bind_method(D_METHOD("set_points", "ids", "nodes", "trunk", "normal", "reverse", "clearances", "states"), &RailTrack::set_points);
	ClassDB::bind_method(D_METHOD("set_signals", "ids", "edges", "dirs", "s", "hashes", "order"), &RailTrack::set_signals);
	ClassDB::bind_method(D_METHOD("sync_signals", "signals"), &RailTrack::sync_signals);
	ClassDB::bind_method(D_METHOD("set_signal", "id", "cleared", "owned", "cancel", "route"), &RailTrack::set_signal);
	ClassDB::bind_method(D_METHOD("release_candidates"), &RailTrack::release_candidates);
	ClassDB::bind_method(D_METHOD("set_signal_flags", "id", "cleared", "owned"), &RailTrack::set_signal_flags);
	ClassDB::bind_method(D_METHOD("set_signal_link", "id", "owner", "destination"), &RailTrack::set_signal_link);
	ClassDB::bind_method(D_METHOD("approach_signals", "edge", "dir", "head_s", "range", "train"), &RailTrack::approach_signals);
	ClassDB::bind_method(D_METHOD("signal_stamp"), &RailTrack::signal_stamp);
	ClassDB::bind_method(D_METHOD("script_route_stamp", "signals"), &RailTrack::script_route_stamp);
	ClassDB::bind_method(D_METHOD("list_routed", "signals", "target"), &RailTrack::list_routed);
	ClassDB::bind_method(D_METHOD("rebuild_claims"), &RailTrack::rebuild_claims);
	ClassDB::bind_method(D_METHOD("set_sections", "names", "edge_sections", "automatic"), &RailTrack::set_sections);
	ClassDB::bind_method(D_METHOD("list_routes", "signals"), &RailTrack::list_routes);
	ClassDB::bind_method(D_METHOD("list_route", "signal"), &RailTrack::list_route);
	ClassDB::bind_method(D_METHOD("unlist_route", "signal"), &RailTrack::unlist_route);
	ClassDB::bind_method(D_METHOD("rebuild_index", "plain"), &RailTrack::rebuild_index);
	ClassDB::bind_method(D_METHOD("claim_conflict", "edge", "point"), &RailTrack::claim_conflict);
	ClassDB::bind_method(D_METHOD("conflicting", "edge", "point", "dir", "excluded"), &RailTrack::conflicting);
	ClassDB::bind_method(D_METHOD("single_line_directions"), &RailTrack::single_line_directions);
	ClassDB::bind_method(D_METHOD("export_index", "edges", "points", "directions", "sections", "section_directions"), &RailTrack::export_index);
	ClassDB::bind_method(D_METHOD("index_matches", "edges", "points", "sections", "section_directions", "listed"), &RailTrack::index_matches);
	ClassDB::bind_method(D_METHOD("sync_trains", "trains"), &RailTrack::sync_trains);
	ClassDB::bind_method(D_METHOD("move_train", "train", "path", "head_s"), &RailTrack::move_train);
	ClassDB::bind_method(D_METHOD("train_near_point", "train", "point"), &RailTrack::train_near_point);
	ClassDB::bind_method(D_METHOD("trains_near_point", "point"), &RailTrack::trains_near_point);
	ClassDB::bind_method(D_METHOD("set_arrivals", "rows", "offsets", "places", "adds", "frame"), &RailTrack::set_arrivals);
	ClassDB::bind_method(D_METHOD("arrivals", "target", "from"), &RailTrack::arrivals);
	ClassDB::bind_method(D_METHOD("platform_claims"), &RailTrack::platform_claims);
	ClassDB::bind_method(D_METHOD("is_red", "signal"), &RailTrack::is_red);
	ClassDB::bind_method(D_METHOD("distance_to_buffer", "edge", "dir", "head_s", "max"), &RailTrack::distance_to_buffer);
	ClassDB::bind_method(D_METHOD("next_signal", "edge", "dir", "head_s", "max"), &RailTrack::next_signal);
	ClassDB::bind_method(D_METHOD("last_distance"), &RailTrack::last_distance);
	ClassDB::bind_method(D_METHOD("last_signal"), &RailTrack::last_signal);
	ClassDB::bind_method(D_METHOD("distance_to_red", "edge", "dir", "head_s", "horizon"), &RailTrack::distance_to_red);
	ClassDB::bind_method(D_METHOD("distance_to_obstruction", "edge", "dir", "head_s", "horizon", "train"), &RailTrack::distance_to_obstruction);
	ClassDB::bind_method(D_METHOD("drive_scan", "edge", "dir", "head_s", "train", "speed", "max_speed", "service_decel", "signal_range"), &RailTrack::drive_scan);
	ClassDB::bind_method(D_METHOD("solve_stop", "block", "stop_dir", "stop_s"), &RailTrack::solve_stop);
	ClassDB::bind_method(D_METHOD("solved_entry", "solved", "edge", "dir"), &RailTrack::solved_entry);
	ClassDB::bind_method(D_METHOD("step_probe", "edge", "dir", "head_s", "distance", "train", "geographic"), &RailTrack::step_probe);
	ClassDB::bind_method(D_METHOD("occupancy_matches", "occupancy", "trains"), &RailTrack::occupancy_matches);
	ClassDB::bind_method(D_METHOD("claims_match", "directions"), &RailTrack::claims_match);
	ClassDB::bind_method(D_METHOD("signals_match", "signals"), &RailTrack::signals_match);
}

// --- static hand-over --------------------------------------------------------

void RailTrack::set_edges(const PackedStringArray &p_ids, const PackedInt32Array &p_a, const PackedInt32Array &p_b, const PackedFloat64Array &p_lengths, const PackedFloat64Array &p_speeds, const PackedInt32Array &p_allowed, const PackedInt64Array &p_hashes) {
	edge_platform.clear();
	const int count = p_ids.size();
	edge_ids = p_ids;
	edge_index.clear();
	edge_a.assign(p_a.ptr(), p_a.ptr() + count);
	edge_b.assign(p_b.ptr(), p_b.ptr() + count);
	edge_length.assign(p_lengths.ptr(), p_lengths.ptr() + count);
	edge_speed.assign(p_speeds.ptr(), p_speeds.ptr() + count);
	edge_hash.assign(p_hashes.ptr(), p_hashes.ptr() + count);
	edge_allowed.resize(count);
	for (int i = 0; i < count; i++) {
		edge_allowed[i] = (int8_t)p_allowed[i];
		edge_index.insert(p_ids[i], i);
	}
	occupant.assign(count, -1);
	claims.assign(count, 0);
	claimed.clear();
	stops_indexed = false;
}

void RailTrack::set_nodes(const PackedInt32Array &p_offsets, const PackedInt32Array &p_edges) {
	node_offsets.assign(p_offsets.ptr(), p_offsets.ptr() + p_offsets.size());
	node_edges.assign(p_edges.ptr(), p_edges.ptr() + p_edges.size());
	node_point.assign(node_offsets.empty() ? 0 : node_offsets.size() - 1, -1);
	stops_indexed = false;
}

void RailTrack::set_points(const PackedStringArray &p_ids, const PackedInt32Array &p_nodes, const PackedInt32Array &p_trunk, const PackedInt32Array &p_normal, const PackedInt32Array &p_reverse, const PackedFloat64Array &p_clearances, const Array &p_states) {
	points.clear();
	point_ids = p_ids;
	point_index.clear();
	points.resize(p_ids.size());
	for (int i = 0; i < p_ids.size(); i++) {
		points[i].trunk = p_trunk[i];
		points[i].normal = p_normal[i];
		points[i].reverse = p_reverse[i];
		points[i].node = p_nodes[i];
		points[i].clearance = p_clearances[i];
		points[i].state = p_states[i];
		node_point[p_nodes[i]] = i;
		point_index.insert(p_ids[i], i);
	}
	stops_indexed = false;
}

void RailTrack::set_signals(const PackedStringArray &p_ids, const PackedInt32Array &p_edges, const PackedInt32Array &p_dirs, const PackedFloat64Array &p_s, const PackedInt64Array &p_hashes, const PackedInt32Array &p_order) {
	const int count = p_ids.size();
	signal_ids = p_ids;
	signal_index.clear();
	signal_edge.assign(p_edges.ptr(), p_edges.ptr() + count);
	signal_s.assign(p_s.ptr(), p_s.ptr() + count);
	signal_hash.assign(p_hashes.ptr(), p_hashes.ptr() + count);
	signal_dir.resize(count);
	for (int i = 0; i < count; i++) {
		signal_dir[i] = (int8_t)p_dirs[i];
		signal_index.insert(p_ids[i], i);
	}
	signal_cleared.assign(count, 0);
	signal_owned.assign(count, 0);
	signal_owner.assign(count, String());
	signal_destination.assign(count, -1);
	signal_cancel.assign(count, 0);
	signal_route.assign(count, std::vector<RouteEntry>());
	routed.clear();
	routed_slot.assign(count, -1);
	// Signals on each (edge, dir), keeping the order the script lists them in.
	const size_t slots = edge_a.size() * 2;
	on_offsets.assign(slots + 1, 0);
	for (int i = 0; i < p_order.size(); i++) {
		const int32_t sig = p_order[i];
		on_offsets[on_key(signal_edge[sig], signal_dir[sig]) + 1]++;
	}
	for (size_t i = 0; i < slots; i++) {
		on_offsets[i + 1] += on_offsets[i];
	}
	on_signals.assign(p_order.size(), -1);
	std::vector<int32_t> fill(on_offsets.begin(), on_offsets.end() - 1);
	for (int i = 0; i < p_order.size(); i++) {
		const int32_t sig = p_order[i];
		on_signals[fill[on_key(signal_edge[sig], signal_dir[sig])]++] = sig;
	}
}

// --- helpers -----------------------------------------------------------------

int32_t RailTrack::edge_of(const String &p_edge) const {
	const int32_t *found = edge_index.getptr(p_edge);
	return found ? *found : -1;
}

inline bool RailTrack::point_reversed(int32_t p_point) const {
	const Dictionary &state = points[p_point].state;
	return (bool)state[keys().reversed];
}

// TrackGraph.next: the edge after `p_edge` in `p_dir`, following the points.
inline bool RailTrack::next(int32_t p_edge, int32_t p_dir, Step &r_step) const {
	const int32_t node = p_dir > 0 ? edge_b[p_edge] : edge_a[p_edge];
	int32_t out = -1;
	bool against = false;
	const int32_t point = node_point[node];
	if (point >= 0) {
		const Point &sw = points[point];
		const bool reversed = point_reversed(point);
		if (p_edge == sw.trunk) {
			out = reversed ? sw.reverse : sw.normal;
		} else {
			out = sw.trunk;
			against = (p_edge == sw.normal && reversed) || (p_edge == sw.reverse && !reversed);
		}
	} else {
		for (int32_t i = node_offsets[node]; i < node_offsets[node + 1]; i++) {
			if (node_edges[i] != p_edge) {
				out = node_edges[i];
				break;
			}
		}
	}
	if (out < 0) {
		return false;
	}
	const int32_t travel = edge_a[out] == node ? 1 : -1;
	if (edge_allowed[out] != 0 && edge_allowed[out] != travel) {
		return false;
	}
	r_step.edge = out;
	r_step.dir = travel;
	r_step.against = against;
	return true;
}

// RailWorld.is_red.
bool RailTrack::red(int32_t p_signal) const {
	const std::vector<RouteEntry> &route = signal_route[p_signal];
	if (!signal_cleared[p_signal] || route.empty() || signal_owned[p_signal]) {
		return true;
	}
	for (const RouteEntry &entry : route) {
		if (entry.edge >= 0 && occupant[entry.edge] >= 0) {
			return true;
		}
		if (entry.point >= 0 && point_reversed(entry.point) != entry.reversed) {
			return true;
		}
	}
	return false;
}

// --- dynamic state -----------------------------------------------------------

void RailTrack::store_signal(int32_t p_signal, bool p_cleared, bool p_owned, bool p_cancel, const Array &p_route) {
	signal_cleared[p_signal] = p_cleared;
	signal_owned[p_signal] = p_owned;
	signal_cancel[p_signal] = p_cancel;
	std::vector<RouteEntry> &route = signal_route[p_signal];
	route.clear();
	const Keys &k = keys();
	for (int i = 0; i < p_route.size(); i++) {
		const Dictionary entry = p_route[i];
		RouteEntry stored;
		stored.edge = edge_of(String(entry.get(k.edge, k.empty)));
		stored.dir = (int8_t)(int)entry.get(k.dir, 0);
		const String point = entry.get(k.point, k.empty);
		const int32_t *found = point.is_empty() ? nullptr : point_index.getptr(point);
		stored.point = found ? *found : -1;
		stored.reversed = (bool)entry.get(k.reversed, false);
		route.push_back(stored);
	}
	const int32_t slot = routed_slot[p_signal];
	if (!route.empty() && slot < 0) {
		routed_slot[p_signal] = (int32_t)routed.size();
		routed.push_back(p_signal);
	} else if (route.empty() && slot >= 0) {
		const int32_t moved = routed.back();
		routed[slot] = moved;
		routed_slot[moved] = slot;
		routed.pop_back();
		routed_slot[p_signal] = -1;
	}
}

void RailTrack::sync_signals(const Dictionary &p_signals) {
	for (int32_t sig : routed) {
		signal_route[sig].clear();
		routed_slot[sig] = -1;
	}
	routed.clear();
	std::fill(signal_cleared.begin(), signal_cleared.end(), (uint8_t)0);
	std::fill(signal_owned.begin(), signal_owned.end(), (uint8_t)0);
	std::fill(signal_owner.begin(), signal_owner.end(), String());
	std::fill(signal_destination.begin(), signal_destination.end(), -1);
	std::fill(signal_cancel.begin(), signal_cancel.end(), (uint8_t)0);
	const Keys &k = keys();
	const Array values = p_signals.values();
	for (int i = 0; i < values.size(); i++) {
		const Dictionary sig = values[i];
		const String sig_id = sig.get(k.id, k.empty);
		const int32_t *found = signal_index.getptr(sig_id);
		if (!found) {
			continue;
		}
		const String owner = sig.get(k.owner, k.empty);
		store_signal(*found, (bool)sig.get(k.cleared, false), !owner.is_empty(), (bool)sig.get(k.cancel, false), sig.get(k.route, Array()));
		signal_owner[*found] = owner;
		const String destination = sig.get(k.destination, k.empty);
		const int32_t *leads = signal_index.getptr(destination);
		signal_destination[*found] = leads ? *leads : -1;
	}
}

void RailTrack::set_signal(const String &p_id, bool p_cleared, bool p_owned, bool p_cancel, const Array &p_route) {
	const int32_t *found = signal_index.getptr(p_id);
	if (found) {
		store_signal(*found, p_cleared, p_owned, p_cancel, p_route);
	}
}

PackedInt32Array RailTrack::release_candidates() const {
	PackedInt32Array result;
	for (int32_t sig : listed) {
		if (signal_route[sig].empty() || signal_owned[sig] || signal_cancel[sig]) {
			result.push_back(sig);
		}
	}
	return result;
}

void RailTrack::set_signal_link(const String &p_id, const String &p_owner, const String &p_destination) {
	const int32_t *found = signal_index.getptr(p_id);
	if (found) {
		signal_owner[*found] = p_owner;
		const int32_t *destination = signal_index.getptr(p_destination);
		signal_destination[*found] = destination ? *destination : -1;
	}
}

PackedFloat64Array RailTrack::approach_signals(const String &p_edge, int p_dir, double p_head_s, double p_range, const String &p_train) const {
	PackedFloat64Array result;
	const int32_t edge = edge_of(p_edge);
	if (edge < 0) {
		return result;
	}
	double distance = 0.0;
	int32_t next = walk_signal(edge, p_dir, p_head_s, p_range, distance);
	int32_t seen[64];
	int count = 0;
	for (int i = 0; i < 64; i++) {
		if (next < 0) {
			break;
		}
		bool repeated = false;
		for (int n = 0; n < count; n++) {
			if (seen[n] == next) {
				repeated = true;
				break;
			}
		}
		if (repeated) {
			break;
		}
		seen[count++] = next;
		const String &owner = signal_owner[next];
		if (!owner.is_empty() && owner != p_train) {
			break;
		}
		result.push_back(next);
		result.push_back(distance);
		if (!signal_automatic[next]) {
			break;
		}
		const std::vector<RouteEntry> &route = signal_route[next];
		if (!signal_cleared[next] || route.empty() || !owner.is_empty()) {
			break;
		}
		bool blocked = false;
		for (const RouteEntry &entry : route) {
			if ((entry.edge >= 0 && occupant[entry.edge] >= 0) || (entry.point >= 0 && point_reversed(entry.point) != entry.reversed)) {
				blocked = true;
				break;
			}
		}
		if (blocked) {
			break;
		}
		const int32_t destination = signal_destination[next];
		if (destination < 0) {
			break;
		}
		// Signals sit before edge ends. Include that remaining distance too.
		const int32_t sig_edge = signal_edge[next];
		const int32_t sig_dir = signal_dir[next];
		double onward = distance + absf(exit_s(sig_edge, sig_dir) - signal_s[next]);
		if (signal_edge[destination] == sig_edge) {
			onward = distance + (signal_s[destination] - signal_s[next]) * sig_dir;
		} else {
			for (const RouteEntry &entry : route) {
				if (entry.edge < 0) {
					continue;
				}
				const bool last = entry.edge == signal_edge[destination];
				onward += absf((last ? signal_s[destination] : exit_s(entry.edge, entry.dir)) - entry_s(entry.edge, entry.dir));
				if (last) {
					break;
				}
			}
		}
		if (onward <= distance) {
			break;
		}
		next = destination;
		distance = onward;
	}
	return result;
}

void RailTrack::set_signal_flags(const String &p_id, bool p_cleared, bool p_owned) {
	const int32_t *found = signal_index.getptr(p_id);
	if (found) {
		signal_cleared[*found] = p_cleared;
		signal_owned[*found] = p_owned;
	}
}

// The script's fingerprint of every locked route (RailWorld._route_stamp) plus
// its cleared and owned flags, computed from the mirror. RailWorld compares it
// with the same sum over the script signals at the start of every step.
int64_t RailTrack::signal_stamp() const {
	uint64_t total = 0;
	for (int32_t sig : routed) {
		const std::vector<RouteEntry> &route = signal_route[sig];
		const int64_t last = route.back().edge >= 0 ? edge_hash[route.back().edge] : 0;
		const int64_t stamp = (signal_hash[sig] ^ ((int64_t)route.size() * 7919)) + last * 31 + ((int64_t)route[0].dir + 2) * 131;
		total += (uint64_t)stamp;
		if (signal_cleared[sig]) {
			total += 5308455;
		}
		if (signal_owned[sig]) {
			total += 39083849;
		}
		if (signal_cancel[sig]) {
			total += 7481;
		}
	}
	return (int64_t)total;
}

// The loop at the top of RailWorld.step, the same integers: for every signal with
// a route, (str(id).hash() ^ (size * 7919)) + str(last edge).hash() * 31 +
// (int(first dir) + 2) * 131, and its cleared/owned/cancel terms. Read from the
// script's dictionaries, not the mirror, so a route changed behind the world's
// back is still seen. Wrapping 64-bit sums, as GDScript's int.
// Read without copying: each signal through the array's own Variant, and its
// route as a Variant (an Array is "true" when it is not empty). Copying every
// dictionary and route into godot-cpp objects cost about 450 us a call.
PackedInt64Array RailTrack::script_route_stamp(const Dictionary &p_signals) const {
	const Keys &k = keys();
	uint64_t route_total = 0;
	uint64_t flag_total = 0;
	int64_t routed_count = 0;
	const Array values = p_signals.values();
	const int64_t n = values.size();
	for (int64_t i = 0; i < n; i++) {
		const Variant &sig = values[i];
		const Variant route_value = sig.get(k.route);
		if (!route_value.booleanize()) {
			continue;
		}
		const Array route = route_value;
		routed_count++;
		const Variant &first = route[0];
		const Variant &last = route[route.size() - 1];
		const uint64_t id_hash = (uint64_t)String(sig.get(k.id)).hash();
		const uint64_t last_hash = (uint64_t)String(last.get(k.edge)).hash();
		const int64_t dir = (int64_t)first.get(k.dir);
		route_total += (id_hash ^ ((uint64_t)route.size() * 7919u)) + last_hash * 31u + (uint64_t)(dir + 2) * 131u;
		if (sig.get(k.cleared).booleanize()) {
			flag_total += 5308455;
		}
		if (sig.get(k.owner).booleanize()) {
			flag_total += 39083849;
		}
		if (sig.get(k.cancel).booleanize()) {
			flag_total += 7481;
		}
	}
	PackedInt64Array result;
	result.append((int64_t)route_total);
	result.append(routed_count);
	result.append((int64_t)flag_total);
	return result;
}

void RailTrack::list_routed(const Dictionary &p_signals, Dictionary p_target) const {
	const Keys &k = keys();
	p_target.clear();
	const Array values = p_signals.values();
	const int64_t n = values.size();
	for (int64_t i = 0; i < n; i++) {
		const Variant &sig = values[i];
		if (sig.get(k.route).booleanize()) {
			p_target[sig.get(k.id)] = sig;
		}
	}
}

void RailTrack::set_sections(const PackedStringArray &p_names, const PackedInt32Array &p_edge_sections, const PackedInt32Array &p_automatic) {
	section_names = p_names;
	edge_section.assign(p_edge_sections.ptr(), p_edge_sections.ptr() + p_edge_sections.size());
	signal_automatic.assign(signal_edge.size(), 0);
	for (int i = 0; i < p_automatic.size(); i++) {
		signal_automatic[p_automatic[i]] = 1;
	}
	listed.clear();
	is_listed.assign(signal_edge.size(), 0);
	edge_claim.assign(edge_a.size(), -1);
	point_claim.assign(points.size(), -1);
	point_claimed.clear();
	section_dir.assign(p_names.size(), 0);
	section_order.clear();
	section_claims.assign(p_names.size() * 2, std::vector<int32_t>());
}

void RailTrack::list_routes(const PackedStringArray &p_signals) {
	for (int32_t sig : listed) {
		is_listed[sig] = 0;
	}
	listed.clear();
	for (int i = 0; i < p_signals.size(); i++) {
		const int32_t *found = signal_index.getptr(p_signals[i]);
		if (found && !is_listed[*found]) {
			is_listed[*found] = 1;
			listed.push_back(*found);
		}
	}
}

void RailTrack::list_route(const String &p_signal) {
	const int32_t *found = signal_index.getptr(p_signal);
	if (found && !is_listed[*found]) {
		is_listed[*found] = 1;
		listed.push_back(*found);
	}
}

void RailTrack::unlist_route(const String &p_signal) {
	const int32_t *found = signal_index.getptr(p_signal);
	if (found && is_listed[*found]) {
		is_listed[*found] = 0;
		for (size_t i = 0; i < listed.size(); i++) {
			if (listed[i] == *found) {
				listed.erase(listed.begin() + i);
				break;
			}
		}
	}
}

// RailWorld._route_stamp.
inline int64_t RailTrack::route_stamp(int32_t p_signal) const {
	const std::vector<RouteEntry> &route = signal_route[p_signal];
	if (route.empty()) {
		return 0;
	}
	const int64_t last = route.back().edge >= 0 ? edge_hash[route.back().edge] : 0;
	return (signal_hash[p_signal] ^ ((int64_t)route.size() * 7919)) + last * 31 + ((int64_t)route[0].dir + 2) * 131;
}

int64_t RailTrack::rebuild_index(bool p_plain) {
	for (int32_t edge : claimed) {
		claims[edge] = 0;
		edge_claim[edge] = -1;
	}
	claimed.clear();
	for (int32_t point : point_claimed) {
		point_claim[point] = -1;
	}
	point_claimed.clear();
	for (int32_t section : section_order) {
		section_dir[section] = 0;
		section_claims[section * 2].clear();
		section_claims[section * 2 + 1].clear();
	}
	section_order.clear();
	uint64_t stamp = 0;
	const size_t count = p_plain ? signal_route.size() : listed.size();
	for (size_t n = 0; n < count; n++) {
		const int32_t sig = p_plain ? (int32_t)n : listed[n];
		const std::vector<RouteEntry> &route = signal_route[sig];
		if (route.empty()) {
			continue;
		}
		stamp += (uint64_t)route_stamp(sig);
		for (const RouteEntry &entry : route) {
			if (entry.edge < 0) {
				continue;
			}
			if (!claims[entry.edge]) {
				claimed.push_back(entry.edge);
			}
			edge_claim[entry.edge] = sig;
			claims[entry.edge] |= entry.dir > 0 ? 1 : 2;
			if (entry.point >= 0) {
				if (point_claim[entry.point] < 0) {
					point_claimed.push_back(entry.point);
				}
				point_claim[entry.point] = sig;
			}
			const int32_t section = edge_section[entry.edge];
			if (section >= 0 && !signal_automatic[sig]) {
				if (section_dir[section] == 0) {
					section_order.push_back(section);
				}
				section_dir[section] = entry.dir;
				std::vector<int32_t> &holders = section_claims[section * 2 + (entry.dir > 0 ? 1 : 0)];
				bool present = false;
				for (int32_t holder : holders) {
					if (holder == sig) {
						present = true;
						break;
					}
				}
				if (!present) {
					holders.push_back(sig);
				}
			}
		}
	}
	return (int64_t)stamp;
}

// The lookup in RailWorld.route_reason: the signal holding the edge, else the
// one holding the point, else -1.
int RailTrack::claim_conflict(const String &p_edge, const String &p_point) const {
	const int32_t edge = edge_of(p_edge);
	if (edge >= 0 && edge_claim[edge] >= 0) {
		return edge_claim[edge];
	}
	if (p_point.is_empty()) {
		return -1;
	}
	const int32_t *point = point_index.getptr(p_point);
	return point ? point_claim[*point] : -1;
}

// RailWorld.conflicting_signals, as signal indices in the script's order.
PackedInt32Array RailTrack::conflicting(const String &p_edge, const String &p_point, int p_dir, const String &p_excluded) const {
	PackedInt32Array result;
	const int32_t *excluded_found = signal_index.getptr(p_excluded);
	const int32_t excluded = excluded_found ? *excluded_found : -1;
	const int32_t edge = edge_of(p_edge);
	const int32_t *point = p_point.is_empty() ? nullptr : point_index.getptr(p_point);
	int32_t first[2] = { edge >= 0 ? edge_claim[edge] : -1, point ? point_claim[*point] : -1 };
	for (int32_t sig : first) {
		if (sig >= 0 && sig != excluded && !result.has(sig)) {
			result.push_back(sig);
		}
	}
	const int32_t section = edge >= 0 ? edge_section[edge] : -1;
	if (section >= 0) {
		for (int32_t sig : section_claims[section * 2 + (-p_dir > 0 ? 1 : 0)]) {
			if (sig != excluded && !result.has(sig)) {
				result.push_back(sig);
			}
		}
	}
	return result;
}

// RailWorld.single_line_directions: the locked direction of every single-line
// section, from the route index and then from the trains standing on it.
Dictionary RailTrack::single_line_directions() const {
	Dictionary result;
	for (int32_t section : section_order) {
		result[section_names[section]] = (int64_t)section_dir[section];
	}
	for (size_t train = 0; train < train_path.size(); train++) {
		const std::vector<int32_t> &edges = train_path[train];
		for (size_t i = 0; i < edges.size(); i++) {
			const int32_t section = edge_section[edges[i]];
			if (section >= 0) {
				result[section_names[section]] = (int64_t)train_dirs[train][i];
			}
		}
	}
	return result;
}

void RailTrack::export_index(Dictionary p_edges, Dictionary p_points, Dictionary p_directions, Dictionary p_sections, Dictionary p_section_directions) const {
	p_edges.clear();
	p_points.clear();
	p_directions.clear();
	p_sections.clear();
	p_section_directions.clear();
	for (int32_t edge : claimed) {
		p_edges[edge_ids[edge]] = signal_ids[edge_claim[edge]];
		p_directions[edge_ids[edge]] = (int64_t)claims[edge];
	}
	for (int32_t point : point_claimed) {
		p_points[point_ids[point]] = signal_ids[point_claim[point]];
	}
	for (int32_t section : section_order) {
		p_section_directions[section_names[section]] = (int64_t)section_dir[section];
		for (int side = 0; side < 2; side++) {
			const std::vector<int32_t> &holders = section_claims[section * 2 + side];
			if (holders.empty()) {
				continue;
			}
			Dictionary held;
			for (int32_t sig : holders) {
				held[signal_ids[sig]] = true;
			}
			p_sections[section_names[section] + String(":") + String::num_int64(side ? 1 : -1)] = held;
		}
	}
}

bool RailTrack::index_matches(const Dictionary &p_edges, const Dictionary &p_points, const Dictionary &p_sections, const Dictionary &p_section_directions, const Array &p_listed) const {
	if ((int64_t)listed.size() != p_listed.size()) {
		return false;
	}
	for (size_t i = 0; i < listed.size(); i++) {
		const int32_t *found = signal_index.getptr(String(p_listed[(int)i]));
		if (!found || *found != listed[i]) {
			return false;
		}
	}
	if ((int64_t)claimed.size() != p_edges.size() || (int64_t)point_claimed.size() != p_points.size() || (int64_t)section_order.size() != p_section_directions.size()) {
		return false;
	}
	const Array edges = p_edges.keys();
	for (int i = 0; i < edges.size(); i++) {
		const int32_t edge = edge_of(String(edges[i]));
		const int32_t *sig = signal_index.getptr(String(p_edges[edges[i]]));
		if (edge < 0 || !sig || edge_claim[edge] != *sig) {
			return false;
		}
	}
	const Array held = p_points.keys();
	for (int i = 0; i < held.size(); i++) {
		const int32_t *point = point_index.getptr(String(held[i]));
		const int32_t *sig = signal_index.getptr(String(p_points[held[i]]));
		if (!point || !sig || point_claim[*point] != *sig) {
			return false;
		}
	}
	const Array sections = p_section_directions.keys();
	for (int i = 0; i < sections.size(); i++) {
		const int32_t section = section_order[i];
		if (section_names[section] != String(sections[i]) || section_dir[section] != (int)p_section_directions[sections[i]]) {
			return false;
		}
	}
	int64_t groups = 0;
	for (size_t slot = 0; slot < section_claims.size(); slot++) {
		const std::vector<int32_t> &holders = section_claims[slot];
		if (holders.empty()) {
			continue;
		}
		groups++;
		const String key = section_names[(int)(slot / 2)] + String(":") + String::num_int64(slot % 2 ? 1 : -1);
		if (!p_sections.has(key)) {
			return false;
		}
		const Dictionary expected = p_sections[key];
		const Array ids = expected.keys();
		if ((int64_t)holders.size() != ids.size()) {
			return false;
		}
		for (size_t i = 0; i < holders.size(); i++) {
			const int32_t *sig = signal_index.getptr(String(ids[(int)i]));
			if (!sig || *sig != holders[i]) {
				return false;
			}
		}
	}
	return groups == p_sections.size();
}

// RailWorld._direction_claims, rebuilt when the script rebuilds its route index.
void RailTrack::rebuild_claims() {
	for (int32_t edge : claimed) {
		claims[edge] = 0;
	}
	claimed.clear();
	for (int32_t sig : routed) {
		for (const RouteEntry &entry : signal_route[sig]) {
			if (entry.edge < 0) {
				continue;
			}
			if (!claims[entry.edge]) {
				claimed.push_back(entry.edge);
			}
			claims[entry.edge] |= entry.dir > 0 ? 1 : 2;
		}
	}
}

void RailTrack::convert_path(const Array &p_path, std::vector<int32_t> &r_edges, std::vector<int8_t> &r_dirs) const {
	r_edges.clear();
	r_dirs.clear();
	const Keys &k = keys();
	for (int i = 0; i < p_path.size(); i++) {
		const Dictionary segment = p_path[i];
		const int32_t edge = edge_of(String(segment[k.edge]));
		if (edge >= 0) {
			r_edges.push_back(edge);
			r_dirs.push_back((int8_t)(int)segment[k.dir]);
		}
	}
}

// RailWorld.occupancy over the active trains, in their order: the last train
// listed on an edge holds it.
void RailTrack::sync_trains(const Array &p_trains) {
	std::fill(occupant.begin(), occupant.end(), -1);
	train_index.clear();
	train_path.resize(p_trains.size());
	train_dirs.resize(p_trains.size());
	train_head.assign(p_trains.size(), 0.0);
	train_length.assign(p_trains.size(), 0.0);
	const Keys &k = keys();
	for (int i = 0; i < p_trains.size(); i++) {
		Object *train = p_trains[i];
		train_path[i].clear();
		train_dirs[i].clear();
		if (train == nullptr) {
			continue;
		}
		train_index.insert(String(train->get(k.train_id)), i);
		convert_path(train->get(k.path), train_path[i], train_dirs[i]);
		train_head[i] = train->get(k.head_s);
		train_length[i] = train->get(k.length);
		for (int32_t edge : train_path[i]) {
			occupant[edge] = i;
		}
	}
}

// The occupancy update in RailWorld.step after a train moved: free the edges it
// held, then take every edge it is on now.
void RailTrack::move_train(int p_train, const Array &p_path, double p_head_s) {
	if (p_train < 0 || (size_t)p_train >= train_path.size()) {
		return;
	}
	train_head[p_train] = p_head_s;
	std::vector<int32_t> &held = train_path[p_train];
	for (int32_t edge : held) {
		if (occupant[edge] == p_train) {
			occupant[edge] = -1;
		}
	}
	// A path is contiguous from its head: the same head edge and the same
	// number of edges is the same set of edges.
	bool same = !held.empty() && (size_t)p_path.size() == held.size();
	if (same) {
		const Dictionary head = p_path[0];
		same = edge_of(String(head[keys().edge])) == held[0];
	}
	if (!same) {
		convert_path(p_path, held, train_dirs[p_train]);
	}
	for (int32_t edge : held) {
		occupant[edge] = p_train;
	}
}

// RailWorld._train_near_switch: does any part of the train stand inside the
// clearance zone of the point?
bool RailTrack::near_point(int32_t p_train, int32_t p_point) const {
	const std::vector<int32_t> &edges = train_path[p_train];
	const std::vector<int8_t> &dirs = train_dirs[p_train];
	const int32_t node = points[p_point].node;
	const double zone = points[p_point].clearance;
	const double head = train_head[p_train];
	double remaining = train_length[p_train];
	for (size_t i = 0; i < edges.size(); i++) {
		const int32_t edge = edges[i];
		const int32_t dir = dirs[i];
		const double start = i == 0 ? head : exit_s(edge, dir);
		const double available = i == 0 ? absf(head - entry_s(edge, dir)) : edge_length[edge];
		const double covered = minf(remaining, available);
		const double end = start - dir * covered;
		if ((edge_a[edge] == node && minf(start, end) < zone) || (edge_b[edge] == node && maxf(start, end) > edge_length[edge] - zone)) {
			return true;
		}
		remaining -= covered;
	}
	return false;
}

int RailTrack::train_near_point(const String &p_train, const String &p_point) const {
	const int32_t *train = train_index.getptr(p_train);
	const int32_t *point = point_index.getptr(p_point);
	if (!train || !point) {
		return -1;
	}
	return near_point(*train, *point) ? 1 : 0;
}

PackedInt32Array RailTrack::trains_near_point(const String &p_point) const {
	PackedInt32Array result;
	const int32_t *point = point_index.getptr(p_point);
	if (!point) {
		return result;
	}
	for (size_t train = 0; train < train_path.size(); train++) {
		if (near_point((int32_t)train, *point)) {
			result.push_back((int32_t)train);
		}
	}
	return result;
}

Dictionary RailTrack::platform_claims() const {
	Dictionary result;
	if ((int64_t)edge_platform.size() != edge_ids.size()) {
		edge_platform.assign((size_t)edge_ids.size(), 0);
	}
	for (int32_t sig : listed) {
		for (const RouteEntry &part : signal_route[sig]) {
			uint8_t &kind = edge_platform[part.edge];
			if (kind == 0) {
				kind = edge_ids[part.edge].get_slice("_P", 1).is_valid_int() ? 2 : 1;
			}
			if (kind == 2) {
				result[edge_ids[part.edge]] = sig;
			}
		}
	}
	return result;
}

// --- arrival estimates ---------------------------------------------------------

void RailTrack::set_arrivals(const PackedFloat64Array &p_rows, const PackedInt32Array &p_offsets, const PackedFloat64Array &p_places, const PackedFloat64Array &p_adds, const PackedFloat64Array &p_frame) {
	arrival_rows = p_rows;
	arrival_offsets = p_offsets;
	arrival_places = p_places;
	arrival_adds = p_adds;
	arrival_frame = p_frame;
}

// LineFrames.seen.
double RailTrack::frame_seen(double p_x, double p_from) const {
	if (arrival_frame.size() < 4) {
		return p_x;
	}
	const double *f = arrival_frame.ptr();
	const double base = f[0], length = f[1], north = f[2], south = f[3];
	const double limit = base - 20000.0;
	const bool x_on = p_x >= limit;
	if (x_on == (p_from >= limit)) {
		return p_x;
	}
	if (!x_on) {
		if (p_x >= south) {
			return base + length + (p_x - south);
		}
		return base - std::fabs(p_x - north);
	}
	const double along = p_x - base;
	if (p_from >= south) {
		return south - (length - along);
	}
	return north - along;
}

// DispatchPrediction.travel_seconds.
static double travel_seconds(double p_distance, double p_speed, double p_limit, double p_accel) {
	if (!std::isfinite(p_distance)) {
		return std::numeric_limits<double>::infinity();
	}
	if (p_distance <= 0) {
		return 0.0;
	}
	const double v = p_limit > 1.0 ? p_limit : 1.0;
	const double initial = p_speed < 0.0 ? 0.0 : (p_speed > v ? v : p_speed);
	const double scaled = p_accel * .65;
	const double a = scaled > .08 ? scaled : .08;
	const double ramp = (v * v - initial * initial) / (2 * a);
	if (p_distance <= ramp) {
		return (std::sqrt(initial * initial + 2 * a * p_distance) - initial) / a;
	}
	return (v - initial) / a + (p_distance - ramp) / v;
}

PackedFloat64Array RailTrack::arrivals(double p_target, double p_from) const {
	PackedFloat64Array result;
	const int64_t count = arrival_rows.size() / 8;
	if (arrival_offsets.size() != count + 1) {
		return result;
	}
	result.resize(count * 2);
	double *out = result.ptrw();
	const double *rows = arrival_rows.ptr();
	const int32_t *offsets = arrival_offsets.ptr();
	const double *places = arrival_places.ptr();
	const double *adds = arrival_adds.ptr();
	for (int64_t i = 0; i < count; i++) {
		const double *row = rows + i * 8;
		const double at = row[0], direction = row[2];
		out[count + i] = frame_seen(row[1], p_from);
		const double target = frame_seen(p_target, at);
		const double distance = (target - at) * direction;
		if (distance < -row[3] - 500) {
			out[i] = std::numeric_limits<double>::infinity();
			continue;
		}
		if (std::fabs(target - at) < 500) {
			out[i] = 0.0;
			continue;
		}
		double seconds = travel_seconds(distance > 0 ? distance : 0.0, row[4], row[5], row[6]);
		if (row[7] >= 0) {
			seconds += row[7];
			for (int32_t k = offsets[i]; k < offsets[i + 1]; k++) {
				if ((target - places[k]) * direction <= 500) {
					break;
				}
				if ((places[k] - at) * direction <= 100) {
					continue;
				}
				seconds += adds[k];
			}
		}
		out[i] = seconds;
	}
	return result;
}

// --- walks -------------------------------------------------------------------

// RailWorld.distance_to_buffer.
double RailTrack::walk_buffer(int32_t p_edge, int32_t p_dir, double p_head_s, double p_max) const {
	int32_t edge = p_edge, dir = p_dir;
	double d = absf(exit_s(edge, dir) - p_head_s);
	Step step;
	while (d < p_max) {
		if (!next(edge, dir, step)) {
			return d;
		}
		edge = step.edge;
		dir = step.dir;
		d += edge_length[edge];
	}
	return INF;
}

// RailWorld.next_signal. Returns the signal index or -1.
int32_t RailTrack::walk_signal(int32_t p_edge, int32_t p_dir, double p_head_s, double p_max, double &r_distance) const {
	double travelled = 0.0;
	int32_t edge = p_edge, dir = p_dir;
	double from_s = p_head_s;
	Step step;
	for (int i = 0; i < 64; i++) {
		int32_t best = -1;
		double best_d = INF;
		const int32_t key = on_key(edge, dir);
		for (int32_t n = on_offsets[key]; n < on_offsets[key + 1]; n++) {
			const int32_t sig = on_signals[n];
			const double d = (signal_s[sig] - from_s) * dir;
			if (d >= 0.0 && d < best_d && travelled + d <= p_max) {
				best = sig;
				best_d = d;
			}
		}
		if (best >= 0) {
			r_distance = travelled + best_d;
			return best;
		}
		travelled += absf(exit_s(edge, dir) - from_s);
		if (travelled > p_max) {
			return -1;
		}
		if (!next(edge, dir, step)) {
			return -1;
		}
		edge = step.edge;
		dir = step.dir;
		from_s = entry_s(edge, dir);
	}
	return -1;
}

// RailWorld._distance_to_red.
double RailTrack::walk_red(int32_t p_edge, int32_t p_dir, double p_head_s, double p_horizon) const {
	int32_t edge = p_edge, dir = p_dir;
	double from_s = p_head_s;
	double distance = 0.0;
	Step step;
	const size_t limit = edge_a.size();
	for (size_t i = 0; i < limit; i++) {
		const int32_t key = on_key(edge, dir);
		for (int32_t n = on_offsets[key]; n < on_offsets[key + 1]; n++) {
			const int32_t sig = on_signals[n];
			const double ahead = (signal_s[sig] - from_s) * dir;
			if (ahead >= 0 && red(sig)) {
				return distance + ahead;
			}
		}
		distance += absf(exit_s(edge, dir) - from_s);
		if (!next(edge, dir, step) || distance > p_horizon) {
			return INF;
		}
		edge = step.edge;
		dir = step.dir;
		from_s = entry_s(edge, dir);
	}
	return INF;
}

// RailWorld._distance_to_obstruction (the walking branch).
double RailTrack::walk_obstruction(int32_t p_edge, int32_t p_dir, double p_head_s, double p_horizon, int32_t p_train) const {
	int32_t edge = p_edge, dir = p_dir;
	double distance = absf(exit_s(edge, dir) - p_head_s);
	Step step;
	const size_t limit = edge_a.size();
	for (size_t i = 0; i < limit; i++) {
		if (distance > p_horizon) {
			return INF;
		}
		if (!next(edge, dir, step)) {
			return INF;
		}
		const int32_t holder = occupant[step.edge];
		if (holder >= 0 && holder != p_train) {
			return distance;
		}
		if (step.against) {
			return distance;
		}
		if (claims[step.edge] & (step.dir > 0 ? 2 : 1)) {
			return distance;
		}
		edge = step.edge;
		dir = step.dir;
		distance += edge_length[edge];
	}
	return INF;
}

// --- queries -----------------------------------------------------------------

bool RailTrack::is_red(const String &p_signal) const {
	const int32_t *found = signal_index.getptr(p_signal);
	return found ? red(*found) : true;
}

double RailTrack::distance_to_buffer(const String &p_edge, int p_dir, double p_head_s, double p_max) const {
	const int32_t edge = edge_of(p_edge);
	return edge < 0 ? INF : walk_buffer(edge, p_dir, p_head_s, p_max);
}

int RailTrack::next_signal(const String &p_edge, int p_dir, double p_head_s, double p_max) const {
	const int32_t edge = edge_of(p_edge);
	tl_signal = edge < 0 ? -1 : walk_signal(edge, p_dir, p_head_s, p_max, tl_distance);
	return tl_signal;
}

double RailTrack::last_distance() const {
	return tl_distance;
}

int RailTrack::last_signal() const {
	return tl_signal;
}

double RailTrack::distance_to_red(const String &p_edge, int p_dir, double p_head_s, double p_horizon) const {
	const int32_t edge = edge_of(p_edge);
	return edge < 0 ? INF : walk_red(edge, p_dir, p_head_s, p_horizon);
}

double RailTrack::distance_to_obstruction(const String &p_edge, int p_dir, double p_head_s, double p_horizon, const String &p_train) const {
	const int32_t edge = edge_of(p_edge);
	if (edge < 0) {
		return INF;
	}
	const int32_t *train = train_index.getptr(p_train);
	return walk_obstruction(edge, p_dir, p_head_s, p_horizon, train ? *train : -1);
}

// Everything RailWorld._drive_automatic reads from the track ahead, in one call:
// [0] horizon  [1] distance to buffer  [2] next signal index (-1 none)
// [3] its distance  [4] 1 if it is red  [5] distance to the first red signal
// [6] distance to an obstruction  [7] envelope target speed  [8] 1 if must brake.
// Empty when the train or its head edge is unknown: the caller uses the script.
PackedFloat64Array RailTrack::drive_scan(const String &p_edge, int p_dir, double p_head_s, const String &p_train, double p_speed, double p_max_speed, double p_service_decel, double p_signal_range) const {
	PackedFloat64Array result;
	const int32_t head = edge_of(p_edge);
	const int32_t *found = train_index.getptr(p_train);
	if (head < 0 || !found) {
		return result;
	}
	const int32_t train = *found;
	// RailWorld.speed_limit_for.
	double line_limit = INF;
	for (int32_t edge : train_path[train]) {
		line_limit = minf(line_limit, edge_speed[edge]);
	}
	// AutomaticControl.horizon.
	const double fastest = maxf(p_speed, minf(p_max_speed, line_limit));
	const double lookahead = maxf(1000.0, fastest * fastest / (2.0 * p_service_decel * COMFORT_FRACTION) + fastest * ANTICIPATION_SECONDS + 100.0);
	// AutomaticControl.speed_envelope.
	double target = maxf(0.0, minf(line_limit, p_max_speed) - LIMIT_MARGIN);
	bool must_brake = false;
	{
		if (tl_visited.size() != edge_a.size() * 2) {
			tl_visited.assign(edge_a.size() * 2, 0);
			tl_visit = 0;
		}
		if (++tl_visit == 0) {
			std::fill(tl_visited.begin(), tl_visited.end(), 0u);
			tl_visit = 1;
		}
		int32_t edge = head, dir = p_dir;
		double distance = absf(exit_s(edge, dir) - p_head_s);
		Step step;
		while (distance <= lookahead) {
			if (!next(edge, dir, step)) {
				break;
			}
			const int32_t key = on_key(step.edge, step.dir);
			if (tl_visited[key] == tl_visit) {
				break;
			}
			tl_visited[key] = tl_visit;
			const double posted_limit = edge_speed[step.edge];
			const double limit = maxf(0.0, posted_limit - LIMIT_MARGIN);
			const double before_board = maxf(0.0, distance - 12.0);
			// curve(t, before_board, limit)
			const double usable = maxf(0.0, before_board - p_speed * ANTICIPATION_SECONDS);
			target = minf(target, std::sqrt(limit * limit + 2.0 * p_service_decel * COMFORT_FRACTION * usable));
			// urgent(t, distance, posted_limit)
			const double required = maxf(0.0, p_speed * p_speed - posted_limit * posted_limit);
			must_brake = must_brake || required > 2.0 * p_service_decel * .8 * maxf(.01, distance);
			edge = step.edge;
			dir = step.dir;
			distance += edge_length[edge];
		}
	}
	double signal_distance = 0.0;
	const int32_t signal = walk_signal(head, p_dir, p_head_s, p_signal_range, signal_distance);
	result.resize(9);
	double *out = result.ptrw();
	out[0] = lookahead;
	out[1] = walk_buffer(head, p_dir, p_head_s, lookahead);
	out[2] = signal;
	out[3] = signal_distance;
	out[4] = signal >= 0 && red(signal) ? 1.0 : 0.0;
	out[5] = walk_red(head, p_dir, p_head_s, lookahead);
	out[6] = walk_obstruction(head, p_dir, p_head_s, lookahead, train);
	out[7] = target;
	out[8] = must_brake ? 1.0 : 0.0;
	return result;
}

// The two probes RailWorld._step_train makes before moving a train `p_distance`
// metres: the obstruction within reach (returned), then the next signal within
// the distance it may still move (last_signal / last_distance).
double RailTrack::step_probe(const String &p_edge, int p_dir, double p_head_s, double p_distance, const String &p_train, bool p_geographic) const {
	const int32_t edge = edge_of(p_edge);
	if (edge < 0) {
		tl_signal = -1;
		return INF;
	}
	const int32_t *train = train_index.getptr(p_train);
	const double obstruction = walk_obstruction(edge, p_dir, p_head_s, p_distance + 1.0, train ? *train : -1);
	double d = p_distance;
	if (d >= obstruction - 0.1) {
		d = maxf(0.0, obstruction - 0.1);
	}
	double range = d + 1.0;
	if (p_geographic && range == 5000.0) {
		range = 25000.0;
	}
	tl_signal = walk_signal(edge, p_dir, p_head_s, range, tl_distance);
	return obstruction;
}

// RouteDistances._index: for every state, the states that lead onto it.
void RailTrack::index_stops() const {
	const size_t edges = edge_a.size();
	std::vector<std::vector<std::pair<int32_t, double>>> incoming(edges * 2);
	for (size_t id = 0; id < edges; id++) {
		for (int direction = -1; direction <= 1; direction += 2) {
			if (edge_allowed[id] != 0 && edge_allowed[id] != direction) {
				continue;
			}
			const int32_t node = direction > 0 ? edge_b[id] : edge_a[id];
			int32_t exits[2] = { -1, -1 };
			const int32_t *begin = nullptr, *end = nullptr;
			const int32_t point = node_point[node];
			if (point >= 0) {
				if ((int32_t)id == points[point].trunk) {
					exits[0] = points[point].normal;
					exits[1] = points[point].reverse;
					begin = exits;
					end = exits + 2;
				} else {
					exits[0] = points[point].trunk;
					begin = exits;
					end = exits + 1;
				}
			} else {
				begin = node_edges.data() + node_offsets[node];
				end = node_edges.data() + node_offsets[node + 1];
			}
			for (const int32_t *other = begin; other != end; other++) {
				if (*other == (int32_t)id) {
					continue;
				}
				const int32_t travel = edge_a[*other] == node ? 1 : -1;
				if (edge_allowed[*other] != 0 && edge_allowed[*other] != travel) {
					continue;
				}
				incoming[*other * 2 + (travel > 0 ? 1 : 0)].push_back(std::make_pair((int32_t)(id * 2 + (direction > 0 ? 1 : 0)), edge_length[id]));
			}
		}
	}
	incoming_offsets.assign(edges * 2 + 1, 0);
	incoming_from.clear();
	incoming_length.clear();
	for (size_t state = 0; state < edges * 2; state++) {
		for (const std::pair<int32_t, double> &entry : incoming[state]) {
			incoming_from.push_back(entry.first);
			incoming_length.push_back(entry.second);
		}
		incoming_offsets[state + 1] = (int32_t)incoming_from.size();
	}
	stops_indexed = true;
}

// RouteDistances._solve for one stop: the distance from the entry of every
// state to the stop, INF where it cannot be reached. Empty when the block is
// unknown. The script keeps the result in its own cache.
PackedFloat64Array RailTrack::solve_stop(const String &p_block, int p_stop_dir, double p_stop_s) const {
	PackedFloat64Array result;
	const int32_t block = edge_of(p_block);
	if (block < 0) {
		return result;
	}
	{
		std::lock_guard<std::mutex> lock(stop_mutex);
		if (!stops_indexed) {
			index_stops();
		}
	}
	const int32_t target = block * 2 + (p_stop_dir > 0 ? 1 : 0);
	result.resize(edge_a.size() * 2);
	double *distances = result.ptrw();
	for (size_t i = 0; i < edge_a.size() * 2; i++) {
		distances[i] = INF;
	}
	const double initial = absf(p_stop_s - entry_s(block, p_stop_dir));
	distances[target] = initial;
	typedef std::pair<double, int32_t> Entry;
	std::priority_queue<Entry, std::vector<Entry>, std::greater<Entry>> heap;
	heap.push(Entry(initial, target));
	while (!heap.empty()) {
		const Entry best = heap.top();
		heap.pop();
		if (best.first > distances[best.second]) {
			continue;
		}
		for (int32_t n = incoming_offsets[best.second]; n < incoming_offsets[best.second + 1]; n++) {
			const double candidate = best.first + incoming_length[n];
			if (candidate < distances[incoming_from[n]]) {
				distances[incoming_from[n]] = candidate;
				heap.push(Entry(candidate, incoming_from[n]));
			}
		}
	}
	return result;
}

// One entry of a solve_stop result: the script's cache[target].get(key, INF).
double RailTrack::solved_entry(const PackedFloat64Array &p_solved, const String &p_edge, int p_dir) const {
	const int32_t edge = edge_of(p_edge);
	const int64_t state = (int64_t)edge * 2 + (p_dir > 0 ? 1 : 0);
	if (edge < 0 || state >= p_solved.size()) {
		return INF;
	}
	return p_solved[state];
}

// --- checks ------------------------------------------------------------------

bool RailTrack::occupancy_matches(const Dictionary &p_occupancy, const Array &p_trains) const {
	int64_t held = 0;
	for (int32_t holder : occupant) {
		if (holder >= 0) {
			held++;
		}
	}
	if (held != p_occupancy.size()) {
		return false;
	}
	const Array edges = p_occupancy.keys();
	for (int i = 0; i < edges.size(); i++) {
		const int32_t edge = edge_of(String(edges[i]));
		if (edge < 0 || occupant[edge] < 0 || occupant[edge] >= p_trains.size()) {
			return false;
		}
		Object *train = p_trains[occupant[edge]];
		if (train == nullptr || String(train->get(keys().train_id)) != String(p_occupancy[edges[i]])) {
			return false;
		}
	}
	return true;
}

bool RailTrack::claims_match(const Dictionary &p_directions) const {
	if ((int64_t)claimed.size() != p_directions.size()) {
		return false;
	}
	const Array edges = p_directions.keys();
	for (int i = 0; i < edges.size(); i++) {
		const int32_t edge = edge_of(String(edges[i]));
		if (edge < 0 || claims[edge] != (int)p_directions[edges[i]]) {
			return false;
		}
	}
	return true;
}

bool RailTrack::signals_match(const Dictionary &p_signals) const {
	const Keys &k = keys();
	const Array values = p_signals.values();
	int64_t with_route = 0;
	for (int i = 0; i < values.size(); i++) {
		const Dictionary sig = values[i];
		const String sig_id = sig.get(k.id, k.empty);
		const int32_t *found = signal_index.getptr(sig_id);
		if (!found) {
			return false;
		}
		const Array route = sig.get(k.route, Array());
		const std::vector<RouteEntry> &stored = signal_route[*found];
		if ((size_t)route.size() != stored.size()) {
			return false;
		}
		if (route.is_empty()) {
			continue; // red whatever its flags say; the mirror need not follow them
		}
		with_route++;
		const String owner = sig.get(k.owner, k.empty);
		if ((bool)sig.get(k.cleared, false) != (bool)signal_cleared[*found] || !owner.is_empty() != (bool)signal_owned[*found] || (bool)sig.get(k.cancel, false) != (bool)signal_cancel[*found]) {
			return false;
		}
		const String leads_to = sig.get(k.destination, k.empty);
		const int32_t *lead = signal_index.getptr(leads_to);
		if (owner != signal_owner[*found] || signal_destination[*found] != (lead ? *lead : -1)) {
			return false;
		}
		for (int n = 0; n < route.size(); n++) {
			const Dictionary entry = route[n];
			const String point = entry.get(k.point, k.empty);
			const int32_t *point_found = point.is_empty() ? nullptr : point_index.getptr(point);
			if (stored[n].edge != edge_of(String(entry.get(k.edge, k.empty))) || stored[n].dir != (int)entry.get(k.dir, 0) || stored[n].point != (point_found ? *point_found : -1)) {
				return false;
			}
			if (stored[n].point >= 0 && stored[n].reversed != (bool)entry.get(k.reversed, false)) {
				return false;
			}
		}
	}
	return with_route == (int64_t)routed.size();
}
