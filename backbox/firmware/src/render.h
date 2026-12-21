// Screen layout for the backbox display. Plain C++ with no hardware in it, so the same code
// runs on the ESP32 and in the desktop simulator (backbox/sim).
//
// The screen is 320x240: the table's picture on top (320x176) and a score panel below (320x64).
#pragma once
#include <stdint.h>
#include <string.h>
#include <stdio.h>
#include "art.h"

#define SCREEN_W 320
#define SCREEN_H 240
#define PANEL_H (SCREEN_H - ART_H)

// Supplied by the hardware side: copy a block of pixels (2 bytes each, high byte first) to the screen.
void lcd_blit(int x, int y, int w, int h, const uint8_t *pixels);

enum { ST_ATTRACT = 0, ST_PLAY = 1, ST_BONUS = 2, ST_OVER = 3, ST_SETUP = 4 };

struct BackboxState {
    int table = 0;
    int state = ST_ATTRACT;
    long long score = 0;
    long long high = 0;
    int ball = 1;
    int bonus_x = 1;
    char message[24] = "";
    uint32_t message_until = 0;   // millisecond clock value when the message expires
    bool linked = false;          // the game is talking to us
    bool names = false;           // a page of names is showing in place of the picture
};

static uint8_t panel_buf[SCREEN_W * PANEL_H * 2];

static inline uint16_t pack565(int r, int g, int b) {
    return (uint16_t)(((r & 0xF8) << 8) | ((g & 0xFC) << 3) | (b >> 3));
}

static inline void panel_px(int x, int y, uint16_t c) {
    if (x < 0 || y < 0 || x >= SCREEN_W || y >= PANEL_H) return;
    uint8_t *p = panel_buf + (y * SCREEN_W + x) * 2;
    p[0] = (uint8_t)(c >> 8);
    p[1] = (uint8_t)c;
}

// Text in lamp-board style: every font pixel becomes a square lamp with a dark gap around it.
static void panel_text(const char *s, int x, int y, int scale, uint16_t lit, uint16_t unlit) {
    int dot = scale > 2 ? scale - 1 : scale;
    for (; *s; s++, x += 8 * scale) {
        int ch = (unsigned char)*s;
        if (ch >= 'a' && ch <= 'z') ch -= 32;
        if (ch < 32 || ch > 95) ch = '?';
        for (int gy = 0; gy < 8; gy++) {
            uint8_t row = pgm_read_byte(&FONT8[(ch - 32) * 8 + gy]);
            for (int gx = 0; gx < 8; gx++) {
                uint16_t c = (row & (0x80 >> gx)) ? lit : unlit;
                if (c == 0) continue;
                for (int dy = 0; dy < dot; dy++)
                    for (int dx = 0; dx < dot; dx++) panel_px(x + gx * scale + dx, y + gy * scale + dy, c);
            }
        }
    }
}

static void panel_text_centred(const char *s, int y, int scale, uint16_t lit, uint16_t unlit) {
    int w = (int)strlen(s) * 8 * scale;
    panel_text(s, (SCREEN_W - w) / 2, y, scale, lit, unlit);
}

static void with_commas(long long v, char *out) {
    char raw[24];
    snprintf(raw, sizeof raw, "%lld", v < 0 ? 0 : v);
    int n = (int)strlen(raw), o = 0;
    for (int i = 0; i < n; i++) {
        out[o++] = raw[i];
        if ((n - i - 1) % 3 == 0 && i != n - 1) out[o++] = ',';
    }
    out[o] = 0;
}

static void draw_art(int table) {
    if (table < 0 || table >= TABLE_COUNT) table = 0;
    // Each picture is one byte a pixel with its own 256-colour palette; a strip at a time is
    // turned into the panel's 16-bit colour here.
    static uint8_t strip[ART_W * 16 * 2];
    const uint8_t *art = ART[table];
    const uint8_t *pal = PAL[table];
    for (int y = 0; y < ART_H; y += 16) {          // in strips, so the hardware side needs no big buffer
        int h = ART_H - y < 16 ? ART_H - y : 16;
        const uint8_t *src = art + (size_t)y * ART_W;
        for (int i = 0; i < ART_W * h; i++) {
            uint8_t c = pgm_read_byte(src + i);
            strip[i * 2] = pgm_read_byte(pal + c * 2);
            strip[i * 2 + 1] = pgm_read_byte(pal + c * 2 + 1);
        }
        lcd_blit(0, y, ART_W, h, strip);
    }
}

