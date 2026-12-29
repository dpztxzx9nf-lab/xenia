extends SceneTree
## Which script functions a frame goes to. Start this first, then qa_busy_spots with --profile in a debug build:
##   godot --headless --path godot -s res://tools/profile_host.gd -- C:/somewhere/functions.txt
##   godot --path godot --max-fps 0 --remote-debug tcp://127.0.0.1:6017 res://tools/qa_busy_spots.tscn -- --profile ...
## Times are for one frame, in milliseconds. Being measured makes scripts slower, so compare them with each other only.
var srv := TCPServer.new()
var peer: PacketPeerStream
var sock: StreamPeerTCP
var names := {}
var acc := {}
var frames := 0
var tot := [0.0,0.0,0.0,0.0,0.0]
var servers := {}
var on := false
var label := ""
var out: FileAccess
func _initialize():
	out = FileAccess.open(OS.get_cmdline_user_args()[0], FileAccess.WRITE)
	print("listen ", srv.listen(6017, "127.0.0.1"))
func _process(_d):
	if peer == null:
		if srv.is_connection_available():
			sock = srv.take_connection()
			peer = PacketPeerStream.new()
			peer.input_buffer_max_size = 1 << 25
			peer.output_buffer_max_size = 1 << 22
			peer.stream_peer = sock
			print("connected")
		return false
	sock.poll()
	while peer.get_available_packet_count() > 0:
		var m = peer.get_var()
		if not m is Array: continue
		handle(m[0], m[2] if m.size() > 2 else m[1])
	if sock.get_status() != StreamPeerTCP.STATUS_CONNECTED:
		print("gone")
		return true
	return false
func prof(yes: bool):
	peer.put_var(["profiler:servers", 1, [yes, [2000, true]]])
func handle(k, d):
	match k:
		"output":
			for i in d[0].size():
				var s: String = d[0][i]
				for l in s.split("\n"):
					if l.begins_with("PROF-ON"):
						label = l.substr(8); acc = {}; servers = {}; frames = 0; tot = [0.0,0.0,0.0,0.0,0.0]; prof(true)
					elif l.begins_with("PROF-OFF"):
						prof(false); dump()
					elif l.strip_edges() != "": print(l)
		"error": 
			print("ERR ", str(d).left(300))
		"servers:function_signature":
			names[d[1]] = d[0]
		"servers:profile_frame":
			frames += 1
			for i in 5: tot[i] += d[1 + i]
			var i := 6
			var n: int = d[i]; i += 1
			for s in n:
				var sn = d[i]; var cnt: int = d[i+1]; i += 2
				for j in range(0, cnt, 2):
					var key = str(sn, "/", d[i+j]); servers[key] = servers.get(key, 0.0) + d[i+j+1]
				i += cnt
			var c: int = d[i]; i += 1
			for f in range(0, c, 5):
				var a = acc.get_or_add(d[i+f], [0,0.0,0.0,0.0])
				a[0] += d[i+f+1]; a[1] += d[i+f+2]; a[2] += d[i+f+3]; a[3] += d[i+f+4]
		"debug_enter":
			print("BREAK ", d); peer.put_var(["continue", 1, []])
		"servers:profile_total": pass
		_: 
			pass
func dump():
	if frames == 0:
		out.store_line("== %s no frames" % label); return
	var f := 1000.0 / frames
	out.store_line("== %s frames %d  frame %.2f process %.2f physics %.2f physframe %.2f script %.2f ms" % [label, frames, tot[0]*f, tot[1]*f, tot[2]*f, tot[3]*f, tot[4]*f])
	for k in servers: out.store_line("  srv %s %.3f" % [k, servers[k]*f])
	for by in [1, 2]:
		out.store_line("-- by %s" % ["", "self", "total"][by])
		var ks = acc.keys(); ks.sort_custom(func(a, b): return acc[a][by] > acc[b][by])
		for k in ks.slice(0, 70):
			var a = acc[k]
			out.store_line("%8.1f calls  self %.3f  total %.3f  internal %.3f  %s" % [float(a[0])/frames, a[1]*f, a[2]*f, a[3]*f, names.get(k, str(k)).replace("res://scripts/", "")])
	out.flush()
