extends RefCounted

const Protocol = preload("res://scripts/net/protocol.gd")
## Adapters nobody else can reach this machine through, matched in their names (lower case):
## virtual machines and WSL, the loopback, proxy tunnels (Clash's "Meta"), Bluetooth, and company
## VPNs: Sangfor's aTrust ("aTrustVNIC") holds an address in a public range (2.0.x.x) that only its
## company network knows, which the room page showed as 公网 IPv4 and the relay sent probes to.
const SKIPPED_ADAPTERS := ["wsl", "vmware", "virtualbox", "hyper-v", "vethernet", "loopback", "meta", "clash",
	"docker", "bluetooth", "蓝牙", "atrust", "sangfor"]
const MAC_VIRTUAL_ADAPTERS := "^(bridge[1-9]\\d{2,}|vmenet\\d+|vnic\\d+|awdl\\d+|llw\\d+)$"
## Kinds of address, the most useful first: a home or office network, a virtual LAN (Radmin VPN,
## Tailscale and the like), then public IPv6 and IPv4.
const KINDS := ["lan", "virtual", "ipv6", "ipv4"]
const KIND_NAMES := {"lan": "局域网", "virtual": "虚拟局域网", "ipv6": "公网 IPv6", "ipv4": "公网 IPv4"}

static func parse(text: String, default_port: int = Protocol.PORT) -> Dictionary:
	var value := text.strip_edges().replace("：", ":").replace(" ", "")
	if value.is_empty():
		return {}
	var host := value
	var port := default_port
	if value.begins_with("["):
		var close := value.find("]")
		if close < 0:
			return {}
		host = value.substr(1, close - 1)
		var rest := value.substr(close + 1)
		if not rest.is_empty():
			if not rest.begins_with(":"):
				return {}
			port = _port(rest.substr(1))
		if not host.contains(":"):
			return {}
	elif value.count(":") == 1:
		host = value.get_slice(":", 0)
		port = _port(value.get_slice(":", 1))
	if host.is_empty() or port < 0:
		return {}
	if host.contains(":"):
		if not host.is_valid_ip_address():
			return {}
	elif not _name(host):
		return {}
	return {"host": host, "port": port}

## A room code typed (relay_client.gd): six digits, with spaces or dashes anywhere and full-width
## digits read as digits ("384162", "384 162", "３８４１６２"). -1 if it is not digits at all, -2
## if it is digits but not six of them.
static func room_code(text: String) -> int:
	var digits := ""
	for character in text.strip_edges():
		var point := character.unicode_at(0)
		if point >= 0xFF10 and point <= 0xFF19:
			digits += char(point - 0xFF10 + 48)
		elif point >= 48 and point <= 57:
			digits += character
		elif not character in [" ", "-", "　", "－"]:
			return -1
	if digits.is_empty():
		return -1
	return digits.to_int() if digits.length() == 6 else -2

static func _port(text: String) -> int:
	if text.is_empty() or not text.is_valid_int() or not text[0].is_valid_int():
		return -1
	var number := text.to_int()
	return number if number >= 1 and number <= 65535 else -1

## A host name or an IPv4 address: letters, digits, dots and dashes, no empty label.
static func _name(text: String) -> bool:
	if text.length() > 253 or text.begins_with(".") or text.ends_with(".") or text.contains(".."):
		return false
	for character in text:
		var code := character.unicode_at(0)
		var letter := (code >= 97 and code <= 122) or (code >= 65 and code <= 90)
		var digit := code >= 48 and code <= 57
		if not (letter or digit or character == "." or character == "-"):
			return false
	# All digits and dots: then a whole IPv4 address.
	if text.replace(".", "").is_valid_int():
		return text.is_valid_ip_address()
	return true

## How a player writes the address to dial: "host:port", an IPv6 address in brackets.
static func text(host: String, port: int) -> String:
	return ("[%s]:%d" if host.contains(":") else "%s:%d") % [host, port]

## An IPv6 address as people write it: the longest run of zero groups as "::", no leading zeros.
static func compact(address: String) -> String:
	if not address.contains(":"):
		return address
	var groups := address.split(":")
	if groups.size() != 8:
		return address
	var best_at := -1
	var best_length := 0
	var at := 0
	while at < 8:
		if groups[at].hex_to_int() == 0:
			var end := at
			while end < 8 and groups[end].hex_to_int() == 0:
				end += 1
			if end - at > best_length and end - at > 1:
				best_at = at
				best_length = end - at
			at = end
		else:
			at += 1
	var parts: PackedStringArray = []
	for i in range(8):
		parts.append("%x" % groups[i].hex_to_int())
	if best_at < 0:
		return ":".join(parts)
	var head := ":".join(parts.slice(0, best_at))
	var tail := ":".join(parts.slice(best_at + best_length))
	return head + "::" + tail

static func kind_of(address: String) -> String:
	if address.contains(":"):
		var groups := address.split(":")
		if groups.size() != 8:
			return ""
		var first := groups[0].hex_to_int()
		return "ipv6" if first >= 0x2000 and first <= 0x3FFF else ""
	var octets := address.split(".")
	if octets.size() != 4:
		return ""
	var a := octets[0].to_int()
	var b := octets[1].to_int()
	if a == 0 or a == 127 or a >= 224 or (a == 169 and b == 254) or (a == 198 and (b == 18 or b == 19)):
		return ""
	if a == 10 or (a == 172 and b >= 16 and b <= 31) or (a == 192 and b == 168):
		return "lan"
	if a == 26 or (a == 100 and b >= 64 and b <= 127):
		return "virtual"
	return "ipv4"

