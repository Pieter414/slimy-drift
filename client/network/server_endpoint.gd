extends RefCounted

const LOCAL_URL := "ws://127.0.0.1:8787/ws"
static var preferred := ""


static func resolve() -> String:
	# Browser builds follow the page's origin, including any non-default port.
	if OS.has_feature("web"):
		var location := JavaScriptBridge.get_interface("location")
		if location == null:
			return ""
		return web_url(location.protocol, location.host, OS.is_debug_build())

	var url := launch_url()
	if url.is_empty():
		url = preferred
	if url.is_empty():
		url = str(ProjectSettings.get_setting("slimmy/network/server_url", "")).strip_edges()
	return native_url(url, OS.is_debug_build())


static func launch_url() -> String:
	var url := OS.get_environment("SLIMMY_SERVER_URL").strip_edges()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--server-url="):
			url = arg.trim_prefix("--server-url=").strip_edges()
			break
	return url


static func from_field(text: String, debug: bool) -> String:
	var url := text.strip_edges().trim_suffix("/")
	if url.is_empty():
		return ""
	if not "://" in url:
		if url in ["localhost", "127.0.0.1"]:
			return LOCAL_URL
		url = "wss://" + url
	if not "/" in url.get_slice("://", 1):
		url += "/ws"
	return native_url(url, debug)


static func web_url(protocol: String, host: String, debug: bool) -> String:
	if host.is_empty():
		return ""
	if protocol == "https:":
		return "wss://" + host + "/ws"
	var loopback := (
		host.get_slice(":", 0) in ["localhost", "127.0.0.1"]
		or host == "[::1]" or host.begins_with("[::1]:")
	)
	if protocol == "http:" and (debug or loopback):
		return "ws://" + host + "/ws"
	return ""


static func native_url(url: String, debug: bool) -> String:
	if url.is_empty() and debug:
		return LOCAL_URL
	if url == LOCAL_URL:
		# The bundled local server can be selected explicitly on desktop.
		return LOCAL_URL
	if not (url.begins_with("wss://") or (debug and url.begins_with("ws://"))):
		return ""
	# This protocol uses a plain endpoint. Credentials travel only in frames.
	var authority := url.get_slice("://", 1).get_slice("/", 0)
	if authority.is_empty() or url != url.strip_escapes() or " " in url:
		return ""
	if "@" in url or "?" in url or "#" in url or "\\" in url or url.count("://") != 1:
		return ""
	if url.length() > 255 or authority.ends_with(":"):
		return ""
	if ":" in authority and not authority.ends_with("]"):
		var port := authority.get_slice(":", authority.get_slice_count(":") - 1)
		if not port.is_valid_int() or int(port) < 1 or int(port) > 65535:
			return ""
	return url
