extends RefCounted
## Kerala Round the Clock (3 Dec 2026): a new authored operating day of 356
## services for the whole map (Kozhikode to beyond Nagercoil, and the Kottayam
## line), planned from scratch by tools/timetables/kerala_overtakes.gd's path
## planner in free mode. Not a published Indian Railways timetable.
##
## Not derived from the Coastal Overtakes day: every departure here is new (all on
## :05/:15/:25/:35/:45/:55). The night is far busier than in that day: long-distance
## mail, superfast and via-Kottayam trains run through it in both directions, and
## the first locals start before 05:00 with the last after 22:00.
##
## Rows: [pattern, first, last, southbound departures, northbound departures], as
## in kerala_overtakes.gd. Departures are at the first point in the running
## direction (portal entry times for NORTH/SOUTH). A southbound via-Kottayam time
## ("kottayam", "kottayam_sf") is the time at Kayamkulam; the generator moves its
## Ernakulam departure earlier by the running time over the Kottayam line.
## The first local row's first southbound train is K1, the default playable service.
## Terminals whose platforms the planner fills (4 Dec 2026): code -> most trains
## on its platforms at once, counting a starting rake from 12 minutes before it
## leaves and an arriving one for 8 minutes after (path_planner.gd
## terminal_capacity). Thiruvananthapuram Central has five platforms but in the
## made day its depot rakes waited (up to an hour) whenever four were booked at
## once; Ernakulam's starters waited at five or six.
const TERMINALS := {"TVC": 3, "ERS": 4}
## Where each planned hold is booked as time in hand before its call rather than
## as dwell (kerala_overtakes.gd holds_as_slack): a train on time still stands
## until its booked departure, but a late one leaves after its passenger dwell
## instead of standing a hold whose crossing or overtake has already gone by.
## "coast_line" and "nagercoil_line": calls with single line on either side,
## Ernakulam-Ambalappuzha and Thiruvananthapuram Central southwards, where the
## holds are crossings: in the made day late trains stood 177 such holds
## (16.7 h). "double_line": the overtake loops, where a late train standing its
## hold was still overtaken in 144 of 259 such stands.
## All off (4 Dec 2026): in trial days slack on every line took 66 overtakes
## away; with slack on both single lines the normal day stopped at 00:12 in a
## standoff at Thiruvananthapuram Central (S019 waiting for the single line
## south, which L078 held while it waited for a platform there); and with slack
## on the coast line K1's ten-minute delay at 07:30 was absorbed at Ezhupunna,
## so the delayed day was the normal day again from 08:58.
const HOLDS_AS_SLACK := {"coast_line": false, "nagercoil_line": false, "double_line": false}
## Planner settings for this day, set by name on the path planner
## (kerala_overtakes.gd planner_tuning), e.g. {"face_limits": true} to count
## every booked stop, technical ones included, against the platform faces.
## Empty: as every day was planned before.
const PLANNER := {}
const PATTERN := [
	# Vande Bharat: daytime, whole map, both ends beyond the railway.
	["vb","NORTH","SOUTH",["05:15","07:55","10:25","13:05","15:35","18:05","20:15"],["04:55","07:25","09:45","12:35","15:05","17:35","20:05"]],
	# Superfast: long-distance, much of it through the night.
	["superfast","NORTH","TVC",["23:05","00:55","02:25","06:35","12:55","19:45"],["05:35","08:55","14:35","18:25","20:25","23:55"]],
	["superfast","NORTH","SOUTH",["00:15","04:05","09:15","16:45"],["02:45","05:05","11:05","17:15"]],
	# Mail / express.
	["mail","NORTH","TVC",["23:35","01:25","04:45","07:15","11:35","15:15","17:55","21:05"],["00:25","03:35","05:55","09:25","13:05","16:25","19:15","22:35"]],
	["mail","NORTH","SOUTH",["02:05","14:05","23:55"],["00:45","12:15","22:15"]],
	["mail","TVC","SOUTH",["01:05","04:35","10:05","14:45","19:05"],["00:05","03:15","07:05","12:45","17:25"]],
	# Via Kottayam (southbound times are at Kayamkulam).
	["kottayam","ERS","TVC",["01:55","03:35","05:15","06:55","08:25","09:55","11:25","13:05","14:45","16:25","18:05","19:45","21:35","23:25"],["01:15","03:05","04:55","06:45","08:35","10:25","12:05","13:55","15:35","17:05","18:45","20:35","22:25","23:45"]],
	["kottayam_sf","ERS","TVC",["02:45","06:25","10:15","13:45","17:15","20:55","23:55"],["00:55","05:25","09:05","12:55","16:35","19:25","22:45"]],
	["kottayam","ERS","SOUTH",["03:05","11:55","18:55"],["02:15","10:45","21:25"]],
	["intercity","ERS","TVC",["05:05","08:35","12:35","16:55","20:25"],["04:35","08:05","13:35","17:55","21:05"]],
	# Locals and MEMUs (all stations). This row's southbound train is K1.
	["local","ERS","NCJ",["07:05"],["16:05"]],
	["local","ERS","KYJ",["04:35","06:55","10:05","13:55","17:05"],["05:25","08:25","11:55","15:35","18:35"]],
	["local","KYJ","TVC",["04:45","06:25","08:05","10:15","12:25","14:35","17:15","20:05"],["05:35","07:15","09:05","11:25","13:35","16:05","18:25","21:15"]],
	["local","KYJ","QLN",["05:55","09:35","12:55","16:15","19:25"],["06:35","10:55","14:15","17:35","20:45"]],
	["local","QLN","TVC",["05:25","06:45","07:35","09:15","11:05","13:25","15:05","16:55","18:15","21:05"],["05:15","06:55","08:15","09:55","12:15","14:05","16:35","17:55","19:35","22:05"]],
	["local","TVC","NCJ",["04:55","06:15","07:45","09:25","11:15","13:05","14:55","16:45","18:55","21:25"],["05:05","06:35","08:25","10:15","12:05","14:25","16:15","18:05","19:45","22:15"]],
	["local","ERS","ALLP",["05:35","07:25","10:55","13:35","16:45","19:55"],["06:15","08:55","12:35","15:25","18:15","21:35"]],
	# The Kottayam line's own trains.
	["k_intercity","ERS","TVC",["07:05","16:35"],["06:25","15:25"]],
	["k_local","ERS","KTYM",["05:05","07:35","10:25","13:45","17:35","20:25"],["06:05","08:45","11:35","15:05","18:55","21:45"]],
	["k_local","KTYM","QLN",["05:55","09:05","14:35","18:35"],["06:55","11:05","16:05","19:55"]],
	["k_local","ERS","KYJ",["08:15","12:05","15:55"],["07:35","11:25","16:35"]],
	# The line north of Ernakulam.
	["n_local","CLT","SRR",["04:55","06:45","09:05","12:05","15:05","17:25","20:15"],["05:25","07:35","10:15","13:25","16:05","18:15","21:05"]],
	["n_local","SRR","ERS",["04:45","06:35","08:55","11:55","15:25","17:35","20:05"],["05:45","07:55","10:35","13:15","16:15","18:45","21:25"]],
	["n_local","TCR","ERS",["05:55","08:15","13:55","18:05","21:15"],["06:55","11:05","15:35","19:55","22:05"]],
	["n_intercity","CLT","ERS",["05:55","10:25","16:35","20:45"],["06:25","12:35","17:15","21:55"]],
	# The busier night, on double line: via-Kottayam expresses and superfasts,
	# northern mails that end at Ernakulam, Kozhikode intercities, and locals on the
	# double line south of Kayamkulam (the two single lines, Ernakulam-Ambalappuzha
	# and Thiruvananthapuram-Eraniel, carry about as much as in Coastal Overtakes).
	["kottayam","ERS","TVC",["04:05","15:35","22:35","02:25","04:45","20:25","21:05","22:05","23:55","07:35","12:25"],["02:35","09:45","19:55","00:15","01:45","03:45","21:15","22:55","23:25","05:45","11:15"]],
	["kottayam_sf","ERS","TVC",["04:55","11:55","03:25","21:45","22:25","08:55"],["03:55","14:25","00:35","02:05","21:55","07:55"]],
	["mail","NORTH","ERS",["21:25","23:45","01:45"],["00:35","02:55","04:15"]],
	["n_intercity","CLT","ERS",["19:15","22:15"],["19:55","22:55"]],
	["local","QLN","TVC",["19:35","22:35","20:45"],["20:55","23:25","21:35"]],
	["local","KYJ","TVC",["22:05","03:55","19:15","23:15"],["23:05","04:15","20:15","22:45"]],
	["k_local","ERS","KTYM",["22:15"],["22:55"]],
	["n_local","SRR","ERS",["22:35","03:45"],["23:15","04:05"]],
	["n_local","CLT","SRR",["22:45"],["23:35"]]]
