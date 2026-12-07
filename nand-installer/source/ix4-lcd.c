/*
 * ix4-lcd.c - Front-panel 128x64 ST7565R LCD daemon for Lenovo/Iomega ix4-300d
 * Drives ST7565R parallel bus via Linux GPIO v2 ioctls (/dev/gpiochip0..1),
 * controls PWM3 backlight (/sys/class/leds/ix4-300d:lcd:backlight), polls
 * front-panel BTN_0/BTN_1 keys, and expands built-in & custom {tokens}.
 * Signals: SIGUSR1=next page, SIGUSR2=backlight, SIGHUP=invert, SIGALRM=auto.
 */
#include <ctype.h>
#include <fcntl.h>
#include <glob.h>
#include <linux/gpio.h>
#include <linux/input.h>
#include <poll.h>
#include <signal.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/stat.h>
#include <sys/sysinfo.h>
#include <sys/utsname.h>
#include <time.h>
#include <unistd.h>

#define MAX_PAGES 16
#define MAX_TOKENS 32
#define MAX_TPL 256
#define MAX_OUT 192

struct custom_tok { char name[24]; char file[128]; char cmd[256]; int div; int ttl; time_t last_ts; char cache[64]; };
static struct custom_tok ctoks[MAX_TOKENS];
static int num_ctoks = 0;
static const uint8_t font5x7[95][5] = {
{0x00,0x00,0x00,0x00,0x00},
{0x00,0x00,0x5f,0x00,0x00},
{0x00,0x07,0x00,0x07,0x00},
{0x14,0x7f,0x14,0x7f,0x14},
{0x24,0x2a,0x7f,0x2a,0x12},
{0x23,0x13,0x08,0x64,0x62},
{0x36,0x49,0x55,0x22,0x50},
{0x00,0x05,0x03,0x00,0x00},
{0x00,0x1c,0x22,0x41,0x00},
{0x00,0x41,0x22,0x1c,0x00},
{0x14,0x08,0x3e,0x08,0x14},
{0x08,0x08,0x3e,0x08,0x08},
{0x00,0x50,0x30,0x00,0x00},
{0x08,0x08,0x08,0x08,0x08},
{0x00,0x60,0x60,0x00,0x00},
{0x20,0x10,0x08,0x04,0x02},
{0x3e,0x51,0x49,0x45,0x3e},
{0x00,0x42,0x7f,0x40,0x00},
{0x42,0x61,0x51,0x49,0x46},
{0x21,0x41,0x45,0x4b,0x31},
{0x18,0x14,0x12,0x7f,0x10},
{0x27,0x45,0x45,0x45,0x39},
{0x3c,0x4a,0x49,0x49,0x30},
{0x01,0x71,0x09,0x05,0x03},
{0x36,0x49,0x49,0x49,0x36},
{0x06,0x49,0x49,0x29,0x1e},
{0x00,0x36,0x36,0x00,0x00},
{0x00,0x56,0x36,0x00,0x00},
{0x08,0x14,0x22,0x41,0x00},
{0x14,0x14,0x14,0x14,0x14},
{0x00,0x41,0x22,0x14,0x08},
{0x02,0x01,0x51,0x09,0x06},
{0x32,0x49,0x79,0x41,0x3e},
{0x7e,0x11,0x11,0x11,0x7e},
{0x7f,0x49,0x49,0x49,0x36},
{0x3e,0x41,0x41,0x41,0x22},
{0x7f,0x41,0x41,0x22,0x1c},
{0x7f,0x49,0x49,0x49,0x41},
{0x7f,0x09,0x09,0x09,0x01},
{0x3e,0x41,0x49,0x49,0x7a},
{0x7f,0x08,0x08,0x08,0x7f},
{0x00,0x41,0x7f,0x41,0x00},
{0x20,0x40,0x41,0x3f,0x01},
{0x7f,0x08,0x14,0x22,0x41},
{0x7f,0x40,0x40,0x40,0x40},
{0x7f,0x02,0x0c,0x02,0x7f},
{0x7f,0x04,0x08,0x10,0x7f},
{0x3e,0x41,0x41,0x41,0x3e},
{0x7f,0x09,0x09,0x09,0x06},
{0x3e,0x41,0x51,0x21,0x5e},
{0x7f,0x09,0x19,0x29,0x46},
{0x46,0x49,0x49,0x49,0x31},
{0x01,0x01,0x7f,0x01,0x01},
{0x3f,0x40,0x40,0x40,0x3f},
{0x1f,0x20,0x40,0x20,0x1f},
{0x3f,0x40,0x38,0x40,0x3f},
{0x63,0x14,0x08,0x14,0x63},
{0x07,0x08,0x70,0x08,0x07},
{0x61,0x51,0x49,0x45,0x43},
{0x00,0x7f,0x41,0x41,0x00},
{0x02,0x04,0x08,0x10,0x20},
{0x00,0x41,0x41,0x7f,0x00},
{0x04,0x02,0x01,0x02,0x04},
{0x40,0x40,0x40,0x40,0x40},
{0x00,0x01,0x02,0x04,0x00},
{0x20,0x54,0x54,0x54,0x78},
{0x7f,0x48,0x44,0x44,0x38},
{0x38,0x44,0x44,0x44,0x20},
{0x38,0x44,0x44,0x48,0x7f},
{0x38,0x54,0x54,0x54,0x18},
{0x08,0x7e,0x09,0x01,0x02},
{0x0c,0x52,0x52,0x52,0x3e},
{0x7f,0x08,0x04,0x04,0x78},
{0x00,0x44,0x7d,0x40,0x00},
{0x20,0x40,0x44,0x3d,0x00},
{0x7f,0x10,0x28,0x44,0x00},
{0x00,0x41,0x7f,0x40,0x00},
{0x7c,0x04,0x18,0x04,0x78},
{0x7c,0x08,0x04,0x04,0x78},
{0x38,0x44,0x44,0x44,0x38},
{0x7c,0x14,0x14,0x14,0x08},
{0x08,0x14,0x14,0x18,0x7c},
{0x7c,0x08,0x04,0x04,0x08},
{0x48,0x54,0x54,0x54,0x20},
{0x04,0x3f,0x44,0x40,0x20},
{0x3c,0x40,0x40,0x20,0x7c},
{0x1c,0x20,0x40,0x20,0x1c},
{0x3c,0x40,0x30,0x40,0x3c},
{0x44,0x28,0x10,0x28,0x44},
{0x0c,0x50,0x50,0x50,0x3c},
{0x44,0x64,0x54,0x4c,0x44},
 {0x00,0x08,0x36,0x41,0x00}, {0x00,0x00,0x7f,0x00,0x00}, {0x00,0x41,0x36,0x08,0x00}, {0x08,0x04,0x08,0x10,0x08}
};
static int fd0 = -1, fd1 = -1;
static uint64_t b0 = 0, b1 = 0;
static uint8_t fb[8][128];
static char pages[MAX_PAGES][8][MAX_TPL];
static uint8_t page_scroll[MAX_PAGES][8];
static char page_bmp[MAX_PAGES][128];
static char page_b64[MAX_PAGES][1600];
static int page_bmp_inv[MAX_PAGES];
static char rendered[8][MAX_OUT];
static int num_pages = 0, cfg_def_pg = 1, cfg_bl = 3, cfg_inv = 1, cfg_con = 38, cfg_ref = 5, cfg_auto = 0, cfg_ms = 400, cfg_px = 6, cfg_save = 0, cfg_ss = 0, ss_sleep = 0, cfg_err = 0, err_sleep = 0;
static uint64_t prev_rx = 0, prev_tx = 0, prev_ns = 0, cur_rx_bps = 0, cur_tx_bps = 0;
static uint64_t prev_cpu_busy = 0, prev_cpu_tot = 0;