// FOUNDING FATHERS: Mary Katharine Goddard's Baltimore broadside of January 1777 was the first
// printing to carry the signers' names. It has 55 of the 56: Thomas McKean had not yet signed.
static const char *const SIGNERS[] = {
    "J HANCOCK", "J BARTLETT", "W WHIPPLE", "M THORNTON", "S ADAMS", "J ADAMS", "R T PAINE", "E GERRY",
    "S HOPKINS", "W ELLERY", "R SHERMAN", "S HUNTINGTON", "W WILLIAMS", "O WOLCOTT", "W FLOYD",
    "P LIVINGSTON", "F LEWIS", "L MORRIS", "R STOCKTON", "J WITHERSPOON", "F HOPKINSON", "J HART",
    "A CLARK", "R MORRIS", "B RUSH", "B FRANKLIN", "J MORTON", "G CLYMER", "J SMITH", "G TAYLOR",
    "J WILSON", "G ROSS", "C RODNEY", "G READ", "S CHASE", "W PACA", "T STONE", "C CARROLL",
    "G WYTHE", "R H LEE", "T JEFFERSON", "B HARRISON", "T NELSON JR", "F L LEE", "C BRAXTON",
    "W HOOPER", "J HEWES", "J PENN", "E RUTLEDGE", "T HEYWARD JR", "T LYNCH JR", "A MIDDLETON",
    "B GWINNETT", "L HALL", "G WALTON",
};
#define SIGNER_COUNT ((int)(sizeof SIGNERS / sizeof SIGNERS[0]))

static uint8_t strip_buf[SCREEN_W * 16 * 2];

// One line of small text into the strip that starts at screen row `top`.
static void strip_text(const char *s, int x, int y, int top, uint16_t c) {
    if (y + 8 <= top || y >= top + 16) return;
    for (; *s; s++, x += 8) {
        int ch = (unsigned char)*s;
        if (ch < 32 || ch > 95) ch = '?';
        for (int gy = 0; gy < 8; gy++) {
            int row_y = y + gy - top;
            if (row_y < 0 || row_y >= 16) continue;
            uint8_t row = pgm_read_byte(&FONT8[(ch - 32) * 8 + gy]);
            for (int gx = 0; gx < 8; gx++) {
                int px = x + gx;
                if (!(row & (0x80 >> gx)) || px < 0 || px >= SCREEN_W) continue;
                uint8_t *p = strip_buf + (row_y * SCREEN_W + px) * 2;
                p[0] = (uint8_t)(c >> 8);
                p[1] = (uint8_t)c;
            }
        }
    }
}

// The names fill the picture area: a heading and three columns, like the broadside's own.
static void draw_names() {
    const uint16_t paper = pack565(232, 216, 176), ink = pack565(38, 26, 16), red = pack565(150, 30, 20);
    const char *h1 = "IN CONGRESS, JULY 4, 1776";
    const char *h2 = "BALTIMORE: MARY KATHARINE GODDARD";
    int rows = (SIGNER_COUNT + 2) / 3;
    for (int top = 0; top < ART_H; top += 16) {
        for (int i = 0; i < SCREEN_W * 16; i++) {
            strip_buf[i * 2] = (uint8_t)(paper >> 8);
            strip_buf[i * 2 + 1] = (uint8_t)paper;
        }
        strip_text(h1, (SCREEN_W - (int)strlen(h1) * 8) / 2, 2, top, red);
        strip_text(h2, (SCREEN_W - (int)strlen(h2) * 8) / 2, 12, top, ink);
        for (int i = 0; i < SIGNER_COUNT; i++)
            strip_text(SIGNERS[i], 2 + (i / rows) * 108, 23 + (i % rows) * 8, top, ink);
        lcd_blit(0, top, SCREEN_W, 16, strip_buf);
    }
}