## Whether an adapter, by its friendly and system names, is one nobody else can reach this
## machine through (SKIPPED_ADAPTERS, and on a Mac MAC_VIRTUAL_ADAPTERS).
static func skipped(adapter: String) -> bool:
	var lower := adapter.to_lower()
	if SKIPPED_ADAPTERS.any(func(word: String) -> bool: return lower.contains(word)):
		return true
	var mac_virtual := RegEx.create_from_string(MAC_VIRTUAL_ADAPTERS)
	return Array(lower.split(" ", false)).any(func(name: String) -> bool: return mac_virtual.search(name) != null)

## A public (global unicast, 2000::/3) IPv6 address, written in full or short ("2001:db8::1").
static func is_public_ipv6(address: String) -> bool:
	if not address.contains(":") or not address.is_valid_ip_address():
		return false
	var first := address.get_slice(":", 0)
	return not first.is_empty() and first.hex_to_int() >= 0x2000 and first.hex_to_int() <= 0x3FFF

## Whether dialing `host` cannot work because it is a public IPv6 address and this machine has none
## on any adapter (unique-local ones, such as a proxy's or a company VPN's tunnel, do not count):
## its packets would go nowhere and the join would only time out. `local` stands in for the
## machine's addresses (tests).
static func lacks_ipv6_for(host: String, local: Variant = null) -> bool:
	if not is_public_ipv6(host):
		return false
	var addresses: Array = IP.get_local_addresses() if local == null else local
	return not addresses.any(func(address: String) -> bool: return is_public_ipv6(address))

## This machine's addresses another player can reach it on, one of each kind, most useful kind
## first: [{"kind", "address", "adapter"}]. Of several home-network addresses the likeliest real
## one is given: on the adapter that also has a public IPv6 address (the one facing the
## internet), and 192.168.x.x before 10.x.x.x before 172.16-31.x.x (the range virtual switches
## and stale adapters tend to hold).
static func local_addresses() -> Array[Dictionary]:
	var best := {}
	for item: Dictionary in IP.get_local_interfaces():
		if skipped(str(item.get("friendly", "")) + " " + str(item.get("name", ""))):
			continue
		var addresses: Array = item.get("addresses", [])
		var facing := addresses.any(func(address: String) -> bool: return kind_of(address) == "ipv6")
		for address: String in addresses:
			var kind := kind_of(address)
			if kind.is_empty():
				continue
			var rank := (0 if facing else 10) + _lan_rank(address)
			if not best.has(kind) or rank < int(best[kind].rank):
				best[kind] = {"kind": kind, "address": address, "adapter": str(item.get("friendly", "")), "rank": rank}
	var found: Array[Dictionary] = []
	for kind: String in KINDS:
		if best.has(kind):
			var entry: Dictionary = best[kind]
			entry.erase("rank")
			found.append(entry)
	return found

static func candidates(limit: int) -> Array[String]:
	var ranked: Array = []
	for item: Dictionary in IP.get_local_interfaces():
		if skipped(str(item.get("friendly", "")) + " " + str(item.get("name", ""))):
			continue
		var addresses: Array = item.get("addresses", [])
		var facing := addresses.any(func(address: String) -> bool: return kind_of(address) == "ipv6")
		for address: String in addresses:
			var kind := kind_of(address)
			if not kind.is_empty():
				ranked.append([KINDS.find(kind) * 100 + (0 if facing else 10) + _lan_rank(address), address])
	ranked.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var found: Array[String] = []
	var public_v6 := 0
	for entry: Array in ranked:
		var address: String = entry[1]
		if found.size() >= limit or address in found:
			continue
		if kind_of(address) == "ipv6":
			if public_v6 >= 2:
				continue
			public_v6 += 1
		found.append(address)
	return found

static func _lan_rank(address: String) -> int:
	if address.begins_with("192.168."):
		return 0
	if address.begins_with("10."):
		return 1
	return 2

## An address as the room page shows it: a public one partly hidden (so a stream does not give it
## away; 复制 copies it whole), a network-internal one in full.
static func shown(kind: String, address: String) -> String:
	if kind == "ipv6":
		var groups := compact(address).split(":")
		return "%s:%s:****:****" % [groups[0], groups[1]]
	if kind == "ipv4":
		var octets := address.split(".")
		return "%s.%s.***.***" % [octets[0], octets[1]]
	return address

## Shared logs retain network types and ports, never hostnames or address prefixes.
static func masked(address: String, port: int = -1) -> String:
	var text := "hostname"
	if address.is_valid_ip_address():
		text = kind_of(address)
		if address.begins_with("198.18.") or address.begins_with("198.19."):
			text = "proxy"
		elif text.is_empty():
			text = "local/other"
	return text if port < 0 else "%s port %d" % [text, port]

## Every [host, port] of a list masked, for the online log.
static func masked_list(entries: Array) -> String:
	var parts: Array[String] = []
	for entry: Array in entries:
		parts.append(masked(str(entry[0]), int(entry[1])))
	return ", ".join(parts) if not parts.is_empty() else "none"

## Keep interfaces distinct without exposing user-defined adapter names.
static func adapters_text() -> String:
	var parts: Array[String] = []
	for item: Dictionary in IP.get_local_interfaces():
		var addresses: Array[String] = []
		for address: String in item.get("addresses", []):
			var lower := address.to_lower()
			if address.begins_with("127.") or address.begins_with("169.254.") or lower.begins_with("fe80") \
					or lower == "0:0:0:0:0:0:0:1" or lower == "::1":
				continue
			addresses.append(masked(address))
		if not addresses.is_empty():
			parts.append("(%s)" % ", ".join(addresses))
	return "; ".join(parts) if not parts.is_empty() else "none"
