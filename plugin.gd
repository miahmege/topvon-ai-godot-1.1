tool
extends EditorPlugin

var dock
var api_input
var prompt_input
var mode_option
var output_box
var status_label
var http = null

const API_URL = "https://idfrlfwewfgkkreooham.supabase.co/functions/v1/api-generate"
const SETTINGS_KEY = "topvon/api_key"
const API_KEY_PAGE_URL = "https://topvon.com/api"

# ================= INIT =================

func _enter_tree():

	dock = VBoxContainer.new()

	var title = Label.new()
	title.text = "Topvon AI"
	dock.add_child(title)

	# API KEY
	var api_label = Label.new()
	api_label.text = "API Key:"
	dock.add_child(api_label)

	api_input = LineEdit.new()
	api_input.secret = true
	dock.add_child(api_input)

	var settings = get_editor_interface().get_editor_settings()
	if settings.has_setting(SETTINGS_KEY):
		api_input.text = str(settings.get_setting(SETTINGS_KEY))

	var get_key_btn = Button.new()
	get_key_btn.text = "Get API Key"
	get_key_btn.connect("pressed", self, "_open_api_page")
	dock.add_child(get_key_btn)

	# PROMPT
	var prompt_label = Label.new()
	prompt_label.text = "Prompt:"
	dock.add_child(prompt_label)

	prompt_input = TextEdit.new()
	prompt_input.rect_min_size = Vector2(340, 100)
	dock.add_child(prompt_input)

	# MODE
	mode_option = OptionButton.new()
	mode_option.add_item("quality")
	mode_option.add_item("speed")
	dock.add_child(mode_option)

	# GENERATE
	var gen_btn = Button.new()
	gen_btn.text = "Generate"
	gen_btn.connect("pressed", self, "_on_generate")
	dock.add_child(gen_btn)

	# STATUS
	status_label = Label.new()
	dock.add_child(status_label)

	# OUTPUT
	output_box = TextEdit.new()
	output_box.readonly = true
	output_box.rect_min_size = Vector2(340, 220)
	dock.add_child(output_box)

	add_control_to_dock(DOCK_SLOT_RIGHT_UL, dock)

	_setup_http()

	print("[Topvon] Plugin loaded.")


func _exit_tree():

	if dock:
		remove_control_from_docks(dock)
		dock.free()

	if http and is_instance_valid(http):
		http.queue_free()


# ================= HTTP =================

func _setup_http():

	http = HTTPRequest.new()
	http.set_use_threads(true)
	get_tree().get_root().add_child(http)
	http.connect("request_completed", self, "_on_request_completed")

	print("[Topvon] HTTP ready.")


# ================= OPEN API PAGE =================

func _open_api_page():
	OS.shell_open(API_KEY_PAGE_URL)


# ================= GENERATE =================

func _on_generate():

	print("[Topvon] Generate pressed")

	var api_key = api_input.text.strip_edges()
	var prompt = prompt_input.text.strip_edges()
	var mode = mode_option.get_item_text(mode_option.get_selected())

	if api_key == "":
		status_label.text = "Enter API Key."
		return

	if prompt == "":
		status_label.text = "Enter Prompt."
		return

	get_editor_interface().get_editor_settings().set_setting(SETTINGS_KEY, api_key)

	status_label.text = "Generating..."
	output_box.text = ""

	var headers = [
		"Content-Type: application/json",
		"Authorization: Bearer " + api_key
	]

	var body = to_json({
		"prompt": prompt,
		"engine": "godot-3.6",
		"mode": mode
	})

	var err = http.request(
		API_URL,
		headers,
		true,
		HTTPClient.METHOD_POST,
		body
	)

	print("[Topvon] request() returned:", err)

	if err != OK:
		status_label.text = "Request failed."


# ================= RESPONSE =================

func _on_request_completed(result, response_code, headers, body):

	print("[Topvon] Response code:", response_code)

	var text = body.get_string_from_utf8()

	if response_code != 200:
		status_label.text = "HTTP Error: " + str(response_code)
		output_box.text = text
		return

	var parsed = JSON.parse(text)

	if parsed.error != OK:
		status_label.text = "Invalid JSON."
		output_box.text = text
		return

	var data = parsed.result

	if data.has("success") and data["success"] == true:

		var generated_code = data.get("code", "")
		output_box.text = generated_code

		# 🔥 SAFE REPLACE FOR GODOT 3.6
		var open_scripts = get_editor_interface().get_open_scripts()

		if open_scripts.size() > 0:

			var script = open_scripts[0]

			if script is Script:
				script.source_code = generated_code
				script.reload()
				status_label.text = "Success | Script replaced."
			else:
				status_label.text = "Generated (No valid script)."

		else:
			# لو مفيش سكربت مفتوح
			var file = File.new()
			var path = "res://TopvonGenerated.gd"

			if file.open(path, File.WRITE) == OK:
				file.store_string(generated_code)
				file.close()
				status_label.text = "Success | Saved as TopvonGenerated.gd"
			else:
				status_label.text = "Generated but failed to save."

	else:
		status_label.text = data.get("error", "Unknown error")
		output_box.text = text