static int read_cpu_load(void) {
 FILE *f = fopen("/proc/stat", "r");
 unsigned long long u = 0, n = 0, s = 0, id = 0, io = 0, irq = 0, sirq = 0, st = 0;
 int pct = 0;
 if (!f) return 0;
 if (fscanf(f, "cpu %llu %llu %llu %llu %llu %llu %llu %llu", &u, &n, &s, &id, &io, &irq, &sirq, &st) >= 4) {
  uint64_t busy = u + n + s + irq + sirq + st;
  uint64_t tot = busy + id + io;
  if (prev_cpu_tot > 0 && tot > prev_cpu_tot) {
   pct = (int)(((busy - prev_cpu_busy) * 100ULL) / (tot - prev_cpu_tot));
  } else if (tot > 0) {
   pct = (int)((busy * 100ULL) / tot);
  }
  prev_cpu_busy = busy;
  prev_cpu_tot = tot;
 }
 fclose(f);
 if (pct < 0) pct = 0; if (pct > 100) pct = 100;
 return pct;
}
static volatile sig_atomic_t running = 1, next_pg = 0, next_bl = 0, tog_inv = 0, tog_auto = 0;

static void on_sig(int s) { if (s == SIGUSR1) next_pg = 1; else if (s == SIGUSR2) next_bl = 1; else if (s == SIGHUP) tog_inv = 1; else if (s == SIGALRM) tog_auto = 1; else running = 0; }

static void sync_io(void) {
 struct gpio_v2_line_values v0 = { .bits = b0, .mask = 0x0fULL }, v1 = { .bits = b1, .mask = 0x1ffULL };
 ioctl(fd0, GPIO_V2_LINE_SET_VALUES_IOCTL, &v0); ioctl(fd1, GPIO_V2_LINE_SET_VALUES_IOCTL, &v1);
}

static void wr(int data, uint8_t val) {
 struct timespec ts = {0, 2000};
 b0 = (data ? 4ULL : 0ULL) | 2ULL; b1 = (b1 & ~0x1feULL) | (((uint64_t)val) << 1) | 1ULL;
 sync_io(); nanosleep(&ts, NULL); b1 &= ~1ULL; sync_io(); nanosleep(&ts, NULL); b0 |= 1ULL; sync_io();
}

/* Initialize ST7565R controller registers, bias, contrast, and polarity */
static void lcd_init(uint8_t c, int inv) {
 b0 = 1ULL; b1 = 0ULL; sync_io(); usleep(20000); b0 = 3ULL; sync_io(); usleep(20000);
 wr(0, 0xA2); wr(0, 0xA0); wr(0, 0xC8); wr(0, 0x40);
 wr(0, 0x2C); usleep(5000); wr(0, 0x2E); usleep(5000); wr(0, 0x2F); usleep(5000);
 wr(0, 0x24); wr(0, 0x81); wr(0, c & 0x3F); wr(0, 0xA4); wr(0, inv ? 0xA7 : 0xA6); wr(0, 0xAF);
}

static void set_bl_level(int lvl) {
 static const int pv[4] = { 0, 96, 180, 255 }; int v = pv[lvl & 3]; glob_t g;
 if (glob("/sys/bus/i2c/devices/0-002e/hwmon/hwmon*", 0, NULL, &g) == 0 && g.gl_pathc > 0) {
  char p[128]; FILE *f;
  snprintf(p, sizeof(p), "%s/pwm3_min", g.gl_pathv[0]); if ((f = fopen(p, "w"))) { fputs("0\n", f); fclose(f); }
  snprintf(p, sizeof(p), "%s/pwm3_enable", g.gl_pathv[0]); if ((f = fopen(p, "w"))) { fputs(v >= 255 ? "0\n" : "1\n", f); fclose(f); }
  snprintf(p, sizeof(p), "%s/pwm3", g.gl_pathv[0]); if ((f = fopen(p, "w"))) { fprintf(f, "%d\n", v); fclose(f); }
 } globfree(&g);
}

static void save_uci_opt(const char *opt, int val) {
 if (!cfg_save) return;
 char cmd[256]; snprintf(cmd, sizeof(cmd), "sed -i 's/^%s=.*/%s=%d/' /etc/ix4-lcd/ix4-lcd.conf 2>/dev/null &", opt, opt, val);
 if (system(cmd) < 0) {}
}

/* Render 5x7 ASCII glyphs into 8x128 page framebuffer with horizontal clip */
static void puts_fb_clip(int pg, int x, int clip_l, int clip_r, const char *s) {
 if (clip_l < 0) clip_l = 0;
 if (clip_r > 128) clip_r = 128;
 while (*s == ' ' || *s == '\t') { s++; x += 6; }
 while (*s && x < clip_r) {
  if (*s == '\t') { s++; x += 6; continue; }
  int k = (*s >= 32 && *s <= 126) ? (*s - 32) : 0, i; s++;
  for (i = 0; i < 5; i++, x++) {
   if (x >= clip_l && x < clip_r) fb[pg][x] = font5x7[k][i];
  }
  if (x >= clip_l && x < clip_r) fb[pg][x] = 0;
  x++;
 }
}

static void puts_fb(int pg, int col, const char *s) {
 puts_fb_clip(pg, col, 0, 128, s);
}

static int row_split_prefix(const char *s, int *pfx_chars) {
 const char *p, *sep = NULL;
 int colons = 0;
 for (p = s; *p; p++) {
  if (*p == ':') { colons++; sep = p; }
 }
 if (colons == 1 && sep && (sep - s) > 0 && (sep - s) <= 12) {
  int adv = (sep[1] == ' ') ? 2 : 1;
  *pfx_chars = (int)(sep - s + adv);
  return (*pfx_chars) * 6;
 }
 *pfx_chars = 0;
 return 0;
}

static int row_needs_scroll(int cur_pg, int r, int tick) {
 int len = (int)strlen(rendered[r]);
 uint8_t mode = page_scroll[cur_pg][r];
 if (len <= 21 || mode == 1) return 0;
 int pfx_c = 0, pfx_px = row_split_prefix(rendered[r], &pfx_c);
 int val_len = len - pfx_c, avail = 128 - pfx_px;
 int val_px = val_len * 6;
 if (val_px <= avail) return 0;
 int pause = (1200 / cfg_ms) < 2 ? 2 : (1200 / cfg_ms);
 int step = (cfg_px > 0) ? cfg_px : 6;
 if (mode == 2 || mode == 5) {
  int span = (val_len + 3) * 6;
  int max_t = pause + (span + step - 1) / step;
  return tick <= max_t;
 }
 return 1;
}

/* Push 8x128 framebuffer pages over GPIO v2 lines to ST7565R RAM */
static void flush_fb(void) {
 wr(0, 0x40);
 int p, x; for (p = 0; p < 8; p++) { wr(0, 0xB0 | p); wr(0, 0x10); wr(0, 0x00); for (x = 0; x < 128; x++) wr(1, fb[p][x]); }
}

static void cmd_str(const char *cmd, char *out, size_t n, const char *def) {
 char wcmd[300]; const char *run = cmd;
 if (!strchr(cmd, '\'')) { snprintf(wcmd, sizeof(wcmd), "timeout 2 sh -c '%s'", cmd); run = wcmd; }
 FILE *f = popen(run, "r");
 if (f && fgets(out, n, f)) out[strcspn(out, "\r\n")] = 0;
 else snprintf(out, n, "%s", def);
 if (f) pclose(f);
}