## The new day (5 Dec 2026, docs/new-day.md): the railway with the Palakkad line to
## Coimbatore, the Nilambur and Guruvayur branches and the Shoranur and Ernakulam
## chords. Everything above keeps its numbers and is planned first, as before;
## these are numbered after it and planned after it, around it.
## More trains on the lines of the day, in the PATTERN form.
const EXTRA_PATTERN := [
	["n_local","CLT","SRR",["10:35","18:55"],["11:45","19:35"]],
	["n_local","SRR","ERS",["13:45","19:05"],["09:25","14:45"]],
	["n_local","TCR","ERS",["10:45","16:25"],["09:05","17:25"]],
	["k_local","ERS","KTYM",["12:15","15:45"],["13:25","16:55"]],
	["n_intercity","CLT","ERS",["13:15"],["08:45"]]]
## Trains over the new lines, as kerala_overtakes.gd route rows: [class, label,
## stock, waypoints in the outward direction, other calls, outward departures,
## return departures (at the first waypoint of each direction; "" none), name of
## the first end, of the last end ("" the station's)]. Waypoints: "X" calls,
## "~X" passes, "X!" calls and reverses, "@N"/"@S"/"@C" the portals beyond
## Kozhikode, Nagercoil and Coimbatore Jn. Real trains guide the patterns
## (docs/rest-of-map-stations.md); times are newly authored.
const ROUTES := [
	# Thiruvananthapuram Central's platforms are full (TERMINALS; its depot rakes
	# waited up to an hour for one in the trials): all but the Kerala and Sabari
	# Expresses start at Kochuveli (TVCN), as many real long-distance trains do.
	# Kerala to Chennai, Bengaluru and the north over the Shoranur chord, not
	# calling at Shoranur; from the Kottayam line over the Ernakulam chord, calling
	# at Ernakulam Town, not Ernakulam Jn.
	["superfast","Kerala Express","lhb",["TVC","KYJ","KTYM","ERN","TCR","PGT","@C"],"superfast",["11:25"],["06:05"],"","New Delhi"],
	["mail","Sabari Express","icf",["TVC","KYJ","KTYM","ERN","TCR","PGT","@C"],"mail",["06:40"],["04:50"],"","Secunderabad"],
	["superfast","Trivandrum Mail","lhb",["TVCN","KYJ","KTYM","ERN","TCR","PGT","@C"],"superfast",["14:50"],["01:40"],"","Chennai Central"],
	["mail","Raptisagar Express","lhb",["TVCN","KYJ","KTYM","ERN","TCR","PGT","@C"],"mail",["16:40"],["02:15"],"","Gorakhpur"],
	["mail","Island Express","icf",["TVCN","KYJ","KTYM","ERN","TCR","PGT","@C"],"mail",["09:35"],["20:40"],"","KSR Bengaluru"],
	["vb","Vande Bharat","vb8",["ERS","TCR","PGT","@C"],"vb",["14:20"],["10:25"],"","KSR Bengaluru"],
	["superfast","Intercity Express","lhb",["ERS","TCR","PGT","@C"],"superfast",["09:10"],["18:35"],"","KSR Bengaluru"],
	# Thrissur side to Palakkad calling at Shoranur: in, change ends, out.
	["mail","Amritha Express","icf",["TVCN","KYJ","KTYM","ERN","TCR","SRR!","PGT"],"mail",["20:35"],["23:05"],"",""],
	["mail","Palaruvi Express","icf",["TVCN","KYJ","KTYM","ERN","TCR","SRR!","PGT"],"mail",["19:10"],["16:05"],"",""],
	["local","MEMU","memu3",["ERS","TCR","SRR!","PGT"],"all",["05:50","15:40"],["09:20","19:15"],"",""],
	# Kottayam line to the north calling at Ernakulam Jn: in, change ends, out.
	["mail","Venad Express","lhb",["TVCN","KYJ","KTYM","ERS!","TCR","SRR"],"mail",["05:05"],["14:35"],"",""],
	["mail","Intercity Express","icf",["TVCN","KYJ","KTYM","ERS!","TCR","GUV"],"mail",["15:30"],["06:25"],"",""],
	# Kozhikode side to Palakkad, straight through Shoranur.
	["mail","West Coast Express","lhb",["@N","CLT","SRR","PGT","@C"],"mail",["16:45"],["18:25"],"Mangaluru","Chennai Central"],
	["superfast","Chennai Mail","lhb",["@N","CLT","SRR","PGT","@C"],"superfast",["19:25"],["02:35"],"Mangaluru","Chennai Central"],
	["superfast","Superfast Express","lhb",["@N","CLT","SRR","PGT","@C"],"superfast",["21:50"],["23:35"],"Mangaluru","Chennai Central"],
	["mail","Intercity Express","lhb",["@N","CLT","SRR","PGT","CBE"],"mail",["07:20"],["14:40"],"Mangaluru",""],
	["mail","Express","icf",["@N","CLT","SRR","PGT","CBE"],"mail",["11:15"],["06:35"],"Kannur",""],
	# The Palakkad line's own stopping trains.
	["local","Passenger","icf",["SRR","PGT","CBE"],"all",["10:05"],["14:15"],"",""],
	["local","MEMU","memu3",["SRR","PGT","CBE"],"all",["05:35","12:20","17:45"],["07:50","13:05","19:30"],"",""],
	# The Nilambur branch (about 8 a day each way; crossings at Angadippuram,
	# Melattur and Vaniyambalam).
	["local","MEMU","memu3",["PGT","SRR","NIL"],"all",["05:30"],["17:05"],"",""],
	["mail","Rajya Rani Express","icf",["TVCN","KYJ","KTYM","ERN","TCR","SRR","NIL"],"mail",["22:50"],["20:00"],"",""],
	["mail","Express","icf",["KTYM","ERN","TCR","SRR","NIL"],"mail",["07:05"],["15:15"],"",""],
	["local","MEMU","memu3",["SRR","NIL"],"all",["09:10","14:20","16:30","18:00","20:35"],["03:10","05:30","07:00","12:00","18:45"],"",""],
	# The Guruvayur branch (about 7 a day each way).
	["local","Passenger","icf",["TCR","GUV"],"all",["06:10","12:40","18:35"],["03:25","09:15","13:40"],"",""],
	["local","Passenger","icf",["ERS","TCR","GUV"],"all",["07:20","17:25"],["10:30",""],"",""],
	["mail","Express","lhb",["TVCN","KYJ","KTYM","ERN","TCR","GUV"],"mail",["20:55"],["23:15"],"",""],
	["mail","Express","icf",["TVCN","KYJ","KTYM","ERN","TCR","GUV"],"mail",["13:35"],["05:45"],"",""],
	# The waits pass (5 Dec 2026): the evening Guruvayur passenger (L226, last
	# among the locals, so the id stays) ends at Thrissur. Southbound from Thrissur
	# 20:40-22:00 four locals ran ahead of five expresses; on to Ernakulam it stood
	# 25 min, 52 min with its hold re-planned, 50 at Aluva moved 75 min later. The
	# branch keeps its train.
	["local","Passenger","icf",["TCR","GUV"],"all",[""],["20:05"],"",""]]
