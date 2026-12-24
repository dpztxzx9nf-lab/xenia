extends RefCounted
class_name EnetLink

# Native ENet over UDP, with DTLS when certificates or a hostname are supplied.
# Low-level ENetConnection is used so DTLS can be configured before the client connects.

signal connected(who: ENetPacketPeer)
signal disconnected(who: ENetPacketPeer)
signal received(from: ENetPacketPeer, data: Dictionary, reliable: bool)

var host: ENetConnection
var peer: ENetPacketPeer
var listening := false
var connecting := false
var ready := false
var last_error := ""
var _peers: Dictionary = {}  # ENetPacketPeer -> true


func close() -> void:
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
		var event: Array = host.service(0)
		if event.is_empty() or int(event[0]) == ENetConnection.EVENT_NONE:
			break
		var kind := int(event[0])
		var who: ENetPacketPeer = event[1]
		if kind == ENetConnection.EVENT_CONNECT:
			_peers[who] = true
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
			var channel := int(event[3]) if event.size() > 3 else WorldNet.CHANNEL_RELIABLE
			var packet: PackedByteArray = who.get_packet()
			var data := WorldNet.unpack(packet)
			if data.is_empty():
				continue
			received.emit(who, data, channel == WorldNet.CHANNEL_RELIABLE)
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
	var flags := ENetPacketPeer.FLAG_RELIABLE if reliable else 0
	var channel := WorldNet.CHANNEL_RELIABLE if reliable else WorldNet.CHANNEL_UNRELIABLE
	who.send(channel, WorldNet.pack(data), flags)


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
		who.peer_disconnect_now()
		_peers.erase(who)