static void file_str(const char *path, int div, char *out, size_t n) {
 FILE *f = fopen(path, "r"); if (!f) { snprintf(out, n, "N/A"); return; }
 if (div > 0) { long v = 0; if (fscanf(f, "%ld", &v) == 1) snprintf(out, n, "%ld", v / div); else snprintf(out, n, "0"); }
 else if (fgets(out, n, f)) out[strcspn(out, "\r\n")] = 0;
 else out[0] = 0;
 fclose(f);
}

static int read_i(const char *p) { FILE *f = fopen(p, "r"); int v = -1; if (f) { if (fscanf(f, "%d", &v) != 1) v = -1; fclose(f); } return v; }
static uint64_t read_u64(const char *p) { FILE *f = fopen(p, "r"); uint64_t v = 0; if (f) { if (fscanf(f, "%llu", &v) != 1) v = 0; fclose(f); } return v; }

static void update_net_rates(void) {
 struct timespec ts; clock_gettime(CLOCK_MONOTONIC, &ts);
 uint64_t now = (uint64_t)ts.tv_sec * 1000000000ULL + (uint64_t)ts.tv_nsec;
 const char *nif = access("/sys/class/net/br0", F_OK) == 0 ? "br0" : "br-lan";
 char rxp[80], txp[80]; snprintf(rxp, sizeof(rxp), "/sys/class/net/%s/statistics/rx_bytes", nif); snprintf(txp, sizeof(txp), "/sys/class/net/%s/statistics/tx_bytes", nif);
 uint64_t rx = read_u64(rxp), tx = read_u64(txp);
 if (prev_ns > 0 && now > prev_ns) {
  uint64_t dt_ms = (now - prev_ns) / 1000000ULL;
  if (dt_ms > 0) { cur_rx_bps = (rx >= prev_rx) ? ((rx - prev_rx) * 1000ULL / dt_ms) : 0; cur_tx_bps = (tx >= prev_tx) ? ((tx - prev_tx) * 1000ULL / dt_ms) : 0; }
 }
 prev_ns = now; prev_rx = rx; prev_tx = tx;
}

static void fmt_rate(uint64_t bps, char *out, size_t n) {
 if (bps >= 1048576ULL) snprintf(out, n, "%llu.%lluM", bps >> 20, ((bps % 1048576ULL) * 10ULL) >> 20);
 else snprintf(out, n, "%lluK", bps >> 10);
}

static void load_defaults(void) {
 num_pages = 3;
 snprintf(pages[0][0], MAX_TPL, "{hostname} {page}{auto}");
 snprintf(pages[0][2], MAX_TPL, "IP: {ip}");
 snprintf(pages[0][3], MAX_TPL, "Up: {uptime}");
 snprintf(pages[0][4], MAX_TPL, "RAM: {ram}");
 snprintf(pages[0][5], MAX_TPL, "CPU:{cpu_temp}C Fan:{fan}");
 snprintf(pages[0][7], MAX_TPL, "{date}       {time}");
 snprintf(pages[1][0], MAX_TPL, "Storage & RAID  {page}{auto}");
 snprintf(pages[1][2], MAX_TPL, "SATA Bays: {sata}");
 snprintf(pages[1][4], MAX_TPL, "RAID: {raid}");
 snprintf(pages[1][6], MAX_TPL, "Flash: {flash}");
 snprintf(pages[2][0], MAX_TPL, "Network & Load  {page}{auto}");
 snprintf(pages[2][2], MAX_TPL, "eth0:{eth0_speed} eth1:{eth1_speed}");
 snprintf(pages[2][3], MAX_TPL, "RX:{rx_rate} TX:{tx_rate}");
 snprintf(pages[2][5], MAX_TPL, "Load: {load}");
}

static const uint8_t default_logo_bmp[1086] = {
 0x42, 0x4d, 0x3e, 0x04, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x3e, 0x00, 0x00, 0x00, 0x28, 0x00,
 0x00, 0x00, 0x80, 0x00, 0x00, 0x00, 0x40, 0x00, 0x00, 0x00, 0x01, 0x00, 0x01, 0x00, 0x00, 0x00,
 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0xc4, 0x0e, 0x00, 0x00, 0xc4, 0x0e, 0x00, 0x00, 0x02, 0x00,
 0x00, 0x00, 0x02, 0x00, 0x00, 0x00, 0xff, 0xff, 0xff, 0xff, 0x00, 0x00, 0x00, 0xff, 0x00, 0x00,
 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
 0x01, 0x80, 0x79, 0xc0, 0xfc, 0xfe, 0x03, 0x87, 0x8e, 0x38, 0x38, 0x00, 0x00, 0x00, 0x00, 0x00,
 0x0e, 0x00, 0xfd, 0xc3, 0xfe, 0xff, 0x83, 0x8f, 0xce, 0x38, 0x38, 0x00, 0x00, 0x00, 0x00, 0x00,
 0x38, 0x01, 0xff, 0xc7, 0xc6, 0xe1, 0xc3, 0x8f, 0xfe, 0x38, 0x38, 0x00, 0x00, 0x00, 0x00, 0x00,
 0xf0, 0x01, 0xe3, 0xcf, 0x00, 0xe0, 0xe3, 0x9e, 0x3e, 0x38, 0x38, 0x00, 0x00, 0x00, 0x00, 0x03,
 0xc0, 0x01, 0xc1, 0xce, 0x00, 0xe0, 0xe3, 0x9c, 0x1e, 0x38, 0x38, 0x00, 0x00, 0x00, 0x00, 0x07,
 0x80, 0x03, 0xc1, 0xce, 0x00, 0xe0, 0xe3, 0x9c, 0x1e, 0x38, 0x38, 0x00, 0x00, 0x00, 0x00, 0x0f,
 0x00, 0x03, 0xc1, 0xce, 0x00, 0xe0, 0x73, 0x9c, 0x1e, 0x38, 0x38, 0x00, 0x00, 0x00, 0x00, 0x1e,
 0x00, 0x03, 0x81, 0xce, 0x00, 0xe0, 0x73, 0x8e, 0x0e, 0x38, 0x38, 0x00, 0x00, 0x00, 0x00, 0x38,
 0x00, 0x03, 0x81, 0xdf, 0xfe, 0xe0, 0x73, 0x8f, 0x1e, 0x38, 0x38, 0x00, 0x00, 0x00, 0x00, 0x78,
 0x00, 0x03, 0x81, 0xdf, 0xfe, 0xe0, 0x73, 0x87, 0xfe, 0x38, 0x38, 0x00, 0x00, 0x00, 0x00, 0xf0,
 0x00, 0x03, 0x81, 0xce, 0x0e, 0xe0, 0x73, 0x80, 0x7e, 0x38, 0x38, 0x00, 0x00, 0x00, 0x01, 0xe0,
 0x00, 0x03, 0xc1, 0xce, 0x0e, 0xf0, 0xf3, 0x80, 0x0e, 0x38, 0x38, 0x00, 0x00, 0x00, 0x01, 0xe0,
 0x00, 0x01, 0xc1, 0xce, 0x0e, 0xf0, 0xf3, 0x80, 0x1e, 0x38, 0x38, 0x00, 0x00, 0x00, 0x03, 0xc0,
 0x00, 0x01, 0xc1, 0xce, 0x1c, 0xf9, 0xe3, 0x84, 0x1c, 0x3c, 0x38, 0x00, 0x00, 0x00, 0x07, 0xc0,
 0x00, 0x00, 0xf3, 0xc7, 0x1c, 0xef, 0xe3, 0x8f, 0xfc, 0x3f, 0xf8, 0x00, 0x00, 0x00, 0x07, 0x80,
 0x00, 0x00, 0xff, 0xc3, 0xf8, 0xef, 0xc3, 0x8f, 0xfc, 0x7b, 0xf0, 0x00, 0x00, 0x00, 0x0f, 0x80,
 0x00, 0x00, 0x3f, 0xc1, 0xf0, 0xe3, 0x80, 0x83, 0xf0, 0x09, 0xe0, 0x00, 0x00, 0x00, 0x0f, 0x00,
 0x00, 0x00, 0x01, 0xc0, 0x00, 0xe0, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x1f, 0x80,
 0x00, 0x00, 0x01, 0xc0, 0x00, 0xe0, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x1f, 0x00,
 0x00, 0x00, 0x01, 0xc0, 0x00, 0xe0, 0x01, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x1e, 0x00,
 0x00, 0x00, 0x01, 0xc0, 0x00, 0xe0, 0x03, 0x80, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x3c, 0x00,
 0x00, 0xdf, 0xe1, 0xc0, 0x01, 0xe0, 0x07, 0xc0, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x38, 0x00,
 0x01, 0x7f, 0xfc, 0x00, 0x00, 0x20, 0x03, 0x80, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x38, 0x00,
 0x00, 0xe0, 0x1e, 0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x38, 0x00,
 0x01, 0x80, 0x07, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x38, 0x00,
 0x03, 0x00, 0x03, 0x80, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x38, 0x00,
 0x06, 0x00, 0x00, 0xe0, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x70, 0x00,
 0x0c, 0x02, 0x00, 0x60, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x70, 0x00,
 0x0c, 0x00, 0x00, 0x70, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x70, 0x00,
 0x18, 0x00, 0x00, 0x78, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x70, 0x00,
 0x18, 0x00, 0x00, 0x38, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x70, 0x00,
 0x18, 0x00, 0x00, 0x18, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x70, 0x00,
 0x18, 0x00, 0x00, 0x1c, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x78, 0x00,
 0x18, 0x00, 0x00, 0x1c, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x38, 0x00,
 0x18, 0x00, 0x00, 0x1e, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x38, 0x00,
 0x08, 0x00, 0x00, 0x1e, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x78, 0x00,
 0x08, 0x00, 0x00, 0x1e, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x78, 0x00,
 0x0c, 0x00, 0x00, 0x1c, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x3c, 0x00,
 0x06, 0x00, 0x00, 0x1e, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x3c, 0x00,
 0x02, 0x00, 0x00, 0x1c, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x3e, 0x00,
 0x01, 0x80, 0x00, 0x1c, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x1e, 0x00,
 0x00, 0xf1, 0x80, 0x3c, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x1e, 0x00,
 0x00, 0x3e, 0x00, 0x3c, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x0f, 0x00,
 0x00, 0x00, 0x00, 0x38, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x0f, 0x80,
 0x00, 0x00, 0x00, 0x7a, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x07, 0xc0,
 0x00, 0x00, 0x00, 0x7e, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x03, 0xe0,
 0x00, 0x00, 0x00, 0xfe, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x03, 0xf0,
 0x00, 0x00, 0x01, 0xfe, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x01, 0xfc,
 0x00, 0x00, 0x03, 0xfc, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x01, 0xfe,
 0x00, 0x00, 0x07, 0xf8, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0xff,
 0x80, 0x00, 0x0f, 0xf0, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x7f,
 0xe0, 0x00, 0x1f, 0xf0, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x3f,
 0xf8, 0x00, 0xff, 0xc0, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x1f,
 0xff, 0xff, 0xff, 0x80, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x07,
 0xff, 0xff, 0xff, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x01,
 0xff, 0xff, 0xfc, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
 0x7f, 0xff, 0xc0, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
 0x1f, 0xfe, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00,
 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00
};

