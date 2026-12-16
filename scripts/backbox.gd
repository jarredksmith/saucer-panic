class_name Backbox
extends Node
## Tells the backbox display what to show. It sends short text lines over UDP to
## pi/backbox_bridge.py, which passes them to the display's USB serial port.
##   S,table,state,score,ball,bonus_x,high      M,message text

const PORT := 47800

var udp := PacketPeerUDP.new()
var last_line := ""
var last_msg := -1
var resend := 0.0


func _ready() -> void:
	udp.set_dest_address("127.0.0.1", PORT)


func update(delta: float, table_index: int, game: Game, hud: Hud) -> void:
	if game == null or hud == null:
		return
	var line := "S,%d,%d,%d,%d,%d,%d" % [table_index, game.state, game.score, game.ball_num, game.bonus_x,
			game.high_score]
	resend -= delta
	if line != last_line or resend <= 0.0:
		last_line = line
		resend = 1.0
		udp.put_packet((line + "\n").to_utf8_buffer())
	if hud.msg_serial != last_msg:
		last_msg = hud.msg_serial
		var text := hud.msg_last.to_upper().replace("\n", " ").left(20)
		if text != "":
			udp.put_packet(("M," + text + "\n").to_utf8_buffer())
