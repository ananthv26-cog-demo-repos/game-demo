extends Node

signal request_received(peer: StreamPeerTCP, method: String, path: String, body: String)

const HOST := "127.0.0.1"
const HEADER_LIMIT := 4096
const BODY_LIMIT := 16384
const CLIENT_LIMIT := 8
const CLIENT_TIMEOUT_MS := 5000
const STATUS := {
	200: "OK", 400: "Bad Request", 403: "Forbidden", 404: "Not Found",
	409: "Conflict", 413: "Content Too Large", 415: "Unsupported Media Type",
	422: "Unprocessable Content", 500: "Internal Server Error",
}

var _listener := TCPServer.new()
var _clients: Array[Dictionary] = []
var _port := 0


func _ready() -> void:
	set_process(false)


func listen(port: int) -> Error:
	var error := _listener.listen(port, HOST)
	if error == OK:
		_port = port
		set_process(true)
	return error


func _process(_delta: float) -> void:
	while _listener.is_connection_available() and _clients.size() < CLIENT_LIMIT:
		var peer := _listener.take_connection()
		if peer == null:
			break
		_clients.append({"peer": peer, "bytes": PackedByteArray(), "since": Time.get_ticks_msec()})
	for index in range(_clients.size() - 1, -1, -1):
		if _read(_clients[index]):
			_clients.remove_at(index)


func _read(client: Dictionary) -> bool:
	var peer: StreamPeerTCP = client.peer
	peer.poll()
	if peer.get_status() != StreamPeerTCP.STATUS_CONNECTED or Time.get_ticks_msec() - client.since > CLIENT_TIMEOUT_MS:
		peer.disconnect_from_host()
		return true
	var available := peer.get_available_bytes()
	if available == 0:
		return false
	var buffer: PackedByteArray = client.bytes
	if available + buffer.size() > HEADER_LIMIT + BODY_LIMIT:
		respond(peer, 413, {"error": "Request is too large."})
		return true
	var data := peer.get_data(available)
	if data[0] != OK:
		peer.disconnect_from_host()
		return true
	buffer.append_array(data[1])
	client.bytes = buffer
	var boundary := _header_boundary(buffer)
	if boundary == -1:
		if buffer.size() < HEADER_LIMIT:
			return false
		respond(peer, 413, {"error": "Request headers are too large."})
		return true
	if boundary + 4 > HEADER_LIMIT:
		respond(peer, 413, {"error": "Request headers are too large."})
		return true
	var lines := buffer.slice(0, boundary).get_string_from_ascii().split("\r\n")
	var request := lines[0].split(" ")
	if request.size() != 3 or request[2] not in ["HTTP/1.1", "HTTP/1.0"]:
		respond(peer, 400, {"error": "Invalid request line."})
		return true
	var headers := {}
	for index in range(1, lines.size()):
		var pair := lines[index].split(":", true, 1)
		if pair.size() != 2:
			respond(peer, 400, {"error": "Invalid request header."})
			return true
		var key := pair[0].strip_edges().to_lower()
		if headers.has(key) and key in ["host", "content-length", "content-type"]:
			respond(peer, 400, {"error": "Duplicate request header."})
			return true
		headers[key] = pair[1].strip_edges()
	if headers.get("host", "") not in [HOST, "localhost", "%s:%d" % [HOST, _port], "localhost:%d" % _port] or headers.has("origin"):
		respond(peer, 403, {"error": "Tuning Lab only accepts local tools."})
		return true
	var length_text: String = headers.get("content-length", "0")
	if headers.has("transfer-encoding") or not length_text.is_valid_int() or length_text.begins_with("-"):
		respond(peer, 400, {"error": "Invalid Content-Length."})
		return true
	var length := length_text.to_int()
	if length > BODY_LIMIT:
		respond(peer, 413, {"error": "Request body is too large."})
		return true
	if request[0] == "POST" and headers.get("content-type", "").split(";")[0].strip_edges().to_lower() != "application/json":
		respond(peer, 415, {"error": "POST requires application/json."})
		return true
	var body_start := boundary + 4
	if buffer.size() < body_start + length:
		return false
	request_received.emit(peer, request[0], request[1], buffer.slice(body_start, body_start + length).get_string_from_utf8())
	return true


static func _header_boundary(buffer: PackedByteArray) -> int:
	for index in range(mini(buffer.size() - 3, HEADER_LIMIT)):
		if buffer[index] == 13 and buffer[index + 1] == 10 and buffer[index + 2] == 13 and buffer[index + 3] == 10:
			return index
	return -1


static func respond(peer: StreamPeerTCP, status: int, payload: Dictionary) -> void:
	var body := JSON.stringify(payload).to_utf8_buffer()
	var header := ("HTTP/1.1 %d %s\r\nContent-Type: application/json\r\nContent-Length: %d\r\nCache-Control: no-store\r\nConnection: close\r\n\r\n" % [
		status, STATUS[status], body.size(),
	]).to_utf8_buffer()
	header.append_array(body)
	peer.put_data(header)
	peer.disconnect_from_host()