static void ensure_default_logo(void) {
 mkdir("/etc/ix4-lcd", 0755);
 if (access("/etc/ix4-lcd/logo.bmp", F_OK) == 0) return;
 FILE *lf = fopen("/etc/ix4-lcd/logo.bmp", "wb");
 if (!lf) return;
 fwrite(default_logo_bmp, 1, sizeof(default_logo_bmp), lf);
 fclose(lf);
}

/* Auto-generate default 4-page /etc/ix4-lcd/ix4-lcd.conf if missing */
static void write_default_conf(const char *path) {
 char dir[256];
 snprintf(dir, sizeof(dir), "%s", path);
 char *sl = strrchr(dir, '/');
 if (sl && sl != dir) { *sl = 0; mkdir(dir, 0755); }
 FILE *out = fopen(path, "w");
 if (!out) return;
 fputs(
  "# Lenovo/Iomega ix4-300d ST7565R 128x64 Front-Panel LCD Configuration\n"
  "default_page=1\nbacklight=3\ninvert=1\ncontrast=38\nrefresh=5\n"
  "auto_scroll=0\nmarquee_ms=400\npixel_scroll=6\nsave_buttons=0\nscreensaver=0\n\n"
  "[page]\nbmp=logo.bmp\nrow0=        {hostname}\nrow1=        {ip}\nrow2=        {time_sec}\n\n"
  "[page]\nrow0={page} {hostname} \nrow2={date}   {time_sec}\nrow4=Up: {uptime}\n"
  "row5=RAM: {ram}\nrow6=CPU:{cpu_load}% {cpu_temp}C Fan:{fan}\nrow7=Flash:{flash}\n\n"
  "[page]\nrow0={page} Storage & RAID\nrow2=SATA Bays: {sata}\nrow4=RAID: {raid}\nrow6=Flash:{flash}\n\n"
  "[page]\nrow0={page} Network & Load\nrow1=IP:{ip}\nrow5=eth0:{eth0_speed} eth1:{eth1_speed}\n"
  "row6=RX:{rx_rate} TX:{tx_rate}\nrow7=Load: {load}\n",
  out);
 fclose(out);
}

