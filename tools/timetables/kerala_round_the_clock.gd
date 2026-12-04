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