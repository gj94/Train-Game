extends RefCounted
## Profiling aid (benchmark only, `--benchmark-sound-ablate=SECONDS`): switches one
## family of train sound off at a time, so that the engine's mixer thread, measured
## from outside the game, shows what each family costs. Nothing here runs in play.
## A family is switched off by pausing its players (a paused playback is not mixed)
## or by disabling effects; "all" puts everything back as the sound code left it.
const KINDS := ["all","no_rolling","all","no_clacks","all","no_squeal","all","no_traction",
	"all","no_reverb","all","no_effects","all","no_train_sound","all"]

static func apply(game, kind: String) -> void:
	for sound in game.train_audio.values():
		var awake: bool=not sound._asleep
		var families := {
			rolling=[sound._rolling],
			clacks=[sound._track,sound._body_player,sound._body_bus_player],
			squeal=[],
		}
		for route in sound._routes:families.clacks.append(route.player)
		for voice in sound._squeals:families.squeal.append(voice.player)
		for family: String in families:
			var off: bool=kind=="no_train_sound" or kind=="no_"+family
			for player in families[family]:
				if player!=null and is_instance_valid(player) and player.playing:player.stream_paused=off or sound._paused
		var engine=sound.engine
		if is_instance_valid(engine):engine.set_dormant(not awake or kind in ["no_traction","no_train_sound"])
		for node in sound.companions:
			if is_instance_valid(node) and node!=engine and node.has_method("set_dormant"):
				node.set_dormant(not awake or kind=="no_train_sound")
		for name: String in sound._buses:
			var index:=AudioServer.get_bus_index(name)
			if index<0:continue
			AudioServer.set_bus_bypass_effects(index,not awake or kind=="no_effects")
			for effect in AudioServer.get_bus_effect_count(index):
				if AudioServer.get_bus_effect(index,effect) is AudioEffectReverb:
					AudioServer.set_bus_effect_enabled(index,effect,kind!="no_reverb")

## How much sound there is right now, for the report.
static func census(game) -> Dictionary:
	var awake:=0;var rolling:=0;var routes:=0;var squeals:=0;var events:=0
	for sound in game.train_audio.values():
		if sound._asleep:continue
		awake+=1;routes+=sound._routes.size();squeals+=sound._squeals.size();events+=sound._events.size()
		for b in sound._bogies:if b.has("ids"):rolling+=2
	return {trains=game.train_audio.size(),awake=awake,rolling_voices=rolling,joint_routes=routes,
		squeal_voices=squeals,queued_impacts=events,buses=AudioServer.bus_count}