/* Parse INI config ([page] and [token] sections) into runtime state */
static void load_conf(const char *path) {
 FILE *f = fopen(path, "r"); char line[2048]; int sec = 0, cur_p = -1, cur_t = -1;
 memset(pages, 0, sizeof(pages)); memset(page_bmp, 0, sizeof(page_bmp)); memset(page_b64, 0, sizeof(page_b64)); memset(page_bmp_inv, 0, sizeof(page_bmp_inv));
 memset(ctoks, 0, sizeof(ctoks)); num_ctoks = 0; num_pages = 0; cfg_err = 0; err_sleep = 0;
 ensure_default_logo();
 if (!f) { write_default_conf(path); f = fopen(path, "r"); }
 if (!f) { load_defaults(); return; }
 while (fgets(line, sizeof(line), f)) {
  if (!strchr(line, '\n')) { int ch; while ((ch = fgetc(f)) != '\n' && ch != EOF); }
  line[strcspn(line, "\r\n")] = 0;
  char *p = line; while (*p && isspace((unsigned char)*p)) p++;
  if (!*p || *p == '#') continue;
  if (strcmp(p, "[token]") == 0) { if (cur_t + 1 < MAX_TOKENS) { cur_t++; num_ctoks = cur_t + 1; sec = 1; } else sec = 0; continue; }
  if (strcmp(p, "[page]") == 0) { if (cur_p + 1 < MAX_PAGES) { cur_p++; num_pages = cur_p + 1; sec = 2; } else sec = 0; continue; }
  char *eq = strchr(p, '='); if (!eq) continue; *eq++ = 0;
  if (sec == 0) {
   if (!strcmp(p, "default_page")) cfg_def_pg = atoi(eq);
   else if (!strcmp(p, "backlight")) cfg_bl = atoi(eq) & 3;
   else if (!strcmp(p, "invert")) cfg_inv = atoi(eq) ? 1 : 0;
   else if (!strcmp(p, "contrast")) cfg_con = atoi(eq) & 63;
   else if (!strcmp(p, "refresh")) { cfg_ref = atoi(eq); if (cfg_ref < 1) cfg_ref = 1; }
   else if (!strcmp(p, "auto_scroll")) cfg_auto = atoi(eq) ? 1 : 0;
   else if (!strcmp(p, "marquee_ms")) { cfg_ms = atoi(eq); if (cfg_ms < 20) cfg_ms = 20; }
   else if (!strcmp(p, "pixel_scroll")) { int v = atoi(eq); cfg_px = (v == 1 || v == 2 || v == 4 || v == 6) ? v : 6; }
   else if (!strcmp(p, "save_buttons")) cfg_save = atoi(eq) ? 1 : 0;
   else if (!strcmp(p, "screensaver")) { cfg_ss = atoi(eq); if (cfg_ss < 0) cfg_ss = 0; }
   else if (!strcmp(p, "error")) {
    cfg_err = 1;
    load_defaults();
    memmove(&pages[1], &pages[0], sizeof(pages[0]) * 3);
    memset(&pages[0], 0, sizeof(pages[0]));
    num_pages = 4;
    snprintf(pages[0][0], MAX_TPL, "CONFIG ERROR!   {page}{auto}");
    snprintf(pages[0][2], MAX_TPL, "%s", eq);
    snprintf(pages[0][5], MAX_TPL, "Hold Top: Reset Cfg");
    snprintf(pages[0][7], MAX_TPL, "Hold Bot: Screen Off");
   }
  } else if (sec == 1 && cur_t >= 0) {
   if (!strcmp(p, "name")) snprintf(ctoks[cur_t].name, sizeof(ctoks[cur_t].name), "%s", eq);
   else if (!strcmp(p, "file")) snprintf(ctoks[cur_t].file, sizeof(ctoks[cur_t].file), "%s", eq);
   else if (!strcmp(p, "cmd")) snprintf(ctoks[cur_t].cmd, sizeof(ctoks[cur_t].cmd), "%s", eq);
   else if (!strcmp(p, "div")) ctoks[cur_t].div = atoi(eq);
   else if (!strcmp(p, "ttl")) ctoks[cur_t].ttl = atoi(eq);
  } else if (sec == 2 && cur_p >= 0 && !strcmp(p, "bmp")) {
   snprintf(page_bmp[cur_p], sizeof(page_bmp[cur_p]), "%s", eq);
  } else if (sec == 2 && cur_p >= 0 && !strcmp(p, "bmp_b64")) {
   snprintf(page_b64[cur_p], sizeof(page_b64[cur_p]), "%s", eq);
  } else if (sec == 2 && cur_p >= 0 && !strcmp(p, "bmp_invert")) {
   page_bmp_inv[cur_p] = atoi(eq) ? 1 : 0;
  } else if (sec == 2 && cur_p >= 0 && strncmp(p, "row", 3) == 0 && p[3] >= '0' && p[3] <= '7') {
   int ri = p[3] - '0';
   if (p[4] == 0) {
    snprintf(pages[cur_p][ri], MAX_TPL, "%s", eq);
   } else if (!strcmp(p + 4, "_scroll")) {
    if (!strcmp(eq, "none")) page_scroll[cur_p][ri] = 1;
    else if (!strcmp(eq, "once")) page_scroll[cur_p][ri] = 2;
    else if (!strcmp(eq, "pingpong")) page_scroll[cur_p][ri] = 3;
    else if (!strcmp(eq, "reverse")) page_scroll[cur_p][ri] = 4;
    else if (!strcmp(eq, "reverse_once")) page_scroll[cur_p][ri] = 5;
    else page_scroll[cur_p][ri] = 0;
   }
  }
 }
 fclose(f);
 if (num_pages <= 0) load_defaults();
}

static int eval_custom_tok(const char *tok, char *val, size_t n) {
 int i; struct timespec ts; clock_gettime(CLOCK_MONOTONIC, &ts);
 for (i = 0; i < num_ctoks; i++) {
  if (ctoks[i].name[0] && !strcmp(tok, ctoks[i].name)) {
   if (ctoks[i].ttl > 0 && ctoks[i].last_ts > 0 && (ts.tv_sec - ctoks[i].last_ts) < ctoks[i].ttl) {
    snprintf(val, n, "%s", ctoks[i].cache);
    return 1;
   }
   if (ctoks[i].file[0]) file_str(ctoks[i].file, ctoks[i].div, val, n);
   else if (ctoks[i].cmd[0]) cmd_str(ctoks[i].cmd, val, n, "");
   snprintf(ctoks[i].cache, sizeof(ctoks[i].cache), "%s", val);
   ctoks[i].last_ts = ts.tv_sec ? ts.tv_sec : 1;
   return 1;
  }
 }
 return 0;
}

