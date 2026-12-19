extends RefCounted
## One length-prefixed request and reply at a time over verified TLS/TCP.
## DNS may prefer IPv4, but the certificate must match the hostname the player configured.

const Packets = preload("res://scripts/net/relay_protocol.gd")
const MAX_BYTES := 128
## Null uses Godot's trusted roots. The local integration server supplies its own test CA.
static var trusted_ca: X509Certificate

var reply_limit := MAX_BYTES
var reply := PackedByteArray()
var _tcp := StreamPeerTCP.new()
var _tls: StreamPeerTLS
var _hostname: String
var _out := PackedByteArray()
var _incoming := PackedByteArray()

static func request(nonce: int, key: PackedByteArray, nickname: String, legacy: bool) -> PackedByteArray:
	var body := Packets._head(Packets.SIGNUP)
	Packets._u32(body, nonce)
	body.append(1 if legacy else 0)
	body.append_array(key)
	Packets._name(body, nickname)
	return body

func start(address: String, hostname: String, port: int, body: PackedByteArray) -> Error:
	_hostname = hostname
	prepare(body)
	return _tcp.connect_to_host(address, port)

## Reuse only after a complete response explicitly permits another heartbeat.
func prepare(body: PackedByteArray) -> void:
	reply.clear()
	_incoming.clear()
	_out.resize(2)
	_out.encode_u16(0, body.size())
	_out.append_array(body)

## Empty while waiting, "done" with one complete reply, or the reason it failed.
func poll() -> String:
	if _tls == null:
		_tcp.poll()
		if _tcp.get_status() == StreamPeerTCP.STATUS_CONNECTING:
			return ""
		if _tcp.get_status() != StreamPeerTCP.STATUS_CONNECTED:
			return "server"
		_tls = StreamPeerTLS.new()
		if _tls.connect_to_stream(_tcp, _hostname, TLSOptions.client(trusted_ca)) != OK:
			return _failed()
	# TLS owns the stream after the handshake. Read through it, including any buffered
	# application data that arrived with the server's final record.
	if _tls.get_status() == StreamPeerTLS.STATUS_HANDSHAKING:
		_tls.poll()
	if _tls.get_status() == StreamPeerTLS.STATUS_HANDSHAKING:
		return ""
	if _tls.get_status() != StreamPeerTLS.STATUS_CONNECTED:
		return _failed()
	if not _out.is_empty():
		var sent := _tls.put_partial_data(_out)
		if sent[0] != OK:
			return "server"
		_out = _out.slice(int(sent[1]))
		if not _out.is_empty():
			return ""
	var read := _tls.get_partial_data(reply_limit + 2 - _incoming.size())
	if read[0] != OK:
		return "server"
	_incoming.append_array(read[1])
	if _incoming.size() < 2:
		return ""
	var size := _incoming.decode_u16(0)
	if size < Packets.HEADER or size > reply_limit or _incoming.size() > size + 2:
		return "server"
	if _incoming.size() < size + 2:
		return ""
	reply = _incoming.slice(2)
	return "done"

## Why TLS failed: a connection the server closed (busy, or past an address's limits) is "server",
## tried again; with the connection still up it is the certificate or the hostname, "tls", not tried
## again.
func _failed() -> String:
	return "tls" if _tcp.get_status() == StreamPeerTCP.STATUS_CONNECTED else "server"

func close() -> void:
	if _tls != null:
		_tls.disconnect_from_stream()
	_tcp.disconnect_from_host()
	_out.clear()
