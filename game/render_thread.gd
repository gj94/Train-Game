extends RefCounted
## Whether the renderer runs on its own thread (the packaged game's default since R102;
## tools and source runs keep the main-thread renderer unless started with
## `--render-thread separate`). Then RenderingServer.frame_pre_draw / frame_post_draw
## are emitted on the render thread, not the main thread, and the main thread does not
## wait for the draw: nothing that touches the game may hang off those signals
## (4 Dec 2026: the simulation step ran from them and raced the main thread: crashes).
static func separate() -> bool:
	var args:=OS.get_cmdline_args()
	var i:=args.find("--render-thread")
	if i>=0 and i+1<args.size():return args[i+1]=="separate"
	return int(ProjectSettings.get_setting_with_override("rendering/driver/threads/thread_model"))==2