/* Expand built-in {tokens}, custom [token]s, and $(cmd) substitutions */
static void expand_row(const char *tpl, char *out, size_t maxn, int pg, int auto_s) {
 size_t o = 0; const char *s = tpl;
 while (*s && o + 1 < maxn) {
  if (s[0] == '$' && s[1] == '(') {
   const char *end = strchr(s + 2, ')');
   if (end && (size_t)(end - (s + 2)) < 255) {
    char cmd[260], val[128];
    memcpy(cmd, s + 2, end - (s + 2)); cmd[end - (s + 2)] = 0;
    cmd_str(cmd, val, sizeof(val), ""); o += snprintf(out + o, maxn - o, "%s", val); s = end + 1; continue;
   }
  } else if (*s == '{') {
   const char *end = strchr(s + 1, '}');
   if (end && (size_t)(end - (s + 1)) < 24) {
    char tok[24], val[64];
    memcpy(tok, s + 1, end - (s + 1)); tok[end - (s + 1)] = 0; val[0] = 0;
    if (eval_custom_tok(tok, val, sizeof(val))) {}
    else if (!strcmp(tok, "page")) snprintf(val, sizeof(val), "%d/%d", pg + 1, num_pages);
    else if (!strcmp(tok, "auto")) snprintf(val, sizeof(val), "%c", auto_s ? '*' : ' ');
    else if (!strcmp(tok, "date")) { tzset(); time_t now = time(NULL); struct tm *tm = localtime(&now); if (tm) strftime(val, sizeof(val), "%Y-%m-%d", tm); }
    else if (!strcmp(tok, "time")) { tzset(); time_t now = time(NULL); struct tm *tm = localtime(&now); if (tm) strftime(val, sizeof(val), "%H:%M", tm); }
    else if (!strcmp(tok, "time_sec")) { tzset(); time_t now = time(NULL); struct tm *tm = localtime(&now); if (tm) strftime(val, sizeof(val), "%H:%M:%S", tm); }
    else if (!strcmp(tok, "hostname")) { if (gethostname(val, sizeof(val)) != 0) snprintf(val, sizeof(val), "ix4-300d"); val[sizeof(val)-1] = 0; }
    else if (!strcmp(tok, "kernel")) { struct utsname u; if (uname(&u) == 0) snprintf(val, sizeof(val), "%.63s", u.release); }
    else if (!strcmp(tok, "ip")) cmd_str("ip -4 -o addr show br0 2>/dev/null | awk '{print $4; exit}' | cut -d/ -f1 | grep . || ip -4 route get 1.1.1.1 2>/dev/null | awk '{for(i=1;i<=NF;i++) if($i==\"src\"){print $(i+1); exit}}'", val, sizeof(val), "No IP");
    else if (!strcmp(tok, "eth0_ip")) cmd_str("ip -4 -o addr show eth0 2>/dev/null | awk '{print $4}' | cut -d/ -f1", val, sizeof(val), "None");
    else if (!strcmp(tok, "eth1_ip")) cmd_str("ip -4 -o addr show eth1 2>/dev/null | awk '{print $4}' | cut -d/ -f1", val, sizeof(val), "None");
    else if (!strcmp(tok, "eth0_speed") || !strcmp(tok, "eth1_speed")) {
     char sp[64]; snprintf(sp, sizeof(sp), "/sys/class/net/%.4s/speed", tok);
     int spd = read_i(sp); if (spd > 0) snprintf(val, sizeof(val), "%dM", spd); else snprintf(val, sizeof(val), "down");
    } else if (!strcmp(tok, "rx_rate")) fmt_rate(cur_rx_bps, val, sizeof(val));
    else if (!strcmp(tok, "tx_rate")) fmt_rate(cur_tx_bps, val, sizeof(val));
    else if (!strcmp(tok, "uptime")) {
     struct sysinfo si; sysinfo(&si); long d = si.uptime / 86400, h = (si.uptime % 86400) / 3600, m = (si.uptime % 3600) / 60;
     if (d > 0) snprintf(val, sizeof(val), "%ldd %ldh %ldm", d, h, m); else snprintf(val, sizeof(val), "%ldh %ldm", h, m);
    } else if (!strcmp(tok, "ram")) {
     FILE *mf = fopen("/proc/meminfo", "r"); unsigned long tot = 0, avail = 0, k = 0; char key[32];
     if (mf) { while (fscanf(mf, "%31s %lu kB", key, &k) == 2) { if (!strcmp(key, "MemTotal:")) tot = k; else if (!strcmp(key, "MemAvailable:")) avail = k; } fclose(mf); }
     if (tot > 0 && avail > 0) snprintf(val, sizeof(val), "%lu/%lu MB", (tot - avail) >> 10, tot >> 10);
     else { struct sysinfo si; sysinfo(&si); snprintf(val, sizeof(val), "%lu/%lu MB", (si.totalram - si.freeram) >> 20, si.totalram >> 20); }
    }
    else if (!strcmp(tok, "soc_temp")) { int v = read_i("/sys/class/thermal/thermal_zone0/temp"); snprintf(val, sizeof(val), "%d", v > 0 ? v / 1000 : 0); }
    else if (!strcmp(tok, "cpu_temp") || !strcmp(tok, "board_temp") || !strcmp(tok, "bay_temp") || !strcmp(tok, "fan")) {
     glob_t g; int v = -1;
     if (glob("/sys/bus/i2c/devices/0-002e/hwmon/hwmon*", 0, NULL, &g) == 0 && g.gl_pathc > 0) {
      char p[128]; const char *fn = !strcmp(tok, "cpu_temp") ? "temp1_input" : (!strcmp(tok, "board_temp") ? "temp2_input" : (!strcmp(tok, "bay_temp") ? "temp3_input" : "fan1_input"));
      snprintf(p, sizeof(p), "%s/%s", g.gl_pathv[0], fn); v = read_i(p);
     } globfree(&g); if (!strcmp(tok, "fan")) snprintf(val, sizeof(val), "%4d", v > 0 ? v : 0);
     else snprintf(val, sizeof(val), "%d", v > 0 ? v / 1000 : 0);
    } else if (!strncmp(tok, "hdd", 3) && tok[3] >= '1' && tok[3] <= '4' && !strcmp(tok + 4, "_temp")) {
     glob_t g; char pat[80]; int v = -1;
     snprintf(pat, sizeof(pat), "/sys/block/sd%c/device/hwmon/hwmon*/temp1_input", 'a' + (tok[3] - '1'));
     if (glob(pat, 0, NULL, &g) == 0 && g.gl_pathc > 0) v = read_i(g.gl_pathv[0]);
     globfree(&g); if (v > 0) snprintf(val, sizeof(val), "%dC", v / 1000); else snprintf(val, sizeof(val), "--");
    } else if (!strcmp(tok, "sata")) {
     int i; char d[32];
     for (i = 0; i < 4; i++) { snprintf(d, sizeof(d), "/sys/block/sd%c", 'a' + i); val[i] = access(d, F_OK) == 0 ? ('1' + i) : '-'; }
     val[4] = 0;
    } else if (!strcmp(tok, "raid")) cmd_str("awk '/^md/{lvl=\"active\"; if(match($0,/raid[0-9]+/)) lvl=substr($0,RSTART,RLENGTH); printf \"%s:%s\", $1, lvl; found=1; exit} END{if(!found) print \"None\"}' /proc/mdstat 2>/dev/null", val, sizeof(val), "None");
    else if (!strcmp(tok, "flash")) cmd_str("mountpoint -q /overlay 2>/dev/null && df -h /overlay | awk 'NR==2{printf \"%s/%s (%s)\", $3, $2, $5}' || df -h / | awk 'NR==2{printf \"%s/%s (%s)\", $3, $2, $5}'", val, sizeof(val), "N/A");
    else if (!strcmp(tok, "mnt_used")) cmd_str("mp=$(awk '$1 ~ /^\\/dev\\/(md|mapper)/ || $2 ~ /^\\/(mnt|srv)\\// {print $2; exit}' /proc/mounts); test -z \"$mp\" && mountpoint -q /mnt 2>/dev/null && mp=/mnt; test -n \"$mp\" && df -h \"$mp\" | awk 'NR==2{printf \"%s/%s (%s)\", $3, $2, $5}' || echo N/A", val, sizeof(val), "N/A");
    else if (!strcmp(tok, "mnt_free")) cmd_str("mp=$(awk '$1 ~ /^\\/dev\\/(md|mapper)/ || $2 ~ /^\\/(mnt|srv)\\// {print $2; exit}' /proc/mounts); test -z \"$mp\" && mountpoint -q /mnt 2>/dev/null && mp=/mnt; test -n \"$mp\" && df -h \"$mp\" | awk 'NR==2{print $4}' || echo N/A", val, sizeof(val), "N/A");
    else if (!strcmp(tok, "smb_clients")) cmd_str("smbstatus -b 2>/dev/null | awk 'NR>4 && NF{c++} END{print c+0}'", val, sizeof(val), "0");
    else if (!strcmp(tok, "eth0")) cmd_str("cat /sys/class/net/eth0/operstate 2>/dev/null", val, sizeof(val), "down");
    else if (!strcmp(tok, "eth1")) cmd_str("cat /sys/class/net/eth1/operstate 2>/dev/null", val, sizeof(val), "down");
    else if (!strcmp(tok, "load")) cmd_str("awk '{print $1\" \"$2\" \"$3}' /proc/loadavg 2>/dev/null", val, sizeof(val), "0.00");
    else if (!strcmp(tok, "cpu_load")) snprintf(val, sizeof(val), "%3d", read_cpu_load());
    o += snprintf(out + o, maxn - o, "%s", val); s = end + 1; continue;
   }
  }
  out[o++] = *s++;
 }
 out[o] = 0;
}

static int refresh_page_data(int pg, int auto_s) {
 int r, need_marquee = 0; update_net_rates();
 for (r = 0; r < 8; r++) {
  expand_row(pages[pg][r], rendered[r], MAX_OUT, pg, auto_s);
  if (row_needs_scroll(pg, r, 0)) need_marquee = 1;
 }
 return need_marquee;
}

static int b64_val(char ch) { if (ch >= 'A' && ch <= 'Z') return ch - 'A'; if (ch >= 'a' && ch <= 'z') return ch - 'a' + 26; if (ch >= '0' && ch <= '9') return ch - '0' + 52; return (ch == '+') ? 62 : (ch == '/' ? 63 : -1); }

