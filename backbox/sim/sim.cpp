// Desktop stand-in for the display: reads the same lines the game sends (stdin), runs the same
// drawing code as the firmware, and writes the screen to a .ppm picture.
//   sim out.ppm [clock_ms] < lines.txt
#include <stdlib.h>
#include <vector>
#define pgm_read_byte(p) (*(const uint8_t *)(p))
#include "../firmware/src/render.h"

static std::vector<uint8_t> screen(SCREEN_W * SCREEN_H * 3, 0);
static int out_of_bounds = 0;

void lcd_blit(int x, int y, int w, int h, const uint8_t *px) {
    if (x < 0 || y < 0 || x + w > SCREEN_W || y + h > SCREEN_H) { out_of_bounds++; return; }
    for (int j = 0; j < h; j++)
        for (int i = 0; i < w; i++) {
            uint16_t c = (uint16_t)((px[0] << 8) | px[1]);
            px += 2;
            uint8_t *o = &screen[((y + j) * SCREEN_W + x + i) * 3];
            o[0] = (uint8_t)(((c >> 11) & 31) * 255 / 31);
            o[1] = (uint8_t)(((c >> 5) & 63) * 255 / 63);
            o[2] = (uint8_t)((c & 31) * 255 / 31);
        }
}

int main(int argc, char **argv) {
    uint32_t now = argc > 2 ? (uint32_t)atol(argv[2]) : 0;
    BackboxState st;
    char line[96], cmd = 0;
    int lines = 0;
    while (fgets(line, sizeof line, stdin)) {
        line[strcspn(line, "\r\n")] = 0;
        backbox_parse(st, line, now, &cmd);
        lines++;
    }
    if (st.names) draw_names(); else draw_art(st.table);
    draw_panel(st, now);
    FILE *f = fopen(argc > 1 ? argv[1] : "screen.ppm", "wb");
    fprintf(f, "P6\n%d %d\n255\n", SCREEN_W, SCREEN_H);
    fwrite(screen.data(), 1, screen.size(), f);
    fclose(f);
    printf("lines=%d table=%d state=%d score=%lld out_of_bounds=%d\n", lines, st.table, st.state, st.score, out_of_bounds);
    return out_of_bounds ? 1 : 0;
}
