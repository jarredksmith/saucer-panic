// Saucer Panic backbox display, for the ESP32-2432S028 "cheap yellow display".
// It listens on its USB serial port (115200 baud) for score lines from the game and
// shows the table's picture with a lamp-board score panel underneath.
//
// The BOOT button on the back of the board fixes a wrong-looking picture:
//   short press  = try the next colour setting (there are four)
//   hold 1 sec   = turn the picture upside down
// Both choices are remembered.
#include <Arduino.h>
#include <SPI.h>
#include <Preferences.h>
#include "render.h"
#include "version.h"

static const int PIN_SCK = 14, PIN_MOSI = 13, PIN_MISO = 12, PIN_CS = 15, PIN_DC = 2, PIN_LIGHT = 21;
static const int PIN_BOOT = 0, PIN_LED_R = 4, PIN_LED_G = 16, PIN_LED_B = 17;

static SPIClass spi(HSPI);
static Preferences prefs;
static BackboxState st;
static int colour_mode = 0;      // bit 0 = inverted panel, bit 1 = red and blue swapped
static bool flipped = false;
static uint32_t last_line_at = 0, last_draw_at = 0;
static char line[96];
static int line_len = 0;

static void command(uint8_t c) {
    digitalWrite(PIN_DC, LOW);
    digitalWrite(PIN_CS, LOW);
    spi.write(c);
    digitalWrite(PIN_CS, HIGH);
}

static void data(const uint8_t *d, int n) {
    digitalWrite(PIN_DC, HIGH);
    digitalWrite(PIN_CS, LOW);
    spi.writeBytes(d, n);
    digitalWrite(PIN_CS, HIGH);
}

static void data1(uint8_t d) { data(&d, 1); }

static void apply_panel_settings() {
    uint8_t m = (flipped ? 0xE0 : 0x20) | ((colour_mode & 2) ? 0x00 : 0x08);   // landscape; 0x08 = BGR panel
    command(0x36); data1(m);
    command((colour_mode & 1) ? 0x21 : 0x20);
}

static void lcd_start() {
    pinMode(PIN_CS, OUTPUT); digitalWrite(PIN_CS, HIGH);
    pinMode(PIN_DC, OUTPUT);
    spi.begin(PIN_SCK, PIN_MISO, PIN_MOSI, -1);
    spi.beginTransaction(SPISettings(27000000, MSBFIRST, SPI_MODE0));
    command(0x01); delay(150);          // reset
    command(0x11); delay(120);          // wake
    command(0x3A); data1(0x55);         // 16-bit colour
    apply_panel_settings();
    command(0x29); delay(20);           // picture on
}

void lcd_blit(int x, int y, int w, int h, const uint8_t *pixels) {
    uint8_t a[4] = {(uint8_t)(x >> 8), (uint8_t)x, (uint8_t)((x + w - 1) >> 8), (uint8_t)(x + w - 1)};
    uint8_t b[4] = {(uint8_t)(y >> 8), (uint8_t)y, (uint8_t)((y + h - 1) >> 8), (uint8_t)(y + h - 1)};
    command(0x2A); data(a, 4);
    command(0x2B); data(b, 4);
    command(0x2C);
    data(pixels, w * h * 2);
}

static void redraw_all() {
    if (st.names) draw_names(); else draw_art(st.table);
    draw_panel(st, millis());
    last_draw_at = millis();
}

static void settings_command(char c) {
    if (c == 'C') { colour_mode = (colour_mode + 1) & 3; prefs.putUChar("colour", colour_mode); }
    if (c == 'F') { flipped = !flipped; prefs.putBool("flip", flipped); }
    apply_panel_settings();
    redraw_all();
}

void setup() {
    Serial.setRxBufferSize(2048);
    Serial.begin(115200);
    for (int p : {PIN_LED_R, PIN_LED_G, PIN_LED_B}) { pinMode(p, OUTPUT); digitalWrite(p, HIGH); }   // LED off
    pinMode(PIN_BOOT, INPUT_PULLUP);
    prefs.begin("backbox", false);
    colour_mode = prefs.getUChar("colour", 0) & 3;
    flipped = prefs.getBool("flip", false);
    lcd_start();
    redraw_all();
    pinMode(PIN_LIGHT, OUTPUT); digitalWrite(PIN_LIGHT, HIGH);
}

void loop() {
    uint32_t now = millis();
    bool dirty = false;
    while (Serial.available()) {
        char c = (char)Serial.read();
        if (c == '\r') continue;
        if (c != '\n') {
            if (line_len < (int)sizeof(line) - 1) line[line_len++] = c;
            continue;
        }
        line[line_len] = 0;
        line_len = 0;
        if (line[0] == 'V' && line[1] == 0) {          // the Pi asks which firmware this is
            Serial.printf("V,%s\n", FW_VERSION);
            continue;
        }
        char cmd = 0;
        int r = backbox_parse(st, line, now, &cmd);
        last_line_at = now;
        if (r == 1) redraw_all();
        else if (r == 2) settings_command(cmd);
        else dirty = true;
    }
    if (st.linked && now - last_line_at > 6000) {      // the game has gone quiet
        st.linked = false;
        dirty = true;
        if (st.names) { st.names = false; redraw_all(); }
    }
    // BOOT button
    static uint32_t down_at = 0;
    static bool was_down = false, long_done = false;
    bool down = digitalRead(PIN_BOOT) == LOW;
    if (down && !was_down) { down_at = now; long_done = false; }
    if (down && !long_done && now - down_at > 1000) { long_done = true; settings_command('F'); }
    if (!down && was_down && !long_done && now - down_at > 30) settings_command('C');
    was_down = down;

    if ((dirty && now - last_draw_at > 40) || now - last_draw_at > 300) {
        draw_panel(st, now);
        last_draw_at = now;
    }
    delay(2);
}