## Terminals of the new lines whose platforms the planner fills for the trains above.
const GENERAL_TERMINALS := {"SRR": 5, "PGT": 3, "CBE": 4, "NIL": 2, "GUV": 2}
## The waits pass (5 Dec 2026, docs/new-day.md). Every train of the new day is
## planned from a fixed time (tools/timetables/round_the_clock_fixed_departures.json:
## the times the planner chose for the 448-service day, so a hand move stays a
## move of that train alone); MOVES shifts a train from there by whole minutes,
## its holds re-planned. Each move is for a wait named in docs/new-day.md.
const MOVES := {
	# Four locals left Thrissur southbound within 21 min (20:39-21:00) ahead of five
	# expresses; L196 stood 61 min at Aluva. (L226, the fourth, now ends at Thrissur:
	# see its row in ROUTES.)
	"L196": -45,
	# Its 22-minute reversal at Ernakulam Jn fell in the 16:00-17:20 crush on the
	# D cabin leg (46 min outside Ernakulam Jn; M121 39 min behind it).
	"M134": -60,
	# Shoranur's single Thrissur leg (B cabin): opposing trains booked onto it within
	# a few minutes waited for each other once one ran late. M132 (reverses at
	# Shoranur) was booked out at 17:27 as V008 came in (17:22): 48.6 min each way.
	"M132": -20,
	# M015 out at 22:30 and L171 at 22:45 met V012 in (22:28; 11 min late in the
	# trial): 40.0 and 39.9 min.
	"M015": -10,
	"L171": 10}
## Trains planned around their fixed time (up to 30 min either way, a move costing
## two minutes of waiting a minute, no credit for being passed), where the fixed
## time no longer fits after the moves around it.
const FREE := []
## Trains left out of the day where the line is overloaded (ids keep their numbers).
const CUT := [
	# Northbound out of Ernakulam 17:15-18:25 ran four locals among six expresses;
	# L188 (Ernakulam-Thrissur, all stations, 20 min behind L225 over the same
	# stations) stood 49 min at Angamaly (60 delayed). Moved 80 min earlier it left
	# in the Kottayam leg's busy 16:00-16:30 instead.
	"L188",
	# The Ernakulam Jn-D cabin single leg carries ten trains an hour 15:45-21:00;
	# the two Ernakulam-Kottayam MEMUs added in the new day crossed it at 16:05
	# and 18:45, in the hours its trains stood up to 46 min at D cabin.
	"L191", "L192"]
