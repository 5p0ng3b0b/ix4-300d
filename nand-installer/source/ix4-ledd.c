#define _GNU_SOURCE
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <ctype.h>
#include <unistd.h>
#include <fcntl.h>
#include <signal.h>
#include <time.h>

static volatile sig_atomic_t running = 1, reload_cfg = 0;
static void on_term(int s) { (void)s; running = 0; }
static void on_hup(int s)  { (void)s; reload_cfg = 1; }

struct led_cfg {
    char power[64], sys[64], sysfail[64], hdd[64], hddfail[64];
    int poll_ms, pulse_ms, blink_on_ms, blink_off_ms, night_start, night_end;
};

static int parse_hhmm(const char *s) {
    int h, m;
    return (s && sscanf(s, "%d:%d", &h, &m) == 2 && h >= 0 && h < 24 && m >= 0 && m < 60) ? h * 60 + m : -1;
}

static void trim(char *s) {
    char *p = s;
    while (*p && isspace((unsigned char)*p)) p++;
    memmove(s, p, strlen(p) + 1);
    size_t n = strlen(s);
    while (n > 0 && isspace((unsigned char)s[n - 1])) s[--n] = '\0';
}

static void load_cfg(const char *path, struct led_cfg *c) {
    strcpy(c->power, "on"); strcpy(c->sys, "sata-usb");
    strcpy(c->sysfail, "off"); strcpy(c->hdd, "off"); strcpy(c->hddfail, "off");
    c->poll_ms = 80; c->pulse_ms = 40; c->blink_on_ms = 500; c->blink_off_ms = 500;
    c->night_start = c->night_end = -1;
    FILE *f = fopen(path, "r");
    if (!f) return;
    char line[256];
    while (fgets(line, sizeof(line), f)) {
        char *h = strchr(line, '#'); if (h) *h = '\0';
        char *eq = strchr(line, '='); if (!eq) continue;
        *eq = '\0'; trim(line); trim(eq + 1);
        if (!strcmp(line, "POWER_LED")) snprintf(c->power, sizeof(c->power), "%s", eq + 1);
        else if (!strcmp(line, "SYS_LED")) snprintf(c->sys, sizeof(c->sys), "%s", eq + 1);
        else if (!strcmp(line, "SYSFAIL_LED")) snprintf(c->sysfail, sizeof(c->sysfail), "%s", eq + 1);
        else if (!strcmp(line, "HDD_LED")) snprintf(c->hdd, sizeof(c->hdd), "%s", eq + 1);
        else if (!strcmp(line, "HDDFAIL_LED")) snprintf(c->hddfail, sizeof(c->hddfail), "%s", eq + 1);
        else if (!strcmp(line, "SATA_USB_POLL_MS")) { int x = atoi(eq + 1); if (x >= 20 && x <= 5000) c->poll_ms = x; }
        else if (!strcmp(line, "SATA_USB_PULSE_MS")) { int x = atoi(eq + 1); if (x >= 10 && x <= 2000) c->pulse_ms = x; }
        else if (!strcmp(line, "BLINK_ON_MS")) { int x = atoi(eq + 1); if (x >= 20 && x <= 10000) c->blink_on_ms = x; }
        else if (!strcmp(line, "BLINK_OFF_MS")) { int x = atoi(eq + 1); if (x >= 20 && x <= 10000) c->blink_off_ms = x; }
        else if (!strcmp(line, "NIGHT_OFF_START")) c->night_start = parse_hhmm(eq + 1);
        else if (!strcmp(line, "NIGHT_OFF_END")) c->night_end = parse_hhmm(eq + 1);
    }
    fclose(f);
}

static void wsys(const char *led, const char *attr, const char *val) {
    char p[160]; snprintf(p, sizeof(p), "/sys/class/leds/%s/%s", led, attr);
    int fd = open(p, O_WRONLY); if (fd >= 0) { (void)write(fd, val, strlen(val)); close(fd); }
}