// Draws the score panel. `now` is a millisecond clock.
static void draw_panel(const BackboxState &s, uint32_t now) {
    int t = (s.table >= 0 && s.table < TABLE_COUNT) ? s.table : 0;
    const uint8_t *L = LAMP[t];
    uint16_t lit = pack565(L[0], L[1], L[2]);
    uint16_t dim = pack565(L[0] * 2 / 3, L[1] * 2 / 3, L[2] * 2 / 3);
    uint16_t unlit = pack565(L[0] / 9, L[1] / 9, L[2] / 9);
    uint16_t back = pack565(10, 6, 4);
    for (int i = 0; i < SCREEN_W * PANEL_H; i++) {
        panel_buf[i * 2] = (uint8_t)(back >> 8);
        panel_buf[i * 2 + 1] = (uint8_t)back;
    }
    for (int x = 0; x < SCREEN_W; x++) {
        panel_px(x, 0, dim);
        panel_px(x, 1, lit);
    }
    char top[24] = "", big[24] = "";
    bool blink_on = (now / 600) % 2 == 0;
    if (!s.linked) {
        snprintf(top, sizeof top, "%s", "WAITING FOR GAME");
    } else if (s.message[0] && (int32_t)(s.message_until - now) > 0 && s.state != ST_ATTRACT) {
        snprintf(top, sizeof top, "%s", s.message);
        with_commas(s.score, big);
    } else if (s.state == ST_ATTRACT) {
        if ((now / 3000) % 2 == 0) {
            snprintf(top, sizeof top, "%s", "HIGH SCORE");
            with_commas(s.high, big);
        } else {
            snprintf(top, sizeof top, "%s", TABLE_NAME[t]);
            if (blink_on) snprintf(big, sizeof big, "%s", "PRESS START");
        }
    } else if (s.state == ST_OVER) {
        snprintf(top, sizeof top, "%s", "GAME OVER");
        with_commas(s.score, big);
    } else if (s.state == ST_SETUP) {
        snprintf(top, sizeof top, "%s", "BUTTON SETUP");
    } else {
        if (s.bonus_x > 1) snprintf(top, sizeof top, "BALL %d  BONUS %dX", s.ball, s.bonus_x);
        else snprintf(top, sizeof top, "BALL %d", s.ball);
        with_commas(s.score, big);
    }
    top[20] = 0;                                   // 20 letters fill the width at this size
    panel_text_centred(top, 9, 2, dim, 0);
    int n = (int)strlen(big);
    int scale = n <= 13 ? 3 : 2;
    if (n) panel_text_centred(big, scale == 3 ? 33 : 37, scale, lit, unlit);
    lcd_blit(0, ART_H, SCREEN_W, PANEL_H, panel_buf);
}

// One line from the game: "S,table,state,score,ball,bonus_x,high", "M,text" or "N,1" / "N,0".
// Returns 1 when the table changed (the picture needs redrawing), 2 for a settings command, else 0.
static int backbox_parse(BackboxState &s, char *line, uint32_t now, char *command_out) {
    if (line[0] == 'S' && line[1] == ',') {
        int table = 0, state = 0, ball = 1, bx = 1;
        long long score = 0, high = 0;
        if (sscanf(line + 2, "%d,%d,%lld,%d,%d,%lld", &table, &state, &score, &ball, &bx, &high) != 6) return 0;
        bool changed = table != s.table || !s.linked;
        if (s.names && (table != s.table || state != ST_PLAY)) { s.names = false; changed = true; }
        s.table = table; s.state = state; s.score = score; s.ball = ball; s.bonus_x = bx; s.high = high;
        s.linked = true;
        return changed ? 1 : 0;
    }
    if (line[0] == 'M' && line[1] == ',') {
        snprintf(s.message, sizeof s.message, "%s", line + 2);
        s.message_until = now + 2200;
        return 0;
    }
    if (line[0] == 'N' && line[1] == ',') {
        bool on = line[2] == '1';
        bool changed = on != s.names;
        s.names = on;
        return changed ? 1 : 0;
    }
    if ((line[0] == 'C' || line[0] == 'F') && line[1] == 0) {
        *command_out = line[0];
        return 2;
    }
    return 0;
}
