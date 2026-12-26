extends RefCounted
class_name EnetLink

# Native ENet over UDP, with DTLS when certificates or a hostname are supplied.
# Low-level ENetConnection is used so DTLS can be configured before the client connects.

signal connected(who: ENetPacketPeer)
signal disconnected(who: ENetPacketPeer)
signal received(from: ENetPacketPeer, data: Dictionary, reliable: bool)

## How long a silent peer is kept, in milliseconds: one whose world is still loading, and one that
## plays. ENet gives up on a peer after five seconds unless told otherwise.
const PATIENCE_LOADING := Vector2i(30000, 60000)
const PATIENCE_PLAYING := Vector2i(10000, 30000)
const TIMEOUT_TRIES := 32
const PUMP_MSEC := 8
## Of what may get lost anyway, only the newest few are kept while nobody polls.
const LOOSE_KEPT := 12

var host: ENetConnection
var peer: ENetPacketPeer
var listening := false
var connecting := false
var ready := false
var last_error := ""
var _peers: Dictionary = {}  # ENetPacketPeer -> true
# While the main thread is busy loading a world, a thread of its own answers the other side.
# The lock is held for every use of the host for as long as that thread runs.
var _pump: Thread
var _lock := Mutex.new()
var _pumping := false
var _held: Array[Array] = []  # [event, peer, channel, packet] in the order they came.
var _held_loose: Array[Array] = []


## Keeps the link alive from a thread until release(), however long the main thread is away.
## What arrives waits for the next poll().
func hold() -> void:
	if host == null or _pump != null:
		return
	_pumping = true
	_pump = Thread.new()
	if _pump.start(_run_pump) != OK:
		_pumping = false
		_pump = null


func release() -> void:
	if _pump == null:
		return
	_lock.lock()
	_pumping = false
	_lock.unlock()
	_pump.wait_to_finish()
	_pump = null


func holding() -> bool:
	return _pump != null


func _run_pump() -> void:
	while true:
		_lock.lock()
		if not _pumping:
			_lock.unlock()
			return
		var row := _service()
		while not row.is_empty():
			var kind := int(row[0])
			if kind == ENetConnection.EVENT_RECEIVE and int(row[2]) != WorldNet.CHANNEL_RELIABLE:
				_held_loose.append(row)
				if _held_loose.size() > LOOSE_KEPT:
					_held_loose.pop_front()
			else:
				_held.append(row)
			if kind == ENetConnection.EVENT_ERROR:
				# The same error would come back on every call.
				_lock.unlock()
				return
			row = _service()
		_lock.unlock()
		OS.delay_msec(PUMP_MSEC)


## The next event as [event, peer, channel, packet], or empty.
func _service() -> Array:
	var event: Array = host.service(0)
	if event.is_empty() or int(event[0]) == ENetConnection.EVENT_NONE:
		return []
	var who: ENetPacketPeer = event[1]
	if int(event[0]) != ENetConnection.EVENT_RECEIVE:
		return [event[0], who, 0, PackedByteArray()]
	return [event[0], who, int(event[3]) if event.size() > 3 else WorldNet.CHANNEL_RELIABLE, who.get_packet()]


func _next_event() -> Array:
	_lock.lock()
	var row: Array = []
	if not _held.is_empty():
		row = _held.pop_front()
	elif not _held_loose.is_empty():
		row = _held_loose.pop_front()
	elif _pump == null:
		row = _service()
	_lock.unlock()
	return row


## Whether a silent peer may still be loading its world, or is playing and should be heard from.
func set_patience(who: ENetPacketPeer, loading: bool) -> void:
	if who == null or not who.is_active():
		return
	var most := PATIENCE_LOADING if loading else PATIENCE_PLAYING
	_lock.lock()
	who.set_timeout(TIMEOUT_TRIES, most.x, most.y)
	_lock.unlock()


func close() -> void:
	release()
	_held.clear()
	_held_loose.clear()
	if host != null:
		host.destroy()
	host = null
	peer = null
	listening = false
	connecting = false
	ready = false
	_peers.clear()


func listen(bind_ip: String, port: int, max_clients: int, tls: TLSOptions) -> Error:
	close()
	host = ENetConnection.new()
	var err := host.create_host_bound(bind_ip, port, max_clients, WorldNet.CHANNEL_COUNT)
	if err != OK:
		last_error = "Could not bind UDP port."
		close()
		return err
	if tls != null:
		err = host.dtls_server_setup(tls)
		if err != OK:
			last_error = "DTLS server setup failed."
			close()
			return err
	listening = true
	ready = true
	return OK


func connect_to(address: String, port: int, hostname: String, tls: TLSOptions) -> Error:
	close()
	host = ENetConnection.new()
	var err := host.create_host(1, WorldNet.CHANNEL_COUNT)
	if err != OK:
		last_error = "Could not open a UDP socket."
		close()
		return err
	if hostname != "":
		err = host.dtls_client_setup(hostname, tls)
		if err != OK:
			last_error = "DTLS client setup failed."
			close()
			return err
	peer = host.connect_to_host(address, port, WorldNet.CHANNEL_COUNT)
	if peer == null:
		last_error = "Could not start the UDP connection."
		close()
		return ERR_CANT_CONNECT
	connecting = true
	return OK


func poll() -> void:
	if host == null:
		return
	while host != null:
		var row := _next_event()
		if row.is_empty():
			break
		var kind := int(row[0])
		var who: ENetPacketPeer = row[1]
		if kind == ENetConnection.EVENT_CONNECT:
			_peers[who] = true
			set_patience(who, true)
			if not listening:
				peer = who
				connecting = false
				ready = true
			connected.emit(who)
		elif kind == ENetConnection.EVENT_DISCONNECT:
			_peers.erase(who)
			if not listening:
				ready = false
				connecting = false
			disconnected.emit(who)
		elif kind == ENetConnection.EVENT_RECEIVE:
			var data := WorldNet.unpack(row[3])
			if data.is_empty():
				continue
			received.emit(who, data, int(row[2]) == WorldNet.CHANNEL_RELIABLE)
		elif kind == ENetConnection.EVENT_ERROR:
			last_error = "UDP connection error."
			# The same error comes back on every call, so stop here or this loop never ends.
			if not listening:
				var lost := peer
				close()
				disconnected.emit(lost)
			break


func send_to(who: ENetPacketPeer, data: Dictionary, reliable: bool) -> void:
	if who == null:
		return
	# Without its flag, ENet sends anything longer than one datagram reliably. The snapshots then
	# pile up for a player who is loading, until the link breaks.
	var flags := ENetPacketPeer.FLAG_RELIABLE if reliable else ENetPacketPeer.FLAG_UNRELIABLE_FRAGMENT
	var channel := WorldNet.CHANNEL_RELIABLE if reliable else WorldNet.CHANNEL_UNRELIABLE
	var packet := WorldNet.pack(data)
	_lock.lock()
	who.send(channel, packet, flags)
	_lock.unlock()


func send(data: Dictionary, reliable: bool) -> void:
	send_to(peer, data, reliable)


func broadcast(data: Dictionary, reliable: bool, skip: ENetPacketPeer = null) -> void:
	for who in _peers.keys():
		if who == skip:
			continue
		send_to(who, data, reliable)


func peers() -> Array:
	return _peers.keys()


func drop(who: ENetPacketPeer) -> void:
	if who != null:
		_lock.lock()
		who.peer_disconnect_now()
		_lock.unlock()
		_peers.erase(who)