static void apply_led(const char *led, const char *m, const struct led_cfg *c, int off) {
    if (off || !strcmp(m, "off")) { wsys(led, "trigger", "none"); wsys(led, "brightness", "0"); }
    else if (!strcmp(m, "on")) wsys(led, "trigger", "default-on");
    else if (!strcmp(m, "blink")) {
        char b1[16], b2[16]; snprintf(b1, 16, "%d", c->blink_on_ms); snprintf(b2, 16, "%d", c->blink_off_ms);
        wsys(led, "trigger", "timer"); wsys(led, "delay_on", b1); wsys(led, "delay_off", b2);
    } else if (!strcmp(m, "sata-usb")) {
        char b1[16]; snprintf(b1, 16, "%d", c->pulse_ms);
        wsys(led, "trigger", "oneshot"); wsys(led, "delay_on", b1); wsys(led, "delay_off", b1);
    } else if (!strncmp(m, "sata", 4) && m[4] >= '1' && m[4] <= '4' && !m[5]) {
        char t[24]; snprintf(t, 24, "ide-disk%c", m[4]); wsys(led, "trigger", t);
    } else if (!strncmp(m, "netdev:", 7)) {
        wsys(led, "trigger", "netdev"); wsys(led, "device_name", m + 7);
        wsys(led, "link", "1"); wsys(led, "rx", "1"); wsys(led, "tx", "1");
    } else if (!strncmp(m, "raw:", 4)) wsys(led, "trigger", m + 4);
    else wsys(led, "trigger", m);
}

static int is_night(const struct led_cfg *c) {
    if (c->night_start < 0 || c->night_end < 0) return 0;
    time_t now = time(NULL); struct tm tm; localtime_r(&now, &tm);
    int cur = tm.tm_hour * 60 + tm.tm_min;
    return (c->night_start <= c->night_end) ? (cur >= c->night_start && cur < c->night_end) : (cur >= c->night_start || cur < c->night_end);
}

static unsigned long long read_sd_io(void) {
    FILE *f = fopen("/proc/diskstats", "r");
    char line[256], dev[64]; unsigned long long tot = 0, r1, r2, r3, r4, w1; unsigned int mj, mn;
    if (!f) return 0;
    while (fgets(line, sizeof(line), f))
        if (sscanf(line, " %u %u %63s %llu %llu %llu %llu %llu", &mj, &mn, dev, &r1, &r2, &r3, &r4, &w1) == 8)
            if (!strncmp(dev, "sd", 2) && dev[2] >= 'a' && dev[2] <= 'z' && !dev[3]) tot += r1 + w1;
    fclose(f); return tot;
}

int main(void) {
    struct sigaction st = { .sa_handler = on_term }, sh = { .sa_handler = on_hup };
    sigaction(SIGTERM, &st, NULL); sigaction(SIGINT, &st, NULL); sigaction(SIGHUP, &sh, NULL);
    struct led_cfg cfg; load_cfg("/etc/ix4-led.conf", &cfg);
    int pn = is_night(&cfg);
    const char *leds[5] = { "ix4-300d:power:white", "ix4-300d:sys:blue", "ix4-300d:sysfail:red", "ix4-300d:hdd:amber", "ix4-300d:hddfail:red" };
    const char *m[5] = { cfg.power, cfg.sys, cfg.sysfail, cfg.hdd, cfg.hddfail };
    for (int i = 0; i < 5; i++) apply_led(leds[i], m[i], &cfg, pn);
    unsigned long long pio = read_sd_io();
    while (running) {
        usleep((useconds_t)cfg.poll_ms * 1000U);
        int nn = is_night(&cfg);
        if (reload_cfg || nn != pn) {
            reload_cfg = 0; load_cfg("/etc/ix4-led.conf", &cfg); pn = is_night(&cfg);
            for (int i = 0; i < 5; i++) apply_led(leds[i], m[i], &cfg, pn);
        }
        if (!pn) {
            unsigned long long cio = read_sd_io();
            if (cio != pio) { pio = cio; for (int i = 0; i < 5; i++) if (!strcmp(m[i], "sata-usb")) wsys(leds[i], "shot", "1"); }
        }
    }
    return 0;
}
