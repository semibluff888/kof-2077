extends "res://scripts/net/net_link.gd"

const Protocol = preload("res://scripts/net/protocol.gd")
const RelayPackets = preload("res://scripts/net/relay_protocol.gd")
const MAX_STRANGERS := 32
const MAX_RELAYED := 64

var socket := PacketPeerUDP.new()
## When rebinding the relay, keep the established LAN port usable until
## the session verifies the new path. Never accept control traffic on it.
var _direct_socket: PacketPeerUDP
var send_errors := 0
var last_send_error := OK
var peer_host := ""
var peer_port := 0
## [packet, host, port] from addresses other than the peer's.
var strangers: Array = []
## [packet, host, port] of the relay protocol, from anyone.
var relayed: Array = []

## Binds the socket: to `port`, or to the next free one of Protocol.PORT_TRIES (0: any port).
## Returns the bound port, or -1.
func open(port: int = 0) -> int:
	var tries := Protocol.PORT_TRIES if port > 0 else 1
	for n in range(tries):
		if socket.bind(port + n if port > 0 else 0, "*") == OK:
			return socket.get_local_port()
	return -1

## Points send() at the peer: `host` a name or an address in any notation, resolved here
## (blocking while a name is looked up). False if it does not resolve or the port is invalid.
func set_peer(host: String, port: int) -> bool:
	var address := IP.resolve_hostname(host, IP.TYPE_ANY)
	if address.is_empty() or port <= 0 or port > 65535:
		return false
	_release_direct()
	peer_host = address
	peer_port = port
	socket.set_dest_address(address, port)
	return true

func has_peer() -> bool:
	return peer_port > 0

## Forgets the peer (a host's room waiting for its next guest): its packets are strangers again.
func clear_peer() -> void:
	_release_direct()
	peer_host = ""
	peer_port = 0

func _release_direct() -> void:
	if _direct_socket != null:
		_direct_socket.close()
		_direct_socket = null

func _put(target: PacketPeerUDP, packet: PackedByteArray) -> void:
	var result := target.put_packet(packet)
	if result != OK:
		send_errors += 1
		last_send_error = result

func send(packet: PackedByteArray) -> void:
	var target := _direct_socket if _direct_socket != null else socket
	if peer_port > 0 and target.is_bound():
		_put(target, packet)

## Sends to someone who is not (yet) the peer: a hello, or a reply to one.
func send_to(packet: PackedByteArray, host: String, port: int) -> void:
	if not socket.is_bound():
		return
	socket.set_dest_address(host, port)
	_put(socket, packet)
	if peer_port > 0:
		socket.set_dest_address(peer_host, peer_port)

func poll() -> Array[PackedByteArray]:
	var packets: Array[PackedByteArray] = []
	if _direct_socket != null and _direct_socket.is_bound():
		while _direct_socket.get_available_packet_count() > 0:
			var old := _direct_socket.get_packet()
			if _direct_socket.get_packet_port() == peer_port and _direct_socket.get_packet_ip() == peer_host \
					and not Protocol.header(old).is_empty():
				packets.append(old)
	if not socket.is_bound():
		return packets
	while socket.get_available_packet_count() > 0:
		var packet := socket.get_packet()
		var host := socket.get_packet_ip()
		var port := socket.get_packet_port()
		if packet.size() > Protocol.MAX_PACKET:
			continue
		if RelayPackets.is_relay(packet):
			if relayed.size() < MAX_RELAYED:
				relayed.append([packet, host, port])
			continue
		if packet.size() < Protocol.HEADER:
			continue
		if peer_port > 0 and port == peer_port and host == peer_host:
			packets.append(packet)
		elif strangers.size() < MAX_STRANGERS:
			strangers.append([packet, host, port])
	return packets

func take_strangers() -> Array:
	var waiting := strangers
	strangers = []
	return waiting

func take_relayed() -> Array:
	var waiting := relayed
	relayed = []
	return waiting

func local_port() -> int:
	return socket.get_local_port() if socket.is_bound() else 0

## Keep the link object shared by the session and relay. A paired link may
## migrate only with its current destination. Changing the path requires
## the session's separate two-way probe.
func adopt(candidate: RefCounted, keep_peer := false, preserve_direct := false) -> bool:
	if candidate == self or candidate.has_peer() or candidate.local_port() <= 0:
		return false
	if has_peer() and (not keep_peer or not candidate.set_peer(peer_host, peer_port)):
		return false
	if preserve_direct and has_peer() and socket.is_bound() and _direct_socket == null:
		_direct_socket = socket
	else:
		socket.close()
	strangers.clear()
	relayed.clear()
	socket = candidate.socket
	peer_port = candidate.peer_port
	peer_host = candidate.peer_host
	candidate.socket = PacketPeerUDP.new()
	candidate.clear_peer()
	return true

func close() -> void:
	_release_direct()
	socket.close()
	peer_port = 0
	strangers.clear()
	relayed.clear()