static void render_bmp_buf(const uint8_t *buf, size_t len, int inv) {
 if (len < 1086 || buf[0] != 'B' || buf[1] != 'M') return;
 uint32_t off = buf[10] | (buf[11] << 8) | (buf[12] << 16) | (buf[13] << 24);
 int32_t w = (int32_t)(buf[18] | (buf[19] << 8) | (buf[20] << 16) | (buf[21] << 24));
 int32_t h = (int32_t)(buf[22] | (buf[23] << 8) | (buf[24] << 16) | (buf[25] << 24));
 uint16_t bpp = buf[28] | (buf[29] << 8); int top_down = (h < 0); if (h < 0) h = -h;
 if (w == 128 && h == 64 && bpp == 1 && off >= 62 && off + 1024 <= len) {
  const uint8_t *raw = buf + off; int pal0_dark = ((buf[54] + buf[55] + buf[56]) < (buf[58] + buf[59] + buf[60])); int y, x;
  for (y = 0; y < 64; y++) { int sy = top_down ? y : (63 - y); for (x = 0; x < 128; x++) {
   int bit = (raw[sy * 16 + (x >> 3)] >> (7 - (x & 7))) & 1; int ink = pal0_dark ? !bit : bit; if (inv) ink = !ink;
   if (ink) fb[y >> 3][x] |= (1U << (y & 7));
  } }
 }
}

/* Decode 128x64 1-bit Windows BMP (file or inline base64) into framebuffer */
static void draw_bmp_bg(int pg) {
 if (pg < 0 || pg >= num_pages) return;
 if (page_b64[pg][0]) {
  uint8_t dec[1200]; size_t out_len = 0; const char *s = page_b64[pg];
  while (*s && out_len + 3 <= sizeof(dec)) {
   int v0 = b64_val(s[0]), v1 = s[1] ? b64_val(s[1]) : -1; if (v0 < 0 || v1 < 0) break;
   dec[out_len++] = (uint8_t)((v0 << 2) | (v1 >> 4));
   if (s[2] && s[2] != '=') { int v2 = b64_val(s[2]); if (v2 < 0) break; dec[out_len++] = (uint8_t)(((v1 & 0xf) << 4) | (v2 >> 2));
    if (s[3] && s[3] != '=') { int v3 = b64_val(s[3]); if (v3 < 0) break; dec[out_len++] = (uint8_t)(((v2 & 0x3) << 6) | v3); } }
   if (!s[1] || !s[2] || !s[3]) break; s += 4;
  } render_bmp_buf(dec, out_len, page_bmp_inv[pg]); return;
 }
 if (!page_bmp[pg][0]) return;
 char bpath[160];
 if (page_bmp[pg][0] == '/') snprintf(bpath, sizeof(bpath), "%s", page_bmp[pg]);
 else snprintf(bpath, sizeof(bpath), "/etc/ix4-lcd/%s", page_bmp[pg]);
 FILE *f = fopen(bpath, "rb"); if (!f) return;
 uint8_t buf[1200]; size_t n = fread(buf, 1, sizeof(buf), f); fclose(f);
 render_bmp_buf(buf, n, page_bmp_inv[pg]);
}

static void draw_frame(int cur_pg, int tick) {
 int r; memset(fb, 0, sizeof(fb)); draw_bmp_bg(cur_pg);
 for (r = 0; r < 8; r++) {
  int len = (int)strlen(rendered[r]); if (len == 0) continue;
  uint8_t mode = page_scroll[cur_pg][r];
  if (len <= 21 || mode == 1) { puts_fb_clip(r, 0, 0, 128, rendered[r]); continue; }
  int pfx_c = 0, pfx_px = row_split_prefix(rendered[r], &pfx_c);
  if (pfx_c > 0) {
   char pfx[20]; snprintf(pfx, sizeof(pfx), "%.*s", pfx_c, rendered[r]);
   puts_fb_clip(r, 0, 0, pfx_px, pfx);
  }
  const char *val = rendered[r] + pfx_c;
  int val_len = len - pfx_c, avail = 128 - pfx_px, val_px = val_len * 6;
  if (val_px <= avail) { puts_fb_clip(r, pfx_px, pfx_px, 128, val); continue; }
  int pause = (1200 / cfg_ms) < 2 ? 2 : (1200 / cfg_ms);
  int step = (cfg_px > 0) ? cfg_px : 6;
  char wrap[MAX_OUT * 2 + 8];
  snprintf(wrap, sizeof(wrap), "%s   %s", val, val);
  int span = (val_len + 3) * 6;
  int px_off = 0;
  if (mode == 3) {
   int max_s = val_px - avail;
   int move_t = (max_s + step - 1) / step;
   int cyc = (pause + move_t) * 2;
   int pos = tick % cyc;
   if (pos < pause) px_off = 0;
   else if (pos < pause + move_t) { px_off = (pos - pause) * step; if (px_off > max_s) px_off = max_s; }
   else if (pos < pause * 2 + move_t) px_off = max_s;
   else { px_off = max_s - (pos - (pause * 2 + move_t)) * step; if (px_off < 0) px_off = 0; }
   puts_fb_clip(r, pfx_px - px_off, pfx_px, 128, val);
   continue;
  }
  if (tick <= pause) px_off = 0;
  else {
   int adv = (tick - pause) * step;
   if (mode == 2) px_off = (adv >= span) ? 0 : adv;
   else if (mode == 4) px_off = (span - (adv % span)) % span;
   else if (mode == 5) px_off = (adv >= span) ? 0 : ((span - adv) % span);
   else px_off = adv % span;
  }
  int ch_skip = px_off / 6, sub_px = px_off % 6;
  puts_fb_clip(r, pfx_px - sub_px, pfx_px, 128, wrap + ch_skip);
 } flush_fb();
}

#define CODE_SCROLL 0x101 /* BTN_1: Scroll Button */
#define CODE_SELECT 0x100 /* BTN_SELECT: Select Button */

static uint64_t now_ms(void) {
 struct timespec ts;
 clock_gettime(CLOCK_MONOTONIC, &ts);
 return (uint64_t)ts.tv_sec * 1000ULL + (uint64_t)ts.tv_nsec / 1000000ULL;
}

/* Find /dev/input/eventN for front-panel gpio-keys (BTN_0 / BTN_1) */
static int open_gpio_keys(void) {
 glob_t g;
 int found = -1;
 if (glob("/dev/input/event*", 0, NULL, &g) == 0) {
  size_t i;
  for (i = 0; i < g.gl_pathc; i++) {
   int fd = open(g.gl_pathv[i], O_RDONLY | O_NONBLOCK);
   if (fd < 0) continue;
   unsigned long keybits[(KEY_MAX / (sizeof(unsigned long) * 8)) + 1];
   memset(keybits, 0, sizeof(keybits));
   if (ioctl(fd, EVIOCGBIT(EV_KEY, sizeof(keybits)), keybits) >= 0) {
    int has_scroll = (keybits[CODE_SCROLL / (sizeof(unsigned long) * 8)] >> (CODE_SCROLL % (sizeof(unsigned long) * 8))) & 1UL;
    int has_select = (keybits[CODE_SELECT / (sizeof(unsigned long) * 8)] >> (CODE_SELECT % (sizeof(unsigned long) * 8))) & 1UL;
    if (has_scroll || has_select) { found = fd; break; }
   }
   close(fd);
  }
 }
 globfree(&g);
 return found;
}

