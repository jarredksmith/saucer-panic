class_name Backbox
extends Node
## Tells the backbox display what to show. It sends short text lines over UDP to
## pi/backbox_bridge.py, which passes them to the display's USB serial port.
##   S,table,state,score,ball,bonus_x,high      M,message text
##   N,1 / N,0   show or hide a table's page of names in place of its picture (Founding Fathers)

const PORT := 47800

var udp := PacketPeerUDP.new()
var last_line := ""
var last_msg := -1
var resend := 0.0
var linked := false      # the bridge says a display is plugged in
var quiet := 0.0
var names := false
var names_resend := 0.0


func _ready() -> void:
	udp.set_dest_address("127.0.0.1", PORT)


func _listen(delta: float) -> void:
	# the bridge answers each packet with "1" (display plugged in) or "0"
	quiet += delta
	while udp.get_available_packet_count() > 0:
		var reply := udp.get_packet()
		linked = reply.size() > 0 and reply[0] == 49
		quiet = 0.0
	if quiet > 4.0:
		linked = false


func show_table(delta: float, table_index: int, high: int) -> void:
	## While flipping through the tables: this table's picture, on its title screen.
	_listen(delta)
	resend -= delta
	var line := "S,%d,%d,0,1,1,%d" % [table_index, Game.ATTRACT, high]
	if line != last_line or resend <= 0.0:
		last_line = line
		resend = 1.0
		udp.put_packet((line + "\n").to_utf8_buffer())


func update(delta: float, table_index: int, game: Game, hud: Hud) -> void:
	_listen(delta)
	if game == null or hud == null:
		return
	# the backbox knows four states; the guide counts as the title screen, initials as game over
	var st := game.state
	if st == Game.GUIDE:
		st = Game.ATTRACT
	elif st == Game.ENTRY:
		st = Game.OVER
	var line := "S,%d,%d,%d,%d,%d,%d" % [table_index, st, game.score, game.ball_num, game.bonus_x,
			game.high_score]
	resend -= delta
	if line != last_line or resend <= 0.0:
		last_line = line
		resend = 1.0
		udp.put_packet((line + "\n").to_utf8_buffer())
	var want: bool = game.rules != null and game.rules.get("names_on") == true and game.state == Game.PLAY
	names_resend -= delta
	if want != names or (want and names_resend <= 0.0):
		names = want
		names_resend = 1.0
		udp.put_packet(("N,%d\n" % int(want)).to_utf8_buffer())
	if hud.msg_serial != last_msg:
		last_msg = hud.msg_serial
		var text := hud.msg_last.to_upper().replace("\n", " ").left(20)
		if text != "":
			udp.put_packet(("M," + text + "\n").to_utf8_buffer())