int main(int argc, char **argv) {
 int c0, c1, opt, i, pg = 0, tick = 0, need_mq = 0; const char *cfg_path = "/etc/ix4-lcd/ix4-lcd.conf";
 struct gpio_v2_line_request r0, r1; struct sigaction sa = { .sa_handler = on_sig };
 sigaction(SIGTERM, &sa, NULL); sigaction(SIGINT, &sa, NULL); sigaction(SIGUSR1, &sa, NULL); sigaction(SIGUSR2, &sa, NULL); sigaction(SIGHUP, &sa, NULL); sigaction(SIGALRM, &sa, NULL);
 while ((opt = getopt(argc, argv, "c:v:")) != -1) { if (opt == 'c') cfg_path = optarg; else if (opt == 'v') cfg_con = (uint8_t)atoi(optarg); }
 load_conf(cfg_path);
 if (!cfg_err && cfg_def_pg >= 1 && cfg_def_pg <= num_pages) pg = cfg_def_pg - 1; else pg = 0;
 c0 = open("/dev/gpiochip0", O_RDONLY); c1 = open("/dev/gpiochip1", O_RDONLY); if (c0 < 0 || c1 < 0) return 1;
 memset(&r0, 0, sizeof(r0)); r0.num_lines = 4; for (i = 0; i < 4; i++) r0.offsets[i] = 28 + i;
 r0.config.flags = GPIO_V2_LINE_FLAG_OUTPUT; snprintf(r0.consumer, sizeof(r0.consumer), "ix4-lcd-c");
 memset(&r1, 0, sizeof(r1)); r1.num_lines = 9; for (i = 0; i < 9; i++) r1.offsets[i] = i;
 r1.config.flags = GPIO_V2_LINE_FLAG_OUTPUT; snprintf(r1.consumer, sizeof(r1.consumer), "ix4-lcd-d");
 if (ioctl(c0, GPIO_V2_GET_LINE_IOCTL, &r0) < 0 || ioctl(c1, GPIO_V2_GET_LINE_IOCTL, &r1) < 0) return 1;
 fd0 = r0.fd; fd1 = r1.fd; close(c0); close(c1);
 set_bl_level(cfg_bl); lcd_init((uint8_t)cfg_con, cfg_inv);
 need_mq = refresh_page_data(pg, cfg_auto); draw_frame(pg, tick);
 int kfd = open_gpio_keys();
 uint64_t scroll_down_ms = 0, select_down_ms = 0;
 int scroll_long_fired = 0, select_long_fired = 0;
 int elapsed_ms = 0, idle_ms = 0;
 while (running) {
  int step_ms = (need_mq && !ss_sleep) ? cfg_ms : (cfg_ref * 1000);
  if (cfg_ss > 0 && !ss_sleep && step_ms > 1000) step_ms = 1000;
  uint64_t t0 = now_ms();
  if (scroll_down_ms && !scroll_long_fired) {
   int rem_hold = (scroll_down_ms + 2000ULL > t0) ? (int)(scroll_down_ms + 2000ULL - t0) : 1;
   if (rem_hold < step_ms) step_ms = rem_hold;
  }
  if (select_down_ms && !select_long_fired) {
   int rem_hold = (select_down_ms + 2000ULL > t0) ? (int)(select_down_ms + 2000ULL - t0) : 1;
   if (rem_hold < step_ms) step_ms = rem_hold;
  }
  int interrupted = 0;
  if (kfd >= 0) {
   struct pollfd pfd = { .fd = kfd, .events = POLLIN };
   int pr = poll(&pfd, 1, step_ms);
   if (!running) break;
   if (pr > 0 && (pfd.revents & POLLIN)) {
    struct input_event ev;
    while (read(kfd, &ev, sizeof(ev)) == (ssize_t)sizeof(ev)) {
     if (ev.type != EV_KEY) continue;
     if (ev.code == CODE_SCROLL) {
      if (ev.value == 1) { scroll_down_ms = now_ms(); scroll_long_fired = 0; }
      else if (ev.value == 0 && scroll_down_ms) {
       if (!scroll_long_fired) next_pg = 1;
       scroll_down_ms = 0; scroll_long_fired = 0;
      }
     } else if (ev.code == CODE_SELECT) {
      if (ev.value == 1) { select_down_ms = now_ms(); select_long_fired = 0; }
      else if (ev.value == 0 && select_down_ms) {
       if (!select_long_fired) next_bl = 1;
       select_down_ms = 0; select_long_fired = 0;
      }
     }
    }
    interrupted = 1;
   } else if (pr < 0) {
    interrupted = 1;
   }
  } else {
   struct timespec req = { step_ms / 1000, (step_ms % 1000) * 1000000L }, rem = {0, 0};
   interrupted = (nanosleep(&req, &rem) < 0); if (!running) break;
  }
  uint64_t t1 = now_ms();
  if (scroll_down_ms && !scroll_long_fired && (t1 - scroll_down_ms) >= 2000ULL) {
   scroll_long_fired = 1; tog_auto = 1; interrupted = 1;
  }
  if (select_down_ms && !select_long_fired && (t1 - select_down_ms) >= 2000ULL) {
   select_long_fired = 1; tog_inv = 1; interrupted = 1;
  }
  int dirty_data = 0;
  if (next_pg || tog_auto || next_bl || tog_inv) {
   idle_ms = 0;
   if (ss_sleep) {
    next_pg = tog_auto = next_bl = tog_inv = 0;
    ss_sleep = 0; wr(0, 0xAF); set_bl_level(cfg_bl); elapsed_ms = 0; dirty_data = 1;
   }
  }
  if (next_pg) { next_pg = 0; if (cfg_auto) { cfg_auto = 0; save_uci_opt("auto_scroll", 0); } pg = (pg + 1) % num_pages; tick = 0; elapsed_ms = 0; dirty_data = 1; }
  if (tog_auto) { tog_auto = 0; if (cfg_err) { if (system("rm -f /etc/ix4-lcd/ix4-lcd.conf && systemctl restart ix4-lcd.service &") < 0) {} } else { cfg_auto = !cfg_auto; save_uci_opt("auto_scroll", cfg_auto); if (cfg_auto) pg = (pg + 1) % num_pages; tick = 0; elapsed_ms = 0; dirty_data = 1; } }
  if (next_bl) { next_bl = 0; if (!err_sleep) { cfg_bl = (cfg_bl + 1) & 3; set_bl_level(cfg_bl); save_uci_opt("backlight", cfg_bl); } }
  if (tog_inv) { tog_inv = 0; if (cfg_err) { err_sleep = !err_sleep; if (err_sleep) { memset(fb, 0, sizeof(fb)); flush_fb(); wr(0, 0xAE); set_bl_level(0); } else { wr(0, 0xAF); set_bl_level(cfg_bl); dirty_data = 1; } } else { cfg_inv = !cfg_inv; wr(0, cfg_inv ? 0xA7 : 0xA6); save_uci_opt("invert", cfg_inv); } }
  if (!interrupted) {
   elapsed_ms += step_ms;
   if (cfg_ss > 0 && !ss_sleep && !cfg_err) {
    idle_ms += step_ms;
    if (idle_ms >= cfg_ss * 1000) {
     ss_sleep = 1;
     memset(fb, 0, sizeof(fb)); flush_fb(); wr(0, 0xAE); set_bl_level(0);
    }
   }
   if (!ss_sleep && need_mq) {
    tick++;
    int r, still = 0;
    for (r = 0; r < 8; r++) if (row_needs_scroll(pg, r, tick)) still = 1;
    need_mq = still;
   }
   if (!ss_sleep && elapsed_ms >= cfg_ref * 1000) { elapsed_ms = 0; if (cfg_auto) { pg = (pg + 1) % num_pages; tick = 0; } dirty_data = 1; }
  }
  if (!ss_sleep && dirty_data) {
   refresh_page_data(pg, cfg_auto);
   int r, still = 0;
   for (r = 0; r < 8; r++) if (row_needs_scroll(pg, r, tick)) still = 1;
   need_mq = still;
  }
  if (!err_sleep && !ss_sleep && (dirty_data || need_mq)) draw_frame(pg, tick);
 }
 if (kfd >= 0) close(kfd);
 memset(fb, 0, sizeof(fb)); flush_fb(); wr(0, 0xAE); set_bl_level(0); return 0;
}
